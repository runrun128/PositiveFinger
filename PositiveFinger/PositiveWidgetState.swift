import Foundation

/// The widget reads only the display fields from the shared, atomically written store.
struct PositiveWidgetState: Decodable {
    static let appGroupID = "group.jp.nichinan.PositiveFinger"
    static let pointsDirectory = "PositivePoints"
    static let pointsFilename = "points.json"
    static let widgetKind = "PositiveFingerCompanion"
    static let companionURL = URL(string: "positivefinger://home/companions")!
    static let companionIDs = ["momo", "soda", "lemon", "mint", "lilac", "peach", "sora", "hana", "yuzu", "mochi", "komugi", "anko", "shizuku", "azuki", "kohaku", "fuwa", "tsukimi", "hotaru", "hoshino", "niji"]

    let equipped: String?
    let dailyCounts: [String: Int]?

    var companionIndex: Int {
        Self.companionIDs.firstIndex(of: equipped ?? "") ?? 0
    }

    func detectionCount(on date: Date) -> Int {
        max(0, dailyCounts?[Self.dayKey(date)] ?? 0)
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func shouldRefresh(previousCompanion: String, companion: String, previousCount: Int, count: Int) -> Bool {
        if previousCompanion != companion { return true }
        guard previousCount != count else { return false }
        return previousCount == 0 || count == 0 || count / 5 != previousCount / 5
    }
}
