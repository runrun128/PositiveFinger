import SwiftUI
import Security
import AuthenticationServices
import CryptoKit

struct PFCloudState: Decodable {
    struct Profile: Decodable {
        let id: String; let display_name: String; let nickname_set: Bool?; let leaderboard_opt_in: Bool?
        let background: String?; let title: String?
        let equipped_character: String?; let favorite_character: String?
        let equipped_outfit: String?; let equipped_title: String?; let equipped_keyboard_theme: String?
    }
    struct Wallet: Decodable { let balance: Int; let daily_earned: Int; let earned_day: String?; let streak: Int; let checkin_day: String? }
    struct Item: Decodable { let item_id: String; let quantity: Int }
    struct CatalogItem: Decodable, Identifiable {
        let item_id: String; let category: String; let name: String; let description: String
        let cost: Int; let rarity: String; let asset: String; let sort: Int
        var id: String { item_id }
    }
    struct Achievement: Decodable, Identifiable {
        let item_id: String; let name: String; let description: String; let rarity: String; let asset: String
        let owned: Bool; let unlocked: Bool
        var id: String { item_id }
    }
    struct Announcement: Decodable, Identifiable { let id: String; let title: String; let body: String; let kind: String }
    struct Event: Decodable, Identifiable { let id: String; let title: String; let description: String; let goal: Int; let progress: Int; let reward: Int; let starts_at: String; let ends_at: String }
    struct Member: Decodable { let event_id: String; let contribution: Int; let claimed: Bool }
    let profile: Profile; let wallet: Wallet; let inventory: [Item]
    let announcements: [Announcement]; let events: [Event]; let memberships: [Member]; let missions: [String]
    let catalog: [CatalogItem]?; let achievements: [Achievement]?
    let companion_growth: [String:Int]?
}

struct PFHistoryEntry: Decodable, Identifiable {
    let kind: String?
    let itemID: String?
    let amount: Int
    let name: String?
    let createdAt: String
    var id: String { (itemID ?? name ?? kind ?? "entry") + createdAt + String(amount) }
    private enum CodingKeys: String, CodingKey {
        case kind, amount, name
        case itemID = "item_id"
        case createdAt = "created_at"
    }
}

struct PFLeaderboard: Decodable {
    struct Entry: Decodable { let place: Int; let display_name: String; let points: Int; let is_me: Bool }
    let entries: [Entry]; let me: Entry?
}

struct PFDailyMissions: Decodable {
    struct Mission: Decodable, Identifiable {
        let id: String
        let title: String
        let detail: String
        let target: Int
        let reward: Int
        let progress: Int
        let claimed: Bool
        let limit_reached: Bool
        var ready: Bool { !claimed && !limit_reached && progress >= target }
    }
    let day: String
    let items: [Mission]
}

struct PFFriendRoom: Decodable, Identifiable {
    struct Member: Decodable {
        let name: String
        let points: Int
        let is_me: Bool
    }
    let id: UUID
    let name: String
    let is_owner: Bool
    let invite_code: UUID?
    let members: [Member]
}


struct PFCapsuleEntry: Decodable, Identifiable {
    enum Rarity: String, Decodable, CaseIterable {
        case hidamari, soyokaze, hoshishizuku, nijinokiseki

        var title: String {
            switch self {
            case .hidamari: "ひだまり"
            case .soyokaze: "そよかぜ"
            case .hoshishizuku: "星しずく"
            case .nijinokiseki: "虹のきせき"
            }
        }
    }

    let item_id: String
    let rarity: Rarity
    let odds_bps: Int
    var id: String { item_id }
}


@MainActor final class PositiveCloud: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = PositiveCloud()
    @Published private(set) var wordBookSyncMessage: String?
    @Published var state: PFCloudState?
    @Published var signedIn = false
    @Published var busy = false
    @Published var message: String?
    @Published var live = false
    @Published var leaderboard: PFLeaderboard?
    @Published var history: [PFHistoryEntry] = []
    @Published var providers: [String] = []
    @Published private(set) var confirmationEmail: String?
    @Published private(set) var dailyMissions: PFDailyMissions?
    @Published private(set) var missionsMessage: String?
    @Published private(set) var identityProviders: Set<String> = []
    @Published private(set) var identityMessage: String?
    private var webAuth: ASWebAuthenticationSession?
    private var activeOAuthFlow: UUID?
    private struct Session: Codable { let access_token: String; let refresh_token: String; let expires_at: Double?; let user: User; struct User: Codable { let id: String } }
    private var session: Session?
    private var refreshing = false
    private var socket: URLSessionWebSocketTask?
    private var listener: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private var syncing = false
    private let base = "https://ctyzaihzltcncspujmnb.supabase.co"
    private let key = "sb_publishable_iMRH0X5OmCc3yy7BkNMAgg_HTKChfT1"
    private let keychainQuery: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.positivefinger.cloud", kSecAttrAccount as String: "session"]

    private override init() {
        super.init()
        var query = keychainQuery; query[kSecReturnData as String] = true
        var found: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess,
           let data = found as? Data, let stored = try? JSONDecoder().decode(Session.self, from: data) {
            session = stored; signedIn = true
        }
    }
    private func saveSession(_ value: Session) throws {
        let data = try JSONEncoder().encode(value)
        let update = [kSecValueData as String: data]
        let status = SecItemUpdate(keychainQuery as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var query = keychainQuery; query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else { throw CloudError.text("ログイン情報を保存できません") }
        } else if status != errSecSuccess { throw CloudError.text("ログイン情報を保存できません") }
        session = value; signedIn = true
    }
    enum CloudError: LocalizedError {
        case text(String)
        case server(status: Int, message: String)
        var errorDescription: String? {
            switch self {
            case let .text(text): return text
            case let .server(_, message): return message
            }
        }
        /// The server answered and definitely did not commit (4xx except timeout/rate limits).
        var isDefinitive: Bool {
            guard case let .server(status, _) = self else { return false }
            return (400..<500).contains(status) && status != 408 && status != 429
        }
    }
    private func request(_ path: String, body: [String: Any] = [:], authorized: Bool = true, method: String = "POST", expectedUserID: String? = nil) async throws -> Data {
        if authorized { try await refreshSessionIfNeeded() }
        if let expectedUserID, session?.user.id != expectedUserID {
            throw CloudError.text("アカウントが切り替わりました。")
        }
        var req = URLRequest(url: URL(string: base + path)!); req.httpMethod = method; req.timeoutInterval = 20
        req.setValue(key, forHTTPHeaderField: "apikey")
        if authorized { guard let session else { throw CloudError.text("ログインしてください") }; req.setValue("Bearer " + session.access_token, forHTTPHeaderField: "Authorization") }
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if method != "GET" { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if authorized, status == 401, expectedUserID == nil || expectedUserID == session?.user.id { signOut() }
            let raw = object?["msg"] as? String ?? object?["message"] as? String ?? object?["error_description"] as? String ?? "通信に失敗しました。もう一度お試しください。"
            throw CloudError.server(status: status, message: raw)
        }
        return data
    }
    private func refreshSessionIfNeeded() async throws {
        if refreshing {
            while refreshing { try await Task.sleep(nanoseconds:50_000_000) }
        }
        guard let session else { throw CloudError.text("ログインしてください") }
        guard (session.expires_at ?? 0) < Date().timeIntervalSince1970 + 90 else { return }
        refreshing = true
        defer { refreshing = false }
        let data: Data
        do { data = try await request("/auth/v1/token?grant_type=refresh_token", body: ["refresh_token":session.refresh_token], authorized: false) }
        catch let error as CloudError { signOut(); throw error }
        try saveSession(JSONDecoder().decode(Session.self, from: data))
    }
    func authenticate(email: String, password: String, signUp: Bool) async {
        guard !busy else { return }
        busy = true
        confirmationEmail = nil
        message = nil
        defer { busy = false }
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let path = signUp ? "/auth/v1/signup" : "/auth/v1/token?grant_type=password"
            let data = try await request(path, body: ["email": address, "password": password], authorized: false)
            guard let session = try? JSONDecoder().decode(Session.self, from: data) else {
                guard signUp else { throw CloudError.text("ログインの結果を確認できませんでした。") }
                confirmationEmail = address
                message = "確認メールが届いたら、メール内のリンクを開いてください。"
                return
            }
            try saveSession(session)
            try PositiveActivityStore.shared.setCloudAccount(session.user.id)
            await sync()
            startLive()
        } catch {
            message = authMessage(error)
        }
    }

    func clearAuthNotice() {
        message = nil
        confirmationEmail = nil
    }

    func resendConfirmation(to address: String) async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            _ = try await request("/auth/v1/resend", body: ["type": "signup", "email": address], authorized: false)
            message = "確認メールを再送しました。迷惑メールフォルダも確認してください。"
        } catch {
            message = authMessage(error)
        }
    }

    private func authMessage(_ error: Error) -> String {
        guard let failure = error as? CloudError,
              case let .server(status, message) = failure else {
            return error is URLError ? "接続できませんでした。通信状況を確認してください。" : error.localizedDescription
        }
        let detail = message.lowercased()
        if status == 429 { return "連続して操作しています。少し待ってからお試しください。" }
        if detail.contains("invalid login credentials") { return "メールアドレスかパスワードを確認してください。" }
        if detail.contains("email not confirmed") { return "確認メールのリンクを開いてからログインしてください。" }
        if detail.contains("already registered") { return "このメールアドレスは登録済みです。「ログイン」を選んでください。" }
        if detail.contains("password") && (detail.contains("weak") || detail.contains("at least")) {
            return "パスワードの条件を満たしていません。文字と数字を組み合わせてください。"
        }
        return message
    }

    func signOut() {
        if activeOAuthFlow != nil { busy = false }
        activeOAuthFlow = nil
        identityProviders = []
        identityMessage = nil
        webAuth?.cancel(); webAuth=nil; leaderboard=nil; message=nil; confirmationEmail=nil; dailyMissions=nil; missionsMessage=nil; wordBookSyncMessage=nil; history=[]; stopLive(); SecItemDelete(keychainQuery as CFDictionary); session = nil; signedIn = false; state = nil
        try? PositiveActivityStore.shared.setCloudAccount(nil)
    }

    /// Deletes the authenticated Supabase user through a server-side Edge Function.
    /// The service-role key stays only on Supabase and is never shipped in the app.
    func deleteAccount() async throws {
        guard !busy else { throw CloudError.text("処理中です") }
        guard let userID = session?.user.id else { throw CloudError.text("ログインしてください") }
        busy = true
        defer { busy = false }
        _ = try await request("/functions/v1/delete-account")
        defer { signOut() }
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys
            where key == "pf.readAnnouncements." + userID
                || key == "pf.pendingCloudAction." + userID
                || (key.hasPrefix("pf.pending.") && key.hasSuffix("." + userID))
                || key.hasPrefix("pf.room.") {
            defaults.removeObject(forKey: key)
        }
        do {
            try PositiveActivityStore.shared.eraseAccountData()
        } catch {
            throw CloudError.text("アカウントは削除されましたが、この端末の記録を消去できませんでした。")
        }
    }
    func sync() async {
        guard signedIn, !syncing else { return }; syncing = true; defer { syncing = false }
        do {
            try await refreshSessionIfNeeded()
            guard let session else { return }
            try PositiveActivityStore.shared.setCloudAccount(session.user.id)
            let queued = try PositiveActivityStore.shared.snapshot().cloudEvents
            for id in queued.prefix(30) {
                let reply = try await request("/rest/v1/rpc/pf_action", body:["p_action":"expression","p_request":id])
                let object = (try JSONSerialization.jsonObject(with:reply)) as? [String:Any]
                if object?["awarded"] as? Bool == false, object?["capped"] as? Bool != true { break }
                try PositiveActivityStore.shared.acknowledgeCloudEvent(id)
            }
            let data = try await request("/rest/v1/rpc/pf_bootstrap")
            let value = try JSONDecoder().decode(PFCloudState.self, from:data)
            guard signedIn, self.session?.user.id == value.profile.id else { return }
            state = value
            let profile = value.profile
            try PositiveActivityStore.shared.applyCloudState(
                balance: value.wallet.balance,
                inventory: Dictionary(uniqueKeysWithValues: value.inventory.map { ($0.item_id, $0.quantity) }),
                background: profile.background ?? "paper",
                title: profile.title ?? "none",
                character: profile.equipped_character ?? "momo",
                favorite: profile.favorite_character,
                outfit: profile.equipped_outfit,
                equippedTitle: profile.equipped_title,
                keyboardTheme: profile.equipped_keyboard_theme ?? "default"
            )
            message = nil
            await loadDailyMissions()
            await syncWordBook()
        } catch { message = error.localizedDescription }
    }

    private func syncWordBook() async {
        guard let userID = session?.user.id,
              let local = try? PositiveActivityStore.shared.snapshot(),
              local.cloudUserID == userID, local.collectsWords else { return }
        let batch = Array(local.pendingWords.sorted().prefix(128))
        do {
            let data = try await request("/rest/v1/rpc/pf_sync_word_book", body: ["p_words": batch], expectedUserID: userID)
            let words = try JSONDecoder().decode([String].self, from: data)
            guard session?.user.id == userID else { return }
            try PositiveActivityStore.shared.acknowledgeWords(batch, received: words, userID: userID)
            wordBookSyncMessage = nil
        } catch {
            guard session?.user.id == userID else { return }
            wordBookSyncMessage = "ことば図鑑を同期できませんでした。次回の同期で再試行します。"
        }
    }

    private func loadDailyMissions() async {
        guard let userID = session?.user.id else { return }
        do {
            let data = try await request("/rest/v1/rpc/pf_daily_missions")
            let missions = try JSONDecoder().decode(PFDailyMissions.self, from: data)
            guard userID == session?.user.id else { return }
            dailyMissions = missions
            missionsMessage = nil
        } catch {
            guard userID == session?.user.id else { return }
            missionsMessage = "ミッションを読み込めませんでした。もう一度お試しください。"
        }
    }

    func claimDailyMission(id: String, day: String) async throws {
        guard !busy else { throw CloudError.text("処理中です") }
        busy = true
        defer { busy = false }
        let namespace = "mission." + day
        let requestID = try pendingRequestID(namespace: namespace, intent: id)
        do {
            _ = try await request("/rest/v1/rpc/pf_claim_daily_mission",
                body: ["p_mission": id, "p_day": day, "p_request": requestID])
            clearPending(namespace: namespace)
            await loadDailyMissions()
            await sync()
        } catch let error as CloudError {
            if error.isDefinitive {
                clearPending(namespace: namespace)
                await loadDailyMissions()
            }
            throw error
        }
    }

    func friendRooms() async throws -> [PFFriendRoom] {
        try JSONDecoder().decode([PFFriendRoom].self, from: await request("/rest/v1/rpc/pf_list_friend_rooms"))
    }

    func createFriendRoom(name: String) async throws -> UUID {
        let requestID = try pendingRequestID(namespace: "friendRoom", intent: name)
        do {
            let data = try await request("/rest/v1/rpc/pf_create_friend_room", body: ["p_name": name, "p_room": requestID])
            let roomID = try JSONDecoder().decode(UUID.self, from: data)
            clearPending(namespace: "friendRoom")
            return roomID
        } catch let error as CloudError {
            if error.isDefinitive { clearPending(namespace: "friendRoom") }
            throw error
        }
    }

    func joinFriendRoom(code: UUID) async throws -> UUID {
        let data = try await request("/rest/v1/rpc/pf_join_friend_room", body: ["p_code": code.uuidString])
        return try JSONDecoder().decode(UUID.self, from: data)
    }

    func rotateFriendInvite(room: UUID) async throws {
        _ = try await request("/rest/v1/rpc/pf_rotate_friend_invite", body: ["p_room": room.uuidString])
    }

    func leaveFriendRoom(room: UUID) async throws {
        _ = try await request("/rest/v1/rpc/pf_leave_friend_room", body: ["p_room": room.uuidString])
    }

    func demoTicketBook() async throws -> PFDemoTicketBook {
        guard let userID = session?.user.id else { throw CloudError.text("ログインしてください") }
        let data = try await request("/rest/v1/rpc/pf_demo_ticket_book", expectedUserID: userID)
        guard session?.user.id == userID else { throw CloudError.text("アカウントが切り替わりました。") }
        return try JSONDecoder().decode(PFDemoTicketBook.self, from: data)
    }

    var pendingDemoOfferID: UUID? {
        guard let id = session?.user.id,
              let intent = UserDefaults.standard.dictionary(forKey: "pf.pending.demoTicket." + id)?["intent"] as? String
        else { return nil }
        return UUID(uuidString: intent)
    }

    func issueDemoTicket(offerID: UUID) async throws -> PFDemoTicket {
        guard let userID = session?.user.id, !busy else { throw CloudError.text("ログインまたは処理状況を確認してください") }
        busy = true
        defer { busy = false }
        let namespace = "demoTicket"
        let id = try pendingRequestID(namespace: namespace, intent: offerID.uuidString)
        do {
            let data = try await request(
                "/rest/v1/rpc/pf_issue_demo_ticket",
                body: ["p_offer":offerID.uuidString, "p_request":id], expectedUserID: userID
            )
            guard session?.user.id == userID else { throw CloudError.text("アカウントが切り替わりました。") }
            let ticket = try JSONDecoder().decode(PFDemoTicket.self, from: data)
            clearPending(namespace: namespace)
            return ticket
        } catch let error as CloudError {
            if error.isDefinitive, session?.user.id == userID { clearPending(namespace: namespace) }
            throw error
        }
    }

    func capsuleOdds() async throws -> [PFCapsuleEntry] {
        let data = try await request("/rest/v1/rpc/pf_capsule_odds")
        let entries = try JSONDecoder().decode([PFCapsuleEntry].self, from: data)
        let ids = Set(entries.map(\.item_id))
        guard entries.count == ids.count, ids == Set(PositiveActivityStore.characters),
              entries.allSatisfy({ (1...10_000).contains($0.odds_bps) }),
              entries.reduce(0, { $0 + $1.odds_bps }) == 10_000 else {
            throw CloudError.text("提供割合を確認できませんでした。")
        }
        return entries
    }

    private var pendingDrawAction: String? {
        guard let userID = session?.user.id else { return nil }
        let intent = UserDefaults.standard.dictionary(forKey: "pf.pendingCloudAction." + userID)?["intent"] as? String
        if intent == "gacha:" { return "gacha" }
        if intent == "gacha_v2:" { return "gacha_v2" }
        return nil
    }

    var hasPendingDraw: Bool { pendingDrawAction != nil }

    func drawCompanion() async throws -> String? {
        try await perform(pendingDrawAction ?? "gacha_v2")
    }

    /// Reuse the same request UUID on an ambiguous network failure so a retry cannot spend twice.
    func perform(_ action: String, item: String? = nil) async throws -> String? {
        guard !busy else { throw CloudError.text("処理中です") }; busy = true; defer { busy = false }
        guard let userID = session?.user.id else { throw CloudError.text("ログインしてください") }
        let storageKey = "pf.pendingCloudAction." + userID
        let intent = action + ":" + (item ?? "")
        var pending = UserDefaults.standard.dictionary(forKey: storageKey) as? [String:String]
        if let pending, pending["intent"] != intent { throw CloudError.text("前の操作の結果を確認できていません。同じ操作をもう一度押してください。") }
        if pending == nil { pending = ["id":UUID().uuidString,"intent":intent]; UserDefaults.standard.set(pending, forKey:storageKey) }
        var body: [String:Any] = ["p_action":action,"p_request":pending!["id"]!]
        if let item { body["p_item"] = item }
        do {
            let isDraw = action == "gacha" || action == "gacha_v2"
            let data: Data
            if action == "gacha_v2" {
                data = try await request("/rest/v1/rpc/pf_draw_companion",
                                         body: ["p_request": pending!["id"]!], expectedUserID: userID)
            } else {
                data = try await request("/rest/v1/rpc/pf_action", body: body)
            }
            let result = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let item = result?["item"] as? String
            if isDraw, !PositiveActivityStore.characters.contains(item ?? "") {
                throw CloudError.text("抽選結果を確認できませんでした。「抽選結果を確認」を押してください。")
            }
            guard session?.user.id == userID else { throw CloudError.text("アカウントが切り替わりました。") }
            UserDefaults.standard.removeObject(forKey: storageKey)
            if !isDraw { await sync() }
            return item
        } catch let error as CloudError {
            // A 5xx/timeout response may have reached the server. Keep this request id so
            // retrying the same operation remains idempotent instead of spending twice.
            if error.isDefinitive { UserDefaults.standard.removeObject(forKey: storageKey) }
            throw error
        }
    }

    /// Reusable request id for RPCs that must not run twice on an ambiguous failure.
    private func pendingRequestID(namespace: String, intent: String) throws -> String {
        guard let session else { throw CloudError.text("ログインしてください") }
        let storageKey = "pf.pending." + namespace + "." + session.user.id
        var pending = UserDefaults.standard.dictionary(forKey: storageKey) as? [String:String]
        if let pending, pending["intent"] != intent {
            throw CloudError.text("前の操作の結果を確認できていません。同じ操作をもう一度押してください。")
        }
        if pending == nil {
            pending = ["id": UUID().uuidString, "intent": intent]
            UserDefaults.standard.set(pending, forKey: storageKey)
        }
        return pending!["id"]!
    }
    private func clearPending(namespace: String) {
        guard let session else { return }
        UserDefaults.standard.removeObject(forKey: "pf.pending." + namespace + "." + session.user.id)
    }

    struct PurchaseResult {
        let balance: Int
        let itemID: String
        let duplicate: Bool
        let owned: Bool
    }

    /// Buys a catalog item. The request UUID makes a retry after a dropped connection safe.
    @discardableResult
    func purchase(itemID: String) async throws -> PurchaseResult {
        guard !busy else { throw CloudError.text("処理中です") }; busy = true; defer { busy = false }
        let requestID = try pendingRequestID(namespace: "purchase", intent: "purchase:" + itemID)
        do {
            let data = try await request("/rest/v1/rpc/pf_purchase", body: ["p_item": itemID, "p_request": requestID])
            clearPending(namespace: "purchase")
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            await sync()
            return PurchaseResult(
                balance: object["balance"] as? Int ?? state?.wallet.balance ?? 0,
                itemID: object["item"] as? String ?? itemID,
                duplicate: object["duplicate"] as? Bool ?? false,
                owned: object["owned"] as? Bool ?? true
            )
        } catch let error as CloudError {
            // Only clear an id when the server definitely rejected the purchase. For a
            // timeout or 5xx, retry with the same id and let pf_purchase return duplicate.
            if error.isDefinitive { clearPending(namespace: "purchase") }
            throw error
        }
    }

    /// Claims an achievement title. Safe to retry; the server checks ownership first.
    func claimAchievement(itemID: String) async throws {
        guard !busy else { throw CloudError.text("処理中です") }; busy = true; defer { busy = false }
        let requestID = try pendingRequestID(namespace: "achievement", intent: "achievement:" + itemID)
        do {
            _ = try await request("/rest/v1/rpc/pf_claim_achievement", body: ["p_id": itemID, "p_request": requestID])
            clearPending(namespace: "achievement")
            await sync()
        } catch let error as CloudError {
            if error.isDefinitive { clearPending(namespace: "achievement") }
            throw error
        }
    }

    /// Applies an owned item to a profile slot. No points move here.
    func equip(slot: String, itemID: String) async throws {
        guard !busy else { throw CloudError.text("処理中です") }; busy = true; defer { busy = false }
        _ = try await request("/rest/v1/rpc/pf_equip", body: ["p_slot": slot, "p_item": itemID])
        await sync()
    }

    func loadHistory() async {
        do {
            history = try JSONDecoder().decode([PFHistoryEntry].self, from: await request("/rest/v1/rpc/pf_history"))
            message = nil
        } catch { message = error.localizedDescription }
    }

    func updateProfile(name: String, ranking: Bool, background: String, title: String) async throws {
        guard !busy else { throw CloudError.text("処理中です") }; busy=true; defer { busy=false }
        _ = try await request("/rest/v1/rpc/pf_update_profile",body:["p_name":name,"p_ranking":ranking,"p_background":background,"p_title":title])
        await sync()
    }
    func loadLeaderboard() async {
        do { leaderboard = try JSONDecoder().decode(PFLeaderboard.self,from:await request("/rest/v1/rpc/pf_leaderboard")); message=nil }
        catch { message=error.localizedDescription }
    }
    func loadProviders() async {
        do {
            var req=URLRequest(url:URL(string:base+"/auth/v1/settings")!); req.timeoutInterval=15; req.setValue(key,forHTTPHeaderField:"apikey")
            let (data,response)=try await URLSession.shared.data(for:req)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let settings=try JSONSerialization.jsonObject(with:data) as? [String:Any],
                  let external=settings["external"] as? [String:Bool] else { return }
            providers=["apple","google"].filter { external[$0] == true }
            if Bundle.main.object(forInfoDictionaryKey:"PFLineLoginEnabled") as? Bool == true { providers.append("custom:line") }
        } catch { }
    }
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
    private struct AuthIdentityList: Decodable {
        struct Identity: Decodable { let provider: String }
        let id: String
        let identities: [Identity]?
    }

    func loadIdentityProviders() async {
        guard let user = session?.user.id else { return }
        do {
            let data = try await request("/auth/v1/user", method: "GET")
            let profile = try JSONDecoder().decode(AuthIdentityList.self, from: data)
            guard session?.user.id == user, profile.id == user else { return }
            identityProviders = Set((profile.identities ?? []).map(\.provider))
        } catch {
            if session?.user.id == user { identityMessage = "アカウントの連携状況を読み込めませんでした。" }
        }
    }

    func signIn(provider: String) {
        guard !signedIn, providers.contains(provider), !busy else { return }
        Task { await startOAuth(provider: provider, linkingTo: nil) }
    }

    func linkIdentity(provider: String) {
        guard let userID = session?.user.id, providers.contains(provider), !identityProviders.contains(provider),
              ["apple", "google"].contains(provider), !busy else { return }
        Task { await startOAuth(provider: provider, linkingTo: userID) }
    }

    private func startOAuth(provider: String, linkingTo userID: String?) async {
        guard !busy, session?.user.id == userID else { return }
        var random = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, random.count, &random) == errSecSuccess else {
            setOAuthMessage("認証を準備できませんでした。", linking: userID != nil)
            return
        }
        func base64URL(_ data: Data) -> String {
            data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        }
        let verifier = base64URL(Data(random))
        let challenge = base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        var query = [
            URLQueryItem(name: "provider", value: provider),
            URLQueryItem(name: "redirect_to", value: "positivefinger://auth/callback"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "s256")
        ]
        if provider == "google" { query.append(URLQueryItem(name: "prompt", value: "select_account")) }
        let flow = UUID()
        busy = true
        message = nil
        identityMessage = nil
        activeOAuthFlow = flow
        do {
            let url: URL
            if userID != nil {
                struct Redirect: Decodable { let url: URL }
                query.append(URLQueryItem(name: "skip_http_redirect", value: "true"))
                var path = URLComponents()
                path.path = "/auth/v1/user/identities/authorize"
                path.queryItems = query
                let data = try await request(path.string!, method: "GET")
                url = try JSONDecoder().decode(Redirect.self, from: data).url
                guard url.scheme == "https", url.host != nil else {
                    throw CloudError.text("認証画面を確認できませんでした。")
                }
            } else {
                var address = URLComponents(string: base + "/auth/v1/authorize")!
                address.queryItems = query
                url = address.url!
            }
            guard activeOAuthFlow == flow, session?.user.id == userID else {
                finishOAuth(flow)
                return
            }
            let auth = ASWebAuthenticationSession(url: url, callbackURLScheme: "positivefinger") { [weak self] callback, error in
                Task { @MainActor in
                    guard let self, self.activeOAuthFlow == flow, self.session?.user.id == userID else { return }
                    defer { self.finishOAuth(flow) }
                    if let error {
                        if (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin {
                            self.setOAuthMessage("認証できませんでした。もう一度お試しください。", linking: userID != nil)
                        }
                        return
                    }
                    guard let callback, callback.scheme == "positivefinger",
                          callback.host == "auth", callback.path == "/callback" else {
                        self.setOAuthMessage("認証結果を確認できませんでした。", linking: userID != nil)
                        return
                    }
                    let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems
                    guard let code = items?.first(where: { $0.name == "code" })?.value else {
                        let failure = items?.first(where: { $0.name == "error_code" || $0.name == "error" })?.value
                        self.setOAuthMessage(failure == "identity_already_exists"
                             ? "このログイン方法は別のアカウントに連携されています。"
                             : "認証を完了できませんでした。", linking: userID != nil)
                        return
                    }
                    do {
                        let data = try await self.request("/auth/v1/token?grant_type=pkce",
                            body: ["auth_code": code, "code_verifier": verifier], authorized: false)
                        let result = try JSONDecoder().decode(Session.self, from: data)
                        guard self.activeOAuthFlow == flow, self.session?.user.id == userID else { return }
                        if let userID, result.user.id != userID {
                            throw CloudError.text("別のアカウントへの切り替えを中止しました。")
                        }
                        try self.saveSession(result)
                        if userID == nil {
                            try PositiveActivityStore.shared.setCloudAccount(result.user.id)
                            await self.sync()
                            self.startLive()
                        } else {
                            await self.loadIdentityProviders()
                            if self.identityProviders.contains(provider) { self.identityMessage = "連携しました。" }
                        }
                    } catch { self.setOAuthMessage(self.authMessage(error), linking: userID != nil) }
                }
            }
            auth.presentationContextProvider = self
            webAuth = auth
            guard auth.start() else { throw CloudError.text("認証画面を開けませんでした。") }
        } catch {
            if activeOAuthFlow == flow {
                if userID != nil && error.localizedDescription.lowercased().contains("manual linking") {
                    setOAuthMessage("現在、手動でのアカウント連携が有効になっていません。", linking: true)
                } else {
                    setOAuthMessage(authMessage(error), linking: userID != nil)
                }
                finishOAuth(flow)
            }
        }
    }

    private func setOAuthMessage(_ text: String, linking: Bool) {
        if linking { identityMessage = text } else { message = text }
    }

    private func finishOAuth(_ flow: UUID) {
        guard activeOAuthFlow == flow else { return }
        activeOAuthFlow = nil
        webAuth = nil
        busy = false
    }

    func stopLive() { listener?.cancel(); heartbeat?.cancel(); socket?.cancel(with:.goingAway,reason:nil); socket=nil; live=false }
    func startLive() {
        guard signedIn, listener == nil || listener?.isCancelled == true else { return }
        listener = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    try await self.refreshSessionIfNeeded()
                    guard let token=self.session?.access_token else { return }
                    let url=URL(string:self.base.replacingOccurrences(of:"https:",with:"wss:")+"/realtime/v1/websocket?apikey="+self.key+"&vsn=1.0.0")!
                    let socket=URLSession.shared.webSocketTask(with:url); self.socket=socket; socket.resume()
                    let payload:[String:Any] = ["topic":"realtime:pf-app","event":"phx_join","ref":"1","payload":["access_token":token,"config":["postgres_changes":[["event":"*","schema":"public","table":"pf_announcements"],["event":"*","schema":"public","table":"pf_events"],["event":"UPDATE","schema":"public","table":"pf_wallets"]]]]]
                    let join = String(data:try JSONSerialization.data(withJSONObject:payload),encoding:.utf8)!
                    try await socket.send(.string(join))
                    self.heartbeat?.cancel()
                    self.heartbeat = Task {
                        while !Task.isCancelled {
                            do { try await Task.sleep(nanoseconds:25_000_000_000); try await socket.send(.string("{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"heartbeat\"}")) }
                            catch { return }
                        }
                    }
                    while !Task.isCancelled {
                        let incoming=try await socket.receive()
                        let bytes:Data
                        switch incoming { case .data(let d): bytes=d; case .string(let s): bytes=Data(s.utf8); @unknown default: continue }
                        let obj=(try? JSONSerialization.jsonObject(with:bytes)) as? [String:Any]
                        if obj?["event"] as? String == "phx_reply", let p=obj?["payload"] as? [String:Any] { self.live=p["status"] as? String == "ok" }
                        if obj?["event"] as? String == "postgres_changes" { await self.sync() }
                    }
                } catch { self.live=false; self.heartbeat?.cancel(); self.socket?.cancel(with:.goingAway,reason:nil) }
                do { try await Task.sleep(nanoseconds:5_000_000_000) } catch { return }
            }
        }
    }
}
