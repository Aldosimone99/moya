import UIKit

/// Rullino automatico (pulsante Vintage). Primo tocco: analizza la foto e applica il filtro più
/// adatto con una correzione di base; tocchi successivi: le alternative; dopo l'ultima si spegne
/// e tornano il filtro e la grana di prima.
extension PhotoEditViewController {
    struct AutoRollSession {
        var profile: AutoRoll.SceneProfile?
        var candidates: [AutoRoll.Candidate] = []
        var position = 0
        /// Filtro e grana da ripristinare quando si spegne
        var restore: (filterID: String?, intensity: CGFloat, grain: CGFloat)?
        var isAnalyzing = false
        /// Look della foto, calcolato una volta: dipende solo dalla foto
        var look: SmartVintageLook?
    }

    func advanceAutoRoll() {
        guard !autoRoll.isAnalyzing else { return }
        guard state.vintageEnabled else {
            autoRoll.restore = (state.filterID, state.filterIntensity, state.filmGrainIntensity)
            if autoRoll.candidates.isEmpty { analyzePhoto() } else { applyAutoRollCandidate(at: 0) }
            return
        }
        if autoRoll.position + 1 < autoRoll.candidates.count {
            applyAutoRollCandidate(at: autoRoll.position + 1)
        } else {
            turnOffAutoRoll()
        }
    }

    /// Lo stato col look Vintage calcolato, se il Vintage è acceso
    func withVintageLook(_ state: PhotoEditState) -> PhotoEditState {
        guard state.vintageEnabled else { return state }
        let look = autoRoll.look
            ?? AutoRoll.look(for: autoRoll.profile ?? AutoRoll.analyze(editingBase, useVision: false))
        autoRoll.look = look
        var result = state
        result.vintageLook = look
        return result
    }

    private func analyzePhoto() {
        autoRoll.isAnalyzing = true
        let base = editingBase
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let profile = AutoRoll.analyze(base)
            let candidates = AutoRoll.recommend(for: profile, thumbnail: AutoRoll.thumbnail(base, side: 160))
            DispatchQueue.main.async {
                guard let self else { return }
                self.autoRoll.isAnalyzing = false
                self.autoRoll.profile = profile
                self.autoRoll.candidates = candidates
                if candidates.isEmpty { self.turnOffAutoRoll() } else { self.applyAutoRollCandidate(at: 0) }
            }
        }
    }

    private func applyAutoRollCandidate(at position: Int) {
        guard let profile = autoRoll.profile else { return }
        let candidate = autoRoll.candidates[position]
        autoRoll.position = position

        var new = state
        new.vintageEnabled = true
        new.filterID = candidate.filterID
        new.filterIntensity = 1
        // La grana scelta dall'utente resta la sua
        let userGrain = autoRoll.restore?.grain ?? 0
        new.filmGrainIntensity = userGrain > 0
            ? userGrain : AutoRoll.grain(for: profile, traits: FilmCatalog.traits(for: candidate.filterID))
        state = withVintageLook(new)

        UISelectionFeedbackGenerator().selectionChanged()
        let name = FilterCatalog.displayName(for: candidate.filterID)
        let reasons = AutoRoll.reasonKeys(for: profile).map { $0.loc }
        let counter = autoRoll.candidates.count > 1 ? "  \(position + 1)/\(autoRoll.candidates.count)" : ""
        feedback.showCaption(([name] + reasons).joined(separator: " · ") + counter)
    }

    private func turnOffAutoRoll() {
        var new = state
        new.vintageEnabled = false
        new.vintageLook = .neutral
        if let restore = autoRoll.restore {
            new.filterID = restore.filterID
            new.filterIntensity = restore.intensity
            new.filmGrainIntensity = restore.grain
        }
        autoRoll.restore = nil
        autoRoll.position = 0
        state = new
        feedback.showCaption("auto_spento".loc)
    }
}
