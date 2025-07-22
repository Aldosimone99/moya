import Foundation

public extension String {
    /// Restituisce la versione localizzata della stringa usando Localizable.strings
    var loc: String { NSLocalizedString(self, comment: "") }
}
