import SwiftUI
import UIKit

// Manager per la gestione della Dark Mode
public class ThemeManager: ObservableObject {
    static let shared = ThemeManager()
    
    @Published var isDarkMode: Bool {
        didSet {
            UserDefaults.standard.set(isDarkMode, forKey: "isDarkMode")
            NotificationCenter.default.post(name: .themeChanged, object: nil)
        }
    }
    
    private init() {
        // Inizializzazione sicura per evitare crash durante il primo caricamento
        self.isDarkMode = UserDefaults.standard.object(forKey: "isDarkMode") as? Bool ?? false
    }
}

extension Notification.Name {
    static let themeChanged = Notification.Name("themeChanged")
}

// Colori della palette MOYA con supporto per Dark Mode
public struct MOYAColors {
    /// Unico accento della fotocamera: stato attivo di zoom, filtri, flash, griglia, messa a fuoco.
    /// (Il rosso resta solo per la registrazione in corso.)
    static let cameraAccent = UIColor.systemYellow

    // Light Mode Colors
    private static let lightBackground = UIColor(red: 244/255, green: 226/255, blue: 207/255, alpha: 1.0) // Beige chiaro
    private static let lightUIElements = UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 1.0) // Marrone caldo
    private static let lightButtons = UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 1.0)    // Rosa polvere
    private static let lightMainText = UIColor(red: 29/255, green: 29/255, blue: 29/255, alpha: 1.0)   // Nero vintage
    private static let lightTexture = UIColor(red: 239/255, green: 237/255, blue: 233/255, alpha: 1.0)    // Grana pellicola
    private static let lightTitleText = UIColor(red: 90/255, green: 62/255, blue: 53/255, alpha: 1.0)  // Marrone scuro per titoli
    
    // Dark Mode Colors - Colori più accesi e contrastati
    private static let darkBackground = UIColor(red: 18/255, green: 18/255, blue: 18/255, alpha: 1.0)  // Nero profondo
    private static let darkUIElements = UIColor(red: 232/255, green: 196/255, blue: 160/255, alpha: 1.0)  // Beige molto chiaro e caldo
    private static let darkButtons = UIColor(red: 212/255, green: 165/255, blue: 116/255, alpha: 1.0)     // Arancio dorato più vivace
    private static let darkMainText = UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)    // Bianco puro per massimo contrasto
    private static let darkTexture = UIColor(red: 30/255, green: 30/255, blue: 30/255, alpha: 1.0)     // Grigio molto scuro
    private static let darkTitleText = UIColor(red: 245/255, green: 213/255, blue: 168/255, alpha: 1.0)   // Oro chiaro per titoli
    
    static var background: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightBackground // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkBackground : lightBackground
    }
    
    static var uiElements: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightUIElements // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkUIElements : lightUIElements
    }
    
    static var buttons: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightButtons // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkButtons : lightButtons
    }
    
    static var mainText: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightMainText // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkMainText : lightMainText
    }
    
    static var texture: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightTexture // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkTexture : lightTexture
    }
    
    static var titleText: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightTitleText // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkTitleText : lightTitleText
    }
}
