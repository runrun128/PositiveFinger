import Foundation
import NaturalLanguage

/// One token produced by NLTagger, or by the built-in fallback tokenizer.
struct PositiveJudgeToken {
    let surface: String
    let base: String
    let pos: String
}

struct PositiveJudgeHit: Codable, Equatable {
    let surface: String
    let base: String
    let polarity: Int
    let negations: Int
    let weight: Int
}

struct PositiveJudgeResult {
    let text: String
    let label: String
    let score: Int
    let isSarcasm: Bool
    let reasons: [String]
    let hits: [PositiveJudgeHit]

    /// Conservative reward predicate: an explicit positive hit, no sarcasm, positive score.
    var isPositive: Bool {
        label == "ポジティブ" && !isSarcasm && score > 0 && hits.contains { $0.polarity > 0 }
    }

    var positiveWords: [String] {
        Array(Set(hits.filter { $0.polarity > 0 }.map(\.base))).sorted()
    }

    var reasonCategories: [String] {
        reasons.map { reason in
            if reason.contains("似ている") { return "similarity" }
            if reason.contains("あとに") { return "contrast" }
            return "marker"
        }
    }
}

struct PositiveJudgeOptions {
    var contrastWeight = 2
    var sarcasmMode = "flag"          // flag / negative / off
    var threshold = 0.7
    var contrastRule = true
    var maxCharacters = 200

    static let `default` = PositiveJudgeOptions()
}

/// On-device Japanese polarity judge using PositiveFinger's built-in lexicon.
/// It never performs network access and never reads files: the lexicon is bundled.
final class PositiveJudgeEngine {
    static let shared = PositiveJudgeEngine()

    private let lexicon: [String: Int]
    private let wordsByLength: [String]

    init(additionalLexicon: [String: Int] = [:], includeSlang: Bool = true, includeSeedEvents: Bool = true, bundledDictionaryURL: URL? = nil) {
        var table = Dictionary(uniqueKeysWithValues: PositiveJudgeLexicon.positive.map { ($0, 1) })
        table.merge(Dictionary(uniqueKeysWithValues: PositiveJudgeLexicon.negative.map { ($0, -1) })) { _, new in new }
        if !includeSlang {
            table = table.filter { !PositiveJudgeLexicon.slang.contains($0.key) }
        }
        // Optional, fully local dictionary. Add the licensed TSV to both bundles to enable it.
        if let url = bundledDictionaryURL ?? Bundle.main.url(forResource: "positive_judge_dictionary", withExtension: "tsv") {
            table.merge(Self.parseDictionary(url)) { _, new in new }
        }
        table.merge(additionalLexicon) { _, new in new }
        self.lexicon = table
        self.wordsByLength = table.keys.sorted { $0.count > $1.count }
        self.includeSeedEvents = includeSeedEvents
    }

    /// Only built-in positive dictionary entries are eligible for the personal word book.
    func collectionWords(in result: PositiveJudgeResult) -> [String] {
        Array(Set(result.hits.compactMap { hit -> String? in
            guard hit.polarity > 0, lexicon[hit.base] == 1, hit.base.count <= 64 else { return nil }
            return hit.base
        }))
    }

    /// Parses tab-separated `word<TAB>score` or `word:...:score` lines. No archive
    /// handling and no network: the file is shipped inside the app bundle.
    static func parseDictionary(_ url: URL) -> [String: Int] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var result: [String: Int] = [:]
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let fields = line.components(separatedBy: "\t")
            let word: String
            let sign: String
            if fields.count >= 2 {
                let markerFirst = fields[0].hasPrefix("ポジ") || fields[0].hasPrefix("ネガ")
                word = markerFirst ? fields[1] : fields[0]
                sign = markerFirst ? fields[0] : fields[1]
            } else if line.filter({ $0 == ":" }).count >= 3 {
                let parts = line.components(separatedBy: ":")
                word = parts.first ?? ""
                sign = parts.last ?? ""
            } else {
                continue
            }
            let cleaned = word.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "　", with: "")
            guard !cleaned.isEmpty else { continue }
            if let value = Double(sign) {
                guard Swift.abs(value) >= 0.5 else { continue }
                result[cleaned] = value > 0 ? 1 : -1
            } else if sign.hasPrefix("ポジ") || sign.lowercased().hasPrefix("p") {
                result[cleaned] = 1
            } else if sign.hasPrefix("ネガ") || sign.lowercased().hasPrefix("n") {
                result[cleaned] = -1
            }
        }
        return result
    }

    private let includeSeedEvents: Bool
    private lazy var events: [(String, Set<String>)] = {
        guard includeSeedEvents else { return [] }
        return PositiveJudgeLexicon.seedEvents.map { ($0, eventWords(tokens($0))) }
    }()

    func judge(_ text: String, options: PositiveJudgeOptions = .default) -> PositiveJudgeResult {
        let result = analyze(
            text,
            contrastWeight: options.contrastWeight,
            mode: options.sarcasmMode,
            events: events,
            threshold: options.threshold,
            contrastRule: options.contrastRule
        )
        return PositiveJudgeResult(
            text: text,
            label: result.label,
            score: result.score,
            isSarcasm: result.sarcasm,
            reasons: result.reasons,
            hits: result.hits
        )
    }

    // MARK: - Tokenizing

    private struct Result {
        let text: String
        var label: String
        let score: Int
        var sarcasm: Bool
        var reasons: [String]
        let hits: [PositiveJudgeHit]
    }

    private func builtinTokens(_ text: String) -> [PositiveJudgeToken] {
        let words = wordsByLength
        let chars = Array(text)
        var i = 0
        var out: [PositiveJudgeToken] = []
        while i < chars.count {
            if chars[i].isWhitespace { i += 1; continue }
            if String(chars[i]).rangeOfCharacter(from: PositiveJudgeLexicon.punctuation) != nil || "。、！？,.!?「」『』（）()".contains(chars[i]) {
                out.append(PositiveJudgeToken(surface: String(chars[i]), base: String(chars[i]), pos: "記号")); i += 1; continue
            }
            let rest = String(chars[i...])
            if let word = words.first(where: { rest.hasPrefix($0) }) {
                out.append(PositiveJudgeToken(surface: word, base: word, pos: "感情語")); i += word.count; continue
            }
            let endings = ["くなかっ", "くなく", "くない", "かった", "くて", "ければ", "く"]
            var inflection: (String, String)?
            for word in words where word.hasSuffix("い") {
                let stem = String(word.dropLast())
                if rest.hasPrefix(stem), let ending = endings.first(where: { rest.dropFirst(stem.count).hasPrefix($0) }) {
                    inflection = (word, ending); break
                }
            }
            if let (base, ending) = inflection {
                let length = base.count - 1 + ending.count
                guard i + length <= chars.count else { i += 1; continue }
                let surface = String(chars[i..<(i + length)])
                if ending.hasPrefix("くない") || ending.hasPrefix("くなかっ") || ending.hasPrefix("くなく") {
                    let adverbial = String(surface.dropLast(ending.count - 1))
                    out.append(PositiveJudgeToken(surface: adverbial, base: base, pos: "形容詞"))
                    let negation = ending.hasPrefix("くなかっ") ? "なかっ" : (ending.hasPrefix("くなく") ? "なく" : "ない")
                    out.append(PositiveJudgeToken(surface: negation, base: negation, pos: "助動詞"))
                } else {
                    out.append(PositiveJudgeToken(surface: surface, base: base, pos: "形容詞"))
                }
                i += surface.count; continue
            }
            if let form = PositiveJudgeLexicon.verbFormKeys.first(where: { rest.hasPrefix($0) }),
               let base = PositiveJudgeLexicon.verbForms[form] {
                out.append(PositiveJudgeToken(surface: form, base: base, pos: "動詞")); i += form.count; continue
            }
            if let negation = PositiveJudgeLexicon.negatorsByLength.first(where: { rest.hasPrefix($0) }) {
                out.append(PositiveJudgeToken(surface: negation, base: negation, pos: "助動詞")); i += negation.count; continue
            }
            if let connector = PositiveJudgeLexicon.contrastByLength.first(where: { rest.hasPrefix($0) }) {
                out.append(PositiveJudgeToken(surface: connector, base: connector, pos: "接続助詞")); i += connector.count; continue
            }
            out.append(PositiveJudgeToken(surface: String(chars[i]), base: String(chars[i]), pos: "未知語"))
            i += 1
        }
        return out
    }

    private func tokens(_ text: String) -> [PositiveJudgeToken] {
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        tagger.string = text
        var raw: [PositiveJudgeToken] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma, options: [.omitWhitespace, .omitPunctuation]) { lemma, range in
            let surface = String(text[range])
            let pos = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lexicalClass).0?.rawValue ?? "未知語"
            raw.append(PositiveJudgeToken(surface: surface, base: lemma?.rawValue ?? surface, pos: pos))
            return true
        }
        guard !raw.isEmpty else { return builtinTokens(text) }
        var merged: [PositiveJudgeToken] = []
        var i = 0
        while i < raw.count {
            var match: (Int, String)?
            for length in stride(from: min(6, raw.count - i), through: 2, by: -1) {
                let joined = raw[i..<(i + length)].map(\.surface).joined()
                if lexicon[joined] != nil { match = (length, joined); break }
            }
            if let (length, word) = match {
                merged.append(PositiveJudgeToken(surface: raw[i..<(i + length)].map(\.surface).joined(), base: word, pos: "名詞"))
                i += length
            } else {
                merged.append(raw[i]); i += 1
            }
        }
        return merged
    }

    private func eventWords(_ tokens: [PositiveJudgeToken]) -> Set<String> {
        Set(tokens.compactMap { token in
            if token.pos == "記号" || ["助詞", "助動詞"].contains(token.pos) || PositiveJudgeLexicon.stopWords.contains(token.base) { return nil }
            return PositiveJudgeLexicon.negators.contains(token.base) ? "ない" : token.base
        })
    }

    private func similarity(_ tokens: [PositiveJudgeToken], _ events: [(String, Set<String>)]) -> (Double, String) {
        let words = eventWords(tokens)
        var best = (0.0, "")
        for (text, event) in events {
            let shared = words.intersection(event).count
            if shared >= 2 && Double(shared) / Double(max(1, event.count)) > best.0 {
                best = (Double(shared) / Double(max(1, event.count)), text)
            }
        }
        return best
    }

    private func learnedEvents(_ text: String) -> [String] {
        let tokens = tokens(text)
        let singles: Set<String> = ["から", "ので", "ため", "て"]
        let pairs: Set<String> = ["の|が", "の|は", "こと|が", "こと|は", "こと|を", "こと|に"]
        var spans: [(Int, Int)] = []
        var i = 0
        while i < tokens.count {
            if i + 1 < tokens.count, pairs.contains(tokens[i].surface + "|" + tokens[i + 1].surface) {
                spans.append((i, i + 2)); i += 2; continue
            }
            if singles.contains(tokens[i].surface) { spans.append((i, i + 1)) }
            i += 1
        }
        var output: [String] = []
        for (start, end) in spans {
            let after = Array(tokens[end...].prefix(while: { !["。", "!", "?", "！", "？"].contains($0.surface) }))
            let hasNegEmotion = after.indices.contains { index in
                guard lexicon[after[index].base] == -1 else { return false }
                return after.dropFirst(index + 1).prefix(while: { PositiveJudgeLexicon.negators.contains($0.base) || ["た", "です"].contains($0.surface) }).filter { PositiveJudgeLexicon.negators.contains($0.base) }.count % 2 == 0
            }
            guard hasNegEmotion else { continue }
            var beforeStart = start
            while beforeStart > 0 && tokens[beforeStart - 1].pos != "記号" { beforeStart -= 1 }
            let words = Array(eventWords(Array(tokens[beforeStart..<start]))).suffix(6)
            if Set(words).count >= 2 { output.append(words.joined(separator: " ")) }
        }
        return Array(Set(output)).sorted()
    }

    // MARK: - Judging

    private func analyze(
        _ text: String,
        contrastWeight: Int,
        mode: String,
        events: [(String, Set<String>)],
        threshold: Double,
        contrastRule: Bool
    ) -> Result {
        let tokens = tokens(text)
        let lastContrast = tokens.lastIndex { PositiveJudgeLexicon.contrast.contains($0.surface) || $0.surface == "が" } ?? -1
        var hits: [PositiveJudgeHit] = []
        var score = 0
        for (i, token) in tokens.enumerated() {
            let polarity = lexicon[token.base] ?? 0
            guard polarity != 0 else { continue }
            var negations = 0
            var j = i + 1
            var gap = 0
            while j < tokens.count {
                let next = tokens[j]
                if next.pos == "記号" { break }
                if PositiveJudgeLexicon.negators.contains(next.base) {
                    negations += 1; gap = 0
                } else if next.surface.count == 1 && next.surface.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "ぁ-ゖ").contains($0) }) {
                    gap += 1
                    if gap > 3 { break }
                } else {
                    break
                }
                j += 1
            }
            let weight = (lastContrast >= 0 && i > lastContrast) ? contrastWeight : 1
            let value = (negations % 2 == 1 ? -polarity : polarity) * weight
            score += value
            hits.append(PositiveJudgeHit(surface: token.surface, base: token.base, polarity: value, negations: negations, weight: weight))
        }
        let positive = hits.contains { $0.polarity > 0 }
        let negative = hits.contains { $0.polarity < 0 }
        let label: String
        if hits.isEmpty { label = "判定不能(感情語なし)" }
        else if positive && negative && score == 0 { label = "混在(ポジ・ネガ両方あり)" }
        else if score > 0 { label = "ポジティブ" }
        else if score < 0 { label = "ネガティブ" }
        else { label = "中立" }

        var result = Result(text: text, label: label, score: score, sarcasm: false, reasons: [], hits: hits)
        if mode != "off", score >= 0, hits.contains(where: { $0.polarity > 0 }) {
            let markers = tokens.filter { ["皮肉", "棒読み"].contains($0.base) }
            if let marker = markers.first { result.reasons.append("「\(marker.surface)」という表現がある") }
            let positiveBases = Set(hits.filter { $0.polarity > 0 }.map(\.base))
            let situation = tokens.filter { !positiveBases.contains($0.base) && !["皮肉", "棒読み"].contains($0.base) }
            let lastHit = hits.last
            let conceded = tokens.contains { PositiveJudgeLexicon.contrast.contains($0.surface) || $0.surface == "でも" || $0.surface == "しかし" }
            if lastHit?.polarity ?? 0 > 0, !conceded {
                var sim = similarity(situation, events)
                if sim.0 < threshold { sim = similarity(tokens, events) }
                if sim.0 >= threshold {
                    result.reasons.append(String(format: "ネガティブな出来事「%@」に似ている(類似度 %.2f)", sim.1, sim.0))
                }
            }
            if contrastRule {
                let clauses = text.components(separatedBy: CharacterSet(charactersIn: "。、.!?！？\n")).filter { !$0.isEmpty }
                if clauses.count > 1 {
                    for i in 0..<(clauses.count - 1) {
                        let left = analyze(clauses[i], contrastWeight: 1, mode: "off", events: [], threshold: threshold, contrastRule: false).score
                        let right = analyze(clauses[i + 1], contrastWeight: 1, mode: "off", events: [], threshold: threshold, contrastRule: false).score
                        let hasConcession = clauses[i].contains("けど") || clauses[i].contains("のに") || clauses[i + 1].hasPrefix("でも") || clauses[i + 1].hasPrefix("しかし")
                        if left < 0 && right > 0 && !hasConcession {
                            result.reasons.append("ネガティブな出来事「\(clauses[i])」のあとに、ポジティブな表現「\(clauses[i + 1])」が続いている")
                            break
                        }
                    }
                }
            }
            if !result.reasons.isEmpty {
                result.sarcasm = true
                result.label = mode == "negative" ? "ネガティブ(皮肉の可能性)" : "皮肉の可能性あり"
            }
        }
        return result
    }
}
