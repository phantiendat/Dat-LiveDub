// Kiểm tra phần logic thuần (DubCore). Chạy: tests/run_core_tests.sh
import Foundation

var failures = 0
func check(_ cond: Bool, _ name: String) {
    print((cond ? "  ✓ " : "  ✗ ") + name)
    if !cond { failures += 1 }
}

@main
enum CoreTests {
    static func main() {
        print("CaptionParser")
        let srt = """
        1
        00:00:01,000 --> 00:00:03,500
        <i>Hello</i> there,
        friend.

        2
        00:00:04,000 --> 00:00:06,000
        Second &amp; last
        """
        let a = CaptionParser.parse(srt)
        check(a.count == 2, "SRT: 2 câu")
        check(a.first?.source == "Hello there, friend.", "SRT: bỏ thẻ, nối dòng")
        check(a.first?.start == 1 && a.first?.end == 3.5, "SRT: mốc thời gian")
        check(a.last?.source == "Second & last", "SRT: HTML entity")

        let vtt = "WEBVTT\n\n00:01.000 --> 00:02.500 align:start\nHi <c>you</c>\n\n01:00:00.000 --> 01:00:01.000\nLate"
        let b = CaptionParser.parse(vtt)
        check(b.count == 2 && b[0].end == 2.5 && b[1].start == 3600, "WebVTT: mốc thời gian có thông số kèm theo")

        let json3 = #"{"events":[{"tStartMs":1000,"dDurationMs":2000,"segs":[{"utf8":"hello"},{"utf8":" world","tOffsetMs":500}]},{"tStartMs":2500,"dDurationMs":1000,"segs":[{"utf8":"\n"}]},{"tStartMs":4000,"dDurationMs":1000,"segs":[{"utf8":"bye"}]}]}"#
        let c = CaptionParser.parse(json3)
        check(c.count == 2 && c[0].source == "hello world" && c[0].start == 1, "json3: sự kiện → câu, bỏ dòng trống")
        let f = CaptionParser.json3Fragments(json3)
        check(f.count == 3 && f[1].start == 1.5 && f[0].end == 1.5, "json3: mẩu chữ có mốc riêng")

        check(CaptionParser.clean(">> Hello there. &gt;&gt; Hi!") == "Hello there. Hi!", "bỏ dấu đổi người nói >>")
        check(CaptionParser.clean("» Next") == "Next" && CaptionParser.clean("a > b") == "a > b", "bỏ », giữ dấu > đơn")

        print("BatchTranslator.parseNumbered")
        check(BatchTranslator.parseNumbered("1| Xin chào\n2| Tạm biệt", count: 2) == ["Xin chào", "Tạm biệt"], "đúng 2 dòng")
        check(BatchTranslator.parseNumbered("1| a\n3| c", count: 2) == nil, "thiếu số → nil")
        check(BatchTranslator.parseNumbered("1| a\n2| b\n3| c", count: 2) == nil, "thừa dòng → nil")
        check(BatchTranslator.parseNumbered("Đây là bản dịch:\n1. [2.0s] a\n2) b", count: 2) == ["a", "b"], "chịu được 1. / 2) / chép [2.0s]")
        check(BatchTranslator.parseNumbered("1| [2.5s, max 9 words] Xin chào\n2| Tạm biệt", count: 2) == ["Xin chào", "Tạm biệt"], "bỏ [2.5s, max 9 words] bị chép lại")
        check(BatchTranslator.wordBudget(2.5) == 10 && BatchTranslator.wordBudget(0.2) == 2, "số từ tối đa theo thời gian")
        check(BatchTranslator.parseNumbered("1| N| Ai cần?\n2| 2| Không ai.", count: 2) == ["Ai cần?", "Không ai."], "bỏ tiền tố N| / số lặp")
        let its = [BatchTranslator.Item(text: "Who needs it?", seconds: 2), BatchTranslator.Item(text: "Nobody.", seconds: 2)]
        check(BatchTranslator.looksShifted(["Nghiên cứu và kiểm chứng", "Không ai cả"], items: its,
                                           context: [("Research and fact-checking", "Nghiên cứu và kiểm chứng")]), "chép lại câu ngữ cảnh → lệch")
        check(!BatchTranslator.looksShifted(["Ai cần điều đó?", "Không ai cả"], items: its, context: []), "dịch đúng → không lệch")
        check(BatchTranslator.isSoundTag("[Music]") && BatchTranslator.isSoundTag("♪ ♪") && !BatchTranslator.isSoundTag("[Laughs] okay"), "nhận tiếng động")

        print("DubPlanner")
        check(DubPlanner.speed(voiceSeconds: 2, slot: 3, base: 1) == 1, "giọng ngắn hơn khe → giữ tốc độ")
        check(abs(DubPlanner.speed(voiceSeconds: 3.9, slot: 2.7, base: 1) - 1.3) < 0.001, "dài hơn khe → nhanh lên")
        check(DubPlanner.speed(voiceSeconds: 10, slot: 2, base: 1) == 1.3, "trần ×1,3")
        check(abs(DubPlanner.speed(voiceSeconds: 1.6, slot: 1.284, base: 1) - 1.6 / 1.284) < 0.001,
              "không cộng thêm thời gian lấn sang câu kế")
        check(DubPlanner.speed(voiceSeconds: 0.75, slot: 0.428, base: 1) == 1.3,
              "câu ngắn dồn dập dùng hết tốc độ cho phép")
        check(DubPlanner.speed(voiceSeconds: 2, slot: 1, base: 1.4) == 1.4,
              "giữ tốc độ cao do người dùng chọn")
        check(abs(DubPlanner.availableTime(now: 9.85, nextStart: 12, rate: 1, outputLatency: 0.15) - 1.85) < 0.001,
              "tính cả trễ đầu ra và thời gian khởi động câu kế")
        check(abs(DubPlanner.availableTime(now: 10.3, nextStart: 13, rate: 1.5, outputLatency: 0.15) - 1.5) < 0.001,
              "tính từ thời điểm phát thực tế khi video chạy nhanh và câu trước lấn giờ")
        check(DubPlanner.finishAllowance(nextVoice: 1.3, nextSlot: 1, base: 1, overrun: 0.2) == 0.15,
              "thoại dồn dập: giới hạn chờ theo mốc gốc")
        check(DubPlanner.finishAllowance(nextVoice: 1.29, nextSlot: 2.13, base: 1, overrun: 0.41) == 0.45,
              "giữ đuôi từ ngắn nếu câu sau còn đủ thời gian để bù")
        check(abs(DubPlanner.finishAllowance(nextVoice: 1.3, nextSlot: 1.25, base: 1, overrun: 0.21) - 0.25) < 0.001,
              "không mượn nhiều hơn phần trống của câu sau")
        check(DubPlanner.finishAllowance(nextVoice: 1, nextSlot: 3, base: 1, overrun: 0.6) == 0.15,
              "câu quá dài: không kéo dài thời gian chờ nếu không đọc hết được")
        let cues = [Cue(id: 0, start: 0, end: 2, source: "a"), Cue(id: 1, start: 3, end: 4, source: "[x]", state: .skipped),
                    Cue(id: 2, start: 6, end: 8, source: "b")]
        check(DubPlanner.hardStop(cues: cues, index: 0) == 6, "được tràn qua câu bị bỏ, cắt ở câu kế")

        print("DubPrefetch")
        func prefetchCues(count: Int, seconds: Double) -> [Cue] {
            (0..<count).map { i in
                Cue(id: i, start: Double(i) * seconds, end: Double(i + 1) * seconds, source: "Cue \(i)")
            }
        }
        let shortCues = prefetchCues(count: 100, seconds: 1.5)
        let regularWindow = DubPrefetch.indices(cues: shortCues, from: 0, now: 0, playbackRate: 1)
        check(regularWindow == Array(0..<12), "câu ngắn: dự trữ 18 s thay vì chỉ 5 câu")
        check(DubPrefetch.indices(cues: shortCues, from: 0, now: 0, playbackRate: 0.5).count == 6,
              "video chậm: ít câu hơn vẫn đủ 18 s thời gian thật")
        check(DubPrefetch.indices(cues: shortCues, from: 0, now: 0, playbackRate: 2).count == 14,
              "video nhanh: tăng dự trữ nhưng không quá 14 câu")
        check(DubPrefetch.indices(cues: prefetchCues(count: 100, seconds: 8), from: 0, now: 0, playbackRate: 1).count == 5,
              "câu dài: giữ tối thiểu 5 câu")
        let sparseCues = prefetchCues(count: 100, seconds: 40)
        check(DubPrefetch.indices(cues: sparseCues, from: 0, now: 0, playbackRate: 1) == [0, 1, 2],
              "không vượt khoảng dịch trước 90 s để đạt đủ 5 câu")
        var skippedCues = shortCues
        skippedCues[0].state = .skipped
        let eligibleWindow = DubPrefetch.indices(cues: skippedCues, from: 0, now: 0, playbackRate: 1) { $0 != 1 }
        check(eligibleWindow.first == 2 && eligibleWindow.last == 11 && eligibleWindow.count == 10,
              "câu bị bỏ / không cần giọng không chiếm chỗ trong dự trữ")
        check(DubPrefetch.indices(cues: shortCues, from: 50, now: 75, playbackRate: 1) == Array(50..<62),
              "tua: dự trữ quanh vị trí mới")
        check(DubPrefetch.indices(cues: shortCues, from: 98, now: 147, playbackRate: 1) == [98, 99],
              "cuối video: nhận ít hơn 5 câu còn lại")
        check(DubPrefetch.indices(cues: [], from: 0, now: 0, playbackRate: 1).isEmpty, "phụ đề rỗng: không dự trữ")
        func prefetchBatch(_ ready: Int, target: Int = 12, start: Bool = false, fresh: Bool = false) -> Int {
            DubPrefetch.translationBatchSize(startHold: start, fresh: fresh, ready: ready, target: target, standard: 10)
        }
        check(prefetchBatch(2, start: true) == 2, "khởi động: vẫn dịch lô 2 câu để phát sớm")
        check(prefetchBatch(1) == 2, "dự trữ gần cạn: trả bản dịch sau 2 câu")
        check(prefetchBatch(2) == 4 && prefetchBatch(11) == 4, "chưa đủ dự trữ: dịch lô 4 câu")
        check(prefetchBatch(12) == 10 && prefetchBatch(12, fresh: true) == 4,
              "đủ dự trữ: trả lô thường, chỗ chưa có ngữ cảnh vẫn giữ lô 4")
        check(prefetchBatch(0, target: 0) == 10, "không còn câu cần giọng: không hạn chế bộ dịch")

        print("CueStore")
        let s = CueStore(videoId: "t", title: "", cues: cues)
        check(s.index(atOrAfter: 1) == 0 && s.index(atOrAfter: 2.5) == 1 && s.index(atOrAfter: 9) == 3, "tìm câu theo thời gian")
        check(s.cue(at: 7)?.source == "b" && s.cue(at: 5) == nil, "câu tại thời điểm")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("livedub-test-\(getpid())")
        s[0].translation = "A"; s[0].state = .translated
        s.saveCache(dir: dir, model: "m")
        let s2 = CueStore(videoId: "t", title: "", cues: cues)
        check(s2.loadCache(dir: dir, model: "m") == 1 && s2[0].translation == "A", "lưu / nạp cache")
        try? FileManager.default.removeItem(at: dir)
        check(s.exportSRT().hasPrefix("1\n00:00:00,000 --> 00:00:02,000\nA\n"), "xuất SRT")

        print("SentenceMerger")
        typealias F = CaptionParser.Fragment
        let frags = [F(start: 0, end: 0.4, text: "so today"), F(start: 0.4, end: 0.9, text: "we are going"),
                     F(start: 0.9, end: 1.3, text: "to cook"), F(start: 2.2, end: 2.6, text: "first the"),
                     F(start: 2.6, end: 3.0, text: "rice."), F(start: 3.0, end: 3.4, text: "then eggs"),
                     F(start: 3.5, end: 4.0, text: "[Music]")]
        let m = SentenceMerger.merge(frags)
        check(m.map(\.source) == ["so today we are going to cook", "first the rice.", "then eggs", "[Music]"],
              "ngắt theo khoảng lặng ≥ 0,6 s, dấu câu, tiếng động")
        check(m[0].start == 0 && m[0].end == 1.3 && m[1].start == 2.2, "thời gian câu = đầu mẩu đầu → cuối mẩu cuối")
        let long = (0..<40).map { F(start: Double($0) * 0.5, end: Double($0) * 0.5 + 0.5, text: "word") }
        check(SentenceMerger.merge(long).allSatisfy { $0.duration <= 12.01 && $0.source.split(separator: " ").count <= 25 },
              "câu dài bị chia (≤ 12 s, ≤ 25 từ)")
        let manual = [Cue(id: 0, start: 0, end: 2, source: "When I was a kid"), Cue(id: 1, start: 2.1, end: 4, source: "I loved music."),
                      Cue(id: 2, start: 4, end: 6, source: "Now I teach it.")]
        check(SentenceMerger.mergeManual(manual).map(\.source) == ["When I was a kid I loved music.", "Now I teach it."],
              "phụ đề tay: ghép nửa câu, giữ câu trọn")
        // Phụ đề tự sinh theo dòng: extension cho mỗi dòng ~1 s, YouTube xuống dòng giữa câu.
        let lines = [F(start: 10, end: 11, text: "anh đã ăn cơm chưa cơm hôm nay"),
                     F(start: 13, end: 14, text: "rất là ngon đấy. Thế còn em"),
                     F(start: 15.5, end: 16.5, text: "thì sao hả anh bạn của tôi ơi"),
                     F(start: 30, end: 31, text: "sau đó một lúc lâu rồi mới nói tiếp")]
        check(SentenceMerger.isLineLevel(lines), "nhận ra phụ đề tự sinh theo dòng")
        check(!SentenceMerger.isLineLevel(frags), "mẩu 1–3 từ không phải theo dòng")
        let joined = SentenceMerger.merge(SentenceMerger.splitLines(lines), maxSeconds: 14, maxWords: 32)
        check(joined.map(\.source) == ["anh đã ăn cơm chưa cơm hôm nay rất là ngon đấy.",
                                        "Thế còn em thì sao hả anh bạn của tôi ơi",
                                        "sau đó một lúc lâu rồi mới nói tiếp"],
              "ghép câu bị cắt khi xuống dòng, tách ở dấu câu, giữ lặng thật")
        check(joined[0].start == 10 && joined[1].start > 13 && joined[1].start < 15, "chia thời gian theo số chữ")

        let quick = [F(start: 0, end: 3.6, text: "Go! We need to go now. Stay here.")]
        let shortLine = SentenceMerger.splitLines(quick)
        check(shortLine.map(\.text) == ["Go! We need to go now.", "Stay here."],
              "giữ lời ngắn trong cùng dòng tự sinh, không tạo khe dưới nửa giây")
        check(shortLine.first?.start == 0 && shortLine.last?.end == 3.6,
              "không đổi biên thời gian gốc khi ghép từ ngắn")
        let explicit = [F(start: 0, end: 0.3, text: "Wait!"), F(start: 0.3, end: 2, text: "Go now.")]
        check(SentenceMerger.splitLines(explicit).map(\.text) == ["Wait!", "Go now."],
              "không ghép lời có mốc riêng vào dòng sau")

        print("DubClock")
        let clk = DubClock()
        clk.set(time: 10, playing: true, rate: 1.5, host: 100)
        check(abs(clk.time(at: 102) - 13) < 1e-9, "tự cộng theo tốc độ phát")
        check(!clk.sync(time: 13.05, playing: true, rate: 1.5, host: 102), "lệch nhỏ (50 ms) → giữ đồng hồ mượt")
        check(clk.sync(time: 40, playing: true, rate: 1.5, host: 102) && clk.time(at: 102) == 40, "tua → đặt lại")
        check(clk.sync(time: 40, playing: false, rate: 1.5, host: 103) && clk.time(at: 110) == 40, "dừng → đứng yên")

        print(failures == 0 ? "TẤT CẢ ĐẠT" : "\(failures) LỖI")
        exit(failures == 0 ? 0 : 1)
    }
}
