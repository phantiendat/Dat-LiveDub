#if canImport(DubCore)
import DubCore
#endif
import Foundation

/// Không có mốc phụ đề để đọc trước. Dịch và tạo giọng câu tiếp trong khi phát câu hiện tại.
@MainActor
final class LiveSpeech: ObservableObject {
    @Published private(set) var english = ""
    @Published private(set) var vietnamese = ""
    @Published private(set) var skipped = 0
    private let input = BrowserSpeech()
    private unowned let owner: DubController
    private var opening: Task<Void, Never>?
    private var ready = false
    private(set) var browser: BrowserSpeech.Browser?
    private var listening = false
    private var epoch = 0
    private var work: Task<Void, Never>?
    private var previous: [(String, String)] = []
    private struct Phrase {
        let text: String
        let time = DubClock.now()
        var expired: Bool { DubClock.now() - time > 8 }
    }
    private var pending: [Phrase] = []
    private var prepared: [(Phrase, String, VoiceClip)] = []

    init(owner: DubController) { self.owner = owner }

    func start(_ browser: BrowserSpeech.Browser) {
        self.browser = browser
        input.onError = { [weak self] message in self?.failed(message) }
        input.onText = { [weak self] epoch, text, final in
            guard let self, self.epoch == epoch else { return }
            self.english = text
            guard final, !BatchTranslator.isSoundTag(text) else { return }
            if self.pending.count == 2 {
                self.pending.removeFirst()
                self.skipped += 1
            }
            self.pending.append(Phrase(text: text))
            self.pump()
        }
        owner.status = "Đang mở Nemotron và kết nối \(browser.rawValue)…"
        opening = Task { [weak self, input] in
            do {
                try await input.start(browser)
                guard let self, !Task.isCancelled else { return }
                self.ready = true
                SharedVieneu.warmUp()
                self.sync(reset: true)
            } catch {
                if !Task.isCancelled { self?.failed(error.localizedDescription) }
            }
        }
    }

    private func failed(_ message: String) {
        owner.stopSpeech()
        owner.status = message
    }

    func stop() {
        ready = false
        opening?.cancel()
        input.onError = { _ in }
        input.onText = { _, _, _ in }
        input.stop()
        clear()
    }

    func sync(reset: Bool = false, ended: Bool = false) {
        guard ready else { return }
        let active = owner.source == .manual || owner.clock.playing
        guard reset || active != listening else { return }
        if ended && !reset && listening && !active {
            listening = false
            input.finish()
            owner.status = "Video đã hết. Phát lại để tiếp tục nghe."
            return
        }
        clear()
        listening = active
        input.listen(epoch: active ? epoch : nil)
        owner.status = active ? "Nemotron đang nghe tiếng Anh." : "Đang chờ video phát tiếp."
    }

    private func clear() {
        epoch += 1
        listening = false
        work?.cancel()
        work = nil
        pending.removeAll()
        prepared.removeAll()
        previous.removeAll()
        english = ""
        vietnamese = ""
        owner.scheduler.player.stop()
        owner.speechVolume(false)
    }

    private func pump() {
        guard work == nil else { return }
        while pending.first?.expired == true { pending.removeFirst(); skipped += 1 }
        guard !pending.isEmpty else { return }
        let phrase = pending.removeFirst()
        let settings = owner.settings
        let request = TranslationRequest(text: phrase.text, source: .english, context: previous,
                                         names: settings.nameList, safe: settings.liveFilter)
        let voice = owner.vieneuVoice
        let current = epoch
        work = Task { [weak self] in
            do {
                let translator = try OMLXLocal.translator(url: settings.omlxURL, model: settings.omlxModel)
                let vi = try await translator.translate(request) { _ in }
                guard let self, self.epoch == current else { return }
                guard !phrase.expired, !SubtitleQuality.isSkip(vi),
                      !SubtitleQuality.looksHallucinated(source: phrase.text, result: vi),
                      let text = self.owner.liveText(vi) else {
                    self.skipped += 1
                    self.next()
                    return
                }
                self.previous = [(phrase.text, vi)]
                voice.synthesize(text) { [weak self] clip in
                    guard let self, current == self.epoch else { return }
                    guard let clip, !clip.samples.isEmpty else {
                        self.failed("VieNeu chưa tạo được giọng. Kiểm tra dịch vụ VieNeu rồi bấm nghe lại.")
                        return
                    }
                    if self.prepared.count == 2 { self.prepared.removeFirst(); self.skipped += 1 }
                    self.prepared.append((phrase, text, clip))
                    self.playNext()
                    self.next()
                }
            } catch {
                guard let self, current == self.epoch else { return }
                self.failed("Lỗi dịch oMLX. " + error.localizedDescription)
            }
        }
    }

    private func next() {
        work = nil
        pump()
    }

    private func playNext() {
        let player = owner.scheduler.player
        guard !player.isPlaying else { return }
        while prepared.first?.0.expired == true { prepared.removeFirst(); skipped += 1 }
        guard !prepared.isEmpty else { owner.speechVolume(false); return }
        let (_, text, clip) = prepared.removeFirst()
        let current = epoch
        vietnamese = text
        owner.speechVolume(true)
        let speed = owner.settings.speed * (prepared.isEmpty ? 1 : 1.1)
        player.play(clip, rate: speed, volume: Float(owner.settings.volume)) { [weak self] in
            guard let self, current == self.epoch else { return }
            self.playNext()
        }
    }
}
