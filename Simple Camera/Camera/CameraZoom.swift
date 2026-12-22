import AVFoundation

/// I livelli di zoom mostrati nella pillola. Ogni pulsante è un gruppo: toccandolo di nuovo si
/// passa al valore successivo del gruppo (1× ↔ 35 mm, oppure i vari tele).
struct ZoomLevels: Equatable {
    let groups: [[CGFloat]]

    init(groups: [[CGFloat]]) { self.groups = groups.filter { !$0.isEmpty } }

    /// Frontale: ogni valore ha il suo pulsante.
    static func front(maxZoom: CGFloat) -> ZoomLevels {
        ZoomLevels(groups: maxZoom >= 1.5 ? [[1], [1.5]] : [[1]])
    }

    /// Posteriore: ultra-grandangolo, principale (1× e 35 mm), tele.
    static func back(hasUltraWide: Bool, wideMaxZoom: CGFloat, teleNative: CGFloat?, maxZoom: CGFloat) -> ZoomLevels {
        ZoomLevels(groups: [
            hasUltraWide ? [0.5] : [],
            wideMaxZoom >= 1.5 ? [1, 1.5] : [1],
            teleNative.map { teleZooms(native: $0, maxZoom: maxZoom) } ?? []
        ])
    }

    private static func teleZooms(native: CGFloat, maxZoom: CGFloat) -> [CGFloat] {
        let zooms: [CGFloat]
        switch native {
        case 5: zooms = [2, 4, 5, 8]
        case 3: zooms = [2, 3, 5]
        default: zooms = [2, 4]
        }
        return Set(zooms.filter { $0 <= max(maxZoom, native) } + [native]).sorted()
    }

    var all: [CGFloat] { groups.flatMap { $0 } }

    func groupIndex(of zoom: CGFloat) -> Int? { groups.firstIndex { $0.contains(zoom) } }

    /// Il valore da impostare toccando un gruppo mentre è attivo `current`.
    func next(inGroup index: Int, current: CGFloat) -> CGFloat {
        let group = groups[index]
        guard let position = group.firstIndex(of: current) else { return group[0] }
        return group[(position + 1) % group.count]
    }

    /// Testo del pulsante: il valore attivo del gruppo, o il primo.
    func title(forGroup index: Int, current: CGFloat) -> String {
        let group = groups[index]
        let zoom = group.contains(current) ? current : group[0]
        return zoom == 1.5 && group.count > 1 ? "35mm" : "\(zoom.clean)×"
    }

    /// Il livello più vicino, se è entro il 10%.
    func snap(_ zoom: CGFloat) -> CGFloat? {
        guard let nearest = all.min(by: { abs($0 - zoom) < abs($1 - zoom) }),
              abs(nearest - zoom) / max(nearest, 0.1) < 0.1 else { return nil }
        return nearest
    }
}

/// Le lenti disponibili sul lato scelto e la conversione tra zoom mostrato e fattore del dispositivo.
///
/// Sul retro si usa la fotocamera virtuale (tripla/doppia): iOS cambia lente da solo in base al
/// fattore di zoom, senza fermare il flusso. Nelle virtuali con ultra-grandangolo il fattore 1 è lo
/// 0,5×, quindi l'1× è la prima soglia di cambio lente (di solito 2).
struct CameraLenses {
    var devices: [AVCaptureDevice] = []
    var active: AVCaptureDevice?
    var isFront = false

    private var isVirtual: Bool {
        guard let active else { return false }
        return [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera].contains(active.deviceType)
    }

    private func device(_ type: AVCaptureDevice.DeviceType) -> AVCaptureDevice? {
        devices.first { $0.deviceType == type }
    }

    private var wide: AVCaptureDevice? { device(.builtInWideAngleCamera) ?? active }

    /// Fattore del dispositivo che corrisponde all'1× mostrato.
    var wideZoomFactor: CGFloat {
        guard !isFront, let active, active.isVirtualDevice,
              active.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }),
              let first = active.virtualDeviceSwitchOverVideoZoomFactors.first else { return 1 }
        return CGFloat(truncating: first)
    }

    /// Vero quando tutte le lenti passano dallo stesso dispositivo (virtuale, frontale o lente
    /// unica): il cambio di zoom non riconfigura la sessione.
    var usesSingleDevice: Bool { isFront || isVirtual || devices.count <= 1 }

    /// Lo zoom ottico del tele, in unità mostrate.
    var teleNativeZoom: CGFloat? {
        guard !isFront, let tele = device(.builtInTelephotoCamera) else { return nil }
        // Virtuale con tele: l'ultima soglia di cambio lente è il tele (es. 10 → 5× con ultra-grandangolo)
        if isVirtual, let active,
           active.constituentDevices.contains(where: { $0.deviceType == .builtInTelephotoCamera }),
           let last = active.virtualDeviceSwitchOverVideoZoomFactors.last {
            return (CGFloat(truncating: last) / wideZoomFactor * 2).rounded() / 2   // 2×, 2,5×, 3×, 4×, 5×
        }
        switch tele.activeFormat.videoMaxZoomFactor {
        case 4.5...: return 5
        case 2.8...: return 3
        case 1.8...: return 2
        default: return nil
        }
    }

    var zoomLevels: ZoomLevels {
        if isFront { return .front(maxZoom: active?.activeFormat.videoMaxZoomFactor ?? 1) }
        let maxZoom: CGFloat
        if isVirtual, let active {
            maxZoom = active.maxAvailableVideoZoomFactor / wideZoomFactor
        } else {
            maxZoom = max(wide?.activeFormat.videoMaxZoomFactor ?? 1,
                          device(.builtInTelephotoCamera)?.activeFormat.videoMaxZoomFactor ?? 1)
        }
        return .back(hasUltraWide: device(.builtInUltraWideCamera) != nil,
                     wideMaxZoom: wide?.activeFormat.videoMaxZoomFactor ?? 1,
                     teleNative: teleNativeZoom, maxZoom: maxZoom)
    }

    /// Solo senza fotocamera virtuale: la lente fisica per uno zoom e il fattore da darle.
    func physicalLens(for zoom: CGFloat) -> (device: AVCaptureDevice, zoom: CGFloat)? {
        guard let active else { return nil }
        if zoom < 1 {
            return device(.builtInUltraWideCamera).map { ($0, 1) } ?? (active, zoom)
        }
        if let native = teleNativeZoom, zoom >= native, let tele = device(.builtInTelephotoCamera) {
            return (tele, max(1, zoom / native))
        }
        return (wide ?? active, zoom)
    }
}
