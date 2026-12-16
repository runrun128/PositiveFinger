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
    static let newCompanionMarks = ["cup.and.saucer.fill", "heart.fill", "drop.fill", "circle.grid.cross.fill", "suit.club.fill", "wind", "moon.stars.fill", "lightbulb.fill", "sparkle", "rainbow"]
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

private extension CompanionGrowthStage {
    var story: String {
        switch self {
        case .seed: "今日からいっしょ。どんなことばに出会えるかな？"
        case .budding: "きみのことばで、小さな芽が出たよ。"
        case .blooming: "おそろいの花とリボン、似合うかな？"
        case .bright: "ここまで育ててくれてありがとう。次はどこへ飛んでいこう？"
        }
    }
}

struct CompanionPortrait: View {
    let index: Int
    let stage: CompanionGrowthStage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var celebration = 0

    var body: some View {
        Button {
            celebration += 1
        } label: {
            ZStack {
                Circle().fill(.white.opacity(0.5))
                Circle().strokeBorder(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [4, 7]))
                    .padding(6)
                Companion(index: index, growthStage: stage)
                    .padding(.vertical, 8)
                    .id(stage)
                    .transition(.scale(scale: 0.75).combined(with: .opacity))
                    .phaseAnimator([0, 1, 2], trigger: celebration) { view, phase in
                        view.scaleEffect(reduceMotion ? 1 : phase == 1 ? 0.94 : phase == 2 ? 1.06 : 1, anchor: .bottom)
                            .offset(y: !reduceMotion && phase == 2 ? -14 : 0)
                    } animation: { _ in .spring(duration: 0.26, bounce: 0.35) }
                ForEach(0..<6, id: \.self) { i in
                    Image(systemName: i.isMultiple(of: 2) ? "sparkle" : "heart.fill")
                        .font(.system(size: CGFloat(13 + i % 3 * 4), weight: .bold))
                        .foregroundStyle([Pop.purple, Pop.pink, Pop.yellow][i % 3])
                        .phaseAnimator([false, true], trigger: celebration) { star, burst in
                            star.scaleEffect(burst && !reduceMotion ? 1.6 : 1)
                                .offset(y: burst && !reduceMotion ? -16 : 0)
                        }
                        .offset(x: (i < 3 ? -1 : 1) * CGFloat(i % 3 == 1 ? 112 : 92),
                                y: CGFloat(i % 3 - 1) * 54)
                }
            }
            .frame(maxWidth: 258).frame(height: 184)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Pop.names[index] + "、" + stage.title)
        .accessibilityHint("タップすると相棒がよろこびます")
        .sensoryFeedback(.success, trigger: celebration)
        .onChange(of: stage) { _, _ in celebration += 1 }
        .animation(reduceMotion ? nil : .spring(duration: 0.4), value: stage)
    }
}

struct CompanionGrowthPreview: View {
    let index: Int
    let uses: Int
    @State private var selection: CompanionGrowthStage?

    private var current: CompanionGrowthStage { CompanionGrowthStage(uses: uses) }
    private var shown: CompanionGrowthStage { selection ?? current }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    Text(Pop.names[index] + "の" + shown.title)
                        .font(.system(.title2, design: .rounded, weight: .black))
                    CompanionPortrait(index: index, stage: shown)
                    Text(shown.story).font(.subheadline.bold()).multilineTextAlignment(.center)
                        .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 18))
                    Text(status).font(.caption.bold())
                }
                .padding(.vertical, 18).padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [Pop.colors[index].opacity(0.38), Pop.yellow.opacity(0.22)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 26))
                VStack(spacing: 12) {
                    HStack {
                        Text("成長アルバム").font(.headline)
                        Spacer()
                        Text("いっしょに獲得 \(uses)回").font(.caption.bold()).monospacedDigit()
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 6)], spacing: 10) {
                        ForEach(CompanionGrowthStage.allCases) { step in
                            stageButton(step)
                        }
                    }
                    Text("姿をタップして見比べよう。相棒に選んでことばポイントを獲得すると育ちます。")
                        .font(.footnote).foregroundStyle(Pop.ink.opacity(0.75))
                }
            }.padding(16)
        }
        .background(Pop.paper).foregroundStyle(Pop.ink).navigationTitle("相棒の成長")
    }

    private var status: String {
        if shown.minimum > uses { return "おためし表示 ・ あと\(shown.minimum - uses)回で解放" }
        if shown != current { return "解放済み ・ \(shown.minimum)回の姿" }
        guard let next = current.next else { return "すべての姿がそろったよ！" }
        return "「\(next.title)」まであと\(next.minimum - uses)回"
    }

    private func stageButton(_ step: CompanionGrowthStage) -> some View {
        Button {
            selection = step == current ? nil : step
        } label: {
            VStack(spacing: 5) {
                Companion(index: index, growthStage: step).frame(height: 65)
                Text(step.title).font(.caption.bold())
                if step == current {
                    Text("いま").font(.caption2.bold()).foregroundStyle(Pop.purple)
                } else {
                    Label("\(step.minimum)回", systemImage: step.minimum > uses ? "lock.fill" : "checkmark")
                        .font(.caption2.bold())
                }
            }.padding(.vertical, 10).frame(maxWidth: .infinity)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(step == shown ? Pop.purple : .clear, lineWidth: 2))
        }.buttonStyle(.plain)
        .accessibilityAddTraits(step == shown ? .isSelected : [])
    }
}

/// Accessories share a 200-unit coordinate system with the finger's body.
private struct GrowthArt: View {
    let stage: CompanionGrowthStage
    let index: Int
    let behind: Bool

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: size.width / 200, y: size.height / 200)
            let accent = [Pop.purple, Pop.pink, Pop.colors[3], Pop.colors[1]][index % 4]
            let gold = Color(red: 1, green: 0.73, blue: 0.13)
            func paint(_ path: Path, _ color: Color, stroke: CGFloat = 3) {
                context.fill(path, with: .color(color))
                if stroke > 0 {
                    context.stroke(path, with: .color(Pop.ink), style: StrokeStyle(lineWidth: stroke, lineJoin: .round))
                }
            }
            func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color, stroke: CGFloat = 3) {
                paint(Path(ellipseIn: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r)), color, stroke: stroke)
            }
            func mirrored(_ path: Path, _ color: Color) {
                paint(path, color)
                paint(path.applying(.init(scaleX: -1, y: 1)), color)
            }
            if behind {
                guard stage == .bright else { return }
                let wing = Path { p in
                    p.move(to: CGPoint(x: 42, y: 12))
                    p.addCurve(to: CGPoint(x: 102, y: -24), control1: CGPoint(x: 72, y: 12), control2: CGPoint(x: 88, y: -34))
                    p.addQuadCurve(to: CGPoint(x: 94, y: 6), control: CGPoint(x: 113, y: -17))
                    p.addQuadCurve(to: CGPoint(x: 82, y: 29), control: CGPoint(x: 113, y: 17))
                    p.addQuadCurve(to: CGPoint(x: 44, y: 47), control: CGPoint(x: 88, y: 51))
                    p.closeSubpath()
                }
                mirrored(wing, .white)
                let feather = Path { p in
                    p.move(to: CGPoint(x: 49, y: 23))
                    p.addQuadCurve(to: CGPoint(x: 84, y: 9), control: CGPoint(x: 75, y: 21))
                    p.addQuadCurve(to: CGPoint(x: 48, y: 39), control: CGPoint(x: 77, y: 35))
                }
                paint(feather, accent.opacity(0.25), stroke: 0)
                paint(feather.applying(.init(scaleX: -1, y: 1)), accent.opacity(0.25), stroke: 0)
                return
            }
            if stage == .bright {
                let crown = Path { p in
                    p.move(to: CGPoint(x: -33, y: -74))
                    p.addLine(to: CGPoint(x: -41, y: -109))
                    p.addLine(to: CGPoint(x: -16, y: -95))
                    p.addLine(to: CGPoint(x: 0, y: -122))
                    p.addLine(to: CGPoint(x: 16, y: -95))
                    p.addLine(to: CGPoint(x: 41, y: -109))
                    p.addLine(to: CGPoint(x: 33, y: -74))
                    p.addQuadCurve(to: CGPoint(x: -33, y: -74), control: CGPoint(x: 0, y: -66))
                    p.closeSubpath()
                }
                paint(crown, Pop.yellow)
                for x in [-41, 0, 41] { dot(CGFloat(x), x == 0 ? -122 : -109, 5, gold) }
                dot(0, -87, 8, accent)
                dot(-2, -89, 2.5, .white, stroke: 0)
            } else {
                let leaf = Path { p in
                    p.move(to: CGPoint(x: 0, y: -82))
                    p.addQuadCurve(to: CGPoint(x: 39, y: -108), control: CGPoint(x: 0, y: -114))
                    p.addQuadCurve(to: CGPoint(x: 0, y: -82), control: CGPoint(x: 38, y: -78))
                    p.closeSubpath()
                }
                paint(leaf, Color(red: 0.49, green: 0.86, blue: 0.53))
                paint(leaf.applying(.init(scaleX: -1, y: 1)), Pop.colors[3])
                if stage == .blooming {
                    let count = 5 + index % 3
                    for i in 0..<count {
                        let angle = 2 * CGFloat.pi * CGFloat(i) / CGFloat(count)
                        dot(15 * sin(angle), -99 - 15 * cos(angle), 11, accent, stroke: 2.5)
                    }
                    dot(0, -99, 11, Pop.yellow)
                }
            }
            if stage == .blooming || stage == .bright {
                let bow = Path { p in
                    p.move(to: CGPoint(x: 0, y: 55))
                    p.addCurve(to: CGPoint(x: 37, y: 48), control1: CGPoint(x: 17, y: 46), control2: CGPoint(x: 32, y: 36))
                    p.addQuadCurve(to: CGPoint(x: 33, y: 77), control: CGPoint(x: 43, y: 68))
                    p.addQuadCurve(to: CGPoint(x: 0, y: 66), control: CGPoint(x: 23, y: 80))
                    p.closeSubpath()
                }
                mirrored(bow, stage == .bright ? gold : accent)
                dot(0, 60, 11, stage == .bright ? accent : Pop.yellow)
                dot(-3, 57, 3, .white, stroke: 0)
            }
        }.allowsHitTesting(false)
    }
}

/// A small, vector-drawn finger companion; scales cleanly on iPhone 8 and Dynamic Type layouts.
struct Companion: View {
    let index: Int
    var growthStage: CompanionGrowthStage = .seed
    var body: some View {
        GeometryReader { geo in
            let h = growthStage == .seed
                ? min(geo.size.height, geo.size.width * 1.05)
                : min(geo.size.height * 0.87, geo.size.width * 0.87)
            ZStack {
                Ellipse().fill(Pop.ink.opacity(0.12)).frame(width: h * 0.75, height: h * 0.09).offset(y: h * 0.43)
                if growthStage == .bright {
                    GrowthArt(stage: growthStage, index: index, behind: true).frame(width: h, height: h)
                }
                Capsule().fill(Pop.colors[index]).frame(width: h * 0.57, height: h * 0.86)
                    .overlay(Capsule().stroke(Pop.ink, lineWidth: max(1, h * 0.017)))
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
                if growthStage != .seed {
                    GrowthArt(stage: growthStage, index: index, behind: false).frame(width: h, height: h)
                }
            }.offset(y: growthStage == .seed ? 0 : h * 0.075)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel("相棒の" + Pop.names[index])
            .accessibilityValue(growthStage.title)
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
