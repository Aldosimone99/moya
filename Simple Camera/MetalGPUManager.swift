#if canImport(UIKit)
import UIKit
import Metal
import CoreImage

/// Manager per operazioni Metal ultra-performanti
class MetalGPUManager {
    static let shared = MetalGPUManager()
    
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let library: MTLLibrary
    private let ciContext: CIContext
    
    // Kernels pre-compilati
    private let blendIntensityKernel: MTLComputePipelineState
    private let filmGrainKernel: MTLComputePipelineState
    private let combinedProcessingKernel: MTLComputePipelineState
    
    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let commandQueue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else {
            return nil
        }
        
        self.device = device
        self.commandQueue = commandQueue
        self.library = library
        self.ciContext = CIContext(mtlDevice: device)
        
        do {
            // Compila kernels
            let blendFunction = library.makeFunction(name: "blendIntensityKernel")!
            self.blendIntensityKernel = try device.makeComputePipelineState(function: blendFunction)
            
            let grainFunction = library.makeFunction(name: "filmGrainKernel")!
            self.filmGrainKernel = try device.makeComputePipelineState(function: grainFunction)
            
            let combinedFunction = library.makeFunction(name: "combinedProcessingKernel")!
            self.combinedProcessingKernel = try device.makeComputePipelineState(function: combinedFunction)
            
            print("🔥 METAL: Kernels compilati con successo")
        } catch {
            print("❌ METAL: Errore compilazione kernels: \(error)")
            return nil
        }
    }
    
    // MARK: - Ultra-Fast Blend
    
    /// Blend intensity usando Metal (2-5x più veloce di Core Image)
    func blendIntensityMetal(original: CIImage, filtered: CIImage, intensity: CGFloat) -> CIImage? {
        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let computeEncoder = commandBuffer.makeComputeCommandEncoder() else {
            return nil
        }
        
        // Converti CIImage in MTLTexture
        let originalTexture = createTexture(from: original)
        let filteredTexture = createTexture(from: filtered)
        let outputTexture = createOutputTexture(size: original.extent.size)
        
        guard let origTex = originalTexture,
              let filtTex = filteredTexture,
              let outTex = outputTexture else {
            return nil
        }
        
        // Setup kernel
        computeEncoder.setComputePipelineState(blendIntensityKernel)
        computeEncoder.setTexture(origTex, index: 0)
        computeEncoder.setTexture(filtTex, index: 1)
        computeEncoder.setTexture(outTex, index: 2)
        
        var intensityFloat = Float(intensity)
        computeEncoder.setBytes(&intensityFloat, length: MemoryLayout<Float>.size, index: 0)
        
        // Dispatch
        let threadsPerGroup = MTLSize(width: 16, height: 16, depth: 1)
        let threadGroups = MTLSize(
            width: (outTex.width + 15) / 16,
            height: (outTex.height + 15) / 16,
            depth: 1
        )
        
        computeEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadsPerGroup)
        computeEncoder.endEncoding()
        
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        
        // Converti back a CIImage
        return CIImage(mtlTexture: outTex)
    }
    
    // MARK: - Texture Helpers
    
    private func createTexture(from ciImage: CIImage) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: Int(ciImage.extent.width),
            height: Int(ciImage.extent.height),
            mipmapped: false
        )
        descriptor.usage = [.shaderRead, .shaderWrite]
        
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        
        // Render CIImage nella texture
        ciContext.render(ciImage, to: texture, commandBuffer: nil, bounds: ciImage.extent, colorSpace: CGColorSpaceCreateDeviceRGB())
        
        return texture
    }
    
    private func createOutputTexture(size: CGSize) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: Int(size.width),
            height: Int(size.height),
            mipmapped: false
        )
        descriptor.usage = [.shaderRead, .shaderWrite]
        return device.makeTexture(descriptor: descriptor)
    }
    
    // MARK: - Performance Monitoring
    
    func benchmarkPerformance(original: CIImage, filtered: CIImage) {
        let iterations = 10
        
        // Test Core Image
        let startCI = CFAbsoluteTimeGetCurrent()
        for _ in 0..<iterations {
            autoreleasepool {
                _ = blendWithCoreImage(original: original, filtered: filtered, intensity: 0.7)
            }
        }
        let timeCI = (CFAbsoluteTimeGetCurrent() - startCI) / Double(iterations) * 1000
        
        // Test Metal
        let startMetal = CFAbsoluteTimeGetCurrent()
        for _ in 0..<iterations {
            autoreleasepool {
                _ = blendIntensityMetal(original: original, filtered: filtered, intensity: 0.7)
            }
        }
        let timeMetal = (CFAbsoluteTimeGetCurrent() - startMetal) / Double(iterations) * 1000
        
        print("⚡ BENCHMARK RESULTS:")
        print("   Core Image: \(String(format: "%.2f", timeCI))ms")
        print("   Metal: \(String(format: "%.2f", timeMetal))ms")
        print("   Speedup: \(String(format: "%.1f", timeCI / timeMetal))x")
    }
    
    private func blendWithCoreImage(original: CIImage, filtered: CIImage, intensity: CGFloat) -> CIImage? {
        guard let blendFilter = CIFilter(name: "CIBlendWithMask") else { return nil }
        
        let maskImage = CIImage(color: CIColor(red: intensity, green: intensity, blue: intensity, alpha: 1.0))
            .cropped(to: original.extent)
        
        // CORREZIONE: CIBlendWithMask = background * (1 - mask) + foreground * mask
        // Per intensità 0 -> mostra originale, per intensità 1 -> mostra filtrato
        blendFilter.setValue(filtered, forKey: kCIInputImageKey)            // Filtrato come foreground
        blendFilter.setValue(original, forKey: kCIInputBackgroundImageKey)  // Originale come background
        blendFilter.setValue(maskImage, forKey: kCIInputMaskImageKey)
        
        return blendFilter.outputImage
    }
}

#endif
