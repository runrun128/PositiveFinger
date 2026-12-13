import SwiftUI
import WidgetKit

private struct CompanionEntry: TimelineEntry {
    let date: Date
    let companionIndex: Int
    let count: Int
}

private struct CompanionProvider: TimelineProvider {
    func placeholder(in context: Context) -> CompanionEntry {
        CompanionEntry(date: Date(), companionIndex: 0, count: 3)
    }

    func getSnapshot(in context: Context, completion: @escaping (CompanionEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CompanionEntry>) -> Void) {
        let now = Date()
        let entry = entry(at: now)
        let nextCheck = now.addingTimeInterval(20 * 60)
        let localMidnight = Calendar.current.dateInterval(of: .day, for: now)?.end ?? nextCheck
        let wordMidnight = PositiveWordBook.calendar.dateInterval(of: .day, for: now)?.end ?? nextCheck
        completion(Timeline(entries: [entry], policy: .after(min(nextCheck, localMidnight, wordMidnight))))
    }

    private func entry(at date: Date) -> CompanionEntry {
        let state: PositiveWidgetState?
        if let file = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: PositiveWidgetState.appGroupID)?
            .appendingPathComponent(PositiveWidgetState.pointsDirectory, isDirectory: true)
            .appendingPathComponent(PositiveWidgetState.pointsFilename),
           let data = try? Data(contentsOf: file) {
            state = try? JSONDecoder().decode(PositiveWidgetState.self, from: data)
        } else {
            state = nil
        }
        return CompanionEntry(date: date, companionIndex: state?.companionIndex ?? 0,
                              count: state?.detectionCount(on: date) ?? 0)
    }
}

@main
struct PositiveFingerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PositiveWidgetState.widgetKind, provider: CompanionProvider()) { entry in
            CompanionWidgetView(entry: entry)
        }
        .configurationDisplayName("ポジティブフィンガーの相棒")
        .description("相棒と今日の検出回数を表示します。中サイズでは、きょうの一語も見られます。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct CompanionWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CompanionEntry

    private var word: PositiveWordEntry { PositiveWordBook.word(on: entry.date) }
    private var accent: Color { Pop.colors[entry.companionIndex] }

    var body: some View {
        Group {
            if family == .systemMedium {
                HStack(spacing: 14) {
                    companion.frame(maxWidth: 112)
                    Divider()
                    VStack(alignment: .leading, spacing: 5) {
                        Label("きょうの一語", systemImage: "text.book.closed")
                            .font(.caption2.weight(.bold))
                        Text(word.word).font(.headline.weight(.black)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(word.note).font(.caption2).lineLimit(2)
                        Spacer(minLength: 4)
                        count
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
            } else {
                VStack(spacing: 2) {
                    companion
                    count
                }
                .padding(10)
            }
        }
        .foregroundStyle(Pop.ink)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [accent.opacity(0.32), Pop.paper], startPoint: .topLeading, endPoint: .bottomTrailing)
                .background(.white)
        }
        .widgetURL(PositiveWidgetState.companionURL)
    }

    private var companion: some View {
        VStack(spacing: 0) {
            Companion(index: entry.companionIndex).accessibilityHidden(true)
            Text(Pop.names[entry.companionIndex]).font(.subheadline.weight(.heavy)).lineLimit(1)
                .accessibilityLabel("相棒の" + Pop.names[entry.companionIndex])
        }
        .frame(maxWidth: .infinity)
    }

    private var count: some View {
        Label {
            Text("今日の検出 \(entry.count)回")
                .font(.caption2.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        } icon: {
            Image(systemName: "bubble.left.fill")
        }
        .padding(.vertical, 3).padding(.horizontal, 7)
        .background(.white.opacity(0.65), in: Capsule())
    }
}
