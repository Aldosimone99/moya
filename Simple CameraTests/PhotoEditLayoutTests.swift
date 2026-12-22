import Testing
import UIKit
@testable import Simple_Camera

/// Geometria dell'anteprima dell'editor (`PhotoEditLayout`) sulle stesse misure di iPhone
/// di `CameraLayoutTests`, e trasformazione usata dall'anteprima Metal.
struct PhotoEditLayoutTests {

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

    /// Verticale 3:4, verticale 9:16, quadrata, orizzontale 3:2, 4:3 e panoramica 2:1
    private static let aspects: [CGFloat] = [3.0 / 4.0, 9.0 / 16.0, 1.0, 3.0 / 2.0, 4.0 / 3.0, 2.0]
    /// Senza barre in basso, e con la barra dei filtri o un pannello (168 pt)
    private static let overlays: [CGFloat] = [0, 168]

    @Test func previewStaysBetweenTheBarsOnEveryIPhone() {
        for device in Self.devices {
            for aspect in Self.aspects {
                for overlay in Self.overlays {
                    let frame = PhotoEditLayout.previewFrame(
                        viewSize: device.size, safeTop: device.insets.top, safeBottom: device.insets.bottom,
                        bottomOverlayHeight: overlay, imageAspect: aspect)
                    let label = "\(device.name), aspetto \(aspect), barra \(overlay)"
                    let top = PhotoEditLayout.topReserved(safeTop: device.insets.top)
                    let bottom = device.size.height - PhotoEditLayout.bottomReserved(
                        safeBottom: device.insets.bottom, overlayHeight: overlay)

                    #expect(frame.minY >= top - 0.5, "\(label): sotto i pulsanti in alto")
                    #expect(frame.maxY <= bottom + 0.5, "\(label): sopra le barre in basso")
                    #expect(frame.minX >= 11.5 && frame.maxX <= device.size.width - 11.5, "\(label): margini laterali")
                    #expect(abs(frame.midX - device.size.width / 2) < 0.5, "\(label): centrata")
                    // Una foto vera, non una striscia
                    #expect(frame.width > 150 && frame.height > 100, "\(label): \(frame)")

                    // La foto (aspect fit) sta tutta nella cornice con il suo rapporto
                    let photo = PhotoEditLayout.aspectFit(CGSize(width: 1000 * aspect, height: 1000), in: frame)
                    #expect(frame.insetBy(dx: -0.5, dy: -0.5).contains(photo), "\(label)")
                    #expect(abs(photo.width / photo.height - aspect) < 0.01, "\(label)")
                }
            }
        }
    }

    /// Le foto verticali e quadrate occupano tutta la cornice: lo zoom parte dalla foto stessa
    @Test func portraitPhotosFillTheFrame() {
        for device in Self.devices {
            for aspect: CGFloat in [3.0 / 4.0, 9.0 / 16.0, 1.0] {
                let frame = PhotoEditLayout.previewFrame(
                    viewSize: device.size, safeTop: device.insets.top, safeBottom: device.insets.bottom,
                    bottomOverlayHeight: 168, imageAspect: aspect)
                #expect(abs(frame.width / frame.height - aspect) < 0.01, "\(device.name) \(aspect)")
            }
        }
    }

    /// La foto più grande possibile: tocca i margini laterali o lo spazio verticale disponibile
    @Test func previewUsesTheAvailableSpace() {
        for device in Self.devices {
            for aspect in Self.aspects {
                let frame = PhotoEditLayout.previewFrame(
                    viewSize: device.size, safeTop: device.insets.top, safeBottom: device.insets.bottom,
                    bottomOverlayHeight: 0, imageAspect: aspect)
                let availableH = device.size.height - PhotoEditLayout.topReserved(safeTop: device.insets.top)
                    - PhotoEditLayout.bottomReserved(safeBottom: device.insets.bottom, overlayHeight: 0)
                let touchesSides = abs(frame.width - (device.size.width - 24)) < 0.5
                let touchesHeight = abs(frame.height - availableH) < 0.5
                #expect(touchesSides || touchesHeight, "\(device.name) \(aspect): \(frame)")
            }
        }
    }

    // MARK: - Trasformazione dell'anteprima Metal

    /// A zoom 1 gli angoli della foto finiscono sugli angoli del rettangolo aspect fit, in pixel
    /// con l'origine in basso (coordinate Core Image della drawable).
    @Test func imageCornersLandOnTheFittedRect() {
        let extent = CGRect(x: 0, y: 0, width: 2048, height: 1536)
        let view = CGSize(width: 400, height: 500)
        let content = CGRect(origin: .zero, size: view)
        let scale: CGFloat = 3
        let t = PhotoEditLayout.drawableTransform(imageExtent: extent, contentRect: content,
                                                  viewHeight: view.height, pixelScale: scale)
        let fit = PhotoEditLayout.aspectFit(extent.size, in: content)   // 400×300 centrata: y 100…400

        // Angolo in basso a sinistra della foto → in basso a sinistra del fit (y dal basso)
        let bottomLeft = CGPoint(x: 0, y: 0).applying(t)
        #expect(abs(bottomLeft.x - fit.minX * scale) < 0.01)
        #expect(abs(bottomLeft.y - (view.height - fit.maxY) * scale) < 0.01)
        // Angolo in alto a destra
        let topRight = CGPoint(x: extent.maxX, y: extent.maxY).applying(t)
        #expect(abs(topRight.x - fit.maxX * scale) < 0.01)
        #expect(abs(topRight.y - (view.height - fit.minY) * scale) < 0.01)
    }

    /// Ingrandita 2× e spostata: il centro della foto segue la vista zoomata
    @Test func zoomedContentMovesTheImage() {
        let extent = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let view = CGSize(width: 300, height: 300)
        // Vista zoomata 2× (600×600) spostata di 150 pt in alto a sinistra: il centro della
        // foto è al centro della vista
        let content = CGRect(x: -150, y: -150, width: 600, height: 600)
        let t = PhotoEditLayout.drawableTransform(imageExtent: extent, contentRect: content,
                                                  viewHeight: view.height, pixelScale: 2)
        let center = CGPoint(x: 500, y: 500).applying(t)
        #expect(abs(center.x - 300) < 0.01 && abs(center.y - 300) < 0.01)
        // Un pixel della foto copre 0,6 punti × 2 pixel per punto
        #expect(abs(t.a - 1.2) < 0.0001 && abs(t.d - 1.2) < 0.0001)
    }

    /// Un'estensione che non parte da (0, 0) dà lo stesso risultato
    @Test func extentOriginIsIgnored() {
        let content = CGRect(x: 10, y: 20, width: 300, height: 200)
        let a = PhotoEditLayout.drawableTransform(imageExtent: CGRect(x: 0, y: 0, width: 600, height: 400),
                                                  contentRect: content, viewHeight: 240, pixelScale: 3)
        let b = PhotoEditLayout.drawableTransform(imageExtent: CGRect(x: -50, y: 30, width: 600, height: 400),
                                                  contentRect: content, viewHeight: 240, pixelScale: 3)
        let pa = CGPoint(x: 600, y: 400).applying(a)
        let pb = CGPoint(x: 550, y: 430).applying(b)
        #expect(abs(pa.x - pb.x) < 0.01 && abs(pa.y - pb.y) < 0.01)
    }
}
