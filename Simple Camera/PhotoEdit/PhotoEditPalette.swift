import SwiftUI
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
    static let activeSegment = MOYAColors.activeSegment
    static let activeSegmentBorder = MOYAColors.activeSegmentBorder.withAlphaComponent(0.26)

    // Barra dei filtri
    /// Oro della selezione, anche per slider e strumenti attivi
    static let selection = Color(red: 0.95, green: 0.78, blue: 0.28)
    /// Filo interno e ombra della card selezionata
    static let cardHighlight = Color(red: 0.82, green: 0.61, blue: 0.33)
    static let cardGlow = Color(red: 0.65, green: 0.49, blue: 0.22)
    /// Bordi delle card non selezionate
    static let cardBorder = Color(red: 0.72, green: 0.67, blue: 0.58)
    static let folderBorder = Color(red: 0.74, green: 0.66, blue: 0.54)
    /// Pulsanti tondi (Normale, Indietro, conferma dell'intensità)
    static let utilityFill = Color(red: 0.24, green: 0.21, blue: 0.18)
    static let utilityFillBottom = Color(red: 0.12, green: 0.12, blue: 0.13)
    static let utilityBorder = Color(red: 0.76, green: 0.72, blue: 0.66)
    /// Etichetta "PACK" sulle cartelle
    static let packText = Color(red: 0.98, green: 0.92, blue: 0.78)
    static let packFill = Color(red: 0.23, green: 0.18, blue: 0.11)
}
