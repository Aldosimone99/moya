import AVFoundation
import CoreImage
import Testing
@testable import Simple_Camera

struct CameraPhotoOptionsTests {
    private func size(_ w: Int32, _ h: Int32) -> CMVideoDimensions { CMVideoDimensions(width: w, height: h) }

    /// Il formato foto di un iPhone Pro: entrambe le scelte, ognuna con la sua dimensione.
    @Test func proPhotoFormatOffersBothSizes() {
        let supported = [size(8064, 6048), size(4032, 3024), size(5712, 4284)]
        #expect(CameraService.megapixelOptions(supported: supported) == ["12MP", "48MP"])
        #expect(CameraService.photoDimensions(for: "12MP", supported: supported)?.width == 4032)
        #expect(CameraService.photoDimensions(for: "48MP", supported: supported)?.width == 8064)
    }

    /// Un formato video a 1080p non ha i 48 MP: la scelta non va proposta.
    @Test func videoFormatOffersOnlyTheBaseSize() {
        let supported = [size(1920, 1080), size(4032, 3024)]
        #expect(CameraService.megapixelOptions(supported: supported) == ["12MP"])
        #expect(CameraService.photoDimensions(for: "48MP", supported: supported)?.width == 4032)
        #expect(CameraService.photoDimensions(for: "12MP", supported: [size(1920, 1080)])?.width == 1920)
        #expect(CameraService.photoDimensions(for: "12MP", supported: []) == nil)
    }

    @Test(arguments: [CGSize(width: 1080, height: 1920), CGSize(width: 1440, height: 1920), CGSize(width: 1920, height: 1080)])
    func filterThumbnailFillsItsFrame(frame: CGSize) {
        let image = CIImage(color: .red).cropped(to: CGRect(origin: .zero, size: frame))
        let thumbnail = CameraFilterThumbnails.thumbnail(of: image)
        #expect(thumbnail.extent == CGRect(origin: .zero, size: CameraFilterThumbnails.pixelSize))
    }
}
