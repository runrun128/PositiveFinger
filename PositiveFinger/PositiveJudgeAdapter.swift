import Foundation
import PFRust

enum PositiveJudgeMode: String {
    case legacy
    case compare
    case v2
    case rust

    static let storageKey = "pf_rust_branch_judge_mode"

    static var current: PositiveJudgeMode {
        if let raw = UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.string(forKey: storageKey),
           let mode = PositiveJudgeMode(rawValue: raw) {
            return mode
        }
        return .rust
    }
}

/// Bridges the new judge into the existing `PositiveExpressionAnalyzing` protocol.
/// The legacy engine is never removed; a single App Group value switches modes.
final class PositiveJudgeAdapter: PositiveExpressionAnalyzing {
    static let shared = PositiveJudgeAdapter()

    var modeProvider: () -> PositiveJudgeMode = { PositiveJudgeMode.current }
    var legacyAnalyzer: PositiveExpressionAnalyzing = PositiveEngine.shared
    private let engine = PositiveJudgeEngine.shared
    private let counters = PositiveJudgeCounters()

    private func rustPrediction(_ text: String) -> PositiveAnalysisResult {
        let input = text.precomposedStringWithCompatibilityMapping
        var terms = [String: Bool]()
        let flags = input.utf8CString.withUnsafeBytes { bytes in
            withUnsafeMutablePointer(to: &terms) { context in
                pf_predict_v1(bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count - 1,
                              2, context) { pointer, start, length, polarity, negations, _ in
                    guard polarity > 0, let pointer, let start else { return }
                    let word = String(decoding: UnsafeBufferPointer(start: start, count: length), as: UTF8.self)
                    pointer.assumingMemoryBound(to: [String: Bool].self).pointee[word] = negations == 0
                }
            }
        }
        guard flags >= 0 else { return PositiveAnalysisResult(matchedWords: [], catalogWords: []) }
        let label = flags & 3
        let sarcasm = flags & 4 != 0
        let positive = label == 1 && !sarcasm
        let labels = ["中立", "ポジティブ", "ネガティブ", "判定保留"]
        // Rust may match a stem. Resolve it to a positive dictionary entry for the word book.
        let words = positive ? terms.keys.sorted() : []
        let catalog = words.isEmpty ? [] : engine.collectionWords(in: engine.judge(input)).filter { word in
            words.contains { terms[$0] == true && (word.hasPrefix($0) || $0.hasPrefix(word)) }
        }
        return PositiveAnalysisResult(
            matchedWords: words, judgeLabel: labels[Int(label)],
            judgeReasons: sarcasm ? ["皮肉の可能性"] : [], isSarcasm: sarcasm, catalogWords: catalog
        )
    }

    func analyze(_ text: String) -> PositiveAnalysisResult {
        switch modeProvider() {
        case .rust:
            return rustPrediction(text)
        case .legacy:
            return legacyAnalyzer.analyze(text)
        case .compare:
            let legacy = legacyAnalyzer.analyze(text)
            // Keep typing responsive: only run the morphological judge on short inputs that
            // the legacy engine already found positive. Rewards still come from legacy.
            guard legacy.isPositive, text.count <= PositiveJudgeOptions.default.maxCharacters else {
                return legacy
            }
            let judged = engine.judge(text)
            counters.record(legacy: legacy, judged: judged)
            return legacy
        case .v2:
            // Long commits take the proven path so typing never waits on tokenization.
            guard text.count <= PositiveJudgeOptions.default.maxCharacters else {
                return legacyAnalyzer.analyze(text)
            }
            let judged = engine.judge(text)
            counters.recordV2(judged)
            return PositiveAnalysisResult(
                matchedWords: judged.isPositive ? judged.positiveWords : [],
                judgeLabel: judged.label,
                judgeReasons: judged.reasons,
                isSarcasm: judged.isSarcasm,
                catalogWords: judged.isPositive ? engine.collectionWords(in: judged) : []
            )
        }
    }
}

/// Only aggregate counters are stored. The entered text and detected words are never persisted.
private final class PositiveJudgeCounters {
    private let defaults = UserDefaults(suiteName: PositiveActivityStore.appGroupID)
    private let queue = DispatchQueue(label: "PositiveFinger.JudgeCounters")

    func record(legacy: PositiveAnalysisResult, judged: PositiveJudgeResult) {
        queue.sync {
            increment("pf_judge_samples")
            if legacy.isPositive != judged.isPositive {
                increment("pf_judge_disagreements")
            }
            if judged.isSarcasm { increment("pf_judge_sarcasm") }
            for category in Set(judged.reasonCategories) {
                increment("pf_judge_reason_" + category)
            }
        }
    }

    func recordV2(_ judged: PositiveJudgeResult) {
        queue.sync {
            increment("pf_judge_samples")
            if judged.isSarcasm { increment("pf_judge_sarcasm") }
        }
    }

    private func increment(_ key: String) {
        guard let defaults else { return }
        defaults.set(defaults.integer(forKey: key) + 1, forKey: key)
    }
}
