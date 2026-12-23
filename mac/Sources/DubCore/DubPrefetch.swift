import Foundation

/// Giữ một khoảng giọng theo thời gian phát, có trần số câu để giới hạn RAM và công việc tổng hợp.
public enum DubPrefetch {
    public static let minimumCount = 5
    public static let maximumCount = 14
    public static let targetSeconds: Double = 18

    public static func indices(cues: [Cue], from: Int, now: Double, playbackRate: Double,
                               lookahead: Double = 90, needsVoice: (Int) -> Bool = { _ in true }) -> [Int] {
        let rate = playbackRate.isFinite && playbackRate > 0 ? max(0.25, playbackRate) : 1
        let target = now + targetSeconds * rate
        let horizon = now + max(0, lookahead)
        var result: [Int] = []
        var i = max(0, from)
        while i < cues.count, result.count < maximumCount {
            let cue = cues[i]
            if cue.start > horizon { break }
            if cue.state != .skipped, needsVoice(i) {
                result.append(i)
                if result.count >= minimumCount, cue.end >= target { break }
            }
            i += 1
        }
        return result
    }

    /// Trả lô nhỏ sớm cho giọng đọc; không dừng bộ dịch trong lúc tổng hợp giọng.
    public static func translationBatchSize(startHold: Bool, fresh: Bool, ready: Int,
                                            target: Int, standard: Int) -> Int {
        if startHold || (target > 0 && ready < min(2, target)) { return 2 }
        if fresh || ready < target { return 4 }
        return standard
    }
}
