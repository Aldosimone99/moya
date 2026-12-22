import Testing
import UIKit
@testable import Simple_Camera

struct PhotoEditStateTests {

    @Test func defaultStateIsIdentity() {
        let state = PhotoEditState()
        #expect(state.isIdentity)
        #expect(state.adjustmentsDictionary(includeVintageLook: true) == nil)
    }

    @Test func anyChangeBreaksIdentity() {
        var s = PhotoEditState(); s.exposure = 0.2
        #expect(!s.isIdentity)
        s = PhotoEditState(); s.filterID = "Film 3"
        #expect(!s.isIdentity)
        s = PhotoEditState(); s.vintageEnabled = true
        #expect(!s.isIdentity)
        s = PhotoEditState(); s.filmGrainIntensity = 0.4
        #expect(!s.isIdentity)
    }

    @Test func saveAndLoadRoundTrip() {
        var s = PhotoEditState()
        s.filterID = "Expired 5"
        s.brightness = 0.1; s.contrast = 1.2; s.saturation = 0.8
        s.exposure = -0.3; s.shadows = 0.2; s.highlights = 0.5; s.filterFade = 0.25
        s.blurIntensity = 0.3; s.filmGrainIntensity = 0.6; s.filmGrainSize = 0.5
        let dict = s.adjustmentsDictionary(includeVintageLook: false)
        let loaded = PhotoEditState(filterID: "Expired 5", adjustments: dict)
        #expect(loaded == s)
    }

    @Test func vintageLookRoundTrips() {
        var s = PhotoEditState()
        s.vintageEnabled = true
        s.vintageLook = SmartVintageLook(
            brightness: 0.05, contrast: 1.1, saturation: 0.9, exposure: 0.1, shadows: 0.2,
            fade: 0.15, blackLift: 0.04, coolTint: 0.02, vignetteIntensity: 0.3,
            blurIntensity: 0.1, filmGrainIntensity: 0.2, filmGrainSize: 0.6)
        let dict = s.adjustmentsDictionary(includeVintageLook: true)
        let loaded = PhotoEditState(filterID: nil, adjustments: dict)
        #expect(loaded.vintageEnabled)
        #expect(loaded.vintageLook == s.vintageLook)
    }

    @Test func vintageLookIsDroppedWhenNotYetAnalyzed() {
        var s = PhotoEditState(); s.vintageEnabled = true
        let dict = s.adjustmentsDictionary(includeVintageLook: false)
        #expect(dict?["filterAIEnabled"] as? Bool == true)
        #expect(dict?["filterAIContrast"] == nil)
    }

    @Test func readsLegacySmartVintageKeys() {
        let legacy: [String: Any] = [
            "smartVintageEnabled": true,
            "smartVintageContrast": CGFloat(1.3),
            "smartVintageFade": CGFloat(0.2)
        ]
        let loaded = PhotoEditState(filterID: nil, adjustments: legacy)
        #expect(loaded.vintageEnabled)
        #expect(loaded.vintageLook.contrast == 1.3)
        #expect(loaded.vintageLook.fade == 0.2)
    }

    @Test func savedGrainSizeIsClampedToSliderRange() {
        let loaded = PhotoEditState(filterID: nil, adjustments: ["filmGrainSize": CGFloat(1.0)])
        #expect(loaded.filmGrainSize == 0.75)
        let small = PhotoEditState(filterID: nil, adjustments: ["filmGrainSize": CGFloat(0.1)])
        #expect(small.filmGrainSize == 0.38)
    }

    @Test func unsavedChangesCompareWithInitialState() {
        var initial = PhotoEditState(); initial.filterID = "KodakGold200"; initial.exposure = 0.3
        var current = initial
        #expect(!current.hasChanges(from: initial))   // aperta con modifiche salvate e non toccata
        current.exposure = 0.4
        #expect(current.hasChanges(from: initial))
        current.exposure = 0.3
        current.vintageLook = .neutral
        #expect(!current.hasChanges(from: initial))   // il look calcolato non conta
    }

    @Test func filterIntensityCountsOnlyWithAFilter() {
        var s = PhotoEditState(); s.filterIntensity = 0.4
        #expect(s.isIdentity)                       // nessun filtro: l'intensità non conta
        s.filterID = "Film 2"
        var full = s; full.filterIntensity = 1
        #expect(s.hasChanges(from: full))
    }

    @Test func unknownOrRenamedFilterLoadsAsNone() {
        #expect(PhotoEditState(filterID: "Filtro sparito", adjustments: nil).filterID == nil)
        #expect(PhotoEditState(filterID: "Film 2", filterIntensity: 3, adjustments: nil).filterIntensity == 1)
    }

    @Test func resettingToDefaultMatchesFreshState() {
        var s = PhotoEditState()
        s.filmGrainIntensity = 0.5; s.filmGrainSize = 0.4; s.blurIntensity = 0.3; s.filterID = "Cinematic 4"
        s = PhotoEditState()
        #expect(s.isIdentity)
        #expect(s.filmGrainSize == CleanGrainConfig.defaultSize)
    }
}
