import os

/// Log della fotocamera: solo in Debug, visibili in Console.app / Xcode con categoria `camera`.
/// In Release la chiamata non fa nulla e il messaggio non viene nemmeno costruito.
enum CameraLog {
    static let logger = Logger(subsystem: "com.aldosimones.moya", category: "camera")
}

@inline(__always)
func camLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    let text = message()
    CameraLog.logger.debug("\(text, privacy: .public)")
    #endif
}
