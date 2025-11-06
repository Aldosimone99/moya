import Foundation
import CoreImage
import CoreGraphics

#if canImport(UIKit)
import UIKit
import MetalKit
#endif

// MARK: - Film Grain Manager (DEPRECATED)

/// DEPRECATED: This class is deprecated and will be removed in a future version.
/// Use CleanGrainProcessor.shared for new grain effects with procedural generation.
class FilmGrainManager {
    static let shared = FilmGrainManager()
    
    private init() {
        print("⚠️ FilmGrainManager is deprecated. Use CleanGrainProcessor.shared instead.")
    }
    
    // MARK: - Legacy Compatibility Methods
    
    /// Legacy method for backward compatibility - redirects to CleanGrainProcessor
    func clearGrainCaches() {
        // No-op - new system doesn't use texture caches
        print("⚠️ clearGrainCaches() is deprecated and has no effect with CleanGrainProcessor")
    }
}
