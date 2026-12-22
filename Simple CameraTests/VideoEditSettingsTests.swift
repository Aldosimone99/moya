import Testing
import AVFoundation
import UIKit
@testable import Simple_Camera

@MainActor
struct VideoEditSettingsTests {

    /// Aprire l'editor non deve riscrivere le impostazioni salvate prima di averle lette:
    /// il video si riapriva su "Normale" e, confermando, perdeva il filtro.
    @Test func openingTheEditorKeepsSavedSettings() throws {
        let id = "test-\(UUID().uuidString)"
        let key = "video_settings_\(id)"
        defer { UserDefaults.standard.removeObject(forKey: key) }
        let saved = Data("""
        {"filterIndex":2,"filterName":"KodakGold200","brightness":0,"contrast":1,"saturation":1,"exposure":0.3,
         "highlights":0,"shadows":0,"temperature":0,"tint":0,"blurIntensity":0,"gamma":1,"filterFade":0,
         "grainType":"none","grainIntensity":0,"filmGrainIntensity":0,"filmGrainSize":1}
        """.utf8)
        UserDefaults.standard.set(saved, forKey: key)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("inesistente.mov")
        let editor = VideoEditViewController(videoAsset: AVURLAsset(url: url), identifier: id)
        editor.loadViewIfNeeded()

        #expect(UserDefaults.standard.data(forKey: key) == saved)
    }
}

struct VideoEditSettingsRoundTripTests {
    @Test func parametersSurviveSaving() throws {
        let id = "test-\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: "video_settings_\(id)") }
        let parameters = VideoEditParameters(filterName: "KodakGold200", blurIntensity: 0.2, exposure: -0.3, highlights: 0.4,
                                             filmGrainIntensity: 0.87, filmGrainSize: 0.5)
        VideoEditSettings.save(parameters, for: id)
        #expect(VideoEditSettings.load(for: id) == parameters)
    }

    /// Il JSON delle versioni precedenti: filtro tolto dal catalogo e dimensione della grana fuori scala.
    @Test func readsOldSettings() throws {
        let id = "test-\(UUID().uuidString)"
        let key = "video_settings_\(id)"
        defer { UserDefaults.standard.removeObject(forKey: key) }
        UserDefaults.standard.set(Data("""
        {"filterIndex":3,"filterName":"Expired 7","brightness":0,"contrast":1,"saturation":1,"exposure":0.3,
         "highlights":0,"shadows":0,"temperature":0,"tint":0,"gamma":1,"filterFade":0,
         "grainType":"none","grainIntensity":0,"filmGrainIntensity":0.5,"filmGrainSize":1}
        """.utf8), forKey: key)

        let parameters = try #require(VideoEditSettings.load(for: id))
        #expect(parameters.filterName == "Expired 1")
        #expect(parameters.exposure == 0.3)
        #expect(parameters.filmGrainSize == FilmGrain.defaultSize)
    }
}
