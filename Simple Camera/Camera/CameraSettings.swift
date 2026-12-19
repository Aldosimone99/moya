import AVFoundation

/// Impostazioni della fotocamera ricordate tra un'apertura e l'altra.
/// Un solo punto di lettura/scrittura su `UserDefaults`, con chiavi prefissate.
enum CameraSettings {

    private static let defaults = UserDefaults.standard
    private static func key(_ name: String) -> String { "camera.\(name)" }

    static var flashMode: AVCaptureDevice.FlashMode {
        get { AVCaptureDevice.FlashMode(rawValue: defaults.integer(forKey: key("flash"))) ?? .off }
        set { defaults.set(newValue.rawValue, forKey: key("flash")) }
    }

    static var isGridEnabled: Bool {
        get { defaults.bool(forKey: key("grid")) }
        set { defaults.set(newValue, forKey: key("grid")) }
    }

    /// 0 = 3:4, 1 = 9:16
    static var resolutionIndex: Int {
        get { defaults.integer(forKey: key("resolution")) }
        set { defaults.set(newValue, forKey: key("resolution")) }
    }

    /// Etichetta della dimensione foto scelta ("12MP", "48MP"); l'indice dipende dal dispositivo.
    static var megapixel: String? {
        get { defaults.string(forKey: key("megapixel")) }
        set { defaults.set(newValue, forKey: key("megapixel")) }
    }

    static var grainIntensity: Double {
        get { defaults.double(forKey: key("grainIntensity")) }
        set { defaults.set(newValue, forKey: key("grainIntensity")) }
    }

    static var grainSize: Double {
        get { defaults.object(forKey: key("grainSize")) as? Double ?? 1.0 }
        set { defaults.set(newValue, forKey: key("grainSize")) }
    }
}
