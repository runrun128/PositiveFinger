import SwiftUI

enum Pop {
    static let ink = Color(red: 0.15, green: 0.13, blue: 0.23)
    static let paper = Color(red: 1, green: 0.98, blue: 0.92)
    static let pink = Color(red: 1, green: 0.43, blue: 0.62)
    static let yellow = Color(red: 1, green: 0.84, blue: 0.26)
    static let purple = Color(red: 0.45, green: 0.33, blue: 0.85)
    static let colors: [Color] = [pink, Color(red: 0.48, green: 0.78, blue: 1), yellow,
                                   Color(red: 0.44, green: 0.83, blue: 0.68), Color(red: 0.75, green: 0.63, blue: 1), Color(red: 1, green: 0.67, blue: 0.43),
                                   Color(red: 0.55, green: 0.82, blue: 0.98), Color(red: 1, green: 0.58, blue: 0.75),
                                   Color(red: 0.98, green: 0.79, blue: 0.28), Color(red: 0.96, green: 0.92, blue: 0.84),
        Color(red: 0.91, green: 0.76, blue: 0.52),
        Color(red: 0.75, green: 0.46, blue: 0.58),
        Color(red: 0.48, green: 0.78, blue: 0.91),
        Color(red: 0.81, green: 0.48, blue: 0.53),
        Color(red: 0.54, green: 0.81, blue: 0.45),
        Color(red: 0.74, green: 0.9, blue: 0.92),
        Color(red: 0.72, green: 0.7, blue: 0.94),
        Color(red: 0.78, green: 0.9, blue: 0.51),
        Color(red: 0.61, green: 0.63, blue: 0.93),
        Color(red: 0.97, green: 0.73, blue: 0.82)]
    static let names = ["もも", "ソーダ", "レモン", "ミント", "ライラック", "ピーチ", "そら", "はな", "ゆず", "もち", "こむぎ", "あんこ", "しずく", "あずき", "みつば", "ふわ", "つきみ", "ほたる", "ほしの", "にじ"]
    static let notes = ["のんびり、きみのペースで。", "ちょっとひと息、しゅわっと。", "小さなできたを、ひとつずつ。", "いつものことばに、深呼吸。", "今日はどんなことばに会える？", "ありがとうって、あったかい。", "雲よりも高く、気分は晴れ。", "小さな花を、毎日に。", "すっぱくても、あったかい。", "ふわふわ、やさしい手ざわり。", "きょうの一歩に、まる。", "ひと休みも、だいじな時間。", "ひとことずつ、澄んでいく。", "小さくても、つよいよ。", "ちいさな葉っぱから、はじめよう。", "力を抜いたら、風にのろう。", "夜にもそっと、ひとこと。", "小さな光を見つけたよ。", "そのことば、遠くまできらり。", "雨あがりに会えて、うれしい。"]
    static let newCompanionMarks = ["cup.and.saucer.fill", "heart.fill", "drop.fill", "circle.grid.cross.fill", "clover.fill", "wind", "moon.stars.fill", "lightbulb.fill", "sparkle", "rainbow"]
    static func index(_ id: String) -> Int { PositiveWidgetState.companionIDs.firstIndex(of: id) ?? 0 }
}

enum CompanionGrowthStage: Int, CaseIterable, Identifiable {
    case seed, budding, blooming, bright
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .seed: "はじまり"
        case .budding: "めばえ"
        case .blooming: "花ざかり"
        case .bright: "ひかり"
        }
    }

    var minimum: Int {
        switch self {
        case .seed: 0
        case .budding: 3
        case .blooming: 10
        case .bright: 25
        }
    }

    init(uses: Int) {
        self = Self.allCases.last(where: { uses >= $0.minimum }) ?? .seed
    }

    var next: Self? { Self(rawValue: rawValue + 1) }

    func progress(uses: Int) -> Double {
        guard let next else { return 1 }
        return min(1, max(0, Double(uses - minimum) / Double(next.minimum - minimum)))
    }
}

struct CompanionGrowthPreview: View {
    let index: Int
    @State private var stage: CompanionGrowthStage = .seed

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text(Pop.names[index]).font(.title.bold())
                Companion(index: index, growthStage: stage).frame(height: 190)
                Picker("成長の姿", selection: $stage) {
                    ForEach(CompanionGrowthStage.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
                Text(stage.minimum > 0 ? "その相棒と、ことばポイントを\(stage.minimum)回獲得すると解放" : "最初に出会ったときの姿")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Text("ここでは成長後の姿を試しに表示できます。成長記録は変わりません。")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(22).frame(maxWidth: .infinity)
        }.background(Pop.paper).foregroundStyle(Pop.ink).navigationTitle("相棒の成長")
    }
}

/// A small, vector-drawn finger companion; scales cleanly on iPhone 8 and Dynamic Type layouts.
struct Companion: View {
    let index: Int
    var growthStage: CompanionGrowthStage = .seed
    var body: some View {
        GeometryReader { geo in
            let h = min(geo.size.height, geo.size.width * 1.05)
            ZStack {
                Ellipse().fill(Pop.ink.opacity(0.12)).frame(width: h * 0.75, height: h * 0.09).offset(y: h * 0.43)
                Capsule().fill(Pop.colors[index]).frame(width: h * 0.57, height: h * 0.86)
                    .overlay(Capsule().stroke(Pop.ink, lineWidth: 2.5))
                Capsule().fill(.white.opacity(0.45)).frame(width: h * 0.23, height: h * 0.18).offset(y: -h * 0.23)
                HStack(spacing: h * 0.16) {
                    ForEach(0..<2) { _ in Capsule().fill(Pop.ink).frame(width: h * 0.035, height: h * 0.07) }
                }.offset(y: h * 0.05)
                HStack(spacing: h * 0.24) { ForEach(0..<2) { _ in Ellipse().fill(Color.white.opacity(0.5)).frame(width: h * 0.08, height: h * 0.045) } }.offset(y: h * 0.13)
                Text(index == 2 ? "⌣" : "ᴗ").font(.system(size: h * 0.19, weight: .bold, design: .rounded)).offset(y: h * 0.14)
                if index == 4 { Image(systemName: "star.fill").font(.system(size: h * 0.15)).foregroundStyle(Pop.yellow).offset(x: h * 0.25, y: -h * 0.3) }
                if index == 3 { Image(systemName: "leaf.fill").font(.system(size: h * 0.18)).foregroundStyle(Pop.purple).rotationEffect(.degrees(-20)).offset(x: h * 0.2, y: -h * 0.32) }
                if index == 6 {
                    Image(systemName: "cloud.fill").font(.system(size: h * 0.2)).foregroundStyle(.white.opacity(0.9)).offset(x: h * 0.24, y: -h * 0.3)
                }
                if index == 7 {
                    Image(systemName: "camera.macro").font(.system(size: h * 0.2)).foregroundStyle(Pop.pink).offset(x: h * 0.24, y: -h * 0.31)
                }
                if index == 8 {
                    Image(systemName: "leaf.fill").font(.system(size: h * 0.18)).foregroundStyle(Color(red: 0.36, green: 0.62, blue: 0.28)).rotationEffect(.degrees(28)).offset(x: h * 0.2, y: -h * 0.33)
                }
                if index >= 10 {
                    Image(systemName: Pop.newCompanionMarks[index - 10])
                        .font(.system(size: h * 0.20, weight: .semibold))
                        .foregroundStyle(index >= 18 ? Pop.yellow : .white, Pop.purple)
                        .padding(h * 0.045)
                        .background(Pop.ink.opacity(0.64), in: Circle())
                        .rotationEffect(.degrees(index.isMultiple(of: 2) ? -13 : 13))
                        .offset(x: h * 0.22, y: -h * 0.31)
                }
                if index == 9 {
                    HStack(spacing: h * 0.22) {
                        ForEach(0..<2) { _ in Ellipse().fill(Pop.pink.opacity(0.5)).frame(width: h * 0.1, height: h * 0.06) }
                    }.offset(y: h * 0.19)
                }
                growthDetails(size: h)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel("相棒の" + Pop.names[index])
            .accessibilityValue(growthStage.title)
    }

    @ViewBuilder
    private func growthDetails(size: CGFloat) -> some View {
        if growthStage != .seed {
            Image(systemName: growthStage == .budding ? "leaf.fill" : "camera.macro")
                .font(.system(size: size * 0.18, weight: .semibold))
                .foregroundStyle(growthStage == .budding ? Pop.colors[3] : Pop.pink)
                .padding(size * 0.04)
                .background(.white, in: Circle())
                .rotationEffect(.degrees(-20))
                .offset(x: -size * 0.27, y: -size * 0.29)
        }
        if growthStage.rawValue >= CompanionGrowthStage.blooming.rawValue {
            Capsule().fill(Pop.purple.opacity(0.82))
                .frame(width: size * 0.49, height: size * 0.10)
                .rotationEffect(.degrees(-7)).offset(y: size * 0.31)
            Circle().fill(Pop.yellow)
                .frame(width: size * 0.08, height: size * 0.08)
                .offset(x: size * 0.14, y: size * 0.29)
        }
        if growthStage == .bright {
            Image(systemName: "sparkles")
                .font(.system(size: size * 0.20, weight: .bold))
                .foregroundStyle(Pop.yellow)
                .offset(x: size * 0.39, y: -size * 0.14)
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.13, weight: .bold))
                .foregroundStyle(Pop.purple)
                .offset(x: -size * 0.39, y: size * 0.08)
        }
    }
}
struct PositiveWordEntry: Identifiable {
    let id: String
    let word: String
    let reading: String
    let category: String
    let note: String
}

enum PositiveWordBook {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    static func word(on date: Date) -> PositiveWordEntry {
        let day = PositiveWidgetState.dayKey(date, calendar: calendar)
        let number = Int(day.replacingOccurrences(of: "-", with: "")) ?? 0
        return entries[number % entries.count]
    }

    static let categories = ["すべて", "ありがとう", "ねぎらい", "応援", "よろこび", "やさしさ"]

    static let entries: [PositiveWordEntry] = [
        .init(id: "arigatou", word: "ありがとう", reading: "ありがとう", category: "ありがとう", note: "相手のしてくれたことを受け取ったよ、と伝えることば。短くても、ちゃんと届きます。"),
        .init(id: "arigatou-gozaimashita", word: "ありがとうございました", reading: "ありがとうございました", category: "ありがとう", note: "改まった場でも使える、ていねいな感謝のことば。"),
        .init(id: "otsukaresama", word: "おつかれさま", reading: "おつかれさま", category: "ねぎらい", note: "がんばりを見つけて、そっとねぎらうことば。"),
        .init(id: "erai", word: "えらい", reading: "えらい", category: "ねぎらい", note: "できたことを、ちゃんと数えてあげることば。"),
        .init(id: "yoku-gambatta", word: "よくがんばった", reading: "よくがんばった", category: "ねぎらい", note: "結果より、そこまでの過程を見てあげることば。"),
        .init(id: "daijoubu", word: "だいじょうぶ", reading: "だいじょうぶ", category: "応援", note: "不安なときに、味方がいるよと伝えることば。"),
        .init(id: "issho-ni", word: "いっしょに", reading: "いっしょに", category: "応援", note: "ひとりじゃないよ、と伝えることば。"),
        .init(id: "itte-rasshai", word: "いってらっしゃい", reading: "いってらっしゃい", category: "応援", note: "出かける人を、笑顔で送り出すことば。"),
        .init(id: "ureshii", word: "うれしい", reading: "うれしい", category: "よろこび", note: "いいことがあったときの、まっすぐな気持ち。"),
        .init(id: "tanoshii", word: "たのしい", reading: "たのしい", category: "よろこび", note: "時間があっという間に感じる、いい気分。"),
        .init(id: "shiawase", word: "しあわせ", reading: "しあわせ", category: "よろこび", note: "小さな満足が、じんわり広がる感じ。"),
        .init(id: "wakuwaku", word: "わくわく", reading: "わくわく", category: "よろこび", note: "これから起きることが楽しみな気持ち。"),
        .init(id: "omedetou", word: "おめでとう", reading: "おめでとう", category: "よろこび", note: "相手のうれしい瞬間を、いっしょに祝うことば。"),
        .init(id: "sugoi", word: "すごいね", reading: "すごいね", category: "よろこび", note: "相手のいいところを、そのまま認めることば。"),
        .init(id: "yasashii", word: "やさしい", reading: "やさしい", category: "やさしさ", note: "相手の気持ちに、そっと寄り添うこと。"),
        .init(id: "hotto", word: "ほっとした", reading: "ほっとした", category: "やさしさ", note: "力がふっと抜ける、安心の瞬間。"),
        .init(id: "kirei", word: "きれい", reading: "きれい", category: "やさしさ", note: "目に入ったものが、心に残るとき。"),
        .init(id: "daisuki", word: "だいすき", reading: "だいすき", category: "やさしさ", note: "大切にしたい気持ちを、まっすぐ伝えることば。"),
        .init(id: "okaeri", word: "おかえり", reading: "おかえり", category: "やさしさ", note: "帰ってきた人を、あたたかく迎えることば。"),
        .init(id: "tasukaru", word: "たすかる", reading: "たすかる", category: "やさしさ", note: "助けてもらったときの、素直な気持ち。")
    ]

    static func color(for category: String) -> Color {
        switch category {
        case "ありがとう": Pop.pink.opacity(0.18)
        case "ねぎらい": Pop.yellow.opacity(0.35)
        case "応援": Pop.colors[1].opacity(0.24)
        case "よろこび": Pop.colors[3].opacity(0.28)
        default: Pop.purple.opacity(0.12)
        }
    }
}
