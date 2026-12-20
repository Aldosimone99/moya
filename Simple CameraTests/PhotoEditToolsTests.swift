import Testing
import UIKit
@testable import Simple_Camera

/// Fase 9: regolazioni complete (T1), annulla/ripristina (S6).
struct PhotoEditToolsTests {

    // MARK: - Regolazioni

    @Test func neutralValuesMatchTheDefaultState() {
        let state = PhotoEditState()
        for adjustment in PhotoEditAdjustment.allCases {
            #expect(adjustment.value(in: state) == adjustment.neutral, "\(adjustment)")
            #expect(!adjustment.isActive(in: state))
            #expect(adjustment.range.contains(adjustment.neutral))
        }
    }

    @Test(arguments: PhotoEditAdjustment.allCases)
    func everyAdjustmentChangesTheStateAndRoundTrips(adjustment: PhotoEditAdjustment) {
        var state = PhotoEditState()
        state[keyPath: adjustment.keyPath] = adjustment.range.upperBound
        #expect(!state.isIdentity)
        #expect(adjustment.isActive(in: state))
        let loaded = PhotoEditState(filterID: nil, adjustments: state.adjustmentsDictionary(includeVintageLook: false))
        #expect(loaded == state)
    }

    @Test func displayedValues() {
        #expect(PhotoEditAdjustment.exposure.display(0.3) == "+0.30")
        #expect(PhotoEditAdjustment.exposure.display(-0.5) == "-0.50")
        #expect(PhotoEditAdjustment.contrast.display(1.3) == "+100")
        #expect(PhotoEditAdjustment.contrast.display(1.0) == "0")
        #expect(PhotoEditAdjustment.saturation.display(0) == "-100")
        #expect(PhotoEditAdjustment.vignette.display(0.5) == "50")
        #expect(PhotoEditAdjustment.warmth.display(-0.25) == "-25")
    }

    @Test(arguments: PhotoEditAdjustment.allCases)
    func everyAdjustmentChangesTheImage(adjustment: PhotoEditAdjustment) throws {
        let base = PhotoEditRendererTests.testImage()
        var state = PhotoEditState()
        state[keyPath: adjustment.keyPath] = adjustment.range.upperBound
        var p = PhotoEditRenderer.Parameters()
        p.exposure = state.exposure; p.brightness = state.brightness; p.contrast = state.contrast
        p.saturation = state.saturation; p.highlights = state.highlights; p.shadows = state.shadows
        p.warmth = state.warmth; p.filterFade = state.filterFade; p.vignette = state.vignette
        let out = PhotoEditRenderer().render(base: base, parameters: p)
        let diff = try #require(PhotoEditRendererTests.difference(out, base))
        #expect(diff.mean > 0.5, "\(adjustment): \(diff.mean)")
    }

    @Test func warmthWarmsAndCools() throws {
        let gray = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { ctx in
            UIColor(white: 0.5, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        func redMinusBlue(_ warmth: CGFloat) throws -> Int {
            var p = PhotoEditRenderer.Parameters()
            p.warmth = warmth
            let px = try #require(PhotoEditRendererTests.pixels(PhotoEditRenderer().render(base: gray, parameters: p)))
            let i = (20 * 40 + 20) * 4
            return Int(px[i]) - Int(px[i + 2])
        }
        #expect(try redMinusBlue(0.8) > 10)
        #expect(try redMinusBlue(-0.8) < -10)
    }

    // MARK: - Annulla/Ripristina

    static func state(exposure: CGFloat) -> PhotoEditState {
        var s = PhotoEditState()
        s.exposure = exposure
        return s
    }

    @Test func undoAndRedoWalkTheHistory() {
        var history = PhotoEditHistory(initial: PhotoEditState())
        #expect(!history.canUndo && !history.canRedo)
        history.record(Self.state(exposure: 0.1))
        history.record(Self.state(exposure: 0.2))

        #expect(history.undo() == Self.state(exposure: 0.1))
        #expect(history.undo() == PhotoEditState())
        #expect(history.undo() == nil)
        #expect(history.redo() == Self.state(exposure: 0.1))
        #expect(history.canRedo)
    }

    @Test func newChangeClearsRedo() {
        var history = PhotoEditHistory(initial: PhotoEditState())
        history.record(Self.state(exposure: 0.1))
        _ = history.undo()
        history.record(Self.state(exposure: 0.5))
        #expect(!history.canRedo)
        #expect(history.current == Self.state(exposure: 0.5))
    }

    @Test func identicalChoicesAreNotNewSteps() {
        var history = PhotoEditHistory(initial: PhotoEditState())
        var s = PhotoEditState()
        s.vintageLook = SmartVintageLook(brightness: 0.1, contrast: 1, saturation: 1, exposure: 0, shadows: 0,
                                         fade: 0, blackLift: 0, coolTint: 0, vignetteIntensity: 0,
                                         blurIntensity: 0, filmGrainIntensity: 0, filmGrainSize: 1)
        history.record(s)   // cambia solo il look calcolato, non una scelta dell'utente
        #expect(!history.canUndo)
    }

    @Test func historyIsBounded() {
        var history = PhotoEditHistory(initial: PhotoEditState(), limit: 5)
        for i in 1...20 { history.record(Self.state(exposure: CGFloat(i) / 100)) }
        var steps = 0
        while history.undo() != nil { steps += 1 }
        #expect(steps == 5)
    }
}
