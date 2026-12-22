import Testing
import CoreGraphics
@testable import Simple_Camera

/// I livelli di zoom della pillola e il punto di messa a fuoco.
struct CameraZoomTests {

    // MARK: Livelli

    @Test func backCameraGroupsFollowTheLenses() {
        let pro = ZoomLevels.back(hasUltraWide: true, wideMaxZoom: 10, teleNative: 5, maxZoom: 15)
        #expect(pro.groups == [[0.5], [1, 1.5], [2, 4, 5, 8]])
        let base = ZoomLevels.back(hasUltraWide: true, wideMaxZoom: 10, teleNative: nil, maxZoom: 10)
        #expect(base.groups == [[0.5], [1, 1.5]])
        // Tele oltre lo zoom massimo: restano solo i livelli raggiungibili, più quello ottico
        let limited = ZoomLevels.back(hasUltraWide: false, wideMaxZoom: 1, teleNative: 3, maxZoom: 3)
        #expect(limited.groups == [[1], [2, 3]])
    }

    @Test func frontCameraHasOneButtonPerLevel() {
        #expect(ZoomLevels.front(maxZoom: 4).groups == [[1], [1.5]])
        #expect(ZoomLevels.front(maxZoom: 1).groups == [[1]])
    }

    @Test func tappingAGroupAgainCyclesThroughIt() {
        let levels = ZoomLevels(groups: [[0.5], [1, 1.5], [2, 3, 5]])
        #expect(levels.next(inGroup: 1, current: 0.5) == 1)
        #expect(levels.next(inGroup: 1, current: 1) == 1.5)
        #expect(levels.next(inGroup: 1, current: 1.5) == 1)
        #expect(levels.next(inGroup: 0, current: 0.5) == 0.5)
        #expect(levels.next(inGroup: 2, current: 5) == 2)
    }

    @Test func titlesShowTheActiveLevel() {
        let levels = ZoomLevels(groups: [[0.5], [1, 1.5], [2, 3]])
        #expect(levels.title(forGroup: 1, current: 2) == "1×")
        #expect(levels.title(forGroup: 1, current: 1.5) == "35mm")
        #expect(levels.title(forGroup: 2, current: 3) == "3×")
        // La frontale non ha il 35 mm: 1,5× è il suo nome
        #expect(ZoomLevels.front(maxZoom: 4).title(forGroup: 1, current: 1) == "1.5×")
    }

    @Test func pinchSnapsOnlyWhenClose() {
        let levels = ZoomLevels(groups: [[0.5], [1, 1.5], [2]])
        #expect(levels.snap(1.05) == 1)
        #expect(levels.snap(1.95) == 2)
        #expect(levels.snap(1.25) == nil)
        #expect(levels.snap(3) == nil)
    }

    // MARK: Messa a fuoco

    @Test func focusPointFollowsCropAndSensorOrientation() {
        // Frame 3:4 in un'anteprima 9:16: si perdono i lati
        let bounds = CGSize(width: 90, height: 160), content = CGSize(width: 300, height: 400)
        func focus(_ x: CGFloat, _ y: CGFloat, mirrored: Bool = false) -> CGPoint {
            CameraViewController.sensorPoint(CGPoint(x: x, y: y), bounds: bounds, content: content, isMirrored: mirrored)
        }
        #expect(focus(45, 80) == CGPoint(x: 0.5, y: 0.5))
        // In alto a sinistra sullo schermo = in basso a sinistra sul sensore, che è in orizzontale
        #expect(focus(0, 0).x == 0)
        #expect(abs(focus(0, 0).y - 0.875) < 0.001)
        #expect(focus(90, 160).x == 1)
        #expect(abs(focus(90, 160).y - 0.125) < 0.001)
        #expect(abs(focus(0, 0, mirrored: true).y - 0.125) < 0.001)
    }

    @Test func focusPointSurvivesMissingSizes() {
        let center = CGPoint(x: 0.5, y: 0.5)
        #expect(CameraViewController.sensorPoint(.zero, bounds: .zero, content: .zero, isMirrored: false) == center)
        #expect(CameraViewController.sensorPoint(CGPoint(x: 5, y: 5), bounds: CGSize(width: 10, height: 10),
                                                          content: .zero, isMirrored: false) == center)
    }
}
