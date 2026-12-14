import Foundation
import CryptoKit
import Darwin
#if os(iOS)
import WidgetKit
#endif

/// Shared aggregates and preferences. Entered text never leaves transient memory.
final class PositiveActivityStore {
    static let appGroupID = PositiveWidgetState.appGroupID
    static let shared = PositiveActivityStore()

    struct Settings: Codable, Equatable {
        var feedbackEnabled = true
        var feedbackInterval: TimeInterval = 30
    }

    struct Snapshot: Codable {
        var detectionCount = 0
        var dailyCounts: [String: Int] = [:]
        var settings = Settings()
        // Existing prototype balance migrates into the local reward wallet.
        var lastFeedbackDate: Date?
        var legacyPoints = 0
        var salt = UUID().uuidString
        var recent: [String: Date] = [:]
        var rewardDay = ""
        var rewardHashes: Set<String> = []
        var dailyEarned = 0
        var collection: [String: Int] = [:]
        var equipped = "momo"
        var selectedBackground = "paper"
        var selectedTitle = "none"
        var balance: Int { legacyPoints }
        var lastRewardDate: Date?
        var cloudUserID: String?
        var cloudEvents: [String] = []
        var collectsWords = false
        var collectedWords: Set<String> = []
        var pendingWords: Set<String> = []
        var exchanges: Set<String> = []
        var questJoined = false
        var questStartCount = 0
        var questProgress = 0
        var questClaimed = false
        // v0.4 catalog ownership and equipment slots.
        var ownedItems: Set<String> = []
        var equippedCharacter = "momo"
        var favoriteCharacter = "momo"
        var equippedOutfit = "paper"
        var equippedTitle = "none"
        var equippedKeyboardTheme = "default"
        var recentAcquisitions: [Acquisition] = []

        struct Acquisition: Codable, Identifiable, Equatable {
            var id = UUID()
            var itemID: String
            var kind: String
            var amount: Int
            var date: Date
        }

        init() {}
        enum CodingKeys: String, CodingKey {
            case detectionCount, dailyCounts, settings, salt, recent, rewardedCount, lastFeedbackDate
            case cloudUserID, cloudEvents, selectedBackground, selectedTitle
            case collectsWords, collectedWords, pendingWords
            case lastRewardDate
            case rewardDay, rewardHashes, dailyEarned, collection, equipped, exchanges, questJoined, questStartCount, questProgress, questClaimed
            case ownedItems, equippedCharacter, favoriteCharacter, equippedOutfit, equippedTitle, equippedKeyboardTheme, recentAcquisitions
            case legacyPoints = "totalPoints"
        }
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            detectionCount = try values.decodeIfPresent(Int.self, forKey: .detectionCount)
                ?? values.decodeIfPresent(Int.self, forKey: .rewardedCount) ?? 0
            dailyCounts = try values.decodeIfPresent([String: Int].self, forKey: .dailyCounts) ?? [:]
            settings = try values.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
            lastFeedbackDate = try values.decodeIfPresent(Date.self, forKey: .lastFeedbackDate)
            legacyPoints = try values.decodeIfPresent(Int.self, forKey: .legacyPoints) ?? 0
            salt = try values.decodeIfPresent(String.self, forKey: .salt) ?? UUID().uuidString
            recent = try values.decodeIfPresent([String: Date].self, forKey: .recent) ?? [:]
            cloudUserID = try values.decodeIfPresent(String.self, forKey: .cloudUserID)
            cloudEvents = try values.decodeIfPresent([String].self, forKey: .cloudEvents) ?? []
            collectsWords = try values.decodeIfPresent(Bool.self, forKey: .collectsWords) ?? false
            collectedWords = try values.decodeIfPresent(Set<String>.self, forKey: .collectedWords) ?? []
            pendingWords = try values.decodeIfPresent(Set<String>.self, forKey: .pendingWords) ?? []
            lastRewardDate = try values.decodeIfPresent(Date.self, forKey: .lastRewardDate)
            rewardDay = try values.decodeIfPresent(String.self, forKey: .rewardDay) ?? ""
            rewardHashes = try values.decodeIfPresent(Set<String>.self, forKey: .rewardHashes) ?? []
            dailyEarned = try values.decodeIfPresent(Int.self, forKey: .dailyEarned) ?? 0
            collection = try values.decodeIfPresent([String: Int].self, forKey: .collection) ?? [:]
            equipped = try values.decodeIfPresent(String.self, forKey: .equipped) ?? "momo"
            selectedBackground = try values.decodeIfPresent(String.self, forKey: .selectedBackground) ?? "paper"
            selectedTitle = try values.decodeIfPresent(String.self, forKey: .selectedTitle) ?? "none"
            exchanges = try values.decodeIfPresent(Set<String>.self, forKey: .exchanges) ?? []
            questJoined = try values.decodeIfPresent(Bool.self, forKey: .questJoined) ?? false
            questStartCount = try values.decodeIfPresent(Int.self, forKey: .questStartCount) ?? 0
            questProgress = try values.decodeIfPresent(Int.self, forKey: .questProgress) ?? 0
            questClaimed = try values.decodeIfPresent(Bool.self, forKey: .questClaimed) ?? false

            let decodedItems = try values.decodeIfPresent(Set<String>.self, forKey: .ownedItems) ?? []
            ownedItems = decodedItems.isEmpty ? Set(collection.keys).union(exchanges) : decodedItems
            equippedCharacter = try values.decodeIfPresent(String.self, forKey: .equippedCharacter) ?? equipped
            favoriteCharacter = try values.decodeIfPresent(String.self, forKey: .favoriteCharacter) ?? equippedCharacter
            equippedOutfit = try values.decodeIfPresent(String.self, forKey: .equippedOutfit) ?? selectedBackground
            equippedTitle = try values.decodeIfPresent(String.self, forKey: .equippedTitle) ?? selectedTitle
            equippedKeyboardTheme = try values.decodeIfPresent(String.self, forKey: .equippedKeyboardTheme) ?? "default"
            recentAcquisitions = try values.decodeIfPresent([Acquisition].self, forKey: .recentAcquisitions) ?? []
        }
        func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(detectionCount, forKey: .detectionCount)
            try values.encode(dailyCounts, forKey: .dailyCounts)
            try values.encode(settings, forKey: .settings)
            try values.encodeIfPresent(lastFeedbackDate, forKey: .lastFeedbackDate)
            try values.encode(legacyPoints, forKey: .legacyPoints)
            try values.encode(salt, forKey: .salt)
            try values.encode(recent, forKey: .recent)
            try values.encodeIfPresent(cloudUserID, forKey: .cloudUserID)
            try values.encode(cloudEvents, forKey: .cloudEvents)
            try values.encode(collectsWords, forKey: .collectsWords)
            try values.encode(collectedWords, forKey: .collectedWords)
            try values.encode(pendingWords, forKey: .pendingWords)
            try values.encodeIfPresent(lastRewardDate, forKey: .lastRewardDate)
            try values.encode(rewardDay, forKey: .rewardDay)
            try values.encode(rewardHashes, forKey: .rewardHashes)
            try values.encode(dailyEarned, forKey: .dailyEarned)
            try values.encode(collection, forKey: .collection)
            try values.encode(equipped, forKey: .equipped)
            try values.encode(selectedBackground, forKey: .selectedBackground)
            try values.encode(selectedTitle, forKey: .selectedTitle)
            try values.encode(exchanges, forKey: .exchanges)
            try values.encode(questJoined, forKey: .questJoined)
            try values.encode(questStartCount, forKey: .questStartCount)
            try values.encode(questProgress, forKey: .questProgress)
            try values.encode(questClaimed, forKey: .questClaimed)
            try values.encode(ownedItems, forKey: .ownedItems)
            try values.encode(equippedCharacter, forKey: .equippedCharacter)
            try values.encode(favoriteCharacter, forKey: .favoriteCharacter)
            try values.encode(equippedOutfit, forKey: .equippedOutfit)
            try values.encode(equippedTitle, forKey: .equippedTitle)
            try values.encode(equippedKeyboardTheme, forKey: .equippedKeyboardTheme)
            try values.encode(recentAcquisitions, forKey: .recentAcquisitions)
        }
    }
    enum StoreError: Error { case unavailable, lockFailed, insufficientPoints, lockedCharacter, invalidReward, alreadyOwned, questNotReady }
    static let drawCost = 25
    static let characters = PositiveWidgetState.companionIDs
    /// Characters added after the first release; used for NEW badges and the gacha lineup.
    static let newCharacters = Set(characters.dropFirst(10))
    /// Starter companions are available without an inventory row.
    static let freeCharacters: Set<String> = ["momo"]

    #if DEBUG
    /// Prototype-only helpers are absent from Release builds.
    func debugAddPoints(_ amount: Int) throws {
        guard [100, 1000, 10000].contains(amount) else { throw StoreError.invalidReward }
        try transaction { state in
            state.legacyPoints = min(1_000_000, state.balance + amount)
        }
    }

    func debugResetProgress() throws {
        try transaction { state in
            let settings = state.settings
            state = Snapshot()
            state.settings = settings
        }
    }
    #endif

    static let exchangeCosts = ["sky": 100, "wordfriend": 50]

    func exchange(_ id: String) throws {
        try transaction { state in
            guard let cost = Self.exchangeCosts[id] else { throw StoreError.invalidReward }
            guard !state.exchanges.contains(id) else { throw StoreError.alreadyOwned }
            guard state.balance >= cost else { throw StoreError.insufficientPoints }
            state.legacyPoints -= cost
            state.exchanges.insert(id)
            state.ownedItems.insert(id)
        }
    }

    func joinPracticeQuest() throws {
        try transaction { state in
            guard !state.questJoined else { return }
            state.questJoined = true
            state.questStartCount = state.detectionCount
        }
    }

    func claimPracticeQuest() throws {
        try transaction { state in
            guard state.questJoined, state.questProgress >= 5, !state.questClaimed else { throw StoreError.questNotReady }
            state.legacyPoints += 25
            state.questClaimed = true
        }
    }

    /// Equal probability, no purchases; spend and grant under the same file lock.
    func draw() throws -> String {
        try transaction { state in
            guard state.legacyPoints >= Self.drawCost else { return nil as String? }
            let character = Self.characters.randomElement()!
            state.legacyPoints -= Self.drawCost
            state.collection[character, default: 0] += 1
            state.ownedItems.insert(character)
            return character
        }.unwrapDraw()
    }

    func equip(_ character: String) throws {
        let valid = try transaction { state in
            guard Self.freeCharacters.contains(character) || state.collection[character, default: 0] > 0 else { return false }
            state.equipped = character
            state.equippedCharacter = character
            return true
        }
        if !valid { throw StoreError.lockedCharacter }
    }
    private let directoryProvider: () -> URL?
    private let mutex = NSLock()

    init() {
        // Resolve after Full Access changes, rather than caching an unavailable container forever.
        self.directoryProvider = {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID)?
                .appendingPathComponent(PositiveWidgetState.pointsDirectory, isDirectory: true)
        }
    }

    init(directory: URL?) {
        self.directoryProvider = { directory?.appendingPathComponent(PositiveWidgetState.pointsDirectory, isDirectory: true) }
    }

    func setCloudAccount(_ id: String?) throws {
        try transaction { state in
            if state.cloudUserID != id {
                state.cloudUserID = id
                state.cloudEvents = []
                state.collectsWords = false
                state.collectedWords = []
                state.pendingWords = []
                state.dailyEarned = 0; state.lastRewardDate = nil; state.recent = [:]
                // Do not import debug/prototype balances into a server wallet.
                state.legacyPoints = 0
                state.collection = [:]; state.exchanges = []; state.equipped = "momo"
                state.selectedBackground = "paper"; state.selectedTitle = "none"
                state.ownedItems = []
                state.equippedCharacter = "momo"; state.favoriteCharacter = "momo"
                state.equippedOutfit = "paper"; state.equippedTitle = "none"
                state.equippedKeyboardTheme = "default"
                state.recentAcquisitions = []
            }
        }
    }

    /// Clears the local detection chart and duplicate fingerprints without changing rewards.
    func eraseDetectionHistory() throws {
        try transaction { state in
            state.detectionCount = 0
            state.dailyCounts.removeAll()
            state.recent.removeAll()
            state.salt = UUID().uuidString
        }
    }

    /// Removes local account-derived activity after a successful server-side account deletion.
    /// Keyboard preferences stay on this device, while counts, hashes, points and ownership do not.
    func eraseAccountData() throws {
        try transaction { state in
            let settings = state.settings
            state = Snapshot()
            state.settings = settings
        }
    }

    func acknowledgeCloudEvent(_ id: String) throws {
        try transaction { $0.cloudEvents.removeAll { $0 == id } }
    }

    /// Mirrors the server-authoritative profile. Ownership is derived from the inventory,
    /// so an item that was never purchased cannot be applied from a stale local cache.
    func applyCloudState(
        balance: Int,
        inventory: [String:Int],
        background: String = "paper",
        title: String = "none",
        character: String = "momo",
        favorite: String? = nil,
        outfit: String? = nil,
        equippedTitle: String? = nil,
        keyboardTheme: String = "default"
    ) throws {
        try transaction { state in
            state.legacyPoints = max(0,balance)
            let owned = Set(inventory.keys)
            state.ownedItems = owned
            state.collection = inventory.filter { Self.characters.contains($0.key) }
            state.exchanges = Set(inventory.keys.filter { Self.exchangeCosts[$0] != nil })

            let nextCharacter = (Self.freeCharacters.contains(character) || owned.contains(character)) ? character : "momo"
            state.equipped = nextCharacter
            state.equippedCharacter = nextCharacter
            let requestedFavorite = favorite ?? nextCharacter
            state.favoriteCharacter = (Self.freeCharacters.contains(requestedFavorite) || owned.contains(requestedFavorite)) ? requestedFavorite : nextCharacter

            let requestedOutfit = outfit ?? background
            let nextOutfit = (requestedOutfit == "paper" || owned.contains(requestedOutfit)) ? requestedOutfit : "paper"
            state.selectedBackground = nextOutfit
            state.equippedOutfit = nextOutfit

            let requestedTitle = equippedTitle ?? title
            let nextTitle = (requestedTitle == "none" || owned.contains(requestedTitle)) ? requestedTitle : "none"
            state.selectedTitle = nextTitle
            state.equippedTitle = nextTitle

            state.equippedKeyboardTheme = (keyboardTheme == "default" || owned.contains(keyboardTheme)) ? keyboardTheme : "default"

            if state.equipped != "momo", state.collection[state.equipped, default: 0] == 0 { state.equipped = "momo" }
        }
    }

    func snapshot(now: Date = Date()) throws -> Snapshot {
        try transaction(now: now) { $0 }
    }

    func updateSettings(_ settings: Settings) throws {
        try transaction { state in
            state.settings.feedbackEnabled = settings.feedbackEnabled
            state.settings.feedbackInterval = 30
        }
    }

    func setWordCollection(_ enabled: Bool) throws {
        try transaction { state in
            guard state.cloudUserID != nil else { return }
            state.collectsWords = enabled
        }
    }

    func acknowledgeWords(_ sent: [String], received: [String], userID: String) throws {
        try transaction { state in
            guard state.cloudUserID == userID, state.collectsWords else { return }
            state.collectedWords.formUnion(received)
            state.pendingWords.subtract(sent)
        }
    }

    /// One committed expression is one detection; repeated text is ignored for 30 seconds.
    func recordDetection(text: String, words: [String] = [], now: Date = Date()) throws -> Bool {
        let normalized = Self.normalize(text)
        guard !normalized.isEmpty else { return false }
        return try transaction(now: now) { state in
            let digest = Self.fingerprint(normalized, salt: state.salt)
            guard state.recent[digest] == nil else { return false }
            state.detectionCount += 1
            state.dailyCounts[Self.dayKey(now), default: 0] += 1
            state.recent[digest] = now
            if state.collectsWords, state.cloudUserID != nil {
                for word in words where state.collectedWords.insert(word).inserted {
                    state.pendingWords.insert(word)
                }
            }
            if state.dailyEarned < 100, state.lastRewardDate.map({ now.timeIntervalSince($0) >= 30 }) ?? true {
                state.lastRewardDate = now
                if state.cloudUserID == nil { state.legacyPoints += 5 }
                else if state.cloudEvents.count < 100 { state.cloudEvents.append(UUID().uuidString) }
                state.dailyEarned += 5
                if state.questJoined, !state.questClaimed { state.questProgress = min(5, state.questProgress + 1) }
            }
            return true
        }
    }

    /// Reserve the feedback slot atomically, including across keyboard restarts.
    func claimFeedback(now: Date = Date()) throws -> Bool {
        try transaction(now: now) { state in
            guard state.settings.feedbackEnabled else { return false }
            if let previous = state.lastFeedbackDate,
               now.timeIntervalSince(previous) < 30 { return false }
            state.lastFeedbackDate = now
            return true
        }
    }

    static func normalize(_ text: String) -> String {
        text.precomposedStringWithCompatibilityMapping
            .components(separatedBy: .whitespacesAndNewlines).joined()
    }

    static func fingerprint(_ text: String, salt: String) -> String {
        SHA256.hash(data: Data((salt + text).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func dayKey(_ date: Date) -> String {
        PositiveWidgetState.dayKey(date)
    }

    private func transaction<T>(now: Date = Date(), _ body: (inout Snapshot) throws -> T) throws -> T {
        #if os(iOS)
        var refreshWidget = false
        defer {
            if refreshWidget { WidgetCenter.shared.reloadTimelines(ofKind: PositiveWidgetState.widgetKind) }
        }
        #endif
        mutex.lock()
        defer { mutex.unlock() }
        guard let directory = directoryProvider() else { throw StoreError.unavailable }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let descriptor = open(directory.appendingPathComponent("points.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw StoreError.lockFailed }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw StoreError.lockFailed }
        defer { flock(descriptor, LOCK_UN) }
        let url = directory.appendingPathComponent(PositiveWidgetState.pointsFilename)
        var state: Snapshot
        if FileManager.default.fileExists(atPath: url.path) {
            state = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: url))
        } else {
            state = Snapshot()
        }
        if state.rewardDay != Self.dayKey(now) {
            state.rewardDay = Self.dayKey(now)
            state.rewardHashes = []
            state.dailyEarned = 0
        }
        state.settings.feedbackInterval = 30
        state.rewardHashes = []
        state.recent = state.recent.filter { (0..<30).contains(now.timeIntervalSince($0.value)) }
        let oldest = Calendar.current.date(byAdding: .day, value: -29, to: now) ?? now
        let firstDay = Self.dayKey(oldest)
        let lastDay = Self.dayKey(now)
        state.dailyCounts = state.dailyCounts.filter { $0.key >= firstDay && $0.key <= lastDay }
        #if os(iOS)
        let previousCompanion = state.equipped
        let previousCount = state.dailyCounts[lastDay, default: 0]
        #endif
        let result = try body(&state)
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
        #if os(iOS)
        refreshWidget = PositiveWidgetState.shouldRefresh(
            previousCompanion: previousCompanion, companion: state.equipped,
            previousCount: previousCount, count: state.dailyCounts[lastDay, default: 0]
        )
        #endif
        return result
    }
}

private extension Optional where Wrapped == String {
    func unwrapDraw() throws -> String {
        guard let value = self else { throw PositiveActivityStore.StoreError.insufficientPoints }
        return value
    }
}

/// Short messages shared by the app and the keyboard extension.
enum PositivePraise {
    static let messages = [
        "日々、ポジティブに頑張ったね🎵えらいぞっ！",
        "そのことば、いいね！今日もえらい！",
        "ことばが、ちょっとした光になってるよ✨",
        "今日も来てくれてありがとう。無理せずいこう。",
        "小さな前向き、ちゃんと積み重なってるよ🌱",
        "あなたのペースで、今日も一歩。",
        "その調子！ことばって、けっこういいものだね。",
        "よく気づいたね。えらいぞっ！",
        "あったかいことばを、ありがとう。",
        "今日のあなたに、小さな花丸🌸",
        "前向きなことば、いいね！",
        "ポジティブフィンガー、今日もいい感じ！"
    ]

    static func message(for seed: Int) -> String {
        guard !messages.isEmpty else { return "" }
        return messages[abs(seed) % messages.count]
    }

    static func random() -> String {
        messages.randomElement() ?? "今日もえらいぞっ！"
    }

    /// Deterministic, gentle message for the prototype room ranking.
    static func roomMessage(name: String, place: Int) -> String {
        let seed = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        let templates = [
            "\(name)さん、今日もことばを届けてくれてありがとう！",
            "\(name)さんの前向きなことばに、元気をもらいました🌱",
            "\(name)さん、\(place)位おめでとう！えらいぞっ！",
            "\(name)さんのペースが、いちばん素敵です。"
        ]
        return templates[seed % templates.count]
    }

    static func mvpMessage(name: String, points: Int) -> String {
        "今日のMVPは\(name)さん！\(points) ptのことばを届けてくれました。ありがとう🎉"
    }
}
