import Testing
import UIKit
@testable import Simple_Camera

struct CameraLayoutTests {

    /// Misure (portrait) degli iPhone iOS 16+ con la loro safe area.
    private static let devices: [(name: String, size: CGSize, insets: UIEdgeInsets)] = [
        ("iPhone SE / 8",     CGSize(width: 375, height: 667), UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0)),
        ("iPhone 8 Plus",     CGSize(width: 414, height: 736), UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0)),
        ("iPhone 13 mini",    CGSize(width: 375, height: 812), UIEdgeInsets(top: 50, left: 0, bottom: 34, right: 0)),
        ("iPhone 14",         CGSize(width: 390, height: 844), UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)),
        ("iPhone 15 Pro",     CGSize(width: 393, height: 852), UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)),
        ("iPhone 17 Pro",     CGSize(width: 402, height: 874), UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)),
        ("iPhone 14 Pro Max", CGSize(width: 430, height: 932), UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)),
        ("iPhone 17 Pro Max", CGSize(width: 440, height: 956), UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)),
    ]

    private func layout(_ d: (name: String, size: CGSize, insets: UIEdgeInsets)) -> CameraLayout {
        CameraLayout(size: d.size, safeInsets: d.insets)
    }

    @Test(arguments: devices) func shutterIsInsideSafeAreaAndCentered(device: (name: String, size: CGSize, insets: UIEdgeInsets)) {
        let l = layout(device)
        let s = l.shutterFrame
        #expect(s.midX == device.size.width / 2, "\(device.name)")
        #expect(s.maxY <= device.size.height - device.insets.bottom, "\(device.name)")
        #expect(s.width >= 72, "\(device.name)")
    }

    @Test(arguments: devices) func sideControlsFitHorizontally(device: (name: String, size: CGSize, insets: UIEdgeInsets)) {
        let l = layout(device)
        #expect(l.leftmostControlEdge >= 12, "\(device.name): effetti a \(l.leftmostControlEdge)")
        #expect(l.rightmostControlEdge <= device.size.width - 12, "\(device.name): switch a \(l.rightmostControlEdge)")
        #expect(l.sideButtonSize >= 44 && l.effectsButtonSize >= 44)
    }

    @Test(arguments: devices) func threeFourPreviewFitsBetweenBarAndControls(device: (name: String, size: CGSize, insets: UIEdgeInsets)) {
        let l = layout(device)
        let p = l.previewFrame(for: .threeFour)
        #expect(p.minY >= l.topBarBottom, "\(device.name)")
        #expect(p.maxY <= l.shutterFrame.minY, "\(device.name)")
        #expect(p.minX >= 0 && p.maxX <= device.size.width, "\(device.name)")
        #expect(abs(p.width / p.height - 0.75) < 0.01, "\(device.name): rapporto \(p.width / p.height)")
        #expect(p.height > device.size.height * 0.5, "\(device.name): preview troppo piccola")
        // Sui telefoni alti lo zoom non copre la preview
        if !l.isCompactHeight { #expect(p.maxY <= l.zoomPillY, "\(device.name)") }
    }

    @Test(arguments: devices) func nineSixteenPreviewFillsWidthWhenPossible(device: (name: String, size: CGSize, insets: UIEdgeInsets)) {
        let l = layout(device)
        let p = l.previewFrame(for: .nineSixteen)
        #expect(abs(p.width / p.height - 9.0 / 16.0) < 0.01, "\(device.name)")
        #expect(p.maxY <= device.size.height && p.minY >= 0, "\(device.name)")
        // Su schermi 19.5:9 la larghezza è tutta occupata; sugli 16:9 (SE) si adatta l'altezza
        if device.size.height / device.size.width >= 16.0 / 9.0 {
            #expect(p.width == device.size.width, "\(device.name)")
        }
    }

    @Test(arguments: devices) func zoomPillSitsAboveShutterAndTapTargetsAreBigEnough(device: (name: String, size: CGSize, insets: UIEdgeInsets)) {
        let l = layout(device)
        #expect(l.zoomPillY + l.zoomPillHeight < l.shutterFrame.minY, "\(device.name)")
        #expect(l.zoomPillY > l.topBarBottom, "\(device.name)")
        #expect(l.zoomPillHeight * 0.82 >= 44, "bottoni zoom non selezionati < 44 pt")
    }

    /// Si deve poter scattare mentre si scelgono i filtri.
    @Test(arguments: devices) func filtersBarLeavesTheShutterFree(device: (name: String, size: CGSize, insets: UIEdgeInsets)) {
        let l = layout(device)
        #expect(l.filtersBarFrame.maxY < l.shutterFrame.minY, "\(device.name)")
        #expect(l.filtersBarFrame.minY > device.size.height * 0.5, "\(device.name): copre metà inquadratura")
    }
}
