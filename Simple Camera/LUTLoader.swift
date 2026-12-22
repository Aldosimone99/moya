import Foundation

/// Carica le LUT in formato binario `.dat` generate da `Scripts/cube2dat.py`.
///
/// Formato: `UInt32` little-endian con la dimensione N, poi N³ triplette RGB in `UInt8`,
/// `UInt16` o `Float32` little-endian; il tipo si riconosce dalla lunghezza del file
/// (`Scripts/pack_lut.py` sceglie il più piccolo senza perdita). Restituisce dati RGBA (alpha = 1) pronti per `CIColorCube`.
enum LUTLoader {

    /// Cerca nel bundle il primo `.dat` con uno dei nomi indicati e lo decodifica.
    static func loadDAT(named names: [String], bundle: Bundle = .main) -> (dimension: Int, data: Data)? {
        for name in names {
            if let url = bundle.url(forResource: name, withExtension: "dat"),
               let result = decodeDAT(at: url) {
                return result
            }
        }
        return nil
    }

    /// Indica se esiste nel bundle un `.dat` con uno dei nomi indicati.
    static func datExists(named names: [String], bundle: Bundle = .main) -> Bool {
        names.contains { bundle.url(forResource: $0, withExtension: "dat") != nil }
    }

    static func decodeDAT(at url: URL) -> (dimension: Int, data: Data)? {
        guard let raw = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return decodeDAT(raw)
    }

    static func decodeDAT(_ raw: Data) -> (dimension: Int, data: Data)? {
        let headerSize = MemoryLayout<UInt32>.size
        guard raw.count > headerSize else { return nil }

        let dimension = Int(UInt32(littleEndian: raw.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }))
        guard (2...128).contains(dimension) else { return nil }

        let entryCount = dimension * dimension * dimension
        let valueCount = entryCount * 3
        let payload = raw.count - headerSize

        var rgba = [Float](repeating: 1.0, count: entryCount * 4)
        /// Copia le triplette RGB in RGBA leggendo il valore i-esimo con `value`
        func fill(_ value: (Int) -> Float) {
            for i in 0..<entryCount {
                for c in 0..<3 { rgba[i * 4 + c] = value(i * 3 + c) }
            }
        }
        let isValid: Bool = raw.withUnsafeBytes { buffer in
            switch payload {
            case valueCount:
                fill { Float(buffer[headerSize + $0]) / 255 }
            case valueCount * 2:
                fill { Float(UInt16(littleEndian: buffer.loadUnaligned(fromByteOffset: headerSize + $0 * 2, as: UInt16.self))) / 65535 }
            case valueCount * 4:
                fill { Float(bitPattern: UInt32(littleEndian: buffer.loadUnaligned(fromByteOffset: headerSize + $0 * 4, as: UInt32.self))) }
            default:
                return false
            }
            return true
        }
        guard isValid else { return nil }
        return (dimension, rgba.withUnsafeBytes { Data($0) })
    }
}
