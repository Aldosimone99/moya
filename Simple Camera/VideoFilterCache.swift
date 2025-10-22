import Foundation
import CoreImage

/// High-performance video filter cache system (VSCO/Tezza style)
/// Pre-compiles and caches CIColorCube filters to avoid repeated CUBE file loading during video playback
class VideoFilterCache {
    static let shared = VideoFilterCache()
    
    // MARK: - Properties
    
    private var preCompiledFilters: [String: CIFilter] = [:]
    private var filterMetadata: [String: FilterMetadata] = [:]
    private let cacheQueue = DispatchQueue(label: "com.simplecamera.videoFilterCache", qos: .userInitiated)
    
    private struct FilterMetadata {
        let dimension: Int
        let cubeData: Data
        let compiledAt: Date
    }
    
    private init() {
        print("🔥 VideoFilterCache: Initializing high-performance filter cache...")
    }
    
    // MARK: - Helper Methods
    
    /// Safe string copy to avoid NSTaggedPointer issues
    private func safeString(_ input: String) -> String {
        return String(input)
    }
    
    /// Resolve filter name aliases (e.g., "Fuji Velvia" -> "Fuji Velvia 100")
    private func resolveFilterName(_ filterName: String) -> String {
        switch filterName {
        case "Fuji Velvia":
            return "Fuji Velvia 100"
        case "Ilford HP5":
            return "Ilford HP5" // Mantieni il nome originale - il file CUBE esiste
        default:
            // Handle Sicilian Mood mapping: "Sicilian Mood 1" -> "Sicilian 1"
            if filterName.hasPrefix("Sicilian Mood ") {
                let number = filterName.replacingOccurrences(of: "Sicilian Mood ", with: "")
                return "Sicilian \(number)"
            }
            return filterName
        }
    }
    
    // MARK: - Public API
    
    /// Pre-compile ALL available filters from directories (SMART discovery)
    func preCompileAllAvailableFilters(progress: @escaping (Float) -> Void = { _ in }, completion: @escaping ([String]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { 
                DispatchQueue.main.async { completion([]) }
                return 
            }
            
            print("🔥 VideoFilterCache: SMART discovery - scanning all filter directories...")
            
            let allFilters = self.discoverAllAvailableFilters()
            var compiledFilters: [String] = []
            let startTime = CFAbsoluteTimeGetCurrent()
            let totalCount = allFilters.count
            
            // Thread-safe counters
            let counterQueue = DispatchQueue(label: "com.simplecamera.counter", qos: .userInitiated)
            var completedCount = 0
            
            // Create a serial queue for thread-safe array access
            let arrayQueue = DispatchQueue(label: "com.simplecamera.compiledFilters", qos: .userInitiated)
            let dispatchGroup = DispatchGroup()
            
            for filterInfo in allFilters {
                dispatchGroup.enter()
                
                DispatchQueue.global(qos: .userInitiated).async {
                    if self.compileFilterFromPath(filterInfo.name, filePath: filterInfo.path, fileType: filterInfo.type) {
                        // Thread-safe access to compiledFilters array
                        arrayQueue.async {
                            compiledFilters.append(filterInfo.name)
                        }
                        print("✅ VideoFilterCache: Pre-compiled '\(filterInfo.name)' from \(filterInfo.type.uppercased())")
                    } else {
                        print("❌ VideoFilterCache: Failed to pre-compile '\(filterInfo.name)'")
                    }
                    
                    // Update progress counter thread-safely
                    counterQueue.async {
                        completedCount += 1
                        let currentProgress = min(Float(completedCount) / Float(totalCount), 1.0)
                        DispatchQueue.main.async {
                            progress(currentProgress)
                        }
                    }
                    
                    dispatchGroup.leave()
                }
            }
            
            dispatchGroup.notify(queue: .main) {
                let totalTime = CFAbsoluteTimeGetCurrent() - startTime
                print("🎉 VideoFilterCache: SMART pre-compilation complete!")
                print("   ✅ Compiled: \(compiledFilters.count)/\(allFilters.count) filters")
                print("   ⏱️ Time: \(String(format: "%.2f", totalTime))s")
                print("   📝 Available: \(compiledFilters.sorted())")
                completion(compiledFilters)
            }
        }
    }
    
    /// Pre-compile a filter for video use (IMMEDIATE - high priority)
    func preCompileFilter(named filterName: String, completion: @escaping (Bool) -> Void) {
        // Use high priority queue for immediate compilation
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { 
                DispatchQueue.main.async { completion(false) }
                return 
            }
            
            // Resolve filter name alias and ensure safe string copy
            let resolvedName = self.resolveFilterName(filterName)
            let safeFilterName = String(resolvedName)
            
            // Check if already compiled (thread-safe)
            if self.cacheQueue.sync(execute: { self.preCompiledFilters[safeFilterName] }) != nil {
                DispatchQueue.main.async { completion(true) }
                return
            }
            
            print("🔥 VideoFilterCache: IMMEDIATE pre-compiling '\(safeFilterName)' for video...")
            
            let startTime = CFAbsoluteTimeGetCurrent()
            let success = self.compileFilter(named: safeFilterName)
            let compilationTime = CFAbsoluteTimeGetCurrent() - startTime
            
            DispatchQueue.main.async {
                if success {
                    print("✅ VideoFilterCache: '\(filterName)' compiled in \(String(format: "%.3f", compilationTime))s")
                } else {
                    print("❌ VideoFilterCache: Failed to pre-compile '\(filterName)'")
                }
                completion(success)
            }
        }
    }
    
    /// Get a pre-compiled filter for immediate use (very fast)
    func getCompiledFilter(named filterName: String) -> CIFilter? {
        let resolvedName = resolveFilterName(filterName)
        let safeFilterName = String(resolvedName)
        return cacheQueue.sync {
            return preCompiledFilters[safeFilterName]
        }
    }
    
    /// Apply a pre-compiled filter to an image (optimized for video)
    func applyFilter(named filterName: String, to image: CIImage) -> CIImage? {
        let resolvedName = resolveFilterName(filterName)
        let safeFilterName = String(resolvedName)
        guard let filter = cacheQueue.sync(execute: { preCompiledFilters[safeFilterName] }) else {
            return nil
        }
        
        // Clone the filter to avoid threading issues
        guard let clonedFilter = filter.copy() as? CIFilter else {
            return nil
        }
        
        clonedFilter.setValue(image, forKey: kCIInputImageKey)
        return clonedFilter.outputImage
    }
    
    /// Check if a filter is pre-compiled and ready for video use
    func isFilterCompiled(named filterName: String) -> Bool {
        let resolvedName = resolveFilterName(filterName)
        let safeFilterName = String(resolvedName)
        return cacheQueue.sync {
            return preCompiledFilters[safeFilterName] != nil
        }
    }
    
    /// Get list of all cached filter names
    func getCachedFilterNames() -> [String] {
        return cacheQueue.sync {
            return Array(preCompiledFilters.keys).map { String($0) }
        }
    }
    
    /// Clear all cached filters (for memory management)
    func clearCache() {
        cacheQueue.async { [weak self] in
            self?.preCompiledFilters.removeAll()
            self?.filterMetadata.removeAll()
            print("🧹 VideoFilterCache: All cached filters cleared")
        }
    }
    
    // MARK: - Private Implementation
    
    private struct FilterInfo {
        let name: String
        let path: String
        let type: String // "dat" or "cube"
    }
    
    private func discoverAllAvailableFilters() -> [FilterInfo] {
        var filters: [FilterInfo] = []
        
        print("🔍 VideoFilterCache: Starting bundle scan for filter files...")
        print("🏗️ VideoFilterCache: Bundle main path: \(Bundle.main.bundlePath)")
        
        // Since files are in the bundle root, scan directly for filter files
        if let bundlePath = Bundle.main.resourcePath {
            print("📁 VideoFilterCache: Scanning bundle root at: \(bundlePath)")
            
            do {
                let allFiles = try FileManager.default.contentsOfDirectory(atPath: bundlePath)
                print("📊 VideoFilterCache: Found \(allFiles.count) total files in bundle")
                
                let datFiles = allFiles.filter { $0.hasSuffix(".dat") }
                let cubeFiles = allFiles.filter { $0.hasSuffix(".cube") }
                
                print("🎯 VideoFilterCache: Found \(datFiles.count) .dat files and \(cubeFiles.count) .cube files")
                
                // Process .dat files
                for datFile in datFiles {
                    let safeDatFile = String(datFile) // Safe copy to avoid NSTaggedPointer issues
                    let fullPath = bundlePath + "/" + safeDatFile
                    let filterName = generateSimpleFilterDisplayName(from: String(safeDatFile.dropLast(4)))
                    
                    let filterInfo = FilterInfo(
                        name: filterName,
                        path: fullPath,
                        type: "dat"
                    )
                    filters.append(filterInfo)
                    print("✅ VideoFilterCache: Added .dat filter: '\(filterName)' (\(safeDatFile))")
                }
                
                // Process .cube files
                for cubeFile in cubeFiles {
                    let safeCubeFile = String(cubeFile) // Safe copy to avoid NSTaggedPointer issues
                    let fullPath = bundlePath + "/" + safeCubeFile
                    let filterName = generateSimpleFilterDisplayName(from: String(safeCubeFile.dropLast(5)))
                    
                    let filterInfo = FilterInfo(
                        name: filterName,
                        path: fullPath,
                        type: "cube"
                    )
                    filters.append(filterInfo)
                    print("✅ VideoFilterCache: Added .cube filter: '\(filterName)' (\(safeCubeFile))")
                }
                
            } catch {
                print("❌ VideoFilterCache: Error reading bundle contents: \(error)")
            }
        } else {
            print("❌ VideoFilterCache: Unable to get bundle resource path")
        }
        
        print("🏁 VideoFilterCache: Discovery completed with \(filters.count) total filters:")
        for filter in filters.prefix(10) { // Show first 10 filters
            print("   - \(filter.name) (\(filter.type))")
        }
        if filters.count > 10 {
            print("   ... and \(filters.count - 10) more filters")
        }
        
        return filters
    }
    
    // Legacy directory-based discovery (keeping for fallback)
    private func discoverAllAvailableFiltersLegacy() -> [FilterInfo] {
        var filters: [FilterInfo] = []
        
        let directories = [
            "CinematicFilters",      // CINEMATIC 1-17.dat
            "ExpiredFilters",        // EXPIRED 1-19.dat  
            "Freefilters",           // Kodak, CineStill, Ilford, Fuji .cube files
            "FilmFilters",           // Analogblue, Cineteal, etc. .dat files
            "FilmFiltersPremium",    // FILM 1-10.dat
            "Sicilianmood"           // sicilianmood1-10.dat
        ]
        
        print("🔍 VideoFilterCache: Starting legacy directory scan...")
        
        for directory in directories {
            print("📁 VideoFilterCache: Scanning directory '\(directory)'...")
            
            // Scan for .dat files
            if let directoryPath = Bundle.main.path(forResource: directory, ofType: nil) {
                print("✅ VideoFilterCache: Found directory at path: \(directoryPath)")
                print("✅ VideoFilterCache: Found directory path: \(directoryPath)")
                do {
                    let files = try FileManager.default.contentsOfDirectory(atPath: directoryPath)
                    print("📂 VideoFilterCache: Found \(files.count) files in \(directory): \(files)")
                    
                    var foundFiltersInDir = 0
                    for file in files {
                        if file.hasSuffix(".dat") {
                            let fileName = String(file.dropLast(4)) // Remove .dat extension
                            let filterName = generateFilterDisplayName(from: fileName, directory: directory)
                            let fullPath = "\(directoryPath)/\(file)"
                            filters.append(FilterInfo(name: filterName, path: fullPath, type: "dat"))
                            foundFiltersInDir += 1
                            print("📄 VideoFilterCache: Found DAT filter '\(filterName)' -> \(file)")
                        } else if file.hasSuffix(".cube") {
                            let fileName = String(file.dropLast(5)) // Remove .cube extension
                            let filterName = generateFilterDisplayName(from: fileName, directory: directory)
                            let fullPath = "\(directoryPath)/\(file)"
                            filters.append(FilterInfo(name: filterName, path: fullPath, type: "cube"))
                            foundFiltersInDir += 1
                            print("📄 VideoFilterCache: Found CUBE filter '\(filterName)' -> \(file)")
                        }
                    }
                    print("✅ VideoFilterCache: Added \(foundFiltersInDir) filters from \(directory)")
                } catch {
                    print("❌ VideoFilterCache: Error scanning directory \(directory): \(error)")
                }
            } else {
                print("❌ VideoFilterCache: Directory '\(directory)' not found in bundle")
                print("🔍 VideoFilterCache: Trying alternative paths for '\(directory)'...")
                
                // Try different paths
                let resourcePaths = [
                    Bundle.main.path(forResource: directory, ofType: nil),
                    Bundle.main.bundlePath + "/" + directory,
                    Bundle.main.resourcePath.map { $0 + "/" + directory }
                ]
                
                for path in resourcePaths {
                    if let actualPath = path, FileManager.default.fileExists(atPath: actualPath) {
                        print("🎯 VideoFilterCache: Found '\(directory)' at alternative path: \(actualPath)")
                        break
                    }
                }
            }
        }
        
        print("🎯 VideoFilterCache: DISCOVERY COMPLETE - Found \(filters.count) total filter files")
        print("📝 VideoFilterCache: Filter names: \(filters.map { $0.name })")
        return filters
    }
    
    private func generateSimpleFilterDisplayName(from fileName: String) -> String {
        // Handle different filter naming patterns based on file name directly
        
        // Cinematic filters (CINEMATIC 1, CINEMATIC 2, etc.)
        if fileName.hasPrefix("CINEMATIC ") {
            let number = fileName.replacingOccurrences(of: "CINEMATIC ", with: "")
            return "Cinematic \(number)"
        }
        
        // Expired filters (EXPIRED 1, EXPIRED 2, etc.)
        if fileName.hasPrefix("EXPIRED ") {
            let suffix = fileName.replacingOccurrences(of: "EXPIRED ", with: "")
            if suffix.contains("BW") {
                return "Expired BW"
            } else if suffix.contains("SEPIA") {
                return "Expired Sepia"
            } else {
                return "Expired \(suffix)"
            }
        }
        
        // Film filters (FILM 1, FILM 2, etc.)
        if fileName.hasPrefix("FILM ") {
            let number = fileName.replacingOccurrences(of: "FILM ", with: "")
            return "Film \(number)"
        }
        
        // Sicilian mood filters (sicilianmood1, sicilianmood2, etc.)
        if fileName.hasPrefix("sicilianmood") {
            let number = fileName.replacingOccurrences(of: "sicilianmood", with: "")
            return "Sicilian \(number)"
        }
        
        // For other filters, return the filename as is (Kodak, Fuji, etc.)
        return String(fileName) // Ensure safe copy
    }
    
    private func generateFilterDisplayName(from fileName: String, directory: String) -> String {
        switch directory {
        case "CinematicFilters":
            if fileName.hasPrefix("CINEMATIC ") {
                let number = fileName.replacingOccurrences(of: "CINEMATIC ", with: "")
                return "Cinematic \(number)"
            }
        case "ExpiredFilters":
            if fileName.hasPrefix("EXPIRED ") {
                let suffix = fileName.replacingOccurrences(of: "EXPIRED ", with: "")
                if suffix.contains("BW") {
                    return "Expired BW"
                } else if suffix.contains("SEPIA") {
                    return "Expired Sepia"
                } else {
                    return "Expired \(suffix)"
                }
            }
        case "FilmFiltersPremium":
            if fileName.hasPrefix("FILM ") {
                let number = fileName.replacingOccurrences(of: "FILM ", with: "")
                return "Film \(number)"
            }
        case "Sicilianmood":
            if fileName.hasPrefix("sicilianmood") {
                let number = fileName.replacingOccurrences(of: "sicilianmood", with: "")
                return "Sicilian \(number)"
            }
        case "Freefilters":
            // Cube files - keep original names
            return fileName
        case "FilmFilters":
            // DAT files - keep original names
            return fileName
        default:
            break
        }
        
        return fileName // Fallback to original file name
    }
    
    private func compileFilterFromPath(_ filterName: String, filePath: String, fileType: String) -> Bool {
        // Load data directly from file path
        guard let cubeData = loadCUBEDataFromPath(filePath, fileType: fileType),
              let dimension = determineCubeDimensionFromData(cubeData, filterName: filterName) else {
            return false
        }
        
        // Create and configure the CIColorCube filter
        guard let filter = CIFilter(name: "CIColorCube") else {
            print("❌ VideoFilterCache: Cannot create CIColorCube filter")
            return false
        }
        
        filter.setValue(dimension, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        
        // Validate the filter
        guard filter.value(forKey: "inputCubeDimension") as? Int == dimension,
              filter.value(forKey: "inputCubeData") != nil else {
            print("❌ VideoFilterCache: Filter validation failed for '\(filterName)'")
            return false
        }
        
        // Cache the compiled filter and metadata - ensure all values are safe copies
        let safeFilterName = String(filterName) // Force copy to avoid NSTaggedPointer issues
        let safeDate = Date(timeIntervalSinceNow: 0) // Force copy to avoid NSTaggedPointer issues
        
        // Thread-safe dictionary access using cacheQueue
        cacheQueue.sync {
            preCompiledFilters[safeFilterName] = filter
            filterMetadata[safeFilterName] = FilterMetadata(
                dimension: dimension,
                cubeData: cubeData,
                compiledAt: safeDate
            )
        }
        
        return true
    }
    
    private func loadCUBEDataFromPath(_ filePath: String, fileType: String) -> Data? {
        do {
            if fileType == "dat" {
                // Load binary .dat file and extract CUBE data
                let data = try Data(contentsOf: URL(fileURLWithPath: filePath))
                return extractCUBEDataFromDAT(data)
            } else if fileType == "cube" {
                // Parse text .cube file
                return parseCUBEFile(at: filePath)
            }
        } catch {
            print("❌ VideoFilterCache: Error loading file \(filePath): \(error)")
        }
        return nil
    }
    
    private func extractCUBEDataFromDAT(_ datData: Data) -> Data? {
        guard datData.count >= 4 else {
            print("❌ VideoFilterCache: DAT file too small")
            return nil
        }
        
        // Read dimension from first 4 bytes (little-endian)
        let dimensionBytes = datData.prefix(4)
        let dimension = dimensionBytes.withUnsafeBytes { $0.load(as: UInt32.self) }
        
        print("🔍 VideoFilterCache: DAT file dimension: \(dimension)")
        
        // DAT files contain RGB data (3 components), not RGBA (4 components)
        let expectedCubeSize = Int(dimension * dimension * dimension * 3 * 4) // 3 components * 4 bytes per float
        let totalExpectedSize = 4 + expectedCubeSize // 4 bytes header + cube data
        
        print("🔍 VideoFilterCache: Expected total size: \(totalExpectedSize), actual: \(datData.count)")
        
        // Verify the file has the expected size for RGB data
        guard datData.count == totalExpectedSize else {
            print("❌ VideoFilterCache: DAT file size mismatch - expected \(totalExpectedSize) for RGB data")
            return nil
        }
        
        // Extract the RGB cube data (skip 4-byte header)
        let rgbData = datData.subdata(in: 4..<datData.count)
        
        // Convert RGB data to RGBA by adding alpha channel (CIColorCube requires RGBA)
        let rgbaData = convertRGBtoRGBA(rgbData)
        
        print("✅ VideoFilterCache: Converted \(rgbData.count) bytes RGB to \(rgbaData.count) bytes RGBA")
        return rgbaData
    }
    
    private func convertRGBtoRGBA(_ rgbData: Data) -> Data {
        let floatCount = rgbData.count / 4 // Number of Float values
        let rgbaFloatCount = (floatCount * 4) / 3 // RGBA has 4 components per pixel
        
        var rgbaData = Data(capacity: rgbaFloatCount * 4)
        
        rgbData.withUnsafeBytes { rgbBytes in
            let rgbFloats = rgbBytes.bindMemory(to: Float.self)
            
            for i in stride(from: 0, to: rgbFloats.count, by: 3) {
                // Copy RGB values
                let r = rgbFloats[i]
                let g = rgbFloats[i + 1] 
                let b = rgbFloats[i + 2]
                let a: Float = 1.0 // Set alpha to 1.0 (fully opaque)
                
                // Append RGBA values
                withUnsafeBytes(of: r) { rgbaData.append(contentsOf: $0) }
                withUnsafeBytes(of: g) { rgbaData.append(contentsOf: $0) }
                withUnsafeBytes(of: b) { rgbaData.append(contentsOf: $0) }
                withUnsafeBytes(of: a) { rgbaData.append(contentsOf: $0) }
            }
        }
        
        return rgbaData
    }
    
    private func determineCubeDimensionFromData(_ data: Data, filterName: String) -> Int? {
        let dataSize = data.count
        let floatSize = MemoryLayout<Float>.size
        
        // Calculate dimension from data size
        for dimension in [64, 32, 128, 16] { // Try most common first
            let expectedSize = dimension * dimension * dimension * 4 * floatSize
            if dataSize == expectedSize {
                print("✅ VideoFilterCache: Detected dimension \(dimension) for '\(filterName)'")
                return dimension
            }
        }
        
        // Default fallback based on filter name/type
        if filterName.lowercased().contains("cinematic") {
            print("🎬 VideoFilterCache: Using dimension 64 for cinematic filter '\(filterName)'")
            return 64 // High quality for cinematic filters
        }
        
        print("⚠️ VideoFilterCache: Using default dimension 32 for '\(filterName)'")
        return 32 // Default dimension
    }
    
    private func compileFilter(named filterName: String) -> Bool {
        // Load CUBE data for the filter
        guard let cubeData = loadCUBEData(for: filterName),
              let dimension = determineCubeDimension(for: filterName, data: cubeData) else {
            return false
        }
        
        // Create and configure the CIColorCube filter
        guard let filter = CIFilter(name: "CIColorCube") else {
            print("❌ VideoFilterCache: Cannot create CIColorCube filter")
            return false
        }
        
        filter.setValue(dimension, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        
        // Validate the filter
        guard filter.value(forKey: "inputCubeDimension") as? Int == dimension,
              filter.value(forKey: "inputCubeData") != nil else {
            print("❌ VideoFilterCache: Filter validation failed for '\(filterName)'")
            return false
        }
        
        // Cache the compiled filter and metadata - ensure all values are safe copies
        let safeFilterName = String(filterName) // Force copy to avoid NSTaggedPointer issues
        let safeDate = Date(timeIntervalSinceNow: 0) // Force copy to avoid NSTaggedPointer issues
        
        // Thread-safe dictionary access using cacheQueue
        cacheQueue.sync {
            preCompiledFilters[safeFilterName] = filter
            filterMetadata[safeFilterName] = FilterMetadata(
                dimension: dimension,
                cubeData: cubeData,
                compiledAt: safeDate
            )
        }
        
        return true
    }
    
    private func loadCUBEData(for filterName: String) -> Data? {
        let possibleNames = generateCorrectFilterNames(filterName)
        let directories = [
            "CinematicFilters",      // CINEMATIC 1-17.dat
            "ExpiredFilters",        // EXPIRED 1-19.dat  
            "Freefilters",           // Kodak, CineStill, Ilford, Fuji .cube files
            "FilmFilters",           // Analogblue, Cineteal, etc. .dat files
            "FilmFiltersPremium",    // FILM 1-10.dat
            "Sicilianmood",          // sicilianmood1-10.dat
            nil                      // Root directory
        ]
        
        print("🔍 VideoFilterCache: Looking for '\(filterName)' with names: \(possibleNames)")
        
        for directory in directories {
            for name in possibleNames {
                // Try .dat files first (binary format) - for Cinematic and Expired filters
                if let path = Bundle.main.path(forResource: name, ofType: "dat", inDirectory: directory) {
                    print("✅ VideoFilterCache: Found .dat file at: \(path)")
                    do {
                        let data = try Data(contentsOf: URL(fileURLWithPath: path))
                        if validateCUBEData(data) {
                            print("✅ VideoFilterCache: Valid CUBE data loaded from .dat file")
                            return data
                        }
                    } catch {
                        print("❌ VideoFilterCache: Error loading .dat file: \(error)")
                    }
                }
                
                // Try .cube files (text format) - for Kodak and CineStill filters
                if let path = Bundle.main.path(forResource: name, ofType: "cube", inDirectory: directory) {
                    print("✅ VideoFilterCache: Found .cube file at: \(path)")
                    if let data = parseCUBEFile(at: path) {
                        print("✅ VideoFilterCache: Valid CUBE data parsed from .cube file")
                        return data
                    }
                }
            }
        }
        
        print("❌ VideoFilterCache: No CUBE file found for '\(filterName)' in any directory")
        return nil
    }
    
    private func generateCorrectFilterNames(_ filterName: String) -> [String] {
        var names: [String] = []
        
        // Map filter names to actual file names (flexible matching)
        let normalized = filterName.lowercased().replacingOccurrences(of: " ", with: "")
        
        if filterName.lowercased().hasPrefix("cinematic") {
            // Extract number from "Cinematic 1" -> "1"
            let number = filterName.replacingOccurrences(of: "Cinematic ", with: "")
            names = [
                "CINEMATIC \(number)",       // Exact match: "CINEMATIC 1"
                "cinematic \(number)",       // Lowercase: "cinematic 1"  
                "Cinematic \(number)",       // Title case: "Cinematic 1"
                "CINEMATIC\(number)",        // No space: "CINEMATIC1"
                "cinematic\(number)"         // No space lowercase: "cinematic1"
            ]
        } else if filterName.lowercased().hasPrefix("expired") {
            // Extract number from "Expired 1" -> "1"
            let number = filterName.replacingOccurrences(of: "Expired ", with: "")
            names = [
                "EXPIRED \(number)",         // Exact match: "EXPIRED 1"
                "expired \(number)",         // Lowercase: "expired 1"
                "Expired \(number)",         // Title case: "Expired 1"
                "EXPIRED\(number)",          // No space: "EXPIRED1"
                "expired\(number)"           // No space lowercase: "expired1"
            ]
        } else if filterName.lowercased().hasPrefix("sicilian") {
            // Extract number from "Sicilian 1" -> "1"
            let number = filterName.replacingOccurrences(of: "Sicilian ", with: "")
            names = [
                "sicilianmood\(number)",     // Exact file name: "sicilianmood1"
                "SICILIANMOOD\(number)",     // Uppercase: "SICILIANMOOD1"  
                "SicilianMood\(number)",     // Title case: "SicilianMood1"
                "sicilian mood \(number)",   // Lowercase with space: "sicilian mood 1"
                "Sicilian Mood \(number)",   // Title case with space: "Sicilian Mood 1"
                "SICILIAN MOOD \(number)"    // Uppercase with space: "SICILIAN MOOD 1"
            ]
        } else if normalized == "kodakgold200" {
            names = ["KodakGold200", "Kodak Gold 200", "kodakgold200"]
        } else if normalized == "kodakportra400" {
            names = ["KodakPortra400", "Kodak Portra 400", "kodakportra400"]
        } else if normalized == "kodakportra800" {
            names = ["KodakPortra800", "Kodak Portra 800", "kodakportra800"]
        } else if normalized == "kodakektar" {
            names = ["Kodak Ektar", "KodakEktar", "kodak ektar"]
        } else if normalized == "kodaksunset" {
            names = ["Kodak Sunset", "KodakSunset", "kodak sunset"]
        } else if normalized == "cinestill800t" {
            names = ["CineStill800T", "Cine Still 800T", "cinestill800t"]
        } else if normalized == "ilfordhp5" {
            names = ["Ilford HP5", "IlfordHP5", "ilford hp5"]
        } else if normalized == "fujivelvia100" {
            names = ["Fuji Velvia 100", "FujiVelvia100", "fuji velvia 100", "Fuji Velvia", "fuji velvia"]
        } else if normalized == "fujisuperia400" {
            names = ["Fuji Superia 400", "FujiSuperia400", "fuji superia 400"]
        } else if normalized == "monochrome" {
            names = ["MonoChrome", "Monochrome", "monochrome"]
        } else if normalized == "warmbreeze" {
            names = ["Warm Breeze", "WarmBreeze", "warm breeze"]
        } else {
            // Per tutti gli altri filtri (analogblue, cineteal, calihaze, etc.)
            names = [
                filterName,                                           // Nome originale
                filterName.lowercased(),                             // Minuscolo
                filterName.uppercased(),                             // Maiuscolo
                filterName.capitalized,                              // Prima lettera maiuscola
                filterName.replacingOccurrences(of: " ", with: ""),  // Senza spazi
                filterName.lowercased().replacingOccurrences(of: " ", with: "")
            ]
        }
        
        // Ensure all strings are safe copies to avoid NSTaggedPointer issues
        return names.map { String($0) }
    }
    
    private func generateFilterNameVariations(_ name: String) -> [String] {
        return generateCorrectFilterNames(name)
    }
    
    private func validateCUBEData(_ data: Data) -> Bool {
        // Basic validation - check if data size makes sense for common cube dimensions
        let dataSize = data.count
        let floatSize = MemoryLayout<Float>.size
        
        print("🔍 VideoFilterCache: Validating CUBE data size: \(dataSize) bytes")
        
        // Check for common cube dimensions for both RGB (3 components) and RGBA (4 components)
        for dimension in [64, 32, 128, 16, 8] { // Try 64 first as it's most common
            // Check for RGBA data (4 components)
            let expectedSizeRGBA = dimension * dimension * dimension * 4 * floatSize
            if dataSize == expectedSizeRGBA {
                print("✅ VideoFilterCache: Valid RGBA CUBE data for dimension \(dimension)")
                return true
            }
            
            // Check for RGB data (3 components) - common in DAT files
            let expectedSizeRGB = dimension * dimension * dimension * 3 * floatSize
            if dataSize == expectedSizeRGB {
                print("✅ VideoFilterCache: Valid RGB CUBE data for dimension \(dimension)")
                return true
            }
        }
        
        print("❌ VideoFilterCache: Invalid CUBE data size: \(dataSize)")
        return false
    }
    
    private func determineCubeDimension(for filterName: String, data: Data) -> Int? {
        let dataSize = data.count
        let floatSize = MemoryLayout<Float>.size
        
        // Calculate dimension from data size - check both RGB and RGBA formats
        for dimension in [64, 32, 128, 16] { // Try most common first
            // Check for RGBA data (4 components)
            let expectedSizeRGBA = dimension * dimension * dimension * 4 * floatSize
            if dataSize == expectedSizeRGBA {
                print("✅ VideoFilterCache: Detected dimension \(dimension) for '\(filterName)' (RGBA format)")
                return dimension
            }
            
            // Check for RGB data (3 components) - common in DAT files
            let expectedSizeRGB = dimension * dimension * dimension * 3 * floatSize
            if dataSize == expectedSizeRGB {
                print("✅ VideoFilterCache: Detected dimension \(dimension) for '\(filterName)' (RGB format)")
                return dimension
            }
        }
        
        // Default fallback based on filter name
        if filterName.lowercased().contains("cinematic") {
            return 64 // High quality for cinematic filters
        }
        
        return 32 // Default dimension
    }
    
    private func parseCUBEFile(at path: String) -> Data? {
        do {
            let fileContent = try String(contentsOfFile: path, encoding: .utf8)
            let lines = fileContent.components(separatedBy: .newlines)
            
            var dimension = 32 // Default
            var colorData: [Float] = []
            
            for line in lines {
                let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
                
                if trimmedLine.hasPrefix("LUT_3D_SIZE") {
                    if let sizeString = trimmedLine.components(separatedBy: " ").last,
                       let size = Int(sizeString) {
                        dimension = size
                    }
                } else if !trimmedLine.isEmpty && 
                         !trimmedLine.hasPrefix("#") && 
                         !trimmedLine.hasPrefix("TITLE") &&
                         !trimmedLine.hasPrefix("LUT_3D_SIZE") &&
                         !trimmedLine.hasPrefix("DOMAIN_MIN") &&
                         !trimmedLine.hasPrefix("DOMAIN_MAX") {
                    
                    let components = trimmedLine.components(separatedBy: .whitespaces)
                        .filter { !$0.isEmpty }
                    
                    if components.count >= 3 {
                        if let r = Float(components[0]),
                           let g = Float(components[1]),
                           let b = Float(components[2]) {
                            colorData.append(r)
                            colorData.append(g)
                            colorData.append(b)
                            colorData.append(1.0) // Alpha
                        }
                    }
                }
            }
            
            // Verify we have the expected amount of data
            let expectedCount = dimension * dimension * dimension * 4
            if colorData.count == expectedCount {
                return Data(bytes: colorData, count: colorData.count * MemoryLayout<Float>.size)
            } else {
                print("❌ VideoFilterCache: CUBE data count mismatch. Expected: \(expectedCount), got: \(colorData.count)")
            }
            
        } catch {
            print("❌ VideoFilterCache: Error parsing CUBE file: \(error)")
        }
        
        return nil
    }
    
    // MARK: - Debug & Statistics
    
    func printCacheStatistics() {
        print("📊 VideoFilterCache Statistics:")
        print("   🎨 Cached filters: \(preCompiledFilters.count)")
        
        for (name, metadata) in filterMetadata {
            print("   📹 \(name): \(metadata.dimension)³ cube, compiled \(metadata.compiledAt)")
        }
    }
    
    func debugAvailableFilters() -> [String] {
        return Array(preCompiledFilters.keys)
    }
}