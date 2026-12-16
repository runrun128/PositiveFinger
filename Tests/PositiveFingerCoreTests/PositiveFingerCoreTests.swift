import XCTest
@testable import PositiveFingerCore

final class PositiveFingerCoreTests: XCTestCase {
    func testPersonalWordBookAddsDistinctDetectionsAndSurvivesSyncRetries() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        try store.setCloudAccount("first")
        let tracker = PositiveKeyboardTracker(store: store)
        tracker.analyzer = PositiveEngine.shared
        tracker.consentCheck = { true }
        tracker.sensitiveInputCheck = { false }
        let now = Date()
        XCTAssertTrue(tracker.processCommittedText("ありがとう。", now: now))
        XCTAssertTrue(try store.snapshot().collectedWords.isEmpty)
        try store.setWordCollection(true)
        XCTAssertFalse(tracker.processCommittedText("楽しくない。", now: now))
        XCTAssertTrue(tracker.processCommittedText("今日はありがとう。", now: now))
        XCTAssertTrue(tracker.processCommittedText("またありがとう。", now: now))
        XCTAssertEqual(try store.snapshot().pendingWords, ["ありがとう"])
        XCTAssertEqual(try store.snapshot().balance, 0)
        let reloaded = PositiveActivityStore(directory: dir)
        try reloaded.acknowledgeWords(["ありがとう"], received: ["ありがとう", "嬉しい"], userID: "first")
        try reloaded.acknowledgeWords(["ありがとう"], received: ["ありがとう", "嬉しい"], userID: "first")
        XCTAssertEqual(try reloaded.snapshot().collectedWords, ["ありがとう", "嬉しい"])
        XCTAssertTrue(try reloaded.snapshot().pendingWords.isEmpty)
        try reloaded.setCloudAccount("second")
        try reloaded.acknowledgeWords([], received: ["嬉しい"], userID: "first")
        XCTAssertTrue(try reloaded.snapshot().collectedWords.isEmpty)
        XCTAssertFalse(try reloaded.snapshot().collectsWords)
    }

    func testRewardCapDuplicateAndAtomicDraw() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        let now = Date()
        XCTAssertThrowsError(try store.draw())
        _ = try store.recordDetection(text: "ありがとう", now: now)
        _ = try store.recordDetection(text: "ありがとう", now: now.addingTimeInterval(31))
        XCTAssertEqual(try store.snapshot(now: now.addingTimeInterval(31)).balance, 10)
        for i in 0..<30 { _ = try store.recordDetection(text: "ありがとう\(i)", now: now.addingTimeInterval(62 + Double(i) * 31)) }
        XCTAssertEqual(try store.snapshot(now: now.addingTimeInterval(1000)).balance, 100)
        DispatchQueue.concurrentPerform(iterations: 10) { _ in _ = try? PositiveActivityStore(directory: dir).draw() }
        let state = try store.snapshot()
        XCTAssertEqual(state.balance, 0)
        XCTAssertEqual(state.collection.values.reduce(0, +), 4)
        XCTAssertThrowsError(try store.equip("unknown"))
        try store.equip("momo")
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        _ = try store.recordDetection(text: "ありがとう", now: tomorrow)
        XCTAssertEqual(try store.snapshot(now: tomorrow).dailyEarned, 5)
    }

    func testPrivacyConsentPersistsVersionAndMigratesLegacyFlag() {
        let suite = "PositiveFingerConsentTests." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else {
            return XCTFail("テスト用のUserDefaultsを作成できませんでした")
        }
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertFalse(PrivacyConsent.isAccepted(in: defaults))
        XCTAssertEqual(PrivacyConsent.acceptedVersion(in: defaults), 0)

        defaults.set(true, forKey: PrivacyConsent.legacyKey)
        XCTAssertTrue(PrivacyConsent.isAccepted(in: defaults))
        XCTAssertEqual(PrivacyConsent.acceptedVersion(in: defaults), 1)

        defaults.set(false, forKey: PrivacyConsent.legacyKey)
        defaults.set(0, forKey: PrivacyConsent.versionKey)
        XCTAssertFalse(PrivacyConsent.isAccepted(in: defaults))

        let acceptedAt = Date(timeIntervalSince1970: 1_800_000_000)
        PrivacyConsent.accept(in: defaults, now: acceptedAt)
        XCTAssertTrue(PrivacyConsent.isAccepted(in: defaults))
        XCTAssertEqual(PrivacyConsent.acceptedVersion(in: defaults), PrivacyConsent.currentVersion)
        XCTAssertEqual(PrivacyConsent.acceptedAt(in: defaults)?.timeIntervalSince1970, acceptedAt.timeIntervalSince1970)
        XCTAssertTrue(defaults.bool(forKey: PrivacyConsent.legacyKey))
    }

    func testTrackerRejectsCommittedTextBeforeConsent() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        let tracker = PositiveKeyboardTracker(store: store)
        tracker.sensitiveInputCheck = { false }
        tracker.consentCheck = { false }

        XCTAssertFalse(tracker.processCommittedText("ありがとう"))
        XCTAssertEqual(try store.snapshot().detectionCount, 0)
        XCTAssertEqual(try store.snapshot().balance, 0)
    }

    func testNegatedExpressionsAreNotRewardCandidates() {
        for text in ["楽しくない", "嬉しくない", "好きじゃない", "ありがとうと言えなかった", "大丈夫ではない"] {
            XCTAssertFalse(PositiveEngine.shared.analyze(text).isPositive, text)
        }
        XCTAssertTrue(PositiveEngine.shared.analyze("好きじゃない。でもありがとう").isPositive)
    }

    func testExchangeAndQuestSurviveReloadAndNeverDoubleSpend() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        XCTAssertThrowsError(try store.exchange("sky"))
        XCTAssertThrowsError(try store.exchange("invalid"))
        XCTAssertThrowsError(try store.claimPracticeQuest())
        let now = Date()
        _ = try store.recordDetection(text: "before", now: now)
        try store.joinPracticeQuest()
        for i in 0..<5 { _ = try store.recordDetection(text: "expression\(i)", now: now.addingTimeInterval(Double(i + 1) * 31)) }
        try store.joinPracticeQuest()
        XCTAssertEqual(try store.snapshot().questProgress, 5)
        try store.claimPracticeQuest()
        XCTAssertThrowsError(try store.claimPracticeQuest())
        XCTAssertEqual(try store.snapshot().balance, 55)
        DispatchQueue.concurrentPerform(iterations: 10) { _ in _ = try? PositiveActivityStore(directory: dir).exchange("wordfriend") }
        let state = try PositiveActivityStore(directory: dir).snapshot()
        XCTAssertEqual(state.balance, 5)
        XCTAssertEqual(state.exchanges, ["wordfriend"])
        XCTAssertTrue(state.questClaimed)
        XCTAssertThrowsError(try store.exchange("wordfriend"))
    }

    func testSameExpressionEarnsAgainAfterInternalCooldownAcrossRestarts() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let now = Date()
        let first = PositiveActivityStore(directory: dir)
        _ = try first.recordDetection(text: "ありがとう", now: now)
        let second = PositiveActivityStore(directory: dir)
        _ = try second.recordDetection(text: "最高", now: now.addingTimeInterval(29))
        XCTAssertEqual(try second.snapshot(now: now.addingTimeInterval(29)).balance, 5)
        _ = try second.recordDetection(text: "ありがとう", now: now.addingTimeInterval(30))
        XCTAssertEqual(try second.snapshot(now: now.addingTimeInterval(30)).balance, 10)
        try second.updateSettings(.init(feedbackEnabled: true, feedbackInterval: 180))
        XCTAssertEqual(try second.snapshot().settings.feedbackInterval, 30)
    }

    #if DEBUG
    func testDebugPointsAndResetPreservePreferencesAndRefreshTracker() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        try store.updateSettings(.init(feedbackEnabled: false, feedbackInterval: 30))
        try store.debugAddPoints(100)
        XCTAssertEqual(try store.snapshot().balance, 100)
        XCTAssertEqual(try store.snapshot().dailyEarned, 0)
        XCTAssertThrowsError(try store.debugAddPoints(-100))
        try store.exchange("wordfriend")
        _ = try store.draw()
        try store.joinPracticeQuest()
        let tracker = PositiveKeyboardTracker(store: store)
        tracker.sensitiveInputCheck = { false }
        tracker.consentCheck = { true }
        let now = Date()
        XCTAssertTrue(tracker.processCommittedText("ありがとう", now: now))
        try store.debugResetProgress()
        let state = try PositiveActivityStore(directory: dir).snapshot()
        XCTAssertEqual(state.balance, 0)
        XCTAssertEqual(state.detectionCount, 0)
        XCTAssertTrue(state.collection.isEmpty)
        XCTAssertTrue(state.exchanges.isEmpty)
        XCTAssertFalse(state.questJoined)
        XCTAssertEqual(state.equipped, "momo")
        XCTAssertFalse(state.settings.feedbackEnabled)
        XCTAssertTrue(tracker.processCommittedText("ありがとう", now: now.addingTimeInterval(1)))
        XCTAssertEqual(try store.snapshot().balance, 5)
    }
    #endif

    func testCloudOutboxAndAuthoritativeWalletDoNotImportPrototypePoints() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        _ = try store.recordDetection(text: "ありがとう")
        try store.setCloudAccount("account-a")
        XCTAssertEqual(try store.snapshot().balance, 0)
        let now = Date().addingTimeInterval(31)
        _ = try store.recordDetection(text: "できた", now: now)
        var state = try store.snapshot(now: now)
        XCTAssertEqual(state.balance, 0)
        XCTAssertEqual(state.cloudEvents.count, 1)
        try store.applyCloudState(balance: 30, inventory: ["soda":2,"sky":1])
        try store.acknowledgeCloudEvent(state.cloudEvents[0])
        state = try store.snapshot(now: now)
        XCTAssertEqual(state.balance, 30)
        XCTAssertEqual(state.collection["soda"], 2)
        XCTAssertTrue(state.exchanges.contains("sky"))
        XCTAssertTrue(state.cloudEvents.isEmpty)
        try store.setCloudAccount("account-b")
        XCTAssertEqual(try store.snapshot().balance, 0)
        XCTAssertTrue(try store.snapshot().collection.isEmpty)
    }

    func testWidgetReadsCompanionAndTodaysCountFromSharedStore() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PositiveActivityStore(directory: directory)
        let now = Date()
        try store.applyCloudState(balance: 10, inventory: ["hana": 1], character: "hana")
        XCTAssertTrue(try store.recordDetection(text: "ありがとう", now: now))
        let url = directory.appendingPathComponent(PositiveWidgetState.pointsDirectory)
            .appendingPathComponent(PositiveWidgetState.pointsFilename)
        let state = try JSONDecoder().decode(PositiveWidgetState.self, from: Data(contentsOf: url))
        XCTAssertEqual(PositiveWidgetState.companionIDs[state.companionIndex], "hana")
        XCTAssertEqual(state.detectionCount(on: now), 1)
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: now))
        XCTAssertEqual(state.detectionCount(on: tomorrow), 0)
    }

    func testWidgetRefreshesOnCompanionSelectionAndCountMilestones() {
        XCTAssertTrue(PositiveWidgetState.shouldRefresh(previousCompanion: "momo", companion: "hana", previousCount: 4, count: 4))
        XCTAssertTrue(PositiveWidgetState.shouldRefresh(previousCompanion: "momo", companion: "momo", previousCount: 0, count: 1))
        XCTAssertFalse(PositiveWidgetState.shouldRefresh(previousCompanion: "momo", companion: "momo", previousCount: 1, count: 2))
        XCTAssertTrue(PositiveWidgetState.shouldRefresh(previousCompanion: "momo", companion: "momo", previousCount: 4, count: 5))
        XCTAssertTrue(PositiveWidgetState.shouldRefresh(previousCompanion: "momo", companion: "momo", previousCount: 5, count: 0))
    }

    func testErasingDetectionHistoryPreservesPointsAndPendingSync() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PositiveActivityStore(directory: directory)
        try store.setCloudAccount("test-account")
        XCTAssertTrue(try store.recordDetection(text: "ありがとう"))
        let before = try store.snapshot()
        XCTAssertEqual(before.detectionCount, 1)
        XCTAssertEqual(before.cloudEvents.count, 1)
        try store.eraseDetectionHistory()
        let after = try store.snapshot()
        XCTAssertEqual(after.detectionCount, 0)
        XCTAssertTrue(after.dailyCounts.isEmpty)
        XCTAssertTrue(after.recent.isEmpty)
        XCTAssertNotEqual(after.salt, before.salt)
        XCTAssertEqual(after.dailyEarned, before.dailyEarned)
        XCTAssertEqual(after.cloudEvents, before.cloudEvents)
    }

    func testAccountDeletionClearsLocalAccountDataButKeepsKeyboardPreferences() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        try store.updateSettings(.init(feedbackEnabled: false, feedbackInterval: 30))
        try store.setCloudAccount("account-a")
        _ = try store.recordDetection(text: "ありがとう")
        try store.applyCloudState(balance: 45, inventory: ["sky": 1, "soda": 2])

        try store.eraseAccountData()

        let state = try store.snapshot()
        XCTAssertNil(state.cloudUserID)
        XCTAssertEqual(state.balance, 0)
        XCTAssertEqual(state.detectionCount, 0)
        XCTAssertTrue(state.dailyCounts.isEmpty)
        XCTAssertTrue(state.ownedItems.isEmpty)
        XCTAssertTrue(state.collection.isEmpty)
        XCTAssertFalse(state.settings.feedbackEnabled)
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    func testLongestPhraseWinsAndRepeatedWordsCountOnce() {
        let result = PositiveEngine.shared.analyze("ありがとうございます。ありがとう！大好き、大好き")
        XCTAssertEqual(Set(result.matchedWords), Set(["ありがとうございます", "ありがとう", "大好き"]))
        XCTAssertEqual(PositiveEngine.shared.analyze("ありがとうありがとう").matchedWords, ["ありがとう"])
        XCTAssertFalse(PositiveEngine.shared.analyze("今日は雨です").isPositive)
        XCTAssertEqual(PositiveEngine.shared.analyze("好ありがとうき").matchedWords, ["ありがとう"])
    }

    func testDetectionPersistsAndDuplicateSurvivesRecreation() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = PositiveActivityStore(directory: directory)
        let now = Date()
        XCTAssertTrue(try first.recordDetection(text: "ありがとう", now: now))
        let second = PositiveActivityStore(directory: directory)
        XCTAssertFalse(try second.recordDetection(text: " ありがとう\n", now: now.addingTimeInterval(1)))
        XCTAssertTrue(try second.recordDetection(text: "すごい", now: now.addingTimeInterval(2)))
        XCTAssertFalse(try second.recordDetection(text: "ありがとう", now: now.addingTimeInterval(3)))
        XCTAssertTrue(try second.recordDetection(text: "ありがとう", now: now.addingTimeInterval(30)))
        let state = try first.snapshot(now: now.addingTimeInterval(30))
        XCTAssertEqual(state.detectionCount, 3)
        XCTAssertEqual(state.balance, 10)
        let json = try String(contentsOf: directory.appendingPathComponent("PositivePoints/points.json"))
        XCTAssertFalse(json.contains("ありがとう"))
        XCTAssertFalse(json.contains("すごい"))
        XCTAssertTrue(try first.snapshot(now: now.addingTimeInterval(61)).recent.isEmpty)
    }

    func testDailyCountsAndRetention() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PositiveActivityStore(directory: directory)
        let now = Date()
        let old = Calendar.current.date(byAdding: .day, value: -40, to: now)!
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        _ = try store.recordDetection(text: "ありがとう", now: old)
        _ = try store.recordDetection(text: "ありがとう", now: yesterday)
        _ = try store.recordDetection(text: "ありがとう", now: now)
        let state = try store.snapshot(now: now)
        XCTAssertEqual(state.detectionCount, 3)
        XCTAssertEqual(state.dailyCounts.count, 2)
        XCTAssertEqual(state.dailyCounts[PositiveActivityStore.dayKey(now)], 1)
        XCTAssertEqual(state.dailyCounts[PositiveActivityStore.dayKey(yesterday)], 1)
        XCTAssertNil(state.dailyCounts[PositiveActivityStore.dayKey(old)])
    }

    func testConcurrentInstancesDoNotLoseDetections() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        DispatchQueue.concurrentPerform(iterations: 20) { index in
            _ = try? PositiveActivityStore(directory: directory).recordDetection(text: "ありがとう\(index)")
        }
        XCTAssertEqual(try PositiveActivityStore(directory: directory).snapshot().detectionCount, 20)
    }

    func testPreviousPrototypeMigratesWithoutNewPointsOrInventedHistory() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let folder = directory.appendingPathComponent("PositivePoints")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = Data(#"{"totalPoints":25,"rewardedCount":3,"todayPoints":5,"day":"2026-10-21","salt":"legacy","recent":{}}"#.utf8)
        try data.write(to: folder.appendingPathComponent("points.json"))
        let store = PositiveActivityStore(directory: directory)
        var state = try store.snapshot()
        XCTAssertEqual(state.detectionCount, 3)
        XCTAssertEqual(state.legacyPoints, 25)
        XCTAssertTrue(state.dailyCounts.isEmpty)
        _ = try store.recordDetection(text: "ありがとう")
        state = try store.snapshot()
        XCTAssertEqual(state.detectionCount, 4)
        XCTAssertEqual(state.legacyPoints, 30)
    }

    func testFeedbackSettingsFrequencyAndSensitiveInput() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PositiveActivityStore(directory: directory)
        var feedbackCount = 0
        let tracker = PositiveKeyboardTracker(store: store) { feedbackCount += 1 }
        tracker.consentCheck = { true }
        let now = Date()
        // Missing host input traits fail closed before analysis or storage.
        XCTAssertFalse(tracker.processCommittedText("ありがとう", now: now))
        XCTAssertEqual(try store.snapshot().detectionCount, 0)
        tracker.sensitiveInputCheck = { false }
        XCTAssertTrue(tracker.processCommittedText("ありがとう", now: now))
        XCTAssertFalse(tracker.processCommittedText("ありがとう", now: now.addingTimeInterval(1)))
        XCTAssertTrue(tracker.processCommittedText("すごい", now: now.addingTimeInterval(2)))
        XCTAssertEqual(feedbackCount, 1)
        XCTAssertTrue(tracker.processCommittedText("大好き", now: now.addingTimeInterval(60)))
        XCTAssertEqual(feedbackCount, 2)
        try store.updateSettings(.init(feedbackEnabled: false, feedbackInterval: 30))
        XCTAssertTrue(tracker.processCommittedText("最高", now: now.addingTimeInterval(120)))
        XCTAssertEqual(feedbackCount, 2)
        XCTAssertEqual(try store.snapshot(now: now.addingTimeInterval(120)).detectionCount, 4)
        XCTAssertFalse(try PositiveActivityStore(directory: directory).snapshot().settings.feedbackEnabled)
        tracker.sensitiveInputCheck = { true }
        XCTAssertFalse(tracker.processCommittedText("ありがとう", now: now.addingTimeInterval(180)))
    }

    func testFeedbackIntervalSurvivesExtensionRecreation() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var feedbackCount = 0
        let now = Date()
        let first = PositiveKeyboardTracker(store: PositiveActivityStore(directory: directory)) { feedbackCount += 1 }
        first.consentCheck = { true }
        first.sensitiveInputCheck = { false }
        XCTAssertTrue(first.processCommittedText("ありがとう", now: now))
        let second = PositiveKeyboardTracker(store: PositiveActivityStore(directory: directory)) { feedbackCount += 1 }
        second.consentCheck = { true }
        second.sensitiveInputCheck = { false }
        XCTAssertTrue(second.processCommittedText("大好き", now: now.addingTimeInterval(10)))
        XCTAssertEqual(feedbackCount, 1)
        XCTAssertTrue(second.processCommittedText("最高", now: now.addingTimeInterval(60)))
        XCTAssertEqual(feedbackCount, 2)
    }

    func testFeedbackStillWorksWithoutSharedStorage() throws {
        let store = PositiveActivityStore(directory: nil)
        XCTAssertThrowsError(try store.recordDetection(text: "ありがとう"))
        var feedbackCount = 0
        let tracker = PositiveKeyboardTracker(store: store) { feedbackCount += 1 }
        tracker.consentCheck = { true }
        tracker.sensitiveInputCheck = { false }
        let now = Date()
        XCTAssertTrue(tracker.processCommittedText("ありがとう", now: now))
        XCTAssertFalse(tracker.processCommittedText("ありがとう", now: now.addingTimeInterval(1)))
        XCTAssertEqual(feedbackCount, 1)
    }
    func testOwnedCosmeticsRequireSelectionAndSurviveRestart() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        try store.setCloudAccount("account-a")
        try store.applyCloudState(balance: 100, inventory: ["sky": 1, "wordfriend": 1])
        XCTAssertEqual(try store.snapshot().selectedBackground, "paper")
        XCTAssertEqual(try store.snapshot().selectedTitle, "none")
        try store.applyCloudState(balance: 100, inventory: ["sky": 1, "wordfriend": 1], background: "sky", title: "wordfriend")
        let reopened = PositiveActivityStore(directory: dir)
        XCTAssertEqual(try reopened.snapshot().selectedBackground, "sky")
        XCTAssertEqual(try reopened.snapshot().selectedTitle, "wordfriend")
        try reopened.setCloudAccount("account-b")
        XCTAssertEqual(try reopened.snapshot().selectedBackground, "paper")
        XCTAssertEqual(try reopened.snapshot().selectedTitle, "none")
    }
    func testUnownedCosmeticsCannotBeAppliedFromCloudCache() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        try store.applyCloudState(balance: 10, inventory: [:], background: "sky", title: "wordfriend")
        XCTAssertEqual(try store.snapshot().selectedBackground, "paper")
        XCTAssertEqual(try store.snapshot().selectedTitle, "none")
    }

    func testCatalogOwnershipAndEquipmentSlotsMirrorCloud() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        try store.setCloudAccount("account-a")
        try store.applyCloudState(
            balance: 40,
            inventory: ["sky": 1, "wordfriend": 1, "soda": 2, "theme_soda": 1],
            background: "sky",
            title: "wordfriend",
            character: "soda",
            favorite: "soda",
            outfit: "sky",
            equippedTitle: "wordfriend",
            keyboardTheme: "theme_soda"
        )
        var state = try store.snapshot()
        XCTAssertEqual(state.equippedOutfit, "sky")
        XCTAssertEqual(state.selectedBackground, "sky")
        XCTAssertEqual(state.equippedTitle, "wordfriend")
        XCTAssertEqual(state.selectedTitle, "wordfriend")
        XCTAssertEqual(state.equippedCharacter, "soda")
        XCTAssertEqual(state.equipped, "soda")
        XCTAssertEqual(state.favoriteCharacter, "soda")
        XCTAssertEqual(state.equippedKeyboardTheme, "theme_soda")
        XCTAssertEqual(state.ownedItems, ["sky", "wordfriend", "soda", "theme_soda"])

        // Values that are not in the inventory fall back to the free defaults.
        try store.applyCloudState(balance: 40, inventory: ["sky": 1], character: "peach",
                                  favorite: "peach", outfit: "sunset", equippedTitle: "title_star",
                                  keyboardTheme: "night")
        state = try store.snapshot()
        XCTAssertEqual(state.equippedCharacter, "momo")
        XCTAssertEqual(state.favoriteCharacter, "momo")
        XCTAssertEqual(state.equippedOutfit, "paper")
        XCTAssertEqual(state.equippedTitle, "none")
        XCTAssertEqual(state.equippedKeyboardTheme, "default")
        XCTAssertEqual(state.ownedItems, ["sky"])
    }

    func testPositiveJudgeHandlesNegationContrastAndSarcasm() {
        let judge = PositiveJudgeEngine()
        XCTAssertTrue(judge.judge("今日は本当にありがとう").isPositive)
        XCTAssertFalse(judge.judge("全然嬉しくない").isPositive)
        XCTAssertFalse(judge.judge("楽しくない").isPositive)
        XCTAssertFalse(judge.judge("最高だけど最悪").isPositive)
        XCTAssertFalse(judge.judge("今日は雨です").isPositive)

        let sarcasm = judge.judge("最高なんて皮肉だ")
        XCTAssertTrue(sarcasm.isSarcasm)
        XCTAssertFalse(sarcasm.isPositive)
        XCTAssertFalse(sarcasm.reasons.isEmpty)
        XCTAssertTrue(sarcasm.reasonCategories.contains("marker"))
    }

    func testRustRewardsAndCatalog() {
        let adapter = PositiveJudgeAdapter()
        adapter.modeProvider = { .rust }
        XCTAssertTrue(adapter.analyze("不安じゃない").isPositive)
        XCTAssertEqual(adapter.analyze("不安じゃない").catalogWords, [])
        let thanks = adapter.analyze("ありがとう！")
        XCTAssertTrue(thanks.isPositive)
        XCTAssertTrue(thanks.catalogWords?.contains("ありがとう") == true)
        XCTAssertTrue(adapter.analyze("疲れたけど楽しかった").isPositive)
        for text in ["嬉しくない", "「最高」", "遅刻して「最高ですね」", "楽しかったけど疲れた", "今日は水曜日"] {
            let result = adapter.analyze(text)
            XCTAssertFalse(result.isPositive, text)
            XCTAssertEqual(result.catalogWords, [], text)
        }
    }

    func testJudgeAdapterModesAndLongTextFallback() {
        let adapter = PositiveJudgeAdapter()
        adapter.legacyAnalyzer = PositiveEngine.shared

        adapter.modeProvider = { .legacy }
        XCTAssertTrue(adapter.analyze("ありがとう").isPositive)
        XCTAssertNil(adapter.analyze("ありがとう").judgeLabel)

        adapter.modeProvider = { .v2 }
        XCTAssertTrue(adapter.analyze("今日は本当にありがとう").isPositive)
        XCTAssertNotNil(adapter.analyze("今日は本当にありがとう").judgeLabel)
        XCTAssertFalse(adapter.analyze("全然嬉しくない").isPositive)

        let long = String(repeating: "ありがとう。", count: 50)
        let fallback = adapter.analyze(long)
        XCTAssertTrue(fallback.isPositive)
        XCTAssertNil(fallback.judgeLabel, "200文字を超える入力はlegacyへ戻る")
    }

    @MainActor
    func testSplitSentenceIsJudgedBeforeAnyPointsAreAwarded() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PositiveActivityStore(directory: directory)
        let tracker = PositiveKeyboardTracker(store: store)
        let adapter = PositiveJudgeAdapter()
        adapter.modeProvider = { .v2 }
        tracker.analyzer = adapter
        tracker.consentCheck = { true }
        tracker.sensitiveInputCheck = { false }

        tracker.appendCommittedText("最高")
        XCTAssertEqual(try store.snapshot().balance, 0)
        tracker.appendCommittedText("だけど最悪")
        tracker.appendCommittedText("。")
        XCTAssertEqual(try store.snapshot().detectionCount, 0)

        tracker.appendCommittedText("ありが")
        tracker.appendCommittedText("とう\n")
        XCTAssertEqual(try store.snapshot().balance, 5)
        XCTAssertEqual(try store.snapshot().detectionCount, 1)
    }

    @MainActor
    func testStandaloneCommitIsJudgedWhenInputPauses() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PositiveActivityStore(directory: directory)
        let feedback = expectation(description: "Standalone commit reaches the judge")
        let tracker = PositiveKeyboardTracker(store: store, idleDelayNanoseconds: 20_000_000) {
            feedback.fulfill()
        }
        let adapter = PositiveJudgeAdapter()
        adapter.modeProvider = { .v2 }
        tracker.analyzer = adapter
        tracker.consentCheck = { true }
        tracker.sensitiveInputCheck = { false }

        tracker.appendCommittedText("ありがとう")
        XCTAssertEqual(try store.snapshot().balance, 0)
        await fulfillment(of: [feedback], timeout: 2)
        XCTAssertEqual(try store.snapshot().balance, 5)
    }

    @MainActor
    func testActiveCompositionAndFieldChangesPreventStaleRewards() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PositiveActivityStore(directory: directory)
        let tracker = PositiveKeyboardTracker(store: store, idleDelayNanoseconds: 10_000_000)
        tracker.consentCheck = { true }
        var sensitive = false
        tracker.sensitiveInputCheck = { sensitive }

        tracker.appendCommittedText("最高")
        tracker.updateComposition(isActive: true)
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(try store.snapshot().detectionCount, 0)

        tracker.discardPendingText()
        tracker.appendCommittedText("ありがとう")
        sensitive = true
        tracker.appendCommittedText("。")
        sensitive = false
        tracker.appendCommittedText("。")
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(try store.snapshot().balance, 0)
    }

    func testNewCharactersKeepTheirIdsAndMomIsTheStarter() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        try store.setCloudAccount("account-a")
        try store.applyCloudState(balance: 0, inventory: ["sora": 1], character: "sora", favorite: "sora")
        var state = try store.snapshot()
        XCTAssertEqual(state.equippedCharacter, "sora")
        XCTAssertEqual(state.favoriteCharacter, "sora")
        XCTAssertTrue(PositiveActivityStore.characters.contains("sora"))
        XCTAssertTrue(PositiveActivityStore.characters.contains("mochi"))
        XCTAssertEqual(PositiveActivityStore.characters.count, 20)
        XCTAssertEqual(PositiveActivityStore.newCharacters.count, 10)
        XCTAssertEqual(PositiveWidgetState.companionIDs.last, "niji")
        try store.applyCloudState(balance: 0, inventory: ["niji": 1], character: "niji", favorite: "niji")
        XCTAssertEqual(try store.snapshot().equippedCharacter, "niji")
        XCTAssertFalse(PositiveActivityStore.characters.contains("poji"))
        try store.setCloudAccount("account-b")
        try store.applyCloudState(balance: 0, inventory: [:], character: "sora", favorite: "sora")
        state = try store.snapshot()
        XCTAssertEqual(state.equippedCharacter, "momo")
        try store.equip("momo")
        state = try store.snapshot()
        XCTAssertEqual(state.equipped, "momo")
        XCTAssertThrowsError(try store.equip("hana"))
    }

    func testPraiseMessagesAreGentleAndUseTheRequestedPhrase() {
        XCTAssertEqual(PositivePraise.messages.first, "日々、ポジティブに頑張ったね🎵えらいぞっ！")
        XCTAssertGreaterThanOrEqual(PositivePraise.messages.count, 10)
        XCTAssertEqual(PositivePraise.message(for: 0), PositivePraise.messages[0])
        XCTAssertEqual(PositivePraise.message(for: 1), PositivePraise.messages[1])
        XCTAssertFalse(PositivePraise.message(for: -3).isEmpty)
        XCTAssertTrue(PositivePraise.mvpMessage(name: "もも", points: 30).contains("もも"))
        XCTAssertTrue(PositivePraise.roomMessage(name: "もも", place: 1).contains("もも"))
    }

    func testLegacySnapshotMigratesSlotsAndExchangeAddsOwnership() throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PositiveActivityStore(directory: dir)
        try store.setCloudAccount("account-a")
        try store.applyCloudState(balance: 60, inventory: [:])
        try store.exchange("wordfriend")
        var state = try store.snapshot()
        XCTAssertEqual(state.balance, 10)
        XCTAssertTrue(state.ownedItems.contains("wordfriend"))
        XCTAssertTrue(state.exchanges.contains("wordfriend"))
        XCTAssertThrowsError(try store.equip("soda"))
        state = try store.snapshot()
        XCTAssertEqual(state.equippedCharacter, "momo")
    }

}
