import Foundation

extension Notification.Name {
    static let positiveStorageAvailable = Notification.Name("PositiveFinger.storageAvailable")
    static let positiveStorageUnavailable = Notification.Name("PositiveFinger.storageUnavailable")
    static let positiveExpressionDetected = Notification.Name("PositiveFinger.expressionDetected")
}

/// Called only for keyboard commits, never for the host app's send action.
final class PositiveKeyboardTracker {
    static let shared = PositiveKeyboardTracker()
    var sensitiveInputCheck: () -> Bool = { true }
    var consentCheck: () -> Bool = { PrivacyConsent.isAccepted() }
    var analyzer: PositiveExpressionAnalyzing = PositiveJudgeAdapter.shared
    private let store: PositiveActivityStore
    private let onFeedback: () -> Void
    private var lastFeedbackDate = Date.distantPast
    private var recent: [String: Date] = [:]
    private let salt = UUID().uuidString
    private var storeGeneration: String?
    private let idleDelayNanoseconds: UInt64
    @MainActor private var pendingText = ""
    @MainActor private var pendingTooLong = false
    @MainActor private var pendingTask: Task<Void, Never>?
    private static let sentenceEndings: Set<Character> = ["。", "！", "？", ".", "!", "?", "．"]
    private static let maximumPendingCharacters = 1024
    private static let compositionExpiryNanoseconds: UInt64 = 8_000_000_000

    init(store: PositiveActivityStore = .shared, idleDelayNanoseconds: UInt64 = 1_250_000_000, onFeedback: @escaping () -> Void = {
        NotificationCenter.default.post(name: .positiveExpressionDetected, object: nil)
    }) {
        self.store = store
        self.idleDelayNanoseconds = idleDelayNanoseconds
        self.onFeedback = onFeedback
    }

    /// Only locally committed fragments are retained, and only for the current sentence.
    @MainActor
    func appendCommittedText(_ text: String, hasUncommittedText: Bool = false) {
        guard consentCheck(), !sensitiveInputCheck() else {
            discardPendingText()
            return
        }
        for character in text {
            if character.isNewline || Self.sentenceEndings.contains(character) {
                finishPendingSentence()
            } else if !pendingTooLong {
                if pendingText.count < Self.maximumPendingCharacters {
                    pendingText.append(character)
                } else {
                    // A truncated sentence could make a positive prefix look like a full statement.
                    pendingText = ""
                    pendingTooLong = true
                }
            }
        }
        updateComposition(isActive: hasUncommittedText)
    }

    @MainActor
    func updateComposition(isActive: Bool) {
        pendingTask?.cancel()
        pendingTask = nil
        guard !pendingText.isEmpty || pendingTooLong else { return }
        guard consentCheck(), !sensitiveInputCheck() else {
            discardPendingText()
            return
        }

        // Uncommitted text may contain the rest of the sentence. Expire the prefix
        // instead of awarding points while that composition is still active.
        let delay = isActive ? Self.compositionExpiryNanoseconds : idleDelayNanoseconds
        pendingTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            if isActive {
                self?.discardPendingText()
            } else {
                self?.finishPendingSentence()
            }
        }
    }

    @MainActor
    func discardPendingText() {
        pendingTask?.cancel()
        pendingTask = nil
        pendingText = ""
        pendingTooLong = false
    }

    @MainActor
    private func finishPendingSentence() {
        let sentence = pendingText.trimmingCharacters(in: .whitespacesAndNewlines)
        discardPendingText()
        guard !sentence.isEmpty else { return }
        processCommittedText(sentence)
    }

    @discardableResult
    func processCommittedText(_ text: String, now: Date = Date()) -> Bool {
        guard consentCheck() else { return false }
        guard !sensitiveInputCheck() else { return false }
        let analysis = analyzer.analyze(text)
        guard analysis.isPositive else { return false }
        if let generation = try? store.snapshot(now: now).salt, generation != storeGeneration {
            recent.removeAll()
            lastFeedbackDate = .distantPast
            storeGeneration = generation
        }
        recent = recent.filter { (0..<30).contains(now.timeIntervalSince($0.value)) }
        let fingerprint = PositiveActivityStore.fingerprint(PositiveActivityStore.normalize(text), salt: salt)
        guard recent[fingerprint] == nil else { return false }
        // Full Access may be off. Feedback still works, but statistics never fall back
        // to an isolated store that the main app could not read.
        let recorded: Bool?
        do {
            recorded = try store.recordDetection(text: text, words: analysis.catalogWords ?? analysis.matchedWords, now: now)
            NotificationCenter.default.post(name: .positiveStorageAvailable, object: nil)
        }
        catch {
            recorded = nil
            NotificationCenter.default.post(name: .positiveStorageUnavailable, object: nil)
        }
        guard recorded != false else { return false }
        recent[fingerprint] = now
        let shouldShow = (try? store.claimFeedback(now: now))
            ?? (now.timeIntervalSince(lastFeedbackDate) >= PositiveActivityStore.Settings().feedbackInterval)
        if shouldShow {
            lastFeedbackDate = now
            onFeedback()
        }
        return true
    }
}
