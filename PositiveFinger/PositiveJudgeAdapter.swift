import Foundation

enum PositiveJudgeMode: String {
    case legacy
    case compare
    case v2

    static let storageKey = "pf_judge_mode"

    static var current: PositiveJudgeMode {
        if let raw = UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.string(forKey: storageKey),
           let mode = PositiveJudgeMode(rawValue: raw) {
            return mode
        }
        // Use the morphological judge for rewards unless a debug mode was explicitly selected.
        return .v2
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

    func analyze(_ text: String) -> PositiveAnalysisResult {
        switch modeProvider() {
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
