//
//  UIImage+FilmGrain.swift
//  Simple Camera
//
//  Created by FilmGrain System on 04/11/2024.
//

import Foundation
import CoreImage

#if canImport(UIKit)
import UIKit

// MARK: - UIImage Film Grain Extension

extension UIImage {
    
    /// Applica un effetto Film Grain all'immagine usando la configurazione specificata
    /// 
    /// - Parameters:
    ///   - config: Configurazione dell'effetto Film Grain
    ///   - processor: Processore da utilizzare (default: FilmGrainProcessor.shared)
    /// - Returns: Immagine con effetto Film Grain applicato, o nil in caso di errore
    ///
    /// Esempio di utilizzo:
    /// ```swift
    /// let config = FilmGrainConfig(intensity: 0.6, size: 1.2, blendMode: .overlay, addDynamicNoise: true)
    /// let grainedImage = originalImage.withFilmGrain(config)
    /// ```
    func withFilmGrain(_ config: FilmGrainConfig, using processor: FilmGrainApplying = FilmGrainProcessor.shared) -> UIImage? {
        return processor.apply(to: self, config: config)
    }
    
    /// Applica Film Grain usando parametri semplificati (VSCO-style)
    ///
    /// - Parameters:
    ///   - intensity: Intensità della grana (0.0-1.0)
    ///   - size: Dimensione della grana (0.5-2.5)
    ///   - addNoise: Se aggiungere rumore dinamico (default: true)
    /// - Returns: Immagine con effetto Film Grain applicato
    ///
    /// Esempio di utilizzo:
    /// ```swift
    /// let grainedImage = originalImage.withFilmGrain(intensity: 0.35, size: 1.0)
    /// ```
    func withFilmGrain(intensity: CGFloat, size: CGFloat = 1.0, addNoise: Bool = true) -> UIImage? {
        let config = FilmGrainConfig(
            intensity: intensity,
            size: size,
            blendMode: .overlay,
            addDynamicNoise: addNoise
        )
        return withFilmGrain(config)
    }
    
    /// Applica Film Grain con preset VSCO-style predefiniti
    ///
    /// - Parameter preset: Preset predefinito da applicare
    /// - Returns: Immagine con effetto Film Grain applicato
    ///
    /// Esempio di utilizzo:
    /// ```swift
    /// let grainedImage = originalImage.withFilmGrainPreset(.vintage)
    /// ```
    func withFilmGrainPreset(_ preset: FilmGrainPreset) -> UIImage? {
        return withFilmGrain(preset.config)
    }
    
    /// Versione asincrona di withFilmGrain per performance migliori
    ///
    /// - Parameters:
    ///   - config: Configurazione dell'effetto Film Grain
    ///   - processor: Processore da utilizzare (default: FilmGrainProcessor.shared)
    ///   - completion: Closure chiamata al completamento dell'elaborazione
    ///
    /// Esempio di utilizzo:
    /// ```swift
    /// originalImage.withFilmGrainAsync(config) { grainedImage in
    ///     DispatchQueue.main.async {
    ///         self.imageView.image = grainedImage
    ///     }
    /// }
    /// ```
    func withFilmGrainAsync(_ config: FilmGrainConfig, 
                           using processor: FilmGrainProcessor = .shared,
                           completion: @escaping (UIImage?) -> Void) {
        processor.applyAsync(to: self, config: config, completion: completion)
    }
    
    /// Versione asincrona con parametri semplificati
    ///
    /// - Parameters:
    ///   - intensity: Intensità della grana (0.0-1.0)
    ///   - size: Dimensione della grana (0.5-2.5)
    ///   - addNoise: Se aggiungere rumore dinamico (default: true)
    ///   - completion: Closure chiamata al completamento dell'elaborazione
    func withFilmGrainAsync(intensity: CGFloat, 
                           size: CGFloat = 1.0, 
                           addNoise: Bool = true,
                           completion: @escaping (UIImage?) -> Void) {
        let config = FilmGrainConfig(
            intensity: intensity,
            size: size,
            blendMode: .overlay,
            addDynamicNoise: addNoise
        )
        withFilmGrainAsync(config, completion: completion)
    }
}

// MARK: - Film Grain Presets

/// Preset predefiniti per effetti Film Grain in stile VSCO
public enum FilmGrainPreset: String, CaseIterable {
    case subtle = "Sottile"
    case vintage = "Vintage" 
    case dramatic = "Drammatico"
    case fine = "Fine"
    case coarse = "Grossolana"
    
    /// Configurazione associata al preset
    public var config: FilmGrainConfig {
        switch self {
        case .subtle:
            return FilmGrainConfig(
                intensity: 0.2,
                size: 0.8,
                blendMode: .softLight,
                addDynamicNoise: true
            )
            
        case .vintage:
            return FilmGrainConfig(
                intensity: 0.35,
                size: 1.2,
                blendMode: .overlay,
                addDynamicNoise: true
            )
            
        case .dramatic:
            return FilmGrainConfig(
                intensity: 0.6,
                size: 1.8,
                blendMode: .overlay,
                addDynamicNoise: true
            )
            
        case .fine:
            return FilmGrainConfig(
                intensity: 0.3,
                size: 0.6,
                blendMode: .softLight,
                addDynamicNoise: false
            )
            
        case .coarse:
            return FilmGrainConfig(
                intensity: 0.45,
                size: 2.2,
                blendMode: .overlay,
                addDynamicNoise: true
            )
        }
    }
    
    /// Nome display per UI
    public var displayName: String {
        return rawValue
    }
    
    /// Descrizione dell'effetto
    public var description: String {
        switch self {
        case .subtle:
            return "Grana leggera e delicata"
        case .vintage:
            return "Effetto pellicola classico"
        case .dramatic:
            return "Grana intensa e marcata"
        case .fine:
            return "Texture fine e uniforme"
        case .coarse:
            return "Grana grossa e pronunciata"
        }
    }
    
    /// Icona suggerita per UI
    public var iconName: String {
        switch self {
        case .subtle:
            return "sparkles"
        case .vintage:
            return "camera.vintage"
        case .dramatic:
            return "sparkles.tv"
        case .fine:
            return "circle.dotted"
        case .coarse:
            return "circle.grid.3x3"
        }
    }
}

// MARK: - Convenience Helpers

extension UIImage {
    
    /// Verifica se l'immagine ha dimensioni appropriate per l'applicazione di Film Grain
    /// Immagini troppo piccole potrebbero non beneficiare dell'effetto
    var isAppropriateForFilmGrain: Bool {
        let minDimension = min(size.width, size.height)
        return minDimension >= 200 // Dimensione minima consigliata
    }
    
    /// Suggerisce la dimensione ottimale della grana in base alle dimensioni dell'immagine
    var recommendedGrainSize: CGFloat {
        let maxDimension = max(size.width, size.height)
        
        switch maxDimension {
        case ..<1000:
            return 0.8  // Immagini piccole → grana fine
        case 1000..<2000:
            return 1.0  // Immagini medie → grana normale
        case 2000..<4000:
            return 1.3  // Immagini grandi → grana media
        default:
            return 1.6  // Immagini molto grandi → grana più pronunciata
        }
    }
    
    /// Crea una configurazione ottimizzata per l'immagine corrente
    func optimizedFilmGrainConfig(intensity: CGFloat = 0.35) -> FilmGrainConfig {
        return FilmGrainConfig(
            intensity: intensity,
            size: recommendedGrainSize,
            blendMode: .overlay,
            addDynamicNoise: true
        )
    }
}

#endif