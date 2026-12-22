import CoreGraphics
import Testing
import UIKit
@testable import Simple_Camera

/// Vista a schermo intero: geometria, voce mostrata quando la galleria cambia, immagini e pagine.
@MainActor
struct GalleryViewerTests {
    private let screen = CGRect(x: 0, y: 0, width: 400, height: 800)
    private let available = CGRect(x: 0, y: 100, width: 400, height: 500)

    @Test(arguments: [0.5, 0.75, 1, 1.5, 3])
    func contentIsWholeAndCentred(aspectRatio: CGFloat) {
        let frame = GalleryViewerLayout.fittedFrame(aspectRatio: aspectRatio, in: available)
        #expect(available.insetBy(dx: -0.01, dy: -0.01).contains(frame))
        #expect(abs(frame.width / frame.height - aspectRatio) < 0.001)
        #expect(abs(frame.midX - available.midX) < 0.001 && abs(frame.midY - available.midY) < 0.001)
        #expect(abs(frame.width - 400) < 0.01 || abs(frame.height - 500) < 0.01)
    }

    @Test(arguments: [0, -1, CGFloat.nan, .infinity])
    func invalidProportionsFillTheSpace(aspectRatio: CGFloat) {
        #expect(GalleryViewerLayout.fittedFrame(aspectRatio: aspectRatio, in: available) == available)
    }

    @Test func insetsCentreSmallContentAndLetLargeContentReachTheEdges() {
        let small = GalleryViewerLayout.insets(contentSize: CGSize(width: 400, height: 300), available: available, bounds: screen)
        #expect(small == UIEdgeInsets(top: 200, left: 0, bottom: 300, right: 0))
        let large = GalleryViewerLayout.insets(contentSize: CGSize(width: 900, height: 900), available: screen, bounds: screen)
        #expect(large == .zero)
    }

    @Test func staysOnTheSameItemWhenOthersArrive() {
        #expect(GalleryViewerLayout.indexAfterChange(currentID: "b", oldIndex: 1, newIDs: ["x", "a", "b"]) == 2)
    }

    @Test func afterDeletingShowsTheOneThatTookItsPlace() {
        #expect(GalleryViewerLayout.indexAfterChange(currentID: "b", oldIndex: 1, newIDs: ["a", "c"]) == 1)
        #expect(GalleryViewerLayout.indexAfterChange(currentID: "c", oldIndex: 2, newIDs: ["a", "b"]) == 1)
        #expect(GalleryViewerLayout.indexAfterChange(currentID: "a", oldIndex: 0, newIDs: []) == nil)
    }

    @Test func dismissNeedsDistanceOrSpeed() {
        #expect(GalleryViewerLayout.shouldDismiss(translation: 150, velocity: 0))
        #expect(GalleryViewerLayout.shouldDismiss(translation: 30, velocity: 1200))
        #expect(!GalleryViewerLayout.shouldDismiss(translation: 60, velocity: 100))
        #expect(!GalleryViewerLayout.shouldDismiss(translation: 150, velocity: -600)) // ci ha ripensato
    }

    @Test func timeText() {
        #expect(VideoScrubberView.text(0) == "0:00")
        #expect(VideoScrubberView.text(75.9) == "1:15")
        #expect(VideoScrubberView.text(3725) == "1:02:05")
    }

    @Test func decodingRespectsTheLimitAndOrientation() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 800), format: format).image { $0.fill(CGRect(x: 0, y: 0, width: 1200, height: 800)) }
        let rotated = UIImage(cgImage: try #require(image.cgImage), scale: 1, orientation: .right)
        try #require(rotated.jpegData(compressionQuality: 0.8)).write(to: url)
        #expect(GalleryViewerPage.decode(url, maxPixels: 600)?.size == CGSize(width: 400, height: 600))
        #expect(GalleryViewerPage.decode(url, maxPixels: 6000)?.size == CGSize(width: 800, height: 1200)) // mai ingrandita
        #expect(GalleryViewerPage.decode(url.appendingPathExtension("x"), maxPixels: 600) == nil)
    }

    /// Una foto modificata di nuovo ha la stessa voce ma un file riscritto: la pagina va rifatta.
    @Test func pageNoticesARewrittenFile() throws {
        let name = "test_\(UUID().uuidString).jpg"
        let url = GalleryStorage.documentsURL.appendingPathComponent(name)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data([1]).write(to: url)
        let item = GalleryItem(imagePath: name, aspectRatio: 1, originalIdentifier: nil, mediaType: .image,
                               videoPath: nil, duration: nil, isModified: true)
        let page = GalleryViewerPage.page(for: item, thumbnail: nil)
        #expect(page is GalleryPhotoPage)
        #expect(page.isShowing(item))
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: url.path)
        #expect(!page.isShowing(item))
    }
}
