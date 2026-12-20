import Foundation

/// Annulla/Ripristina dell'editor (S6): una pila di `PhotoEditState`.
///
/// Si registra uno stato quando una modifica è "finita" (tocco su un filtro, dito staccato da
/// uno slider…): così un trascinamento è un solo passo, non cento.
struct PhotoEditHistory {
    private(set) var current: PhotoEditState
    private var past: [PhotoEditState] = []
    private var future: [PhotoEditState] = []
    let limit: Int

    init(initial: PhotoEditState, limit: Int = 50) {
        current = initial
        self.limit = limit
    }

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    /// Registra un nuovo stato. Ignora quelli uguali all'attuale (scelte dell'utente uguali).
    mutating func record(_ state: PhotoEditState) {
        guard state.hasChanges(from: current) else {
            current = state   // aggiorna dettagli che non contano (es. look Vintage calcolato)
            return
        }
        past.append(current)
        if past.count > limit { past.removeFirst(past.count - limit) }
        current = state
        future.removeAll()
    }

    mutating func undo() -> PhotoEditState? {
        guard let previous = past.popLast() else { return nil }
        future.append(current)
        current = previous
        return previous
    }

    mutating func redo() -> PhotoEditState? {
        guard let next = future.popLast() else { return nil }
        past.append(current)
        current = next
        return next
    }
}
