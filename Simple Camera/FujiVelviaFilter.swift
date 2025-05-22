import UIKit
import CoreImage
import AVFoundation

class FujiVelviaFilter {
    static let shared = FujiVelviaFilter()
    private init() {}

    var isCUBEFileAvailable: Bool {
        guard let url = Bundle.main.url(forResource: "Fuji Velvia 100", withExtension: "cube") else {
            print("File CUBE Fuji Velvia 100.cube non trovato")
            return false
        }
        return FileManager.default.fileExists(atPath: url.path)
    }

    func applyFujiVelvia(to image: UIImage) -> UIImage? {
        guard let url = Bundle.main.url(forResource: "Fuji Velvia 100", withExtension: "cube"),
              let ciImage = CIImage(image: image),
              let filter = CIFilter(name: "CIColorCubeWithColorSpace")
        else { return nil }

        do {
            let raw = try Data(contentsOf: url)
            let dim = 64
            let cube = try AVAsset3DColorCube(cubeData: raw, dimension: dim, colorSpace: CGColorSpaceCreateDeviceRGB())
            let cubeData = cube.data as Data

            filter.setValue(ciImage, forKey: kCIInputImageKey)
            filter.setValue(cubeData, forKey: "inputCubeData")
            filter.setValue(dim, forKey: "inputCubeDimension")
            filter.setValue(cube.colorSpace, forKey: "inputColorSpace")

            guard let output = filter.outputImage else { return nil }
            let ctx = CIContext()
            guard let cg = ctx.createCGImage(output, from: output.extent) else { return nil }
            return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
        } catch {
            print("Errore applicando Fuji Velvia: \(error)")
            return nil
        }
    }
}
