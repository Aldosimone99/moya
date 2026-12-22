import AVFoundation
import CoreGraphics

/// Il colore dei video scritti dall'app: Rec. 709, nei pixel e nelle etichette del file.
/// Prima i pixel erano sRGB: i lettori li leggevano come Rec. 709 e a ogni esportazione il video si schiariva.
enum VideoColor {
    /// Lo spazio con cui il sistema rilegge un video con quelle etichette. Non è `CGColorSpace.itur_709`,
    /// che ha un'altra curva: con quello i video uscivano ancora più chiari.
    static let space: CGColorSpace = {
        let attachments = [
            kCVImageBufferColorPrimariesKey: kCVImageBufferColorPrimaries_ITU_R_709_2,
            kCVImageBufferTransferFunctionKey: kCVImageBufferTransferFunction_ITU_R_709_2,
            kCVImageBufferYCbCrMatrixKey: kCVImageBufferYCbCrMatrix_ITU_R_709_2
        ] as CFDictionary
        return CVImageBufferCreateColorSpaceFromAttachments(attachments)?.takeRetainedValue()
            ?? CGColorSpace(name: CGColorSpace.sRGB)!
    }()

    static let properties = [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
    ]
}
