import Foundation
import CoreML
import PencilKit
import UIKit

enum Files {
    static func resource(_ name: String, _ ext: String) throws -> URL {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: name, withExtension: ext)
            ?? bundle.url(forResource: name, withExtension: ext, subdirectory: "Resources")
        else { throw AppProblem("同梱ファイルが見つかりません。\(name).\(ext)") }
        return url
    }
    static func json<T: Decodable>(_ name: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(contentsOf: resource(name,"json")))
    }
}

struct AppProblem: LocalizedError {
    let reason: String
    init(_ message: String) { reason = message }
    var errorDescription: String? { reason }
}

extension String {
    var syllables: [Character] {
        precomposedStringWithCanonicalMapping.filter {
            guard let code = $0.unicodeScalars.first?.value else { return false }
            return (0xAC00...0xD7A3).contains(code)
        }.map { $0 }
    }
}

// PencilKit draws on a transparent surface. Ignore the colour and use ink coverage.
struct InkBitmap: Sendable {
    let alpha: [UInt8]
    let width: Int
    let box: CGRect

    @MainActor init?(_ drawing: PKDrawing) {
        let r = drawing.bounds.integral
        guard !r.isEmpty, !r.isInfinite, r.width > 9, r.height > 9,
              r.width < 4096, r.height < 4096 else { return nil }
        let scale = min(4.0, 448.0 / max(r.width, r.height))
        guard let cg = drawing.image(from: r, scale: scale).cgImage else { return nil }
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w*h*4)
        let ok = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                bytesPerRow: w*4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        var a = [UInt8](repeating: 0, count: w*h)
        var left = w, top = h, right = -1, bottom = -1
        for i in a.indices {
            a[i] = bytes[4*i+3]
            if a[i] > 100 {
                left = min(left,i%w); right = max(right,i%w)
                top = min(top,i/w); bottom = max(bottom,i/w)
            }
        }
        guard right > left, bottom > top else { return nil }
        width = w; alpha = a
        box = CGRect(x: left, y: top, width: right-left+1, height: bottom-top+1)
    }

    // Area resampling after trimming. The auxiliary model expects opposite polarity.
    func tensor(auxiliary: Bool) throws -> MLMultiArray {
        let side = auxiliary ? 32 : 64
        let pad = auxiliary ? 2 : 0
        let count = side - pad*2
        let array = try MLMultiArray(shape: [1,NSNumber(value: side),NSNumber(value: side)], dataType: .float32)
        let out = array.dataPointer.assumingMemoryBound(to: Float.self)
        for i in 0..<(side*side) { out[i] = 0 }
        let dx = Double(box.width) / Double(count), dy = Double(box.height) / Double(count)
        for row in 0..<count {
            let y0 = Double(box.minY) + Double(row)*dy
            let y1 = min(Double(box.maxY), y0+dy)
            for col in 0..<count {
                let x0 = Double(box.minX) + Double(col)*dx
                let x1 = min(Double(box.maxX), x0+dx)
                var sum = 0.0
                for y in Int(y0)..<Int(ceil(y1)) {
                    let wy = min(Double(y+1),y1) - max(Double(y),y0)
                    for x in Int(x0)..<Int(ceil(x1)) {
                        let wx = min(Double(x+1),x1) - max(Double(x),x0)
                        sum += Double(alpha[y*width+x])*wx*wy
                    }
                }
                let ink = Float(sum / (255*dx*dy))
                out[(row+pad)*side+col+pad] = auxiliary ? ink : 1-2*ink
            }
        }
        return array
    }
}

struct Reading: Sendable {
    let guessed: String
    let errors: [String]
    var ok: Bool { errors.isEmpty }
}

actor Recognizer {
    private struct Labels: Decodable { let supported: String }
    private var main: MLModel?
    private var aux: MLModel?
    private var known = [Set<Int>](repeating: [], count: 3)

    private func load(_ id: String) throws -> MLModel {
        // Raw .mlmodel bytes are packaged as data for both Xcode and Swift Playgrounds.
        let input = try Files.resource(id, "bin")
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mlmodel")
        try FileManager.default.copyItem(at: input, to: temp)
        defer { try? FileManager.default.removeItem(at: temp) }
        let compiled = try MLModel.compileModel(at: temp)
        let config = MLModelConfiguration()
        config.computeUnits = .all
        return try MLModel(contentsOf: compiled, configuration: config)
    }

    func prepare() throws {
        if main != nil { return }
        let labels: Labels = try Files.json("Labels")
        for ch in labels.supported {
            for (i,v) in Self.parts(ch).enumerated() { known[i].insert(v) }
        }
        main = try load("HangulMobile")
    }

    static func parts(_ ch: Character) -> [Int] {
        let n = Int(ch.unicodeScalars.first!.value) - 0xAC00
        return [n/588, (n/28)%21, n%28]
    }

    private func run(_ model: MLModel, _ input: MLMultiArray) throws -> MLFeatureProvider {
        let features = try MLDictionaryFeatureProvider(dictionary: ["ink": MLFeatureValue(multiArray: input)])
        return try model.prediction(from: features)
    }

    func check(_ image: InkBitmap, expected: Character) throws -> Reading {
        try prepare()
        guard let model = main else { throw AppProblem("モデルを開けませんでした。") }
        let target = Self.parts(expected)
        let result = try run(model, image.tensor(auxiliary: false))
        var other: MLMultiArray?
        if target.indices.contains(where: { !known[$0].contains(target[$0]) }) {
            if aux == nil { aux = try load("HangulAux") }
            guard let aux else { throw AppProblem("補助モデルを開けませんでした。") }
            other = try run(aux,image.tensor(auxiliary: true)).featureValue(for: "scores")?.multiArrayValue
        }
        var predicted = [Int](), errors = [String]()
        for (i,name) in ["initial","vowel","finalSound"].enumerated() {
            let useAux = !known[i].contains(target[i])
            let offset = useAux ? [0,19,40][i] : 0
            let size = [19,21,28][i]
            guard let scores = useAux ? other : result.featureValue(for: name)?.multiArrayValue,
                  scores.count >= offset+size else { throw AppProblem("文字認識の出力を確認してください。") }
            var best = 0
            for j in 1..<size where scores[offset+j].floatValue > scores[offset+best].floatValue { best = j }
            predicted.append(best)
            if best != target[i] { errors.append(["最初の子音","母音","パッチム"][i]) }
        }
        let code = 0xAC00 + predicted[0]*588 + predicted[1]*28 + predicted[2]
        return Reading(guessed: String(UnicodeScalar(code)!), errors: errors)
    }
}
