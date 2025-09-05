import Foundation
#if canImport(AppKit)
import AppKit
#endif
#if canImport(UIKit)
import UIKit
#endif
#if canImport(SwiftUI)
import SwiftUI
#endif
#if canImport(DeveloperToolsSupport)
import DeveloperToolsSupport
#endif

#if SWIFT_PACKAGE
private let resourceBundle = Foundation.Bundle.module
#else
private class ResourceBundleClass {}
private let resourceBundle = Foundation.Bundle(for: ResourceBundleClass.self)
#endif

// MARK: - Color Symbols -

@available(iOS 11.0, macOS 10.13, tvOS 11.0, *)
extension ColorResource {

}

// MARK: - Image Symbols -

@available(iOS 11.0, macOS 10.7, tvOS 11.0, *)
extension ImageResource {

    /// The "analogblue" asset catalog image resource.
    static let analogblue = ImageResource(name: "analogblue", bundle: resourceBundle)

    /// The "analogsunlight" asset catalog image resource.
    static let analogsunlight = ImageResource(name: "analogsunlight", bundle: resourceBundle)

    /// The "calihaze" asset catalog image resource.
    static let calihaze = ImageResource(name: "calihaze", bundle: resourceBundle)

    /// The "cinematic" asset catalog image resource.
    static let cinematic = ImageResource(name: "cinematic", bundle: resourceBundle)

    /// The "cinematic1" asset catalog image resource.
    static let cinematic1 = ImageResource(name: "cinematic1", bundle: resourceBundle)

    /// The "cinematic10" asset catalog image resource.
    static let cinematic10 = ImageResource(name: "cinematic10", bundle: resourceBundle)

    /// The "cinematic11" asset catalog image resource.
    static let cinematic11 = ImageResource(name: "cinematic11", bundle: resourceBundle)

    /// The "cinematic12" asset catalog image resource.
    static let cinematic12 = ImageResource(name: "cinematic12", bundle: resourceBundle)

    /// The "cinematic13" asset catalog image resource.
    static let cinematic13 = ImageResource(name: "cinematic13", bundle: resourceBundle)

    /// The "cinematic14" asset catalog image resource.
    static let cinematic14 = ImageResource(name: "cinematic14", bundle: resourceBundle)

    /// The "cinematic15" asset catalog image resource.
    static let cinematic15 = ImageResource(name: "cinematic15", bundle: resourceBundle)

    /// The "cinematic16" asset catalog image resource.
    static let cinematic16 = ImageResource(name: "cinematic16", bundle: resourceBundle)

    /// The "cinematic17" asset catalog image resource.
    static let cinematic17 = ImageResource(name: "cinematic17", bundle: resourceBundle)

    /// The "cinematic2" asset catalog image resource.
    static let cinematic2 = ImageResource(name: "cinematic2", bundle: resourceBundle)

    /// The "cinematic3" asset catalog image resource.
    static let cinematic3 = ImageResource(name: "cinematic3", bundle: resourceBundle)

    /// The "cinematic4" asset catalog image resource.
    static let cinematic4 = ImageResource(name: "cinematic4", bundle: resourceBundle)

    /// The "cinematic5" asset catalog image resource.
    static let cinematic5 = ImageResource(name: "cinematic5", bundle: resourceBundle)

    /// The "cinematic6" asset catalog image resource.
    static let cinematic6 = ImageResource(name: "cinematic6", bundle: resourceBundle)

    /// The "cinematic7" asset catalog image resource.
    static let cinematic7 = ImageResource(name: "cinematic7", bundle: resourceBundle)

    /// The "cinematic8" asset catalog image resource.
    static let cinematic8 = ImageResource(name: "cinematic8", bundle: resourceBundle)

    /// The "cinematic9" asset catalog image resource.
    static let cinematic9 = ImageResource(name: "cinematic9", bundle: resourceBundle)

    /// The "cinestill800t" asset catalog image resource.
    static let cinestill800T = ImageResource(name: "cinestill800t", bundle: resourceBundle)

    /// The "cinetal" asset catalog image resource.
    static let cinetal = ImageResource(name: "cinetal", bundle: resourceBundle)

    /// The "expired" asset catalog image resource.
    static let expired = ImageResource(name: "expired", bundle: resourceBundle)

    /// The "expired10" asset catalog image resource.
    static let expired10 = ImageResource(name: "expired10", bundle: resourceBundle)

    /// The "expired11" asset catalog image resource.
    static let expired11 = ImageResource(name: "expired11", bundle: resourceBundle)

    /// The "expired12" asset catalog image resource.
    static let expired12 = ImageResource(name: "expired12", bundle: resourceBundle)

    /// The "expired13" asset catalog image resource.
    static let expired13 = ImageResource(name: "expired13", bundle: resourceBundle)

    /// The "expired14" asset catalog image resource.
    static let expired14 = ImageResource(name: "expired14", bundle: resourceBundle)

    /// The "expired15" asset catalog image resource.
    static let expired15 = ImageResource(name: "expired15", bundle: resourceBundle)

    /// The "expired16" asset catalog image resource.
    static let expired16 = ImageResource(name: "expired16", bundle: resourceBundle)

    /// The "expired17" asset catalog image resource.
    static let expired17 = ImageResource(name: "expired17", bundle: resourceBundle)

    /// The "expired2" asset catalog image resource.
    static let expired2 = ImageResource(name: "expired2", bundle: resourceBundle)

    /// The "expired3" asset catalog image resource.
    static let expired3 = ImageResource(name: "expired3", bundle: resourceBundle)

    /// The "expired4" asset catalog image resource.
    static let expired4 = ImageResource(name: "expired4", bundle: resourceBundle)

    /// The "expired5" asset catalog image resource.
    static let expired5 = ImageResource(name: "expired5", bundle: resourceBundle)

    /// The "expired6" asset catalog image resource.
    static let expired6 = ImageResource(name: "expired6", bundle: resourceBundle)

    /// The "expired7" asset catalog image resource.
    static let expired7 = ImageResource(name: "expired7", bundle: resourceBundle)

    /// The "expired8" asset catalog image resource.
    static let expired8 = ImageResource(name: "expired8", bundle: resourceBundle)

    /// The "expired9" asset catalog image resource.
    static let expired9 = ImageResource(name: "expired9", bundle: resourceBundle)

    /// The "expiredbw" asset catalog image resource.
    static let expiredbw = ImageResource(name: "expiredbw", bundle: resourceBundle)

    /// The "expiredfilm1" asset catalog image resource.
    static let expiredfilm1 = ImageResource(name: "expiredfilm1", bundle: resourceBundle)

    /// The "expiredsepia" asset catalog image resource.
    static let expiredsepia = ImageResource(name: "expiredsepia", bundle: resourceBundle)

    /// The "fujivelvia" asset catalog image resource.
    static let fujivelvia = ImageResource(name: "fujivelvia", bundle: resourceBundle)

    /// The "goldendrift" asset catalog image resource.
    static let goldendrift = ImageResource(name: "goldendrift", bundle: resourceBundle)

    /// The "grain_ex1" asset catalog image resource.
    static let grainEx1 = ImageResource(name: "grain_ex1", bundle: resourceBundle)

    /// The "grain_ex2" asset catalog image resource.
    static let grainEx2 = ImageResource(name: "grain_ex2", bundle: resourceBundle)

    /// The "grain_og1" asset catalog image resource.
    static let grainOg1 = ImageResource(name: "grain_og1", bundle: resourceBundle)

    /// The "grain_og2" asset catalog image resource.
    static let grainOg2 = ImageResource(name: "grain_og2", bundle: resourceBundle)

    /// The "ilfordhp5" asset catalog image resource.
    static let ilfordhp5 = ImageResource(name: "ilfordhp5", bundle: resourceBundle)

    /// The "instagram" asset catalog image resource.
    static let instagram = ImageResource(name: "instagram", bundle: resourceBundle)

    /// The "kodakektar" asset catalog image resource.
    static let kodakektar = ImageResource(name: "kodakektar", bundle: resourceBundle)

    /// The "kodakgold200" asset catalog image resource.
    static let kodakgold200 = ImageResource(name: "kodakgold200", bundle: resourceBundle)

    /// The "kodakportra400" asset catalog image resource.
    static let kodakportra400 = ImageResource(name: "kodakportra400", bundle: resourceBundle)

    /// The "kodakportra800" asset catalog image resource.
    static let kodakportra800 = ImageResource(name: "kodakportra800", bundle: resourceBundle)

    /// The "logo" asset catalog image resource.
    static let logo = ImageResource(name: "logo", bundle: resourceBundle)

    /// The "logoBackground" asset catalog image resource.
    static let logoBackground = ImageResource(name: "logoBackground", bundle: resourceBundle)

    /// The "lomochrome92" asset catalog image resource.
    static let lomochrome92 = ImageResource(name: "lomochrome92", bundle: resourceBundle)

    /// The "mutedteal" asset catalog image resource.
    static let mutedteal = ImageResource(name: "mutedteal", bundle: resourceBundle)

    /// The "neonpalm" asset catalog image resource.
    static let neonpalm = ImageResource(name: "neonpalm", bundle: resourceBundle)

    /// The "placeholder" asset catalog image resource.
    static let placeholder = ImageResource(name: "placeholder", bundle: resourceBundle)

    /// The "premium_bg" asset catalog image resource.
    static let premiumBg = ImageResource(name: "premium_bg", bundle: resourceBundle)

    /// The "sicilianmood" asset catalog image resource.
    static let sicilianmood = ImageResource(name: "sicilianmood", bundle: resourceBundle)

    /// The "sicilianmood1" asset catalog image resource.
    static let sicilianmood1 = ImageResource(name: "sicilianmood1", bundle: resourceBundle)

    /// The "sicilianmood10" asset catalog image resource.
    static let sicilianmood10 = ImageResource(name: "sicilianmood10", bundle: resourceBundle)

    /// The "sicilianmood2" asset catalog image resource.
    static let sicilianmood2 = ImageResource(name: "sicilianmood2", bundle: resourceBundle)

    /// The "sicilianmood3" asset catalog image resource.
    static let sicilianmood3 = ImageResource(name: "sicilianmood3", bundle: resourceBundle)

    /// The "sicilianmood4" asset catalog image resource.
    static let sicilianmood4 = ImageResource(name: "sicilianmood4", bundle: resourceBundle)

    /// The "sicilianmood5" asset catalog image resource.
    static let sicilianmood5 = ImageResource(name: "sicilianmood5", bundle: resourceBundle)

    /// The "sicilianmood6" asset catalog image resource.
    static let sicilianmood6 = ImageResource(name: "sicilianmood6", bundle: resourceBundle)

    /// The "sicilianmood7" asset catalog image resource.
    static let sicilianmood7 = ImageResource(name: "sicilianmood7", bundle: resourceBundle)

    /// The "sicilianmood8" asset catalog image resource.
    static let sicilianmood8 = ImageResource(name: "sicilianmood8", bundle: resourceBundle)

    /// The "sicilianmood9" asset catalog image resource.
    static let sicilianmood9 = ImageResource(name: "sicilianmood9", bundle: resourceBundle)

    /// The "warmbreeze" asset catalog image resource.
    static let warmbreeze = ImageResource(name: "warmbreeze", bundle: resourceBundle)

}

// MARK: - Color Symbol Extensions -

#if canImport(AppKit)
@available(macOS 10.13, *)
@available(macCatalyst, unavailable)
extension AppKit.NSColor {

}
#endif

#if canImport(UIKit)
@available(iOS 11.0, tvOS 11.0, *)
@available(watchOS, unavailable)
extension UIKit.UIColor {

}
#endif

#if canImport(SwiftUI)
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
extension SwiftUI.Color {

}

@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
extension SwiftUI.ShapeStyle where Self == SwiftUI.Color {

}
#endif

// MARK: - Image Symbol Extensions -

#if canImport(AppKit)
@available(macOS 10.7, *)
@available(macCatalyst, unavailable)
extension AppKit.NSImage {

    /// The "analogblue" asset catalog image.
    static var analogblue: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .analogblue)
#else
        .init()
#endif
    }

    /// The "analogsunlight" asset catalog image.
    static var analogsunlight: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .analogsunlight)
#else
        .init()
#endif
    }

    /// The "calihaze" asset catalog image.
    static var calihaze: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .calihaze)
#else
        .init()
#endif
    }

    /// The "cinematic" asset catalog image.
    static var cinematic: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic)
#else
        .init()
#endif
    }

    /// The "cinematic1" asset catalog image.
    static var cinematic1: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic1)
#else
        .init()
#endif
    }

    /// The "cinematic10" asset catalog image.
    static var cinematic10: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic10)
#else
        .init()
#endif
    }

    /// The "cinematic11" asset catalog image.
    static var cinematic11: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic11)
#else
        .init()
#endif
    }

    /// The "cinematic12" asset catalog image.
    static var cinematic12: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic12)
#else
        .init()
#endif
    }

    /// The "cinematic13" asset catalog image.
    static var cinematic13: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic13)
#else
        .init()
#endif
    }

    /// The "cinematic14" asset catalog image.
    static var cinematic14: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic14)
#else
        .init()
#endif
    }

    /// The "cinematic15" asset catalog image.
    static var cinematic15: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic15)
#else
        .init()
#endif
    }

    /// The "cinematic16" asset catalog image.
    static var cinematic16: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic16)
#else
        .init()
#endif
    }

    /// The "cinematic17" asset catalog image.
    static var cinematic17: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic17)
#else
        .init()
#endif
    }

    /// The "cinematic2" asset catalog image.
    static var cinematic2: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic2)
#else
        .init()
#endif
    }

    /// The "cinematic3" asset catalog image.
    static var cinematic3: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic3)
#else
        .init()
#endif
    }

    /// The "cinematic4" asset catalog image.
    static var cinematic4: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic4)
#else
        .init()
#endif
    }

    /// The "cinematic5" asset catalog image.
    static var cinematic5: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic5)
#else
        .init()
#endif
    }

    /// The "cinematic6" asset catalog image.
    static var cinematic6: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic6)
#else
        .init()
#endif
    }

    /// The "cinematic7" asset catalog image.
    static var cinematic7: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic7)
#else
        .init()
#endif
    }

    /// The "cinematic8" asset catalog image.
    static var cinematic8: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic8)
#else
        .init()
#endif
    }

    /// The "cinematic9" asset catalog image.
    static var cinematic9: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinematic9)
#else
        .init()
#endif
    }

    /// The "cinestill800t" asset catalog image.
    static var cinestill800T: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinestill800T)
#else
        .init()
#endif
    }

    /// The "cinetal" asset catalog image.
    static var cinetal: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .cinetal)
#else
        .init()
#endif
    }

    /// The "expired" asset catalog image.
    static var expired: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired)
#else
        .init()
#endif
    }

    /// The "expired10" asset catalog image.
    static var expired10: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired10)
#else
        .init()
#endif
    }

    /// The "expired11" asset catalog image.
    static var expired11: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired11)
#else
        .init()
#endif
    }

    /// The "expired12" asset catalog image.
    static var expired12: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired12)
#else
        .init()
#endif
    }

    /// The "expired13" asset catalog image.
    static var expired13: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired13)
#else
        .init()
#endif
    }

    /// The "expired14" asset catalog image.
    static var expired14: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired14)
#else
        .init()
#endif
    }

    /// The "expired15" asset catalog image.
    static var expired15: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired15)
#else
        .init()
#endif
    }

    /// The "expired16" asset catalog image.
    static var expired16: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired16)
#else
        .init()
#endif
    }

    /// The "expired17" asset catalog image.
    static var expired17: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired17)
#else
        .init()
#endif
    }

    /// The "expired2" asset catalog image.
    static var expired2: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired2)
#else
        .init()
#endif
    }

    /// The "expired3" asset catalog image.
    static var expired3: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired3)
#else
        .init()
#endif
    }

    /// The "expired4" asset catalog image.
    static var expired4: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired4)
#else
        .init()
#endif
    }

    /// The "expired5" asset catalog image.
    static var expired5: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired5)
#else
        .init()
#endif
    }

    /// The "expired6" asset catalog image.
    static var expired6: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired6)
#else
        .init()
#endif
    }

    /// The "expired7" asset catalog image.
    static var expired7: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired7)
#else
        .init()
#endif
    }

    /// The "expired8" asset catalog image.
    static var expired8: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired8)
#else
        .init()
#endif
    }

    /// The "expired9" asset catalog image.
    static var expired9: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expired9)
#else
        .init()
#endif
    }

    /// The "expiredbw" asset catalog image.
    static var expiredbw: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expiredbw)
#else
        .init()
#endif
    }

    /// The "expiredfilm1" asset catalog image.
    static var expiredfilm1: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expiredfilm1)
#else
        .init()
#endif
    }

    /// The "expiredsepia" asset catalog image.
    static var expiredsepia: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .expiredsepia)
#else
        .init()
#endif
    }

    /// The "fujivelvia" asset catalog image.
    static var fujivelvia: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .fujivelvia)
#else
        .init()
#endif
    }

    /// The "goldendrift" asset catalog image.
    static var goldendrift: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .goldendrift)
#else
        .init()
#endif
    }

    /// The "grain_ex1" asset catalog image.
    static var grainEx1: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .grainEx1)
#else
        .init()
#endif
    }

    /// The "grain_ex2" asset catalog image.
    static var grainEx2: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .grainEx2)
#else
        .init()
#endif
    }

    /// The "grain_og1" asset catalog image.
    static var grainOg1: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .grainOg1)
#else
        .init()
#endif
    }

    /// The "grain_og2" asset catalog image.
    static var grainOg2: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .grainOg2)
#else
        .init()
#endif
    }

    /// The "ilfordhp5" asset catalog image.
    static var ilfordhp5: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .ilfordhp5)
#else
        .init()
#endif
    }

    /// The "instagram" asset catalog image.
    static var instagram: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .instagram)
#else
        .init()
#endif
    }

    /// The "kodakektar" asset catalog image.
    static var kodakektar: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .kodakektar)
#else
        .init()
#endif
    }

    /// The "kodakgold200" asset catalog image.
    static var kodakgold200: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .kodakgold200)
#else
        .init()
#endif
    }

    /// The "kodakportra400" asset catalog image.
    static var kodakportra400: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .kodakportra400)
#else
        .init()
#endif
    }

    /// The "kodakportra800" asset catalog image.
    static var kodakportra800: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .kodakportra800)
#else
        .init()
#endif
    }

    /// The "logo" asset catalog image.
    static var logo: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .logo)
#else
        .init()
#endif
    }

    /// The "logoBackground" asset catalog image.
    static var logoBackground: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .logoBackground)
#else
        .init()
#endif
    }

    /// The "lomochrome92" asset catalog image.
    static var lomochrome92: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .lomochrome92)
#else
        .init()
#endif
    }

    /// The "mutedteal" asset catalog image.
    static var mutedteal: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .mutedteal)
#else
        .init()
#endif
    }

    /// The "neonpalm" asset catalog image.
    static var neonpalm: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .neonpalm)
#else
        .init()
#endif
    }

    /// The "placeholder" asset catalog image.
    static var placeholder: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .placeholder)
#else
        .init()
#endif
    }

    /// The "premium_bg" asset catalog image.
    static var premiumBg: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .premiumBg)
#else
        .init()
#endif
    }

    /// The "sicilianmood" asset catalog image.
    static var sicilianmood: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood)
#else
        .init()
#endif
    }

    /// The "sicilianmood1" asset catalog image.
    static var sicilianmood1: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood1)
#else
        .init()
#endif
    }

    /// The "sicilianmood10" asset catalog image.
    static var sicilianmood10: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood10)
#else
        .init()
#endif
    }

    /// The "sicilianmood2" asset catalog image.
    static var sicilianmood2: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood2)
#else
        .init()
#endif
    }

    /// The "sicilianmood3" asset catalog image.
    static var sicilianmood3: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood3)
#else
        .init()
#endif
    }

    /// The "sicilianmood4" asset catalog image.
    static var sicilianmood4: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood4)
#else
        .init()
#endif
    }

    /// The "sicilianmood5" asset catalog image.
    static var sicilianmood5: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood5)
#else
        .init()
#endif
    }

    /// The "sicilianmood6" asset catalog image.
    static var sicilianmood6: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood6)
#else
        .init()
#endif
    }

    /// The "sicilianmood7" asset catalog image.
    static var sicilianmood7: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood7)
#else
        .init()
#endif
    }

    /// The "sicilianmood8" asset catalog image.
    static var sicilianmood8: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood8)
#else
        .init()
#endif
    }

    /// The "sicilianmood9" asset catalog image.
    static var sicilianmood9: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .sicilianmood9)
#else
        .init()
#endif
    }

    /// The "warmbreeze" asset catalog image.
    static var warmbreeze: AppKit.NSImage {
#if !targetEnvironment(macCatalyst)
        .init(resource: .warmbreeze)
#else
        .init()
#endif
    }

}
#endif

#if canImport(UIKit)
@available(iOS 11.0, tvOS 11.0, *)
@available(watchOS, unavailable)
extension UIKit.UIImage {

    /// The "analogblue" asset catalog image.
    static var analogblue: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .analogblue)
#else
        .init()
#endif
    }

    /// The "analogsunlight" asset catalog image.
    static var analogsunlight: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .analogsunlight)
#else
        .init()
#endif
    }

    /// The "calihaze" asset catalog image.
    static var calihaze: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .calihaze)
#else
        .init()
#endif
    }

    /// The "cinematic" asset catalog image.
    static var cinematic: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic)
#else
        .init()
#endif
    }

    /// The "cinematic1" asset catalog image.
    static var cinematic1: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic1)
#else
        .init()
#endif
    }

    /// The "cinematic10" asset catalog image.
    static var cinematic10: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic10)
#else
        .init()
#endif
    }

    /// The "cinematic11" asset catalog image.
    static var cinematic11: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic11)
#else
        .init()
#endif
    }

    /// The "cinematic12" asset catalog image.
    static var cinematic12: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic12)
#else
        .init()
#endif
    }

    /// The "cinematic13" asset catalog image.
    static var cinematic13: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic13)
#else
        .init()
#endif
    }

    /// The "cinematic14" asset catalog image.
    static var cinematic14: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic14)
#else
        .init()
#endif
    }

    /// The "cinematic15" asset catalog image.
    static var cinematic15: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic15)
#else
        .init()
#endif
    }

    /// The "cinematic16" asset catalog image.
    static var cinematic16: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic16)
#else
        .init()
#endif
    }

    /// The "cinematic17" asset catalog image.
    static var cinematic17: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic17)
#else
        .init()
#endif
    }

    /// The "cinematic2" asset catalog image.
    static var cinematic2: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic2)
#else
        .init()
#endif
    }

    /// The "cinematic3" asset catalog image.
    static var cinematic3: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic3)
#else
        .init()
#endif
    }

    /// The "cinematic4" asset catalog image.
    static var cinematic4: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic4)
#else
        .init()
#endif
    }

    /// The "cinematic5" asset catalog image.
    static var cinematic5: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic5)
#else
        .init()
#endif
    }

    /// The "cinematic6" asset catalog image.
    static var cinematic6: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic6)
#else
        .init()
#endif
    }

    /// The "cinematic7" asset catalog image.
    static var cinematic7: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic7)
#else
        .init()
#endif
    }

    /// The "cinematic8" asset catalog image.
    static var cinematic8: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic8)
#else
        .init()
#endif
    }

    /// The "cinematic9" asset catalog image.
    static var cinematic9: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinematic9)
#else
        .init()
#endif
    }

    /// The "cinestill800t" asset catalog image.
    static var cinestill800T: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinestill800T)
#else
        .init()
#endif
    }

    /// The "cinetal" asset catalog image.
    static var cinetal: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .cinetal)
#else
        .init()
#endif
    }

    /// The "expired" asset catalog image.
    static var expired: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired)
#else
        .init()
#endif
    }

    /// The "expired10" asset catalog image.
    static var expired10: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired10)
#else
        .init()
#endif
    }

    /// The "expired11" asset catalog image.
    static var expired11: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired11)
#else
        .init()
#endif
    }

    /// The "expired12" asset catalog image.
    static var expired12: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired12)
#else
        .init()
#endif
    }

    /// The "expired13" asset catalog image.
    static var expired13: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired13)
#else
        .init()
#endif
    }

    /// The "expired14" asset catalog image.
    static var expired14: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired14)
#else
        .init()
#endif
    }

    /// The "expired15" asset catalog image.
    static var expired15: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired15)
#else
        .init()
#endif
    }

    /// The "expired16" asset catalog image.
    static var expired16: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired16)
#else
        .init()
#endif
    }

    /// The "expired17" asset catalog image.
    static var expired17: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired17)
#else
        .init()
#endif
    }

    /// The "expired2" asset catalog image.
    static var expired2: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired2)
#else
        .init()
#endif
    }

    /// The "expired3" asset catalog image.
    static var expired3: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired3)
#else
        .init()
#endif
    }

    /// The "expired4" asset catalog image.
    static var expired4: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired4)
#else
        .init()
#endif
    }

    /// The "expired5" asset catalog image.
    static var expired5: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired5)
#else
        .init()
#endif
    }

    /// The "expired6" asset catalog image.
    static var expired6: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired6)
#else
        .init()
#endif
    }

    /// The "expired7" asset catalog image.
    static var expired7: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired7)
#else
        .init()
#endif
    }

    /// The "expired8" asset catalog image.
    static var expired8: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired8)
#else
        .init()
#endif
    }

    /// The "expired9" asset catalog image.
    static var expired9: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expired9)
#else
        .init()
#endif
    }

    /// The "expiredbw" asset catalog image.
    static var expiredbw: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expiredbw)
#else
        .init()
#endif
    }

    /// The "expiredfilm1" asset catalog image.
    static var expiredfilm1: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expiredfilm1)
#else
        .init()
#endif
    }

    /// The "expiredsepia" asset catalog image.
    static var expiredsepia: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .expiredsepia)
#else
        .init()
#endif
    }

    /// The "fujivelvia" asset catalog image.
    static var fujivelvia: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .fujivelvia)
#else
        .init()
#endif
    }

    /// The "goldendrift" asset catalog image.
    static var goldendrift: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .goldendrift)
#else
        .init()
#endif
    }

    /// The "grain_ex1" asset catalog image.
    static var grainEx1: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .grainEx1)
#else
        .init()
#endif
    }

    /// The "grain_ex2" asset catalog image.
    static var grainEx2: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .grainEx2)
#else
        .init()
#endif
    }

    /// The "grain_og1" asset catalog image.
    static var grainOg1: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .grainOg1)
#else
        .init()
#endif
    }

    /// The "grain_og2" asset catalog image.
    static var grainOg2: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .grainOg2)
#else
        .init()
#endif
    }

    /// The "ilfordhp5" asset catalog image.
    static var ilfordhp5: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .ilfordhp5)
#else
        .init()
#endif
    }

    /// The "instagram" asset catalog image.
    static var instagram: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .instagram)
#else
        .init()
#endif
    }

    /// The "kodakektar" asset catalog image.
    static var kodakektar: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .kodakektar)
#else
        .init()
#endif
    }

    /// The "kodakgold200" asset catalog image.
    static var kodakgold200: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .kodakgold200)
#else
        .init()
#endif
    }

    /// The "kodakportra400" asset catalog image.
    static var kodakportra400: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .kodakportra400)
#else
        .init()
#endif
    }

    /// The "kodakportra800" asset catalog image.
    static var kodakportra800: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .kodakportra800)
#else
        .init()
#endif
    }

    /// The "logo" asset catalog image.
    static var logo: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .logo)
#else
        .init()
#endif
    }

    /// The "logoBackground" asset catalog image.
    static var logoBackground: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .logoBackground)
#else
        .init()
#endif
    }

    /// The "lomochrome92" asset catalog image.
    static var lomochrome92: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .lomochrome92)
#else
        .init()
#endif
    }

    /// The "mutedteal" asset catalog image.
    static var mutedteal: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .mutedteal)
#else
        .init()
#endif
    }

    /// The "neonpalm" asset catalog image.
    static var neonpalm: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .neonpalm)
#else
        .init()
#endif
    }

    /// The "placeholder" asset catalog image.
    static var placeholder: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .placeholder)
#else
        .init()
#endif
    }

    /// The "premium_bg" asset catalog image.
    static var premiumBg: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .premiumBg)
#else
        .init()
#endif
    }

    /// The "sicilianmood" asset catalog image.
    static var sicilianmood: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood)
#else
        .init()
#endif
    }

    /// The "sicilianmood1" asset catalog image.
    static var sicilianmood1: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood1)
#else
        .init()
#endif
    }

    /// The "sicilianmood10" asset catalog image.
    static var sicilianmood10: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood10)
#else
        .init()
#endif
    }

    /// The "sicilianmood2" asset catalog image.
    static var sicilianmood2: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood2)
#else
        .init()
#endif
    }

    /// The "sicilianmood3" asset catalog image.
    static var sicilianmood3: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood3)
#else
        .init()
#endif
    }

    /// The "sicilianmood4" asset catalog image.
    static var sicilianmood4: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood4)
#else
        .init()
#endif
    }

    /// The "sicilianmood5" asset catalog image.
    static var sicilianmood5: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood5)
#else
        .init()
#endif
    }

    /// The "sicilianmood6" asset catalog image.
    static var sicilianmood6: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood6)
#else
        .init()
#endif
    }

    /// The "sicilianmood7" asset catalog image.
    static var sicilianmood7: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood7)
#else
        .init()
#endif
    }

    /// The "sicilianmood8" asset catalog image.
    static var sicilianmood8: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood8)
#else
        .init()
#endif
    }

    /// The "sicilianmood9" asset catalog image.
    static var sicilianmood9: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .sicilianmood9)
#else
        .init()
#endif
    }

    /// The "warmbreeze" asset catalog image.
    static var warmbreeze: UIKit.UIImage {
#if !os(watchOS)
        .init(resource: .warmbreeze)
#else
        .init()
#endif
    }

}
#endif

// MARK: - Thinnable Asset Support -

@available(iOS 11.0, macOS 10.13, tvOS 11.0, *)
@available(watchOS, unavailable)
extension ColorResource {

    private init?(thinnableName: Swift.String, bundle: Foundation.Bundle) {
#if canImport(AppKit) && os(macOS)
        if AppKit.NSColor(named: NSColor.Name(thinnableName), bundle: bundle) != nil {
            self.init(name: thinnableName, bundle: bundle)
        } else {
            return nil
        }
#elseif canImport(UIKit) && !os(watchOS)
        if UIKit.UIColor(named: thinnableName, in: bundle, compatibleWith: nil) != nil {
            self.init(name: thinnableName, bundle: bundle)
        } else {
            return nil
        }
#else
        return nil
#endif
    }

}

#if canImport(UIKit)
@available(iOS 11.0, tvOS 11.0, *)
@available(watchOS, unavailable)
extension UIKit.UIColor {

    private convenience init?(thinnableResource: ColorResource?) {
#if !os(watchOS)
        if let resource = thinnableResource {
            self.init(resource: resource)
        } else {
            return nil
        }
#else
        return nil
#endif
    }

}
#endif

#if canImport(SwiftUI)
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
extension SwiftUI.Color {

    private init?(thinnableResource: ColorResource?) {
        if let resource = thinnableResource {
            self.init(resource)
        } else {
            return nil
        }
    }

}

@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
extension SwiftUI.ShapeStyle where Self == SwiftUI.Color {

    private init?(thinnableResource: ColorResource?) {
        if let resource = thinnableResource {
            self.init(resource)
        } else {
            return nil
        }
    }

}
#endif

@available(iOS 11.0, macOS 10.7, tvOS 11.0, *)
@available(watchOS, unavailable)
extension ImageResource {

    private init?(thinnableName: Swift.String, bundle: Foundation.Bundle) {
#if canImport(AppKit) && os(macOS)
        if bundle.image(forResource: NSImage.Name(thinnableName)) != nil {
            self.init(name: thinnableName, bundle: bundle)
        } else {
            return nil
        }
#elseif canImport(UIKit) && !os(watchOS)
        if UIKit.UIImage(named: thinnableName, in: bundle, compatibleWith: nil) != nil {
            self.init(name: thinnableName, bundle: bundle)
        } else {
            return nil
        }
#else
        return nil
#endif
    }

}

#if canImport(AppKit)
@available(macOS 10.7, *)
@available(macCatalyst, unavailable)
extension AppKit.NSImage {

    private convenience init?(thinnableResource: ImageResource?) {
#if !targetEnvironment(macCatalyst)
        if let resource = thinnableResource {
            self.init(resource: resource)
        } else {
            return nil
        }
#else
        return nil
#endif
    }

}
#endif

#if canImport(UIKit)
@available(iOS 11.0, tvOS 11.0, *)
@available(watchOS, unavailable)
extension UIKit.UIImage {

    private convenience init?(thinnableResource: ImageResource?) {
#if !os(watchOS)
        if let resource = thinnableResource {
            self.init(resource: resource)
        } else {
            return nil
        }
#else
        return nil
#endif
    }

}
#endif

// MARK: - Backwards Deployment Support -

/// A color resource.
struct ColorResource: Swift.Hashable, Swift.Sendable {

    /// An asset catalog color resource name.
    fileprivate let name: Swift.String

    /// An asset catalog color resource bundle.
    fileprivate let bundle: Foundation.Bundle

    /// Initialize a `ColorResource` with `name` and `bundle`.
    init(name: Swift.String, bundle: Foundation.Bundle) {
        self.name = name
        self.bundle = bundle
    }

}

/// An image resource.
struct ImageResource: Swift.Hashable, Swift.Sendable {

    /// An asset catalog image resource name.
    fileprivate let name: Swift.String

    /// An asset catalog image resource bundle.
    fileprivate let bundle: Foundation.Bundle

    /// Initialize an `ImageResource` with `name` and `bundle`.
    init(name: Swift.String, bundle: Foundation.Bundle) {
        self.name = name
        self.bundle = bundle
    }

}

#if canImport(AppKit)
@available(macOS 10.13, *)
@available(macCatalyst, unavailable)
extension AppKit.NSColor {

    /// Initialize a `NSColor` with a color resource.
    convenience init(resource: ColorResource) {
        self.init(named: NSColor.Name(resource.name), bundle: resource.bundle)!
    }

}

protocol _ACResourceInitProtocol {}
extension AppKit.NSImage: _ACResourceInitProtocol {}

@available(macOS 10.7, *)
@available(macCatalyst, unavailable)
extension _ACResourceInitProtocol {

    /// Initialize a `NSImage` with an image resource.
    init(resource: ImageResource) {
        self = resource.bundle.image(forResource: NSImage.Name(resource.name))! as! Self
    }

}
#endif

#if canImport(UIKit)
@available(iOS 11.0, tvOS 11.0, *)
@available(watchOS, unavailable)
extension UIKit.UIColor {

    /// Initialize a `UIColor` with a color resource.
    convenience init(resource: ColorResource) {
#if !os(watchOS)
        self.init(named: resource.name, in: resource.bundle, compatibleWith: nil)!
#else
        self.init()
#endif
    }

}

@available(iOS 11.0, tvOS 11.0, *)
@available(watchOS, unavailable)
extension UIKit.UIImage {

    /// Initialize a `UIImage` with an image resource.
    convenience init(resource: ImageResource) {
#if !os(watchOS)
        self.init(named: resource.name, in: resource.bundle, compatibleWith: nil)!
#else
        self.init()
#endif
    }

}
#endif

#if canImport(SwiftUI)
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
extension SwiftUI.Color {

    /// Initialize a `Color` with a color resource.
    init(_ resource: ColorResource) {
        self.init(resource.name, bundle: resource.bundle)
    }

}

@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
extension SwiftUI.Image {

    /// Initialize an `Image` with an image resource.
    init(_ resource: ImageResource) {
        self.init(resource.name, bundle: resource.bundle)
    }

}
#endif