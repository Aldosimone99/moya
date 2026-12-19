import Foundation

/// Carica le LUT in formato binario `.dat` generate da `Scripts/cube2dat.py`.
///
/// Formato: `UInt32` little-endian con la dimensione N, poi N³ triplette RGB in `Float32`
/// little-endian. Restituisce dati RGBA (alpha = 1) pronti per `CIColorCube`.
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
        guard raw.count == headerSize + entryCount * 3 * MemoryLayout<Float>.size else { return nil }

        var rgba = [Float](repeating: 1.0, count: entryCount * 4)
        raw.withUnsafeBytes { buffer in
            for i in 0..<entryCount {
                for c in 0..<3 {
                    let offset = headerSize + (i * 3 + c) * MemoryLayout<Float>.size
                    let bits = UInt32(littleEndian: buffer.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
                    rgba[i * 4 + c] = Float(bitPattern: bits)
                }
            }
        }
        return (dimension, rgba.withUnsafeBytes { Data($0) })
    }
}
