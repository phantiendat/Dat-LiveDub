#if canImport(DubCore)
import DubCore
#endif
import AVFoundation
import ScreenCaptureKit

/// Một phiên nghe cho đúng ứng dụng đã chọn. Không lấy micro hoặc âm thanh toàn máy.
/// Trạng thái kết nối thuộc MainActor. PCM và model chỉ được truy cập từ queue.
final class BrowserSpeech: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    enum Browser: String, CaseIterable {
        case brave = "Brave", chrome = "Chrome", edge = "Edge", safari = "Safari", firefox = "Firefox"
        var bundleID: String {
            switch self {
            case .brave: return "com.brave.Browser"
            case .chrome: return "com.google.Chrome"
            case .edge: return "com.microsoft.edgemac"
            case .safari: return "com.apple.Safari"
            case .firefox: return "org.mozilla.firefox"
            }
        }
    }

    @MainActor private var stream: SCStream?
    @MainActor var onText: (Int, String, Bool) -> Void = { _, _, _ in }
    @MainActor var onError: (String) -> Void = { _ in }

    // Model, converter và mốc phiên chỉ thay đổi trên cùng hàng đợi nhận PCM.
    private let queue = DispatchQueue(label: "dat.livedub.nemotron", qos: .userInitiated)
    private let target = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
    private var converter: AVAudioConverter?
    private var model: NemotronStream?
    private var epoch: Int?

    @MainActor func start(_ browser: Browser) async throws {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        } catch {
            throw TranslatorError.server("Cho phép Dat-LiveDub ghi màn hình và âm thanh hệ thống trong Quyền riêng tư & Bảo mật, rồi mở lại app. " + error.localizedDescription)
        }
        try Task.checkCancellation()
        let apps = content.applications.filter { $0.bundleIdentifier == browser.bundleID }
        guard !apps.isEmpty, let display = content.displays.first else {
            throw TranslatorError.server("Hãy mở video trong \(browser.rawValue) rồi bấm nghe lại.")
        }
        let filter = SCContentFilter(display: display, including: apps, exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48000
        config.channelCount = 1
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        let capture = SCStream(filter: filter, configuration: config, delegate: self)
        try capture.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    self.model = try NemotronStream()
                    done.resume()
                } catch {
                    done.resume(throwing: TranslatorError.server("Không nạp được Nemotron ở ~/AI/ASR-Trial/models/nemo. " + error.localizedDescription))
                }
            }
        }
        try Task.checkCancellation()
        try await capture.startCapture()
        if Task.isCancelled {
            try? await capture.stopCapture()
            throw CancellationError()
        }
        stream = capture
    }

    @MainActor func stop() {
        if let capture = stream {
            stream = nil
            Task { try? await capture.stopCapture() }
        }
        queue.async {
            self.epoch = nil
            self.model = nil
            self.converter = nil
        }
    }

    @MainActor func listen(epoch: Int?) {
        queue.async {
            self.epoch = epoch
            self.converter = nil
            do { try self.model?.reset() } catch { self.fail(error) }
        }
    }

    /// Khi video hết, cho model đủ khoảng lặng để chốt từ cuối, rồi ngắt đầu vào.
    @MainActor func finish() {
        queue.async {
            guard let epoch = self.epoch, let model = self.model else { return }
            self.epoch = nil
            do {
                try model.feed(Array(repeating: 0, count: 8960)) { text, final in
                    DispatchQueue.main.async { self.onText(epoch, text, final) }
                }
            } catch { self.fail(error) }
        }
    }

    private func fail(_ error: Error) {
        epoch = nil
        Task { @MainActor in self.onError(error.localizedDescription) }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in self.onError(error.localizedDescription) }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let epoch, let model, sb.isValid, sb.numSamples > 0 else { return }
        do {
            let samples = try convert(sb)
            try model.feed(samples) { text, final in
                DispatchQueue.main.async { self.onText(epoch, text, final) }
            }
        } catch { fail(error) }
    }

    private func convert(_ sb: CMSampleBuffer) throws -> [Float] {
        let unsupported = TranslatorError.server("Không chuyển được âm thanh trình duyệt sang PCM 16 kHz.")
        let count = AVAudioFrameCount(sb.numSamples)
        guard let desc = sb.formatDescription,
              var asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee,
              let format = AVAudioFormat(streamDescription: &asbd),
              let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { throw unsupported }
        input.frameLength = count
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sb, at: 0, frameCount: Int32(count),
                    into: input.mutableAudioBufferList) == noErr else { throw unsupported }
        if converter?.inputFormat != format { converter = AVAudioConverter(from: format, to: target) }
        let capacity = AVAudioFrameCount(ceil(Double(count) * target.sampleRate / format.sampleRate)) + 256
        guard let converter, let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity)
            else { throw unsupported }
        var consumed = false
        var error: NSError?
        let result = converter.convert(to: output, error: &error) { _, flag in
            if consumed { flag.pointee = .noDataNow; return nil }
            consumed = true
            flag.pointee = .haveData
            return input
        }
        if let error { throw error }
        guard result != .error, let channel = output.floatChannelData?[0] else { throw unsupported }
        return Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength)))
    }
}
