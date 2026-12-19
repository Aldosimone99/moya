import CoreGraphics

extension CGFloat {
    /// Testo corto per le etichette: "2" invece di "2.0", "1.5" con un decimale.
    var clean: String {
        let intVal = Int(self)
        if self == CGFloat(intVal) { return "\(intVal)" }
        return String(format: "%.1f", self)
    }
}
