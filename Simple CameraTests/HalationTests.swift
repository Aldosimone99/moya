import Testing
import CoreImage
@testable import Simple_Camera

/// Alone rosso di Cine 800T (`CIImage.halation`): attorno alle luci, mai altrove, e della
/// stessa misura relativa a ogni risoluzione (anteprima, export, video).
struct HalationTests {

    /// Fondo uniforme con un quadrato al centro, lato = 1/10 dell'immagine
    static func scene(side: CGFloat, background: CIColor, light: CIColor) -> CIImage {
        let frame = CGRect(x: 0, y: 0, width: side, height: side)
        return CIImage(color: light).cropped(to: CGRect(x: side * 0.45, y: side * 0.45, width: side * 0.1, height: side * 0.1))
            .composited(over: CIImage(color: background).cropped(to: frame))
    }

    static let context = CIContext(options: [.workingColorSpace: NSNull()])

    /// Colore (0…255) nel punto in coordinate relative
    static func color(_ image: CIImage, x: CGFloat, y: CGFloat) -> [Int] {
        let e = image.extent
        var px = [UInt8](repeating: 0, count: 4)
        context.render(image, toBitmap: &px, rowBytes: 4,
                       bounds: CGRect(x: (e.width * x).rounded(), y: (e.height * y).rounded(), width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
        return px.map(Int.init)
    }

    static let dark = CIColor(red: 0.08, green: 0.08, blue: 0.08)

    @Test func lightsInTheDarkGetARedHalo() {
        let input = Self.scene(side: 1000, background: Self.dark, light: .white)
        let output = input.halation()
        #expect(output.extent == input.extent)
        let near = Self.color(output, x: 0.555, y: 0.5), far = Self.color(output, x: 0.9, y: 0.9)
        #expect(near[0] > near[1] + 20 && near[1] > near[2], "vicino alla luce: \(near)")
        #expect(near[3] == 255)
        #expect(far.prefix(3).allSatisfy { abs($0 - 20) <= 2 }, "lontano dalla luce: \(far)")
        #expect(Self.color(output, x: 0.5, y: 0.5).prefix(3).allSatisfy { $0 >= 253 })
    }

    /// Senza luci forti (grigio medio, blu del cielo) e dentro un bianco esteso non cambia nulla
    @Test func nothingChangesWithoutStrongLights() {
        let sky = CIColor(red: 0.45, green: 0.65, blue: 1)
        for (background, light) in [(Self.dark, CIColor(red: 0.6, green: 0.6, blue: 0.6)), (Self.dark, sky), (.white, .white)] {
            let input = Self.scene(side: 400, background: background, light: light)
            let output = input.halation()
            for x in [0.1, 0.5, 0.56] as [CGFloat] {
                let a = Self.color(input, x: x, y: 0.5), b = Self.color(output, x: x, y: 0.5)
                #expect(zip(a, b).allSatisfy { abs($0 - $1) <= 2 }, "\(a) → \(b)")
            }
        }
    }

    @Test func haloKeepsItsRelativeSize() {
        let small = Self.scene(side: 500, background: Self.dark, light: .white).halation()
        let large = Self.scene(side: 2000, background: Self.dark, light: .white).halation()
        for x in [0.56, 0.57, 0.59] as [CGFloat] {
            let a = Self.color(small, x: x, y: 0.5), b = Self.color(large, x: x, y: 0.5)
            #expect(zip(a, b).allSatisfy { abs($0 - $1) <= 10 }, "x \(x): \(a) / \(b)")
        }
    }
}
