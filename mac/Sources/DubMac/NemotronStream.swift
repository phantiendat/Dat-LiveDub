import CoreML
import Foundation

/// Nemotron English 560 ms. Gọi tuần tự ngoài main thread với PCM mono 16 kHz.
/// Chỉ đoạn đã chốt (true) mới đưa sang dịch. Bản tạm (false) thay thế bản tạm trước.
final class NemotronStream {
    private let models: NemoModels
    private var decoder: NemoDecoder
    private var input: [Float] = []
    private var pending: [Float] = []
    private var voicedFrames = 0
    private var quietFrames = 0
    private var peak: Float = 0
    private var clauseBlocks = 0
    private var partial = ""

    init() throws {
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("AI/ASR-Trial/models/nemo", isDirectory: true)
        let models = try NemoModels(root)
        self.models = models
        decoder = try NemoDecoder(models)
    }

    /// Đổi video hoặc tua thì bỏ cả âm đang chờ và trạng thái của câu cũ.
    func reset() throws {
        input.removeAll(keepingCapacity: true)
        try resetUtterance()
    }

    private func resetUtterance() throws {
        decoder = try NemoDecoder(models)
        pending.removeAll(keepingCapacity: true)
        voicedFrames = 0
        quietFrames = 0
        peak = 0
        clauseBlocks = 0
        partial = ""
    }

    func feed(_ samples: [Float], emit: (String, Bool) -> Void) throws {
        input.append(contentsOf: samples)
        var offset = 0
        let frameSize = 320 // 20 ms
        while offset + frameSize <= input.count {
            let frame = input[offset..<(offset + frameSize)]
            offset += frameSize
            let rms = (frame.reduce(Float.zero) { $0 + $1 * $1 } / Float(frameSize)).squareRoot()
            pending.append(contentsOf: frame)
            peak = max(rms, peak * 0.98)
            if rms >= max(0.001, peak * 0.045) {
                voicedFrames += 1
                quietFrames = 0
            } else {
                quietFrames += 1
            }

            // Giữ 160 ms trước tiếng nói. Không chạy model cho khoảng lặng hoặc tiếng tạch.
            if voicedFrames < 3 {
                if quietFrames >= 4 { voicedFrames = 0 }
                if pending.count > 8 * frameSize { pending.removeFirst(frameSize) }
                continue
            }

            let endpoint = quietFrames >= (voicedFrames >= 75 ? 18 : 25)
            if pending.count == NemoDecoder.blockSize || endpoint {
                // step đệm 0 cho block cuối. Chốt hết từ còn lại trước khi xóa cache.
                try autoreleasepool { try decoder.step(pending) }
                pending.removeAll(keepingCapacity: true)
                clauseBlocks += 1
                publish(endpoint: endpoint, emit: emit)
                if endpoint { try resetUtterance() }
            }
        }
        input.removeFirst(offset)
    }

    private func publish(endpoint: Bool, emit: (String, Bool) -> Void) {
        let words = decoder.text.split(separator: " ")
        // RNN-T chỉ nối token. Giữ từ cuối tới khi SentencePiece báo sang từ tiếp theo.
        let stable = endpoint || decoder.text.last == " " ? words.count : max(0, words.count - 1)
        var cut = 0
        for index in 0..<stable {
            let word = words[index]
            if let last = word.last, ".!?".contains(last) {
                cut = index + 1
                break
            }
            if index >= 4, let last = word.last, ",;:".contains(last) {
                cut = index + 1
                break
            }
        }
        if endpoint {
            cut = words.count
        } else if cut == 0 && (stable >= 10 || clauseBlocks >= 6) {
            cut = stable
        }

        if cut > 0 {
            let clause = words.prefix(cut).joined(separator: " ")
            decoder.text = String(decoder.text[words[cut - 1].endIndex...])
            partial = ""
            clauseBlocks = 0
            if clause.contains(where: { $0.isLetter || $0.isNumber }) { emit(clause, true) }
        }
        let preview = decoder.text.trimmingCharacters(in: .whitespaces)
        if !preview.isEmpty && preview != partial {
            partial = preview
            emit(preview, false)
        }
    }
}

// Giao thức tensor theo FluidAudio v0.18.8 StreamingNemotronAsrManager,
// dùng preprocessor Core ML gốc như bản thử nghiệm Nemotron EN 560 ms.
private struct NemoModels {
    let pre, enc, joint: MLModel
    let vocab: [String: String]

    init(_ root: URL) throws {
        func load(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
            let config = MLModelConfiguration()
            config.computeUnits = units
            return try MLModel(contentsOf: root.appendingPathComponent(name + ".mlmodelc"), configuration: config)
        }
        pre = try load("preprocessor", .cpuOnly)
        enc = try load("encoder/encoder_int8_v2", .cpuAndNeuralEngine)
        joint = try load("decoder_joint", .cpuOnly)
        let data = try Data(contentsOf: root.appendingPathComponent("tokenizer.json"))
        vocab = try JSONDecoder().decode([String: String].self, from: data)
    }
}

private typealias NemoTensor = MLMultiArray

private func nemoTensor(_ shape: [NSNumber]) throws -> NemoTensor {
    let a = try NemoTensor(shape: shape, dataType: .float32)
    memset(a.dataPointer, 0, a.count * MemoryLayout<Float>.size)
    return a
}

private func nemoScalar(_ n: Int, _ dims: [NSNumber] = [1]) throws -> NemoTensor {
    let a = try NemoTensor(shape: dims, dataType: .int32)
    a[0] = NSNumber(value: n)
    return a
}

private func nemoInfer(_ m: MLModel, _ values: [String: NemoTensor]) throws -> MLFeatureProvider {
    try m.prediction(from: MLDictionaryFeatureProvider(dictionary: values))
}

private func nemoOut(_ p: MLFeatureProvider, _ name: String) throws -> NemoTensor {
    guard let a = p.featureValue(for: name)?.multiArrayValue else { throw NemoError.output(name) }
    return a
}

private enum NemoError: LocalizedError {
    case output(String)
    var errorDescription: String? {
        switch self {
        case .output(let name): return "Đầu ra Nemotron không tương thích: \(name)"
        }
    }
}

private final class NemoDecoder {
    static let blockSize = 8960
    let model: NemoModels
    var ch, ct, len, h, c: NemoTensor
    var token = 1024
    var melHistory = [Float](repeating: 0, count: 128 * 9)
    var text = ""

    init(_ model: NemoModels) throws {
        self.model = model
        ch = try nemoTensor([1, 24, 70, 1024])
        ct = try nemoTensor([1, 24, 1024, 8])
        len = try nemoScalar(1)
        h = try nemoTensor([2, 1, 640])
        c = try nemoTensor([2, 1, 640])
    }

    func step(_ samples: [Float]) throws {
        guard samples.count <= Self.blockSize else { throw NemoError.output("audio") }
        let audio = try nemoTensor([1, NSNumber(value: Self.blockSize)])
        samples.withUnsafeBufferPointer { buffer in
            if let src = buffer.baseAddress {
                audio.dataPointer.copyMemory(from: src, byteCount: buffer.count * MemoryLayout<Float>.size)
            }
        }
        let raw = try nemoOut(nemoInfer(model.pre, [
            "audio": audio, "audio_length": nemoScalar(Self.blockSize)
        ]), "mel")
        guard raw.shape.count == 3, raw.shape[1].intValue == 128, raw.shape[2].intValue >= 56,
              raw.dataType == .float32 else { throw NemoError.output("mel") }
        // Nối 9 khung mel từ block trước với 56 khung mới.
        let mel = try nemoTensor([1, 128, 65])
        let frames = raw.shape[2].intValue
        let stride1 = raw.strides[1].intValue, stride2 = raw.strides[2].intValue
        let dst = mel.dataPointer.assumingMemoryBound(to: Float.self)
        let src = raw.dataPointer.assumingMemoryBound(to: Float.self)
        withExtendedLifetime(raw) {
            for f in 0..<128 {
                for i in 0..<9 {
                    dst[f * 65 + i] = melHistory[f * 9 + i]
                    melHistory[f * 9 + i] = src[f * stride1 + (frames - 9 + i) * stride2]
                }
                for i in 0..<56 { dst[f * 65 + 9 + i] = src[f * stride1 + i * stride2] }
            }
        }
        let result = try nemoInfer(model.enc, [
            "mel": mel, "mel_length": nemoScalar(65), "cache_channel": ch, "cache_time": ct, "cache_len": len
        ])
        ch = try nemoOut(result, "cache_channel_out")
        ct = try nemoOut(result, "cache_time_out")
        len = try nemoOut(result, "cache_len_out")
        let e = try nemoOut(result, "encoded")
        guard e.dataType == .float32, e.shape.count == 3, e.shape[1].intValue == 1024
            else { throw NemoError.output("encoded") }
        let frame = try nemoTensor([1, 1024, 1])
        let row = frame.dataPointer.assumingMemoryBound(to: Float.self)
        let matrix = e.dataPointer.assumingMemoryBound(to: Float.self)
        let s1 = e.strides[1].intValue, s2 = e.strides[2].intValue
        defer { withExtendedLifetime(e) {} }
        for t in 0..<e.shape[2].intValue {
            for i in 0..<1024 { row[i] = matrix[i * s1 + t * s2] }
            for _ in 0..<10 {
                let p = try nemoInfer(model.joint, [
                    "encoder": frame, "token": nemoScalar(token, [1, 1]), "token_length": nemoScalar(1),
                    "h_in": h, "c_in": c
                ])
                let logits = try nemoOut(p, "logits")
                guard logits.count == 1025, logits.dataType == .float32 else { throw NemoError.output("logits") }
                let l = logits.dataPointer.assumingMemoryBound(to: Float.self)
                var best = 0
                withExtendedLifetime(logits) {
                    for i in 1..<1025 where l[i] > l[best] { best = i }
                }
                if best == 1024 { break }
                token = best
                h = try nemoOut(p, "h_out")
                c = try nemoOut(p, "c_out")
                if best != 0, let piece = model.vocab[String(best)] {
                    text += piece.replacingOccurrences(of: "▁", with: " ")
                }
            }
        }
    }
}
