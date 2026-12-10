import Foundation

/// Versioned privacy consent shared by the app and the keyboard extension.
/// Only the consent version and acceptance date are stored; no entered text.
enum PrivacyConsent {
    /// Increment only when the policy changes in a way that requires re-consent.
    static let currentVersion = 1

    static let versionKey = "pf_privacy_consent_version"
    static let acceptedAtKey = "pf_privacy_consent_accepted_at"
    /// Previous prototype flag. Kept so existing installs migrate without a second prompt.
    static let legacyKey = "pf_privacy_consent_v1"

    static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: PositiveActivityStore.appGroupID)
    }

    static var defaults: UserDefaults {
        sharedDefaults ?? .standard
    }

    /// Returns 0 when the user has never accepted a version.
    static func acceptedVersion(in store: UserDefaults? = nil) -> Int {
        let store = store ?? defaults
        let version = store.integer(forKey: versionKey)
        if version > 0 {
            return version
        }
        if store.bool(forKey: legacyKey) {
            return 1
        }
        return 0
    }

    static func isAccepted(in store: UserDefaults? = nil) -> Bool {
        acceptedVersion(in: store) >= currentVersion
    }

    static func acceptedAt(in store: UserDefaults? = nil) -> Date? {
        let store = store ?? defaults
        let interval = store.double(forKey: acceptedAtKey)
        return interval > 0 ? Date(timeIntervalSince1970: interval) : nil
    }

    @discardableResult
    static func accept(in store: UserDefaults? = nil, now: Date = Date()) -> Bool {
        let store = store ?? defaults
        store.set(currentVersion, forKey: versionKey)
        store.set(now.timeIntervalSince1970, forKey: acceptedAtKey)
        // Keep the legacy flag in sync for older keyboard builds during rollout.
        store.set(true, forKey: legacyKey)
        return true
    }
}
