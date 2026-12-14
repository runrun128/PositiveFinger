import SwiftUI

/// Five-section shop backed by the server catalog. Purchases are confirmed before they
/// spend points and every button is disabled while a request is in flight.
struct PositiveShopView: View {
    @ObservedObject var cloud: PositiveCloud
    let snapshot: PositiveActivityStore.Snapshot
    let onChanged: () -> Void

    enum Category: String, CaseIterable, Identifiable {
        case recommended, titles, characters, dressUp, owned
        var id: String { rawValue }
        var label: String {
            switch self {
            case .recommended: "おすすめ"
            case .titles: "称号"
            case .characters: "相棒"
            case .dressUp: "着せ替え"
            case .owned: "所持"
            }
        }
    }

    @State private var category: Category = .recommended
    @State private var dressUpTab = 0
    @State private var pendingPurchase: PFCloudState.CatalogItem?
    @State private var workingItemID: String?
    @State private var message: String?

    /// Free starter items always behave as owned even if the wallet never inserted them.
    private var owned: Set<String> { snapshot.ownedItems.union(["momo", "paper", "default"]) }

    private var categoryBlurb: String {
        switch category {
        case .recommended: "いまおすすめのごほうび。購入前にポイントを確認できます。"
        case .titles: "プロフィールやホームに表示できる称号。実績で解放されるものもあります。"
        case .characters: "ホームでいっしょに過ごす相棒。購入後はお気に入りにも設定できます。"
        case .dressUp: dressUpTab == 0
            ? "ホームの部屋の色を着せ替え。購入したものは何度でも付け替えられます。"
            : "キーボードの色・柄・角丸を着せ替え。プレビューで確認してから購入できます。"
        case .owned: "持っているアイテムの確認と付け替え。ポイントは追加で減りません。"
        }
    }

    private var catalog: [PFCloudState.CatalogItem] {
        if let remote = cloud.state?.catalog, !remote.isEmpty { return remote }
        return Self.fallbackCatalog
    }

    private var visibleItems: [PFCloudState.CatalogItem] {
        switch category {
        case .recommended:
            return catalog.filter { item in
                guard !owned.contains(item.item_id) else { return false }
                if let achievement = achievement(for: item.item_id) { return achievement.unlocked }
                return item.cost > 0
            }.sorted { $0.sort < $1.sort }.prefix(8).map { $0 }
        case .titles:
            return catalog.filter { $0.category == "title" }.sorted { $0.sort < $1.sort }
        case .characters:
            return catalog.filter { $0.category == "character" }.sorted { $0.sort < $1.sort }
        case .dressUp:
            let wanted = dressUpTab == 0 ? "outfit" : "keyboard_theme"
            return catalog.filter { $0.category == wanted }.sorted { $0.sort < $1.sort }
        case .owned:
            return catalog.filter { item in
                if owned.contains(item.item_id) { return true }
                // Free default cosmetics that are not achievement rewards are always available.
                return item.cost == 0 && achievement(for: item.item_id) == nil
            }.sorted { $0.sort < $1.sort }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            eyebrow("THE REWARD COUNTER")
            VStack(alignment: .leading, spacing: 8) {
                Text("がんばった分、\nすきなものに。").font(.system(size: 30, weight: .black, design: .rounded))
                HStack {
                    Text("つかえるポイント").font(.subheadline.bold())
                    Spacer()
                    Text("\(snapshot.balance) pt").font(.title2.bold())
                }
                .padding(18).popPanel(Pop.yellow, radius: 20)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Category.allCases) { item in
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) { category = item }
                        } label: {
                            Text(item.label)
                                .font(.subheadline.bold())
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .foregroundStyle(category == item ? .white : Pop.ink)
                                .background(category == item ? Pop.purple : Color.white, in: Capsule())
                                .overlay(Capsule().stroke(Pop.ink.opacity(category == item ? 0 : 0.1)))
                        }
                        .buttonStyle(PositivePressStyle())
                        .accessibilityAddTraits(category == item ? .isSelected : [])
                    }
                }
            }

            if category == .dressUp {
                Picker("着せ替え", selection: $dressUpTab) {
                    Text("ルーム").tag(0)
                    Text("キーボード").tag(1)
                }
                .pickerStyle(.segmented)
            }

            Text(categoryBlurb)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineSpacing(3)

            if category == .owned {
                ownedSection
            } else {
                if visibleItems.isEmpty {
                    Text(category == .recommended ? "すべてのアイテムを持っています。着せ替えを楽しんでください。" : "アイテムを準備しています。")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    ForEach(visibleItems) { item in
                        itemCard(item)
                    }
                }
                Text("購入したアイテムは、いつでも所持アイテムから付け替えられます。ポイントは購入時だけ減ります。")
                    .font(.caption).foregroundStyle(.secondary)
            }

            if let message {
                Text(message).font(.caption).foregroundStyle(Pop.purple)
            }
        }
        .sheet(item: $pendingPurchase) { item in
            ShopPurchaseSheet(cloud: cloud, item: item, balance: snapshot.balance) {
                pendingPurchase = nil
                onChanged()
            }
        }
    }

    private var ownedSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text("いまの設定").font(.headline)
                equippedRow("称号", snapshot.equippedTitle == "none" ? "表示しない" : name(of: snapshot.equippedTitle), "rosette")
                equippedRow("相棒", name(of: snapshot.equippedCharacter), "person.crop.circle")
                equippedRow("ルーム", name(of: snapshot.equippedOutfit), "paintpalette")
                equippedRow("キーボード", KeyboardThemeCatalog.spec(id: snapshot.equippedKeyboardTheme)?.name ?? "いつものキーボード", "keyboard")
            }
            .padding(18).popPanel(.white)

            if snapshot.equippedKeyboardTheme != "default" {
                Button("キーボードをデフォルトに戻す") { applyTheme("default") }
                    .font(.subheadline.bold())
            }
            if snapshot.equippedOutfit != "paper" || snapshot.equippedTitle != "none" {
                Button("称号とルームをデフォルトに戻す") {
                    Task {
                        do {
                            try await cloud.equip(slot: "outfit", itemID: "paper")
                            try await cloud.equip(slot: "title", itemID: "none")
                            onChanged()
                        } catch { message = error.localizedDescription }
                    }
                }
                .font(.subheadline.bold())
            }

            Text("所持アイテム").font(.headline)
            if visibleItems.isEmpty {
                Text("まだアイテムを持っていません。").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(visibleItems) { item in
                HStack(spacing: 12) {
                    preview(for: item).frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).font(.subheadline.bold())
                        Text(isEquipped(item) ? "使用中" : item.description).font(.caption2)
                            .foregroundStyle(isEquipped(item) ? Pop.purple : Color.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    if item.category == "character" {
                        Button {
                            Task {
                                do { try await cloud.equip(slot: "favorite", itemID: item.item_id); onChanged() }
                                catch { message = error.localizedDescription }
                            }
                        } label: {
                            Image(systemName: snapshot.favoriteCharacter == item.item_id ? "star.fill" : "star")
                                .foregroundStyle(Pop.yellow)
                        }
                        .accessibilityLabel("お気に入りに設定")
                    }
                    if !isEquipped(item) && item.cost > 0 {
                        Button("つかう") { apply(item) }
                            .font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Pop.purple.opacity(0.12), in: Capsule())
                    }
                }
                .padding(12).popPanel(.white, radius: 16)
            }

            Divider()
            Text("購入・獲得履歴").font(.headline)
            if cloud.history.isEmpty {
                Text("履歴を読み込んでいます。").font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(cloud.history.prefix(20)) { entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(historyLabel(entry.kind)).font(.caption.bold())
                            Text(entry.name ?? "ポイント").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(entry.amount >= 0 ? "+\(entry.amount) pt" : "\(entry.amount) pt")
                            .font(.caption.bold())
                            .foregroundStyle(entry.amount >= 0 ? Pop.purple : Color.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            NavigationLink {
                PositiveTicketDemoView(cloud: cloud)
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Label("チケット交換デモ", systemImage: "ticket").font(.subheadline.bold())
                    Text("専用のデモポイントで、割引券や交換券の発行を体験できます。")
                        .font(.caption).foregroundStyle(.secondary).lineSpacing(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16).popPanel(Pop.paper)
            }

        }
        .task { if cloud.history.isEmpty { await cloud.loadHistory() } }
    }

    private func itemCard(_ item: PFCloudState.CatalogItem) -> some View {
        let isOwned = owned.contains(item.item_id)
        let affordable = snapshot.balance >= item.cost
        let achievement = achievement(for: item.item_id)
        let claimable = !isOwned && item.cost == 0 && (achievement?.unlocked ?? false)
        let achievementLocked = !isOwned && item.cost == 0 && achievement != nil && achievement?.unlocked == false
        return VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .top) {
                preview(for: item).frame(height: 104).frame(maxWidth: .infinity)
                HStack(alignment: .top) {
                    rarityBadge(item.rarity)
                    Spacer(minLength: 4)
                    categoryBadge(item.category)
                }
                .padding(6)
            }
            Text(item.name).font(.subheadline.bold()).lineLimit(1)
            Text(item.description).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                .frame(minHeight: 28, alignment: .top)
            HStack {
                if isOwned {
                    Label("所持済み", systemImage: "checkmark.circle.fill").font(.caption2.bold()).foregroundStyle(Pop.purple)
                } else if claimable {
                    Text("実績を達成").font(.caption2.bold()).foregroundStyle(Pop.purple)
                } else if achievementLocked {
                    Text("実績で解放").font(.caption2.bold())
                } else {
                    Text("\(item.cost) pt").font(.caption.bold())
                }
                Spacer(minLength: 0)
            }
            Button {
                if isOwned { apply(item) }
                else if claimable { claim(item) }
                else if item.cost > 0 { pendingPurchase = item }
            } label: {
                Text(isOwned ? (isEquipped(item) ? "使用中" : "つかう")
                     : claimable ? "受け取る"
                     : achievementLocked ? "未達成"
                     : "購入する")
                    .font(.caption.bold()).frame(maxWidth: .infinity).padding(.vertical, 10)
                    .foregroundStyle(isOwned || claimable || affordable ? Pop.ink : Color.secondary)
                    .background(isOwned ? Pop.purple.opacity(0.14) : (claimable || affordable ? Pop.yellow : Pop.ink.opacity(0.07)), in: RoundedRectangle(cornerRadius: 11))
            }
            .disabled((!isOwned && !claimable && !affordable) || (isOwned && isEquipped(item)) || achievementLocked || workingItemID != nil)
            .opacity(!isOwned && !claimable && !affordable ? 0.55 : 1)
        }
        .padding(12)
        .popPanel(isOwned ? Pop.purple.opacity(0.08) : .white, radius: 20)
    }

    @ViewBuilder
    private func preview(for item: PFCloudState.CatalogItem) -> some View {
        switch item.category {
        case "character":
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Pop.colors[Pop.index(item.item_id)].opacity(0.22))
                Companion(index: Pop.index(item.item_id)).padding(8)
            }
        case "keyboard_theme":
            if let spec = KeyboardThemeCatalog.spec(id: item.item_id) {
                KeyboardThemePreview(spec: spec)
            } else {
                RoundedRectangle(cornerRadius: 14).fill(Pop.ink.opacity(0.06))
            }
        case "outfit":
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(outfitColor(item.item_id))
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Companion(index: Pop.index(snapshot.equipped)).frame(height: 54)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 8)
            }
        default:
            RoundedRectangle(cornerRadius: 14).fill(Pop.pink.opacity(0.16))
                .overlay(Image(systemName: "rosette").font(.system(size: 34)).foregroundStyle(Pop.pink))
        }
    }

    private func rarityBadge(_ rarity: String) -> some View {
        Text(rarityLabel(rarity))
            .font(.system(size: 9, weight: .black, design: .monospaced))
            .padding(.horizontal, 7).padding(.vertical, 4)
            .background(rarityColor(rarity), in: Capsule())
    }

    private func categoryBadge(_ category: String) -> some View {
        Text(categoryLabel(category))
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .padding(.horizontal, 7).padding(.vertical, 4)
            .foregroundStyle(Pop.ink.opacity(0.7))
            .background(.white.opacity(0.82), in: Capsule())
    }

    private func categoryLabel(_ category: String) -> String {
        switch category {
        case "title": "称号"
        case "character": "相棒"
        case "outfit": "ルーム"
        case "keyboard_theme": "キーボード"
        default: ""
        }
    }

    private func equippedRow(_ title: String, _ value: String, _ symbol: String) -> some View {
        HStack {
            Label(title, systemImage: symbol).font(.subheadline)
            Spacer()
            Text(value).font(.subheadline.bold()).foregroundStyle(Pop.purple)
        }
    }

    private func apply(_ item: PFCloudState.CatalogItem) {
        guard workingItemID == nil else { return }
        workingItemID = item.item_id
        Task {
            defer { workingItemID = nil }
            do {
                if item.category == "keyboard_theme" {
                    applyTheme(item.item_id)
                    return
                }
                try await cloud.equip(slot: slot(for: item.category), itemID: item.item_id)
                onChanged()
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func claim(_ item: PFCloudState.CatalogItem) {
        guard workingItemID == nil else { return }
        workingItemID = item.item_id
        Task {
            defer { workingItemID = nil }
            do {
                try await cloud.claimAchievement(itemID: item.item_id)
                message = "「\(item.name)」を受け取りました。"
                onChanged()
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func achievement(for itemID: String) -> PFCloudState.Achievement? {
        (cloud.state?.achievements ?? []).first { $0.item_id == itemID }
    }

    private func applyTheme(_ itemID: String) {
        let previous = KeyboardThemeStore.selectedThemeID
        do {
            if itemID == "default" {
                KeyboardThemeStore.resetToDefault()
            } else if let spec = KeyboardThemeCatalog.spec(id: itemID) {
                try KeyboardThemeStore.install(spec)
            }
            Task {
                do {
                    try await cloud.equip(slot: "keyboard_theme", itemID: itemID)
                    onChanged()
                } catch {
                    if let spec = KeyboardThemeCatalog.spec(id: previous) { try? KeyboardThemeStore.install(spec) }
                    message = error.localizedDescription
                }
            }
        } catch {
            message = "キーボードテーマを保存できませんでした。フルアクセスを確認してください。"
        }
    }

    private func slot(for category: String) -> String {
        switch category {
        case "title": "title"
        case "character": "character"
        case "outfit": "outfit"
        case "keyboard_theme": "keyboard_theme"
        default: "title"
        }
    }

    private func isEquipped(_ item: PFCloudState.CatalogItem) -> Bool {
        switch item.category {
        case "title": snapshot.equippedTitle == item.item_id
        case "character": snapshot.equippedCharacter == item.item_id
        case "outfit": snapshot.equippedOutfit == item.item_id
        case "keyboard_theme": snapshot.equippedKeyboardTheme == item.item_id
        default: false
        }
    }

    private func name(of id: String) -> String {
        catalog.first { $0.item_id == id }?.name ?? id
    }

    private func outfitColor(_ id: String) -> Color {
        switch id {
        case "sky": Pop.colors[1].opacity(0.45)
        case "sunset": Color(red: 1, green: 0.76, blue: 0.55)
        case "forest": Color(red: 0.72, green: 0.86, blue: 0.68)
        default: Pop.paper
        }
    }

    private func rarityLabel(_ rarity: String) -> String {
        switch rarity {
        case "rare": "RARE"
        case "epic": "EPIC"
        case "legendary": "LEGEND"
        default: "COMMON"
        }
    }

    private func rarityColor(_ rarity: String) -> Color {
        switch rarity {
        case "rare": Pop.colors[1].opacity(0.5)
        case "epic": Pop.purple.opacity(0.25)
        case "legendary": Pop.yellow.opacity(0.7)
        default: Pop.ink.opacity(0.08)
        }
    }

    private func historyLabel(_ kind: String?) -> String {
        switch kind {
        case "purchase": "購入"
        case "gacha": "ガチャ"
        case "achievement": "実績"
        case "exchange": "交換"
        case "expression": "ことば"
        case "checkin": "チェックイン"
        case "mission": "ミッション"
        case "admin_test": "テスト付与"
        default: "ポイント"
        }
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .black, design: .monospaced)).tracking(2).foregroundStyle(Pop.purple)
    }

    /// Used only before the server catalog arrives (or on an older backend).
    static let fallbackCatalog: [PFCloudState.CatalogItem] = [
        .init(item_id: "wordfriend", category: "title", name: "ことばの友", description: "ホームのバッジに、あなたの称号を。", cost: 50, rarity: "common", asset: "title.wordfriend", sort: 10),
        .init(item_id: "title_first_word", category: "title", name: "はじめの一歩", description: "はじめてことばを見つけた証。", cost: 0, rarity: "common", asset: "title.first_word", sort: 20),
        .init(item_id: "title_100_words", category: "title", name: "ことばの探求者", description: "100のことばを見つけた証。", cost: 0, rarity: "rare", asset: "title.100_words", sort: 30),
        .init(item_id: "title_7_days", category: "title", name: "七日つづき", description: "7日つづけて開いた証。", cost: 0, rarity: "rare", asset: "title.7_days", sort: 40),
        .init(item_id: "title_1000_words", category: "title", name: "ことばの灯火", description: "1000のことばを見つけた証。", cost: 0, rarity: "epic", asset: "title.1000_words", sort: 50),
        .init(item_id: "title_star", category: "title", name: "星のまたたき", description: "夜空にひかる、特別な称号。", cost: 200, rarity: "epic", asset: "title.star", sort: 60),
        .init(item_id: "momo", category: "character", name: "もも", description: "のんびり、きみのペースで。", cost: 0, rarity: "common", asset: "character.momo", sort: 110),
        .init(item_id: "soda", category: "character", name: "ソーダ", description: "ちょっとひと息、しゅわっと。", cost: 150, rarity: "common", asset: "character.soda", sort: 120),
        .init(item_id: "lemon", category: "character", name: "レモン", description: "小さなできたを、ひとつずつ。", cost: 150, rarity: "common", asset: "character.lemon", sort: 130),
        .init(item_id: "mint", category: "character", name: "ミント", description: "いつものことばに、深呼吸。", cost: 200, rarity: "rare", asset: "character.mint", sort: 140),
        .init(item_id: "lilac", category: "character", name: "ライラック", description: "今日はどんなことばに会える？", cost: 200, rarity: "rare", asset: "character.lilac", sort: 150),
        .init(item_id: "peach", category: "character", name: "ピーチ", description: "ありがとうって、あったかい。", cost: 300, rarity: "epic", asset: "character.peach", sort: 160),
        .init(item_id: "sora", category: "character", name: "そら", description: "雲よりも高く、気分は晴れ。", cost: 180, rarity: "rare", asset: "character.sora", sort: 170),
        .init(item_id: "hana", category: "character", name: "はな", description: "小さな花を、毎日に。", cost: 220, rarity: "rare", asset: "character.hana", sort: 180),
        .init(item_id: "yuzu", category: "character", name: "ゆず", description: "すっぱくても、あったかい。", cost: 260, rarity: "epic", asset: "character.yuzu", sort: 190),
        .init(item_id: "mochi", category: "character", name: "もち", description: "ふわふわ、やさしい手ざわり。", cost: 320, rarity: "epic", asset: "character.mochi", sort: 200),
        .init(item_id: "paper", category: "outfit", name: "いつものクリーム", description: "あたたかい、いつもの部屋。", cost: 0, rarity: "common", asset: "outfit.paper", sort: 210),
        .init(item_id: "sky", category: "outfit", name: "ソーダの空", description: "ホームやずかんを、さわやかな空色に。", cost: 100, rarity: "common", asset: "outfit.sky", sort: 220),
        .init(item_id: "sunset", category: "outfit", name: "夕焼けの部屋", description: "一日の終わりに、あたたかな色。", cost: 150, rarity: "rare", asset: "outfit.sunset", sort: 230),
        .init(item_id: "forest", category: "outfit", name: "森のこもれび", description: "木もれ日のやさしい部屋。", cost: 160, rarity: "rare", asset: "outfit.forest", sort: 240),
        .init(item_id: "default", category: "keyboard_theme", name: "いつものキーボード", description: "標準のキーボード配色。", cost: 0, rarity: "common", asset: "theme.default", sort: 310),
        .init(item_id: "theme_soda", category: "keyboard_theme", name: "ソーダ", description: "しゅわっと軽やかなキーボード。", cost: 120, rarity: "common", asset: "theme.soda", sort: 320),
        .init(item_id: "sakura", category: "keyboard_theme", name: "さくら", description: "やわらかな春色のキーボード。", cost: 200, rarity: "rare", asset: "theme.sakura", sort: 330),
        .init(item_id: "night", category: "keyboard_theme", name: "よるのしずく", description: "落ち着いた夜のキーボード。", cost: 250, rarity: "epic", asset: "theme.night", sort: 340)
    ]
}

private struct ShopPurchaseSheet: View {
    @ObservedObject var cloud: PositiveCloud
    let item: PFCloudState.CatalogItem
    let balance: Int
    let onComplete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var working = false
    @State private var error: String?

    private var shortfall: Int { max(0, item.cost - balance) }

    @ViewBuilder
    private var preview: some View {
        switch item.category {
        case "keyboard_theme":
            if let spec = KeyboardThemeCatalog.spec(id: item.item_id) {
                KeyboardThemePreview(spec: spec)
                    .frame(height: 132)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        case "character":
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Pop.colors[Pop.index(item.item_id)].opacity(0.2))
                Companion(index: Pop.index(item.item_id)).padding(.vertical, 8)
            }
            .frame(height: 132)
        case "outfit":
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(outfitColor(item.item_id))
                Companion(index: 0).frame(height: 64)
            }
            .frame(height: 92)
        default:
            RoundedRectangle(cornerRadius: 14).fill(Pop.pink.opacity(0.14))
                .frame(height: 82)
                .overlay(Image(systemName: "rosette").font(.system(size: 34)).foregroundStyle(Pop.pink))
        }
    }

    private func outfitColor(_ id: String) -> Color {
        switch id {
        case "sky": Pop.colors[1].opacity(0.45)
        case "sunset": Color(red: 1, green: 0.76, blue: 0.55)
        case "forest": Color(red: 0.72, green: 0.86, blue: 0.68)
        default: Pop.paper
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
            Text("PURCHASE CHECK").font(.system(size: 10, weight: .black, design: .monospaced)).tracking(2).foregroundStyle(Pop.purple)
            Text(item.name).font(.title2.bold())
            Text(item.description).font(.subheadline).foregroundStyle(.secondary)

            preview

            VStack(spacing: 10) {
                HStack { Text("必要ポイント"); Spacer(); Text("\(item.cost) pt").bold() }
                HStack { Text("いまのポイント"); Spacer(); Text("\(balance) pt") }
                Divider()
                HStack { Text("購入後"); Spacer(); Text("\(balance - item.cost) pt").bold().foregroundStyle(shortfall > 0 ? .red : Pop.purple) }
            }
            .padding(16).background(Pop.paper, in: RoundedRectangle(cornerRadius: 16))

            if shortfall > 0 {
                Text("あと \(shortfall) pt 必要です。ことばを届けてから、もう一度お試しください。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }

            Button {
                working = true; error = nil
                Task {
                    do {
                        try await cloud.purchase(itemID: item.item_id)
                        working = false
                        onComplete()
                        dismiss()
                    } catch {
                        working = false
                        self.error = error.localizedDescription
                    }
                }
            } label: {
                HStack {
                    Spacer()
                    if working { ProgressView().tint(.white) }
                    Text(working ? "購入しています" : "\(item.cost) ptで購入する").font(.headline)
                    Spacer()
                }
                .padding(16).foregroundStyle(.white)
                .background(shortfall > 0 ? Color.gray : Pop.purple, in: RoundedRectangle(cornerRadius: 15))
            }
            .disabled(working || shortfall > 0)

            Button("キャンセル") { dismiss() }.font(.subheadline.bold()).frame(maxWidth: .infinity)
                .disabled(working)
            }
            .padding(24)
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.light)
    }
}
