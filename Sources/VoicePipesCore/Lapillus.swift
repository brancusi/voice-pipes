import Accelerate
import CoreML
import Foundation

/// Greedy RNN-T for KUBERSTAR's pinned Lapillus v2 conversion. Audio is mono at 16 kHz.
package actor Lapillus {
    package static let shared = Lapillus()
    private let custom: String?
    package init(custom: String? = nil) { self.custom = custom }
    private var encoder: MLModel?
    private var weights = [Float]()
    private var vocab = [String]()
    private let width = 640
    private let blank = 1024
    private let window = 30 * 16000

    package func prepare() throws {
        guard encoder == nil else { return }
        guard #available(macOS 15, *) else { throw LocalModelFailure("Lapillus requires macOS 15 or later.") }
        let folder: URL
        if let custom {
            folder = try CustomModel.checked(custom, adapter: .lapillus).folder
        } else {
            try CatalogModel.lapillus.install()
            folder = CatalogModel.lapillus.folder
        }
        let config = MLModelConfiguration()
        config.computeUnits = .cpuAndGPU
        config.functionName = "window30"
        weights = try Data(contentsOf: folder.appendingPathComponent("decoder.bin")).withUnsafeBytes {
            Array($0.bindMemory(to: Float.self))
        }
        vocab = try String(contentsOf: folder.appendingPathComponent("vocab.txt"), encoding: .utf8)
            .split(separator: "\n").map { String($0.prefix { $0 != " " }) }
        guard vocab.count == blank + 1, weights.count == 20006400 / 4 + blank + 1 else {
            throw LocalModelFailure("Invalid Lapillus decoder.")
        }
        encoder = try MLModel(contentsOf: folder.appendingPathComponent("Encoder.mlmodelc"), configuration: config)
    }

    package func transcribe(_ samples: [Float]) throws -> String {
        try prepare()
        var parts = [String]()
        var start = 0
        while start < samples.count {
            try Task.checkCancellation()
            var end = min(start + window, samples.count)
            if end < samples.count {
                // Prefer a quiet 100 ms interval near the boundary over cutting a word in half.
                var minimum = Float.infinity
                for i in stride(from: end - 1600, through: end - 80000, by: -1600) {
                    let power = samples[i..<(i + 1600)].reduce(Float.zero) { $0 + $1 * $1 }
                    if power < minimum { minimum = power; end = i + 800 }
                }
            }
            let text = try autoreleasepool { try decode(samples[start..<end]) }
            if !text.isEmpty { parts.append(text) }
            start = end
        }
        return parts.joined(separator: " ")
    }

    private func decode(_ samples: ArraySlice<Float>) throws -> String {
        let audio = try MLMultiArray(shape: [1, NSNumber(value: window)], dataType: .float32)
        memset(audio.dataPointer, 0, window * MemoryLayout<Float>.stride)
        samples.withUnsafeBytes { audio.dataPointer.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        let length = try MLMultiArray(shape: [1], dataType: .int32)
        length[0] = NSNumber(value: samples.count)
        let input = try MLDictionaryFeatureProvider(dictionary: ["audio": audio, "length": length])
        guard let output = try encoder?.prediction(from: input),
              let matrix = output.featureValue(for: "projected")?.multiArrayValue,
              let frameCount = output.featureValue(for: "frames")?.multiArrayValue, frameCount.count == 1,
              matrix.shape.count == 3, matrix.shape[0] == 1, matrix.shape[2].intValue == width,
              (0...min(400, matrix.shape[1].intValue)).contains(frameCount[0].intValue) else {
            throw LocalModelFailure("Invalid Lapillus encoder output.")
        }

        let frames = frameCount[0].intValue
        // Byte offsets and i/f/g/o gate order are fixed by the verified decoder.json.
        func values(_ offset: Int, _ count: Int) -> [Float] { Array(weights[offset / 4..<(offset / 4 + count)]) }
        func addProduct(_ offset: Int, _ x: [Float], _ y: inout [Float]) {
            weights.withUnsafeBufferPointer { w in
                var product = [Float](repeating: 0, count: y.count)
                vDSP_mmul(w.baseAddress! + offset / 4, 1, x, 1, &product, 1,
                          vDSP_Length(y.count), 1, vDSP_Length(width))
                vDSP_vadd(product, 1, y, 1, &y, 1, vDSP_Length(y.count))
            }
        }
        func sigmoid(_ x: Float) -> Float { 1 / (1 + exp(-x)) }
        var hidden = [Float](repeating: 0, count: width)
        var cell = hidden, projection = hidden
        func predict(_ token: Int) {
            var gates = values(15731200, 4 * width)
            addProduct(2624000, values(token * width * 4, width), &gates)
            addProduct(9177600, hidden, &gates)
            for i in 0..<width {
                cell[i] = sigmoid(gates[i + width]) * cell[i] + sigmoid(gates[i]) * tanh(gates[i + 2 * width])
                hidden[i] = sigmoid(gates[i + 3 * width]) * tanh(cell[i])
            }
            projection = values(17379840, width)
            addProduct(15741440, hidden, &projection)
        }

        predict(blank)
        var text = ""
        for t in 0..<frames {
            try Task.checkCancellation()
            let row = (0..<width).map { matrix[[0, NSNumber(value: t), NSNumber(value: $0)]].floatValue }
            for _ in 0..<10 {
                var logits = values(20006400, blank + 1)
                addProduct(17382400, zip(row, projection).map { max(0, $0 + $1) }, &logits)
                guard let next = logits.indices.max(by: { logits[$0] < logits[$1] }), next != blank else { break }
                text += vocab[next]
                predict(next)
            }
        }
        return text.replacingOccurrences(of: "▁", with: " ").trimmingCharacters(in: .whitespaces)
    }
}
