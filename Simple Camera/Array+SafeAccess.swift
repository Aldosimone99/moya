import Foundation

extension Array {
    /// Safe array access that returns nil instead of crashing
    subscript(safe index: Int) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}
