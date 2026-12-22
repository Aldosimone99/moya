import UIKit

/// Colori dell'editor foto (U7), prima ripetuti come RGB nel controller e nell'anteprima.
/// Il marrone dei pulsanti è lo stesso per i pulsanti tondi in alto e per la pillola
/// Vintage/Strumenti.
enum PhotoEditPalette {
    /// Sfondo dietro la foto (#141416)
    static let background = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0)
    /// Pulsanti in alto (Indietro, Conferma) e pillola Vintage/Strumenti
    static let button = UIColor(red: 0.31, green: 0.27, blue: 0.22, alpha: 0.74)
    /// Pulsanti secondari (annulla, ripeti, prima e dopo, condividi)
    static let secondaryButton = UIColor(red: 0.31, green: 0.27, blue: 0.22, alpha: 0.6)
    /// Segmento attivo della pillola
    static let activeSegment = UIColor(red: 0.55, green: 0.44, blue: 0.33, alpha: 0.95)
    static let activeSegmentBorder = UIColor(red: 0.96, green: 0.83, blue: 0.64, alpha: 0.26)
}
