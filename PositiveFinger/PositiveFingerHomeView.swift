import SwiftUI
import Charts
import CoreImage.CIFilterBuiltins
import UIKit

struct PositiveFingerHomeView: View {
    var route: Binding<PositiveFingerRoute?> = .constant(nil)
    private enum CredentialField: Hashable { case email, password }
    @FocusState private var credentialField: CredentialField?
    @State private var showPassword = false
    @State private var showingKeyboardPreferences = false
    @State private var friendInvite: UUID?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var cloud = PositiveCloud.shared
    @State private var email = ""
    @State private var password = ""
    @State private var showingCloudAccount = false
    @State private var snapshot = PositiveActivityStore.Snapshot()
    @State private var tab = 0
    @State private var error: String?
    @State private var reveal: String?
    @State private var drawing = false
    @State private var showingCapsuleOdds = false
    @State private var capsuleOdds: [PFCapsuleEntry] = []
    @State private var capsuleOddsFailed = false
    @State private var playMode = 0
    @State private var signingUp = false
    @State private var nickname = ""
    @State private var rankingOptIn = false
    @State private var backgroundChoice = "paper"
    @State private var titleChoice = "none"
    @State private var profileMessage: String?
    @State private var confirmingAccountDeletion = false
    @State private var confirmingHistoryDeletion = false
    @State private var dataMessage: String?
    @State private var deletingAccount = false
    @State private var showingNotifications = false
    @State private var showingRanking = false
    @State private var showingFriendRoom = false
    @State private var collectionMode = 0
    @State private var choosingCompanion = false
    @State private var wordCategory = "すべて"
    @State private var readAnnouncementIDs: Set<String> = []
    #if DEBUG
    @State private var showingDebugMenu = false
    @State private var confirmingDebugReset = false
    @State private var debugMessage: String?
    #endif
    @State private var showSetup = false
    @State private var showLicenses = false
    @State private var showPrivacyPolicy = false
    private let store = PositiveActivityStore.shared

    var body: some View {
        Group {
            if !cloud.signedIn { welcome }
            else if cloud.state == nil { connectionScreen.transition(.opacity) }
            else if cloud.state?.profile.nickname_set != true { nicknameSetup }
            else { appTabs.transition(.opacity) }
        }
        .tint(Pop.purple).preferredColorScheme(.light)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: cloud.state != nil)
        .onAppear {
            // PositiveFinger deliberately starts with manual conversion, including existing installs.
            let defaults = UserDefaults(suiteName: PositiveActivityStore.appGroupID)
            if defaults?.bool(forKey: "pf_manual_conversion_migrated") != true {
                defaults?.set(false, forKey: "live_conversion")
                defaults?.set(true, forKey: "pf_manual_conversion_migrated")
            }
            refresh()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { refresh(); cloud.startLive(); Task { await cloud.sync(); refresh() } }
            else { cloud.stopLive() }
        }
        .task { await cloud.loadProviders() }
        .task { if cloud.signedIn { await cloud.sync(); refresh(); cloud.startLive() } }
        .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { _ in
            guard scenePhase == .active, cloud.signedIn else { return }
            Task { await cloud.sync(); refresh() }
        }
        .onReceive(cloud.$state) { _ in refresh(); loadReadAnnouncements(); reconcileKeyboardTheme() }
        .onAppear { handleRoute() }
        .onChange(of: route.wrappedValue) { handleRoute() }
        .onChange(of: cloud.state?.profile.nickname_set) { handleRoute() }
        .onChange(of: cloud.signedIn) { value in if !value { showingCloudAccount=false; showingRanking=false; showingNotifications=false; showingFriendRoom=false; friendInvite=nil; reveal=nil; nickname=""; password=""; capsuleOdds=[]; capsuleOddsFailed=false; showingCapsuleOdds=false; tab=0 } }
        .sheet(isPresented: $showingNotifications) { notifications }
        .sheet(isPresented: $showingRanking) { ranking }
        .sheet(isPresented: $showingCapsuleOdds) { capsuleOddsTable }
        .sheet(isPresented: $showingFriendRoom, onDismiss: { friendInvite = nil }) {
            FriendRoomView(cloud: cloud, invite: $friendInvite)
        }
        .sheet(isPresented: $showingKeyboardPreferences) {
            NavigationStack {
                Form { keyboardSettingsSection }
                    .navigationTitle("キーボード設定")
                    .toolbar { Button("閉じる") { showingKeyboardPreferences = false } }
            }
        }
        .sheet(isPresented: $showingCloudAccount) { cloudAccount }
        .alert("お知らせ", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
        .sheet(isPresented: $showSetup) { setup }
        #if DEBUG
        .sheet(isPresented: $showingDebugMenu) { debugMenu }
        #endif
        .sheet(isPresented: $showLicenses) {
            NavigationStack {
                ScrollView { Text(licenses).font(.caption).textSelection(.enabled).padding() }
                    .navigationTitle("ライセンス").toolbar { Button("閉じる") { showLicenses = false } }
            }
        }
        .sheet(isPresented: $showPrivacyPolicy) { PrivacyPolicyView() }
        .sensoryFeedback(.success, trigger: reveal) { _, new in new != nil }
        .sheet(item: Binding(get: { reveal.map { Prize(id: $0) } }, set: { reveal = $0?.id })) { prize in
            prizeView(prize.id).presentationDetents([.medium, .large])
        }
    }

    private func handleRoute() {
        switch route.wrappedValue {
        case .keyboardSettings:
            showingKeyboardPreferences = true
            route.wrappedValue = nil
        case .companions:
            guard cloud.state?.profile.nickname_set == true else { return }
            tab = 2
            collectionMode = 0
            route.wrappedValue = nil
        case .friendInvite(let code):
            guard cloud.state?.profile.nickname_set == true else { return }
            showingCloudAccount = false
            showingNotifications = false
            showingRanking = false
            friendInvite = code
            showingFriendRoom = true
            route.wrappedValue = nil
        case nil:
            break
        }
    }

    private var appTabs: some View {
        TabView(selection: $tab) {
            page { home }.tabItem { Label("ホーム", systemImage: "house.fill") }.tag(0)
            page {
                Picker("あそぶ", selection: $playMode) { Text("ガチャ").tag(0); Text("イベント").tag(1) }.pickerStyle(.segmented)
                if playMode == 0 { arcade } else { liveEvents }
            }.tabItem { Label("あそぶ", systemImage: "sparkles.rectangle.stack.fill") }.tag(1)
            page { collection }.tabItem { Label("ずかん", systemImage: "square.grid.2x2.fill") }.tag(2)
            page { PositiveShopView(cloud: cloud, snapshot: snapshot) { refresh() } }
                .tabItem { Label("ショップ", systemImage: "gift.fill") }.tag(3)
            NavigationStack { settings }.tabItem { Label("設定", systemImage: "slider.horizontal.3") }.tag(4)
        }
    }

    private func page<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            ScrollView { VStack(alignment: .leading, spacing: 24) { content() }.padding(22) }
                .background(roomBackground).foregroundStyle(Pop.ink)
                .toolbar(.hidden, for: .navigationBar)
                .refreshable { refresh() }
        }
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("POSITIVE").tracking(3)
                    Text("FINGER!").tracking(3)
                }.font(.system(size: 16, weight: .black, design: .rounded))
                Spacer()
                Button { showingNotifications = true } label: {
                    Image(systemName: "bell").font(.title3).padding(13).popPanel(.white,radius:18)
                        .overlay(alignment:.topTrailing) { if hasUnreadAnnouncements { Circle().fill(Pop.pink).frame(width:9,height:9).padding(5) } }
                }.accessibilityLabel(hasUnreadAnnouncements ? "お知らせ、未読あり" : "お知らせ")
            }
            HStack(spacing: 12) {
                Image(systemName: "sun.max.fill")
                    .font(.title2)
                    .foregroundStyle(Pop.purple)
                    .frame(width: 42, height: 42)
                    .background(.white, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("こんにちは、\(cloud.state?.profile.display_name ?? "")さん")
                        .font(.title3.bold())
                    Text(PositivePraise.message(for: snapshot.detectionCount))
                        .font(.caption)
                        .foregroundStyle(Pop.ink.opacity(0.7))
                        .lineSpacing(2)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Pop.yellow.opacity(0.16), in: RoundedRectangle(cornerRadius: 18))
            HStack(alignment: .top) {
                Text("ことばが、\nごほうびに。").font(.system(size: 34, weight: .black, design: .rounded)).lineSpacing(3)
                Spacer(minLength: 0)
                Text(equippedTitleLabel).font(.system(size: 12, weight: .black, design: .rounded)).padding(12)
                    .background(Pop.yellow, in: Capsule()).rotationEffect(.degrees(9)).padding(.top, 12)
            }
            VStack(spacing: 0) {
                HStack {
                    Text(Pop.names[Pop.index(snapshot.equipped)]).font(.headline.bold())
                    Spacer()
                    Text(companionGrowthStage(snapshot.equipped).title).font(.system(.caption, design: .monospaced).bold())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.white.opacity(0.7), in: Capsule())
                    Text("NO. \(String(format: "%02d", Pop.index(snapshot.equipped) + 1))").font(.system(.caption, design: .monospaced).bold())
                }
                CompanionPortrait(index: Pop.index(snapshot.equipped), stage: companionGrowthStage(snapshot.equipped))
                    .id(snapshot.equipped).padding(.vertical, 12)
                Text(Pop.notes[Pop.index(snapshot.equipped)]).font(.subheadline.bold()).padding(.bottom, 10)
                VStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.55))
                            Capsule().fill(Pop.purple).frame(width: geo.size.width * companionProgress)
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.45), value: companionProgress)
                        }
                    }.frame(height: 6)
                    Text(companionGrowthCaption)
                        .font(.caption.bold()).foregroundStyle(Pop.ink.opacity(0.8))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 10)
                NavigationLink {
                    CompanionGrowthPreview(index: Pop.index(snapshot.equipped), uses: companionUses)
                } label: {
                    HStack {
                        Label("成長アルバム", systemImage: "sparkles")
                        Spacer()
                        Text("\(companionUses)回").monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }.font(.subheadline.bold()).padding(12)
                        .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 15))
                }
                .padding(.bottom, 16)
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("つかえるポイント").font(.caption.bold())
                        (Text(snapshot.balance.formatted()).font(.system(size: 45, weight: .black, design: .rounded)) + Text(" pt").font(.headline))
                    }
                    Spacer()
                    Button { playMode = 0; tab = 1 } label: { Image(systemName: "arrow.up.right").font(.title2.bold()).frame(width: 50, height: 50).popPanel(Pop.yellow, radius: 18) }
                        .accessibilityLabel("ガチャへ")
                }.padding(.top, 18).overlay(alignment: .top) { Rectangle().frame(height: 1.5) }
            }.padding(20).popPanel(Pop.colors[Pop.index(snapshot.equipped)].opacity(0.28), radius: 28)
            cloudHome
            learningCourses
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("きょうのことば貯金").font(.headline)
                    Spacer()
                    Text("\(cloud.state?.wallet.earned_day == serverDay ? (cloud.state?.wallet.daily_earned ?? 0) : 0) / 100 pt").font(.caption.bold())
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Pop.ink.opacity(0.08))
                        Capsule().fill(Pop.purple).frame(width: geo.size.width * min(1, CGFloat(cloud.state?.wallet.earned_day == serverDay ? (cloud.state?.wallet.daily_earned ?? 0) : 0) / 100))
                    }
                }.frame(height: 12)
                Text("前向きな表現を確定すると +5 pt。\n無理せず、いつもの会話で。")
                    .font(.caption).lineSpacing(4).foregroundStyle(Pop.ink.opacity(0.65))
            }
            Button { showSetup = true } label: {
                HStack { Image(systemName: "keyboard"); Text("まずはキーボードを使ってみよう").font(.subheadline.bold()); Spacer(); Image(systemName: "chevron.right") }
                    .padding(17).popPanel(.white, radius: 18)
            }
            HStack(spacing: 14) {
                Button { playMode = 1; tab = 1 } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "flag.2.crossed.fill").font(.title2)
                        Text("みんなのクエスト").font(.subheadline.bold())
                        Text("イベントを見る →").font(.caption)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(16).popPanel(Pop.colors[3].opacity(0.3))
                }
                Button { tab = 3 } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "gift.fill").font(.title2)
                        Text("ポイント交換所").font(.subheadline.bold())
                        Text("ごほうびを選ぶ →").font(.caption)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(16).popPanel(Pop.yellow.opacity(0.4))
                }
            }.buttonStyle(PositivePressStyle())
            Text("アプリ内専用ポイントです。現金・ギフト券への交換はまだありません。")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var learningCourses: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("情報モラル学習", systemImage: "book.closed.fill").font(.headline)
            Text("アプリと同じアカウントで学習記録を引き継げます。")
                .font(.caption).foregroundStyle(Pop.ink.opacity(0.7))
            HStack(spacing: 10) {
                learningCourseLink("低学年向け", page: "lower.html")
                learningCourseLink("高学年向け", page: "upper.html")
            }
        }
        .padding(16).popPanel(.white, radius: 18)
    }

    private func learningCourseLink(_ title: String, page: String) -> some View {
        let base = URL(string: "https://runrun128.github.io/PositiveFinger/manabi/")!
        return Link(destination: base.appendingPathComponent(page)) {
            HStack(spacing: 6) {
                Text(title).font(.subheadline.bold())
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.caption)
            }
            .padding(.horizontal, 10).padding(.vertical, 12)
            .background(Pop.pink.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
        }
        .accessibilityHint("ブラウザで教材を開きます")
    }

    private var arcade: some View {
        VStack(alignment: .leading, spacing: 22) {
            eyebrow("THE CAPSULE CLUB")
            Text("次は、だれに\n会えるかな？").font(.system(size: 32, weight: .black, design: .rounded))
            HStack { Text("相棒カプセル").font(.headline); Spacer(); Text("全\(PositiveActivityStore.characters.count)種").font(.caption.bold()).padding(8).background(.white, in: Capsule()) }
            ZStack {
                RoundedRectangle(cornerRadius: 36).fill(Pop.colors[1].opacity(0.28))
                VStack(spacing: 0) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 55).fill(.white.opacity(0.7)).overlay(RoundedRectangle(cornerRadius: 55).stroke(Pop.ink, lineWidth: 2))
                        HStack(spacing: -16) {
                            ForEach(0..<3) { i in Companion(index: i).frame(width: 84, height: 100).rotationEffect(.degrees(Double(i - 1) * 18)) }
                        }.padding(.top, 14)
                        Text("PF").font(.system(size: 15, weight: .black, design: .rounded)).offset(y: -65)
                    }.frame(height: 192)
                    VStack(spacing: 12) {
                        Text("GOOD WORDS, GOOD FRIENDS").font(.system(size: 9, weight: .black, design: .monospaced)).tracking(1)
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 33, weight: .bold))
                            .rotationEffect(.degrees(drawing && !reduceMotion ? 180 : 0))
                            .animation(.easeInOut(duration: 0.5), value: drawing)
                            .frame(width: 70, height: 70).popPanel(Pop.yellow, radius: 35)
                        Capsule().fill(Pop.ink).frame(width: 90, height: 15)
                    }.frame(maxWidth: .infinity).padding(18).background(Pop.pink)
                        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Pop.ink, lineWidth: 2))
                }.frame(maxWidth: 245).padding(26)
            }.frame(height: 365)
            Button(action: draw) {
                HStack {
                    Text(drawing ? "抽選結果を読み込み中…" : cloud.hasPendingDraw ? "抽選結果を確認" : "1回まわす").font(.headline)
                    Spacer()
                    if !cloud.hasPendingDraw { Text("25 pt").font(.headline) }
                }
                    .padding(20).foregroundStyle(.white).popPanel(Pop.purple, radius: 20)
            }.buttonStyle(PositivePressStyle())
                .disabled(drawing || cloud.busy || (!cloud.hasPendingDraw && (snapshot.balance < 25 || capsuleOdds.isEmpty)))
                .opacity(!cloud.hasPendingDraw && snapshot.balance < 25 ? 0.5 : 1)
            Text(snapshot.balance < 25 ? "あと \(25 - snapshot.balance) pt でまわせるよ。" : "いま \(snapshot.balance) pt ／ 1回 25 pt")
                .font(.subheadline.bold()).frame(maxWidth: .infinity)
            Button { showingCapsuleOdds = true } label: {
                Label("レア度・提供割合を見る", systemImage: "list.bullet.rectangle")
                    .font(.subheadline.bold())
            }
            if capsuleOddsFailed {
                Text("提供割合を取得できませんでした。表から再読み込みできます。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("重複あり。出会った相棒はずかんに残ります。ポイントの購入はありません。")
                .font(.caption).foregroundStyle(.secondary)
        }
        .task { if capsuleOdds.isEmpty { await loadCapsuleOdds() } }
    }

    private var capsuleOddsTable: some View {
        NavigationStack {
            List {
                if capsuleOdds.isEmpty {
                    if capsuleOddsFailed {
                        Text("提供割合を読み込めませんでした。")
                        Button("再読み込み") { Task { await loadCapsuleOdds() } }
                    } else {
                        ProgressView("提供割合を読み込み中")
                    }
                }
                ForEach(PFCapsuleEntry.Rarity.allCases, id: \.self) { rarity in
                    let entries = capsuleOdds.filter { $0.rarity == rarity }
                    if !entries.isEmpty {
                        Section {
                            ForEach(entries) { entry in
                                HStack(spacing: 12) {
                                    let index = Pop.index(entry.item_id)
                                    Companion(index: index).frame(width: 36, height: 42).accessibilityHidden(true)
                                    Text(Pop.names[index])
                                    Spacer()
                                    Text(oddsLabel(entry.odds_bps)).monospacedDigit()
                                }.accessibilityElement(children: .combine)
                            }
                        } header: {
                            HStack {
                                Text(rarity.title)
                                Spacer()
                                Text(oddsLabel(entries.reduce(0) { $0 + $1.odds_bps }))
                            }
                        }
                    }
                }
            }
            .navigationTitle("レア度・提供割合")
            .toolbar { Button("閉じる") { showingCapsuleOdds = false } }
            .task { if capsuleOdds.isEmpty { await loadCapsuleOdds() } }
        }
    }

    private func oddsLabel(_ basisPoints: Int) -> String {
        (Double(basisPoints) / 10_000).formatted(.percent.precision(.fractionLength(0...2)))
    }

    private func loadCapsuleOdds() async {
        do {
            capsuleOdds = try await cloud.capsuleOdds()
            capsuleOddsFailed = false
        } catch {
            if !Task.isCancelled { capsuleOddsFailed = true }
        }
    }

    private var collection: some View {
        VStack(alignment: .leading, spacing: 20) {
            eyebrow("YOUR LITTLE FRIENDS")
            Picker("ずかん", selection: $collectionMode) {
                Text("相棒").tag(0)
                Text("ことば").tag(1)
            }
            .pickerStyle(.segmented)
            if collectionMode == 0 { companionCollection } else { wordBook }
        }
    }

    private var companionCollection: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline) {
                Text("相棒ずかん").font(.system(size: 32, weight: .black, design: .rounded))
                Spacer()
                Text("\(PositiveActivityStore.characters.filter { PositiveActivityStore.freeCharacters.contains($0) || snapshot.collection[$0, default: 0] > 0 }.count) / \(PositiveActivityStore.characters.count)").font(.headline)
            }
            Text("集めて、選んで。ホームでいっしょに。").font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                ForEach(Array(PositiveActivityStore.characters.enumerated()), id: \.element) { i, id in
                    let unlocked = PositiveActivityStore.freeCharacters.contains(id) || snapshot.collection[id, default: 0] > 0
                    Button {
                        chooseCompanion(id)
                    } label: {
                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Text(String(format: "NO. %02d", i + 1))
                                if PositiveActivityStore.newCharacters.contains(id) {
                                    Text("NEW").font(.system(size: 8, weight: .black, design: .monospaced))
                                        .padding(.horizontal, 5).padding(.vertical, 2)
                                        .background(Pop.pink.opacity(0.2), in: Capsule())
                                }
                                Spacer()
                                if snapshot.equipped == id { Image(systemName: "checkmark.circle.fill") }
                            }.font(.caption2.bold())
                            if unlocked { Companion(index: i, growthStage: companionGrowthStage(id)).frame(height: 90) }
                            else { Image(systemName: "questionmark").font(.system(size: 36, weight: .black, design: .rounded)).frame(height: 90).opacity(0.3) }
                            Text(unlocked ? Pop.names[i] : "？？？").font(.headline)
                            if unlocked {
                                Text(companionGrowthStage(id).title).font(.caption.bold())
                                    .padding(.horizontal, 9).padding(.vertical, 3)
                                    .background(.white.opacity(0.8), in: Capsule())
                            }
                            Text(id == "momo" ? "はじめの相棒" : unlocked ? "\(snapshot.collection[id, default: 0])回出会った" : "カプセルで出会おう").font(.caption2)
                        }.padding(14).frame(maxWidth: .infinity).popPanel(unlocked ? Pop.colors[i].opacity(0.24) : .white, radius: 22)
                    }.buttonStyle(PositivePressStyle()).disabled(!unlocked || choosingCompanion || cloud.busy)
                }
            }
        }
    }

    private func chooseCompanion(_ id: String) {
        guard !choosingCompanion, cloud.state?.profile.equipped_character != id else { return }
        choosingCompanion = true
        Task {
            defer { choosingCompanion = false }
            do {
                try await equipCompanion(id)
            } catch { self.error = error.localizedDescription }
        }
    }

    private func equipCompanion(_ id: String) async throws {
        guard let userID = cloud.state?.profile.id else {
            throw PositiveCloud.CloudError.text("ログインしてください。")
        }
        try await cloud.equip(slot: "character", itemID: id)
        guard cloud.signedIn, cloud.state?.profile.id == userID else {
            throw PositiveCloud.CloudError.text("アカウントが切り替わりました。")
        }
        // If another sync is running, use the local inventory when it already has this companion.
        let updated = try store.snapshot()
        if updated.equipped != id,
           PositiveActivityStore.freeCharacters.contains(id) || updated.collection[id, default: 0] > 0 {
            try store.equip(id)
        }
        refresh()
    }

    private var wordBook: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("ポジティブ\nことば図鑑").font(.system(size: 30, weight: .black, design: .rounded)).lineSpacing(2)
                Spacer()
                Text("\(snapshot.collectedWords.count)語").font(.headline)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Pop.yellow, in: Capsule())
            }
            myWords

            Text("気になったことばを、今日の会話で使ってみてください。")
                .font(.subheadline).foregroundStyle(Pop.ink.opacity(0.65)).lineSpacing(3)

            VStack(alignment: .leading, spacing: 8) {
                Text("きょうの一語").font(.system(size: 10, weight: .black, design: .monospaced)).tracking(2).foregroundStyle(Pop.purple)
                Text(todayWord.word).font(.title2.bold())
                Text(todayWord.note).font(.subheadline).foregroundStyle(Pop.ink.opacity(0.75)).lineSpacing(3)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Pop.yellow.opacity(0.28), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Pop.ink.opacity(0.06)))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PositiveWordBook.categories, id: \.self) { category in
                        Button { wordCategory = category } label: {
                            Text(category)
                                .font(.caption.bold())
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .foregroundStyle(wordCategory == category ? .white : Pop.ink)
                                .background(wordCategory == category ? Pop.purple : Color.white, in: Capsule())
                                .overlay(Capsule().stroke(Pop.ink.opacity(wordCategory == category ? 0 : 0.1)))
                        }
                        .buttonStyle(PositivePressStyle())
                    }
                }
            }

            LazyVStack(spacing: 12) {
                ForEach(filteredWords) { entry in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(entry.word).font(.title3.bold())
                            Text(entry.reading).font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text(entry.category).font(.caption2.bold())
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(PositiveWordBook.color(for: entry.category), in: Capsule())
                        }
                        Text(entry.note).font(.subheadline).foregroundStyle(Pop.ink.opacity(0.75)).lineSpacing(3)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Pop.ink.opacity(0.06)))
                }
            }
        }
    }

    private var myWords: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("使ったことばを集める", isOn: Binding(
                get: { snapshot.collectsWords },
                set: { enabled in
                    do {
                        try store.setWordCollection(enabled)
                        refresh()
                        if enabled { Task { await cloud.sync(); refresh() } }
                    } catch { self.error = "図鑑の設定を保存できませんでした。" }
                }
            )).font(.subheadline.bold())
            Text("オンにすると、キーボードで検出した辞書内のポジティブ語が自分の図鑑に増えます。単語だけをアカウントで同期します。")
                .font(.caption).foregroundStyle(.secondary)
            if let message = cloud.wordBookSyncMessage, snapshot.collectsWords {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            Text("集めたことば").font(.headline)
            if snapshot.collectedWords.isEmpty {
                Text("「ありがとう」などを入力して、最初のことばを集めよう。")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 95))], alignment: .leading, spacing: 8) {
                    ForEach(snapshot.collectedWords.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, id: \.self) { word in
                        Text(word).font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(Pop.colors[1].opacity(0.23), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }.padding(16).background(.white, in: RoundedRectangle(cornerRadius: 18))
    }

    private var todayWord: PositiveWordEntry {
        PositiveWordBook.word(on: Date())
    }

    private var filteredWords: [PositiveWordEntry] {
        wordCategory == "すべて" ? PositiveWordBook.entries : PositiveWordBook.entries.filter { $0.category == wordCategory }
    }

    private var cloudHome: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let state = cloud.state {
                HStack(alignment: .center, spacing: 14) {
                    ZStack {
                        Circle().fill(state.wallet.checkin_day == serverDay ? Color.white.opacity(0.7) : Pop.yellow)
                        Image(systemName: "sun.max.fill")
                            .font(.title2)
                            .foregroundStyle(Pop.purple)
                    }
                    .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.wallet.checkin_day == serverDay ? "今日も来てくれてありがとう" : "今日のごほうびをどうぞ")
                            .font(.title3.bold())
                            .foregroundStyle(Pop.ink)
                        Text("連続チェックイン \(state.wallet.streak) 日")
                            .font(.subheadline)
                            .foregroundStyle(Pop.ink.opacity(0.65))
                    }
                    Spacer(minLength: 8)
                    Button { cloudAction("checkin") } label: {
                        Text(state.wallet.checkin_day == serverDay ? "受取済み" : "+10 pt")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(state.wallet.checkin_day == serverDay ? Color.white.opacity(0.65) : Pop.yellow, in: Capsule())
                    }
                    .disabled(cloud.busy || state.wallet.checkin_day == serverDay)
                }
                .padding(16)
                .background(Pop.yellow.opacity(0.2), in: RoundedRectangle(cornerRadius: 20))

                dailyMissions

                VStack(spacing: 10) {
                    Button { showingRanking = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "chart.bar.xaxis").font(.title3).foregroundStyle(Pop.purple)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("みんなのことばランキング").font(.subheadline.bold())
                                Text("上位50人と自分の順位を見る").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(14)
                        .background(Pop.paper, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(PositivePressStyle())

                    Button { showingFriendRoom = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.2.fill").font(.title3).foregroundStyle(Pop.purple)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("フレンドルーム").font(.subheadline.bold())
                                Text("リンクやQRで招待して、きょうのことばを競おう").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(14)
                        .background(Pop.purple.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(PositivePressStyle())
                }
            }
            if !snapshot.cloudEvents.isEmpty { Label("ポイントを同期しています", systemImage: "arrow.triangle.2.circlepath").font(.caption).foregroundStyle(.secondary) }
            if let message = cloud.message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(20)
        .background(.white, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Pop.ink.opacity(0.06)))
    }
    private var dailyMissions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("きょうのミッション").font(.title3.bold())
            Text("毎日0時（日本時間）に2つのミッションが選ばれます。")
                .font(.caption).foregroundStyle(.secondary)
            if let missions = cloud.dailyMissions, missions.day == serverDay {
                ForEach(missions.items) { mission in
                    missionRow(mission, day: missions.day)
                }
            } else if let message = cloud.missionsMessage {
                Text(message).font(.caption).foregroundStyle(.secondary)
                Button("読み込み直す") { Task { await cloud.sync() } }
            } else {
                PositiveSkeleton(rows: 2, label: "ミッションを読み込み中")
            }
        }
    }

    private func missionRow(_ mission: PFDailyMissions.Mission, day: String) -> some View {
        let progress = min(mission.progress, mission.target)
        let muted = mission.claimed || mission.limit_reached
        let status = mission.claimed ? "受取済み" : muted ? "本日終了" : mission.ready ? "+\(mission.reward) ptを受け取る" : "達成前"
        return VStack(alignment: .leading, spacing: 8) {
            Label(mission.title, systemImage: mission.claimed ? "checkmark.circle.fill" : "flag.fill")
                .font(.subheadline.bold())
                .foregroundStyle(mission.claimed ? .secondary : Pop.ink)
            Text(mission.detail).font(.caption).foregroundStyle(.secondary)
            HStack {
                ProgressView(value: Double(progress), total: Double(mission.target))
                    .tint(mission.claimed ? .gray : Pop.purple)
                Text("\(progress)/\(mission.target)").font(.caption.monospacedDigit())
            }
            Button {
                Task {
                    do { try await cloud.claimDailyMission(id: mission.id, day: day); refresh() }
                    catch { self.error = error.localizedDescription }
                }
            } label: {
                Text(status).font(.caption.bold())
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(mission.ready ? Pop.yellow : .gray.opacity(0.14), in: Capsule())
            }
            .buttonStyle(PositivePressStyle())
            .disabled(cloud.busy || !mission.ready)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(mission.ready ? Pop.yellow.opacity(0.12) : Pop.paper, in: RoundedRectangle(cornerRadius: 16))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: mission.claimed)
        .sensoryFeedback(.success, trigger: mission.claimed) { old, new in !old && new }
    }

    private var serverDay: String {
        var calendar = Calendar(identifier:.gregorian); calendar.timeZone = TimeZone(identifier:"Asia/Tokyo")!
        let p = calendar.dateComponents([.year,.month,.day],from:Date())
        return String(format:"%04d-%02d-%02d",p.year!,p.month!,p.day!)
    }
    private var cloudAccount: some View {
        NavigationStack {
            Form {
                Section("アカウント") {
                    Text(cloud.state?.profile.display_name ?? "接続中")
                    Text("ポイント・相棒はこのアカウントで共有されます。").font(.caption)
                    Button("同期し直す") { Task { await cloud.sync(); refresh(); cloud.startLive() } }
                    Button("ログアウト",role:.destructive) { cloud.signOut(); refresh() }
                }
                linkedAccountsSection
                Section { NavigationLink("データ管理・削除") { dataManagement } }
            }
            .task {
                await cloud.loadProviders()
                await cloud.loadIdentityProviders()
            }
            .navigationTitle("アカウント").toolbar { Button("閉じる") { showingCloudAccount=false } }
        }
    }
    private var linkedAccountsSection: some View {
        Section("アカウント連携") {
            Text("今のアカウントにログイン方法を追加します。ポイントと相棒はそのまま使えます。")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(["apple", "google"], id: \.self) { provider in
                let title = provider == "apple" ? "Apple" : "Google"
                if cloud.identityProviders.contains(provider) {
                    Label(title + "と連携済み", systemImage: "checkmark.circle.fill")
                } else if cloud.providers.contains(provider) {
                    Button(title + "を連携する") { cloud.linkIdentity(provider: provider) }
                        .disabled(cloud.busy)
                }
            }
            if let message = cloud.identityMessage {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func authenticate(_ signUp: Bool) {
        guard canAuthenticate else { return }
        credentialField = nil
        let value = password
        Task {
            await cloud.authenticate(email: email, password: value, signUp: signUp)
            if cloud.signedIn || cloud.confirmationEmail != nil { password = "" }
            if cloud.state != nil { showingCloudAccount = false }
            refresh()
        }
    }
    private func cloudAction(_ action:String, item:String? = nil) {
        Task {
            do { _ = try await cloud.perform(action,item:item); refresh() }
            catch { self.error=error.localizedDescription }
        }
    }
    private var liveEvents: some View {
        VStack(alignment:.leading,spacing:20) {
            eyebrow("TOGETHER, A LITTLE BETTER")
            Text("ひとりの一歩が、\nみんなの力に。").font(.system(size:32,weight:.black,design:.rounded))
            if let state=cloud.state {
                if state.events.isEmpty { Text("次のイベントを準備しています。お知らせを楽しみに！").font(.subheadline) }
                ForEach(state.events) { event in
                    let member=state.memberships.first { $0.event_id==event.id }
                    VStack(alignment:.leading,spacing:16) {
                        Text(event.title).font(.title2.bold())
                        Text(event.description).font(.subheadline)
                        ProgressView(value:Double(min(event.progress,event.goal)),total:Double(event.goal)).tint(Pop.purple)
                        Text("みんなで \(event.progress) / \(event.goal) 回").font(.headline)
                        Text("あなたの貢献 \(member?.contribution ?? 0) 回 · 達成報酬 \(event.reward) pt").font(.caption)
                        if let member {
                            Button(member.claimed ? "報酬受取済み" : "達成報酬を受け取る") { cloudAction("claim_event",item:event.id) }
                                .disabled(cloud.busy || member.claimed || member.contribution<1 || event.progress<event.goal)
                        } else {
                            Button("イベントに参加する") { cloudAction("join_event",item:event.id) }.disabled(cloud.busy)
                        }
                    }.padding(20).popPanel(Pop.colors[3].opacity(0.25))
                }
            } else { Text("ログインして、みんなで同じクエストに参加しよう。"); Button("登録・ログイン") { showingCloudAccount=true } }
        }
    }

    private var canAuthenticate: Bool {
        let parts = email.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "@", omittingEmptySubsequences: false)
        return !cloud.busy && parts.count == 2 && parts.allSatisfy { !$0.isEmpty && !$0.contains(where: \.isWhitespace) }
            && password.count >= (signingUp ? 8 : 1)
    }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("POSITIVE FINGER").font(.caption.bold()).tracking(3)
                Text(signingUp ? "アカウントを作る" : "おかえりなさい")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                Text("いつものことばに、小さなごほうび。").foregroundStyle(.secondary)
                if case .friendInvite = route.wrappedValue {
                    Label("ログインすると招待されたルームに参加できます。", systemImage: "person.2")
                        .font(.subheadline)
                }
                Picker("アカウント", selection: $signingUp) {
                    Text("ログイン").tag(false)
                    Text("新規登録").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(cloud.busy)
                .onChange(of: signingUp) { _ in
                    cloud.clearAuthNotice()
                    password = ""
                    showPassword = false
                }

                if cloud.confirmationEmail == nil { socialSignIn }
                if let address = cloud.confirmationEmail {
                    confirmationForm(address)
                } else {
                    credentialsForm
                }
                if let message = cloud.message {
                    Text(message).font(.subheadline).foregroundStyle(Pop.purple)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Pop.paper)
        .foregroundStyle(Pop.ink)
    }

    @ViewBuilder
    private var socialSignIn: some View {
        if !cloud.providers.isEmpty {
            Text("またはメールアドレスで続ける").font(.caption).foregroundStyle(.secondary)
            ForEach(cloud.providers, id: \.self) { provider in
                Button {
                    credentialField = nil
                    cloud.clearAuthNotice()
                    cloud.signIn(provider: provider)
                } label: {
                    HStack {
                        Text(provider == "apple" ? "Appleで続ける" : provider == "google" ? "Googleで続ける" : "LINEで続ける")
                        Spacer()
                        Image(systemName: "arrow.up.forward")
                    }
                    .font(.subheadline.bold()).padding(14)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Pop.ink.opacity(0.18)))
                }
                .disabled(cloud.busy)
            }
        }
    }

    private var credentialsForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("メールアドレス").font(.caption.bold())
            TextField("you@example.com", text: $email)
                .textContentType(.username).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($credentialField, equals: .email)
                .submitLabel(.next).onSubmit { credentialField = .password }
                .padding(14).background(Pop.paper, in: RoundedRectangle(cornerRadius: 12))
            Text("パスワード").font(.caption.bold())
            HStack {
                Group {
                    if showPassword { TextField("パスワード", text: $password) }
                    else { SecureField("パスワード", text: $password) }
                }
                .textContentType(signingUp ? .newPassword : .password)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($credentialField, equals: .password)
                .submitLabel(.go).onSubmit { authenticate(signingUp) }
                Button { showPassword.toggle() } label: {
                    Image(systemName: showPassword ? "eye.slash" : "eye")
                }
                .buttonStyle(PositivePressStyle())
                .accessibilityLabel(showPassword ? "パスワードを隠す" : "パスワードを表示")
            }
            .padding(14).background(Pop.paper, in: RoundedRectangle(cornerRadius: 12))
            if signingUp {
                Text("8文字以上。登録後にメールアドレスを確認します。").font(.caption).foregroundStyle(.secondary)
            }
            Button { authenticate(signingUp) } label: {
                HStack {
                    if cloud.busy { ProgressView().tint(.white) }
                    Text(signingUp ? "アカウントを作成" : "ログイン").font(.headline)
                }
                .frame(maxWidth: .infinity).padding(15)
                .foregroundStyle(.white)
                .background(canAuthenticate ? Pop.purple : .gray, in: RoundedRectangle(cornerRadius: 15))
            }
            .disabled(!canAuthenticate)

        }
        .padding(18).background(.white, in: RoundedRectangle(cornerRadius: 24))
    }

    private func confirmationForm(_ address: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("確認メールを開いてください", systemImage: "envelope.badge").font(.headline)
            Text(address).font(.subheadline.bold()).textSelection(.enabled)
            Text("メール内のリンクを開いたあと、このアプリに戻ってログインしてください。")
                .font(.subheadline).foregroundStyle(.secondary)
            Button("ログインに進む") { signingUp = false }
                .buttonStyle(.borderedProminent)
                .disabled(cloud.busy)
            Button("確認メールを再送") {
                Task { await cloud.resendConfirmation(to: address) }
            }
            .disabled(cloud.busy)
            Button("メールアドレスを修正") { cloud.clearAuthNotice(); credentialField = .email }
                .disabled(cloud.busy)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 24))
    }
    private var connectionScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let message = cloud.message {
                    Label("接続できませんでした", systemImage: "cloud.slash").font(.title2.bold())
                    Text(message).font(.subheadline).foregroundStyle(.secondary)
                    Button("もう一度接続する") { Task { await cloud.sync(); refresh() } }
                        .buttonStyle(.borderedProminent).disabled(cloud.busy)
                    Button("別のアカウントでログイン") { cloud.signOut() }
                } else {
                    Text("ホームを準備しています").font(.title2.bold())
                    PositiveSkeleton(rows: 4, label: "ホームを読み込み中")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .background(Pop.paper)
    }

    private var nicknameSetup: some View {
        NavigationStack {
            Form {
                Section { Text("はじめまして！").font(.title.bold()); Text("アプリで使うニックネームを決めよう。あとからマイページで変更できます。") }
                Section("ニックネーム") { TextField("2〜16文字",text:$nickname).textInputAutocapitalization(.never); Text("本名やメールアドレスを使う必要はありません。").font(.caption) }
                Section {
                    Toggle("ランキングに参加する",isOn:$rankingOptIn)
                    Text("参加すると、ニックネームと、言葉で獲得した累計ポイントが他の利用者に表示されます。いつでも変更できます。").font(.caption)
                }
                Section { Button("この名前ではじめる") { saveProfile() }.disabled(cloud.busy || !validNickname) }
                if let profileMessage { Text(profileMessage).font(.caption) }
                Section { Button("ログアウト") { cloud.signOut() } }
            }.navigationTitle("あなたのことを教えてね")
                .onAppear { loadProfileDraft() }
        }
    }
    private var validNickname: Bool { let n=nickname.trimmingCharacters(in:.whitespacesAndNewlines); return (2...16).contains(n.count) }
    private func loadProfileDraft() {
        if let p=cloud.state?.profile {
            nickname=p.nickname_set == true ? p.display_name : ""
            rankingOptIn=p.leaderboard_opt_in ?? false
            backgroundChoice=p.background ?? "paper"; titleChoice=p.title ?? "none"
        }
        profileMessage=nil
    }
    private func saveProfile() {
        Task {
            do {
                try await cloud.updateProfile(name:nickname.trimmingCharacters(in:.whitespacesAndNewlines),ranking:rankingOptIn,background:backgroundChoice,title:titleChoice)
                profileMessage="保存しました。"; refresh()
            } catch { profileMessage=error.localizedDescription }
        }
    }
    private var myPage: some View {
        Form {
            Section { HStack { Companion(index:Pop.index(snapshot.equipped), growthStage: companionGrowthStage(snapshot.equipped)).frame(width:70,height:80); VStack(alignment:.leading,spacing:6) { Text(cloud.state?.profile.display_name ?? "").font(.title3.bold()); Text("会員ID：" + String((cloud.state?.profile.id ?? "").suffix(8))).font(.caption).textSelection(.enabled) } } }
            Section("ニックネーム") { TextField("2〜16文字",text:$nickname); Text("本名でなくても大丈夫。同じ名前の人がいる場合があります。").font(.caption) }
            Section("ランキング") {
                Toggle("ランキングに参加する",isOn:$rankingOptIn)
                Text("参加中はニックネームと累計のことばポイントを公開します。テスト付与やチェックイン分は順位に含めません。").font(.caption)
            }
            Section { Button("変更を保存") { saveProfile() }.disabled(cloud.busy || !validNickname) }
            Section { NavigationLink("データ管理・削除") { dataManagement } }
            if let profileMessage { Text(profileMessage).font(.caption) }
        }
        .navigationTitle("マイページ")
        .onAppear { loadProfileDraft() }
    }

    private var dataManagement: some View {
        Form {
            Section("このiPhone") {
                Text("検出回数とことばの記録を消去します。ポイントや購入履歴は保持されます。")
                    .font(.caption).foregroundStyle(.secondary)
                Button("このiPhoneの検出記録を消去", role: .destructive) { confirmingHistoryDeletion = true }
                    .disabled(deletingAccount || snapshot.detectionCount == 0)
            }
            Section("アカウントとクラウド") {
                Text("アカウント、ポイント、相棒、購入・獲得履歴、学習記録、ことば図鑑、ランキング掲載、ルームの参加情報を削除します。自分が作ったルームも削除されます。")
                    .font(.caption).foregroundStyle(.secondary)
                Button(deletingAccount ? "削除しています…" : "アカウントを削除", role: .destructive) {
                    confirmingAccountDeletion = true
                }
                .disabled(cloud.busy || deletingAccount)
                if deletingAccount { ProgressView().accessibilityLabel("アカウントを削除しています") }
            }
            if let dataMessage { Text(dataMessage).font(.footnote).accessibilityAddTraits(.updatesFrequently) }
        }
        .navigationTitle("データ管理")
        .confirmationDialog("このiPhoneの検出記録を消去しますか？", isPresented: $confirmingHistoryDeletion, titleVisibility: .visible) {
            Button("検出記録を消去", role: .destructive) {
                do {
                    try store.eraseDetectionHistory()
                    refresh()
                    dataMessage = "検出記録を消去しました。"
                } catch { dataMessage = "検出記録を消去できませんでした。" }
            }
            Button("キャンセル", role: .cancel) {}
        }
        .confirmationDialog("アカウントを削除しますか？", isPresented: $confirmingAccountDeletion, titleVisibility: .visible) {
            Button("アカウントとデータを削除", role: .destructive) {
                deletingAccount = true
                dataMessage = nil
                Task {
                    defer { deletingAccount = false }
                    do { try await cloud.deleteAccount() }
                    catch {
                        if cloud.signedIn { dataMessage = error.localizedDescription }
                        else { self.error = error.localizedDescription }
                    }
                }
            }
            Button("キャンセル", role: .cancel) {}
        } message: { Text("この操作は元に戻せません。ログインにも使えなくなります。") }
    }

    private var appearance: some View {
        Form {
            Section("ルーム") {
                Picker("ルーム",selection:$backgroundChoice) {
                    ForEach(outfitOptions) { item in Text(item.name).tag(item.item_id) }
                }.pickerStyle(.inline)
                Text("ルームの着せ替えはショップの「着せ替え」から入手できます。").font(.caption)
            }
            Section("称号") {
                Picker("称号",selection:$titleChoice) {
                    Text("表示しない").tag("none")
                    ForEach(titleOptions) { item in Text(item.name).tag(item.item_id) }
                }.pickerStyle(.inline)
                Text("称号はショップ・実績で入手できます。").font(.caption)
            }
            Section { Button("着せ替えを保存") { saveProfile() }.disabled(cloud.busy) }
            if let profileMessage { Text(profileMessage).font(.caption) }
        }.navigationTitle("称号・ルーム").onAppear { loadProfileDraft() }
    }

    private var outfitOptions: [PFCloudState.CatalogItem] {
        let remote = (cloud.state?.catalog ?? []).filter { $0.category == "outfit" }
        let list = remote.isEmpty ? PositiveShopView.fallbackCatalog.filter { $0.category == "outfit" } : remote
        return list.filter { $0.cost == 0 || snapshot.ownedItems.contains($0.item_id) }.sorted { $0.sort < $1.sort }
    }
    private var titleOptions: [PFCloudState.CatalogItem] {
        let remote = (cloud.state?.catalog ?? []).filter { $0.category == "title" && $0.item_id != "none" }
        let list = remote.isEmpty ? PositiveShopView.fallbackCatalog.filter { $0.category == "title" } : remote
        return list.filter { snapshot.ownedItems.contains($0.item_id) }.sorted { $0.sort < $1.sort }
    }
    private var hasUnreadAnnouncements: Bool { !(cloud.state?.announcements ?? []).filter { !readAnnouncementIDs.contains($0.id) }.isEmpty }
    private func loadReadAnnouncements() {
        readAnnouncementIDs=Set(UserDefaults.standard.stringArray(forKey:"pf.readAnnouncements."+(cloud.state?.profile.id ?? "")) ?? [])
    }
    private var notifications: some View {
        NavigationStack {
            List {
                if let notes=cloud.state?.announcements, !notes.isEmpty {
                    ForEach(notes) { note in
                        VStack(alignment:.leading,spacing:12) {
                            Text(note.kind).font(.caption.bold()).foregroundStyle(Pop.purple)
                            Text(note.title).font(.headline)
                            Text(note.body).font(.subheadline).lineSpacing(4).textSelection(.enabled)
                        }.padding(.vertical,10)
                    }
                } else { Label("新しいお知らせはありません",systemImage:"bell.slash").foregroundStyle(.secondary) }
            }.navigationTitle("お知らせ").toolbar { Button("閉じる") { showingNotifications=false } }
                .refreshable { await cloud.sync() }
                .onAppear {
                    readAnnouncementIDs.formUnion((cloud.state?.announcements ?? []).map(\.id))
                    UserDefaults.standard.set(Array(readAnnouncementIDs),forKey:"pf.readAnnouncements."+(cloud.state?.profile.id ?? ""))
                }
        }
    }
    private var ranking: some View {
        NavigationStack {
            List {
                Section {
                    Text("ことばが集まるランキング").font(.title3.bold())
                    Text("言葉で獲得した累計ポイント順。ポイントを使っても減りません。同じ点数なら同じ順位です。").font(.caption)
                    if cloud.state?.profile.leaderboard_opt_in != true { Text("あなたは非参加です。参加する場合は、設定 → マイページで変更できます。").font(.caption).foregroundStyle(Pop.purple) }
                }
                if let board=cloud.leaderboard {
                    if let me=board.me { Section("あなたの順位") { rankingRow(me) } }
                    Section("みんなの記録・上位50人") {
                        if board.entries.isEmpty { Text("まだ参加者がいません。自分のペースでことばを届けよう。").font(.subheadline) }
                        ForEach(Array(board.entries.enumerated()),id:\.offset) { _,entry in rankingRow(entry) }
                    }
                } else if let message=cloud.message { Text(message); Button("再読み込み") { Task { await cloud.loadLeaderboard() } } }
                else if let message = cloud.message { Text(message).font(.caption) }
                else { PositiveSkeleton(rows: 4, label: "ランキングを読み込み中") }
            }.navigationTitle("ランキング").toolbar { Button("閉じる") { showingRanking=false } }
                .task { await cloud.loadLeaderboard() }.refreshable { await cloud.loadLeaderboard() }
        }
    }
    private func rankingRow(_ entry:PFLeaderboard.Entry) -> some View {
        HStack(spacing:14) {
            Text("\(entry.place)").font(.title3.bold()).frame(minWidth:28)
            VStack(alignment:.leading,spacing:4) { Text(entry.display_name).font(.subheadline.bold()); if entry.is_me { Text("あなた").font(.caption).foregroundStyle(Pop.purple) } }
            Spacer(); Text("\(entry.points.formatted()) pt").font(.subheadline.bold())
        }.padding(.vertical,6).accessibilityElement(children:.combine)
    }

    private var keyboardSettingsSection: some View {
        Section("キーボード") {
            NavigationLink("キーボードの追加・使い方") { keyboardSetupContent }
            Picker("日本語キーボード", selection: Binding(
                get: { KeyboardLayoutPreferences.japanese },
                set: { KeyboardLayoutPreferences.japanese = $0 }
            )) {
                Text("フリック").tag(KeyboardLayoutPreferences.Layout.flick)
                Text("ローマ字（タップ）").tag(KeyboardLayoutPreferences.Layout.qwerty)
            }
            .pickerStyle(.segmented)
            Text("ローマ字を選ぶと、英語キーボードと同じQWERTY配列で、キーをタップして日本語を入力できます。変更後はキーボードを一度切り替えてください。")
                .font(.caption).foregroundStyle(.secondary)
            Picker("英語キーボード", selection: Binding(
                get: { KeyboardLayoutPreferences.english },
                set: { KeyboardLayoutPreferences.english = $0 }
            )) {
                Text("QWERTY").tag(KeyboardLayoutPreferences.Layout.qwerty)
                Text("フリック").tag(KeyboardLayoutPreferences.Layout.flick)
            }
            .pickerStyle(.segmented)
            Toggle("タイプ音", isOn: Binding(
                get: { UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.bool(forKey: "sound_enable_setting") ?? false },
                set: { UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.set($0, forKey: "sound_enable_setting"); refresh() }
            ))
            Text("入力・削除・確定に合わせてキーの音が鳴ります。音量や消音設定によっては鳴らないことがあります。")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("キーの振動", isOn: Binding(
                get: { UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.bool(forKey: "enable_key_haptics") ?? false },
                set: { UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.set($0, forKey: "enable_key_haptics"); refresh() }
            ))
            Text("振動にはキーボードの「フルアクセスを許可」が必要です。オンにしても振動しない場合は、iPhoneの設定 → 一般 → キーボード → キーボード → ポジティブフィンガー でフルアクセスを確認してください。")
                .font(.caption2).foregroundStyle(.secondary)
            Toggle("入力中の自動変換", isOn: Binding(
                get: { UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.bool(forKey: "live_conversion") ?? false },
                set: { UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.set($0, forKey: "live_conversion"); refresh() }
            ))
            Text("オフなら、候補をタップしたときに漢字へ変換します。変更後は入力を確定し、キーボードを切り替えてください。").font(.caption)
            Toggle("検出時のメッセージ", isOn: Binding(get: { snapshot.settings.feedbackEnabled }, set: {
                var settings = snapshot.settings; settings.feedbackEnabled = $0; save(settings)
            }))

        }
    }

    private var settings: some View {
        Form {
            Section {
                NavigationLink { myPage } label: { Label("マイページ",systemImage:"person.crop.circle") }
                NavigationLink { appearance } label: { Label("称号・ルームの着せ替え",systemImage:"paintpalette") }
                Button { tab = 3 } label: { Label("キーボードの着せ替え",systemImage:"keyboard.badge.ellipsis") }
                Button { showingRanking=true } label: { Label("ランキング",systemImage:"chart.bar.xaxis") }
                Button { showingCloudAccount=true } label: { Label("アカウント",systemImage:"person.badge.key") }
            }
            keyboardSettingsSection
            Section { NavigationLink("データ管理・削除") { dataManagement } }
            Section("ことばの記録") {
                HStack { Text("これまでの検出"); Spacer(); Text("\(snapshot.detectionCount)回").bold() }
                Chart(recentDays, id: \.self) { date in
                    BarMark(x: .value("日", date, unit: .day), y: .value("回数", snapshot.dailyCounts[PositiveActivityStore.dayKey(date), default: 0])).foregroundStyle(Pop.purple).cornerRadius(3)
                }.chartYScale(domain: 0...max(1, recentDays.map { snapshot.dailyCounts[PositiveActivityStore.dayKey($0), default: 0] }.max() ?? 0)).frame(height: 130)
            }
            Section("ポイントについて") {
                Text("対象の表現を確定すると5 pt。1日100 ptまで。ガチャは25 pt。ガチャ画面でレア度と提供割合を確認できます。相棒の重複はずかんで確認できます。")
                Text("ポイントはPositiveFinger内専用です。ログイン時はアカウントで共有されます。換金・他社ポイントへの交換・購入には対応していません。")
            }.font(.caption)
            Section("プライバシー") {
                Text("入力文を外部に送りません。ログイン時は利用者ID・獲得イベント・ポイント・相棒をサーバーに保存します。全文や入力履歴も保存しません。端末内に回数・ポイント・相棒・設定と、重複判定用のハッシュを保存します。語句の検出は気持ちの評価ではありません。パスワードなどの機密入力は解析対象外です。").font(.caption)
                Button { showPrivacyPolicy = true } label: { Label("プライバシーポリシー", systemImage: "hand.raised.fill") }
                if let acceptedAt = PrivacyConsent.acceptedAt() {
                    Text("同意済み（版 \(PrivacyConsent.acceptedVersion())）・\(acceptedAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Button("オープンソースライセンス") { showLicenses = true }
            }
            Section("サポート") {
                Link(destination: PositiveFingerSupport.mailURL) {
                    Label("お問い合わせ", systemImage: "envelope")
                }
                Text(PositiveFingerSupport.email).font(.caption).textSelection(.enabled)
            }
            Text("POSITIVE FINGER / PLAYFUL PROTOTYPE").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.secondary)
                #if DEBUG
                .contentShape(Rectangle())
                .onTapGesture(count: 5) { debugMessage = nil; showingDebugMenu = true }
                #endif
        }.navigationTitle("設定とあそび方")
    }

    #if DEBUG
    private var debugMenu: some View {
        NavigationStack {
            Form {
                if cloud.signedIn { Text("クラウド接続中です。テスト操作は端末内データだけに適用され、サーバー残高は変わりません。") .font(.caption) }
                Section {
                    Label("開発・動作確認専用", systemImage: "wrench.and.screwdriver.fill")
                    Text("このメニューは開発用ビルドだけに含まれます。追加したポイントは現金や他社ポイントには交換できません。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("ポイントを追加") {
                    HStack { Text("現在の残高"); Spacer(); Text("\(snapshot.balance) pt").bold() }
                    ForEach([100, 1000, 10000], id: \.self) { amount in
                        Button("＋\(amount.formatted()) pt") {
                            do {
                                try store.debugAddPoints(amount)
                                refresh()
                                debugMessage = "\(amount.formatted()) pt追加しました。"
                            } catch { debugMessage = "追加できませんでした。" }
                        }
                    }
                    Text("テスト追加は通常の獲得上限やクエストの進捗には含みません。残高の上限は1,000,000 ptです。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("判定エンジン") {
                    Picker("モード", selection: Binding(
                        get: { PositiveJudgeMode.current.rawValue },
                        set: { UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.set($0, forKey: PositiveJudgeMode.storageKey) }
                    )) {
                        Text("Rust（共通エンジン）").tag("rust")
                        Text("legacy").tag("legacy")
                        Text("compare").tag("compare")
                        Text("v2").tag("v2")
                    }
                    Text("Rustは引用・否定・逆接を考慮し、曖昧な場合は加点を保留します。compareはlegacyが前向きと判断した短い入力だけを新判定と照合し、ポイントはlegacyで付与します。v2は200文字まで新しい判定を使います。保存されるのは集計カウンタだけで、入力文は保存しません。")
                        .font(.caption).foregroundStyle(.secondary)
                    LabeledContent("解析", value: "端末内・Rust / Swift")
                        .font(.caption)
                    LabeledContent("Swift判定の集計", value: "\(judgeCounter("pf_judge_samples")) 件").font(.caption)
                    LabeledContent("legacyとの不一致", value: "\(judgeCounter("pf_judge_disagreements")) 件").font(.caption)
                    LabeledContent("皮肉の可能性", value: "\(judgeCounter("pf_judge_sarcasm")) 件").font(.caption)
                    Text("上記のカウンタはSwift版の集計です。カウンタはこの端末のApp Groupにだけ保存します。")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Section("データリセット") {
                    Button("プレイデータをリセット", role: .destructive) { confirmingDebugReset = true }
                    Text("ポイント・検出記録・相棒・交換アイテム・クエストを初期状態に戻します。キーボードの設定は残します。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let debugMessage { Section { Text(debugMessage).font(.subheadline).accessibilityAddTraits(.updatesFrequently) } }
            }
            .navigationTitle("テストメニュー")
            .toolbar { Button("閉じる") { showingDebugMenu = false } }
            .confirmationDialog("プレイデータをリセットしますか？", isPresented: $confirmingDebugReset, titleVisibility: .visible) {
                Button("リセットする", role: .destructive) {
                    do {
                        try store.debugResetProgress()
                        refresh()
                        reveal = nil
                        debugMessage = "プレイデータをリセットしました。"
                    } catch { debugMessage = "リセットできませんでした。" }
                }
                Button("キャンセル", role: .cancel) { }
            } message: { Text("元には戻せません。設定とキーボードの登録状態はそのまま残ります。") }
        }
    }
    #endif

    private var setup: some View {
        NavigationStack {
            keyboardSetupContent
                .toolbar { Button("閉じる") { showSetup = false } }
        }
    }

    private var keyboardSetupContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Companion(index: 0).frame(height: 140).frame(maxWidth: .infinity)
                Text("いつもの入力で、\nポイントをためよう。").font(.system(size: 28, weight: .black, design: .rounded))
                ForEach(Array(["設定 → 一般 → キーボード → キーボードを開く", "新しいキーボードを追加 → ポジティブフィンガー", "ポジティブフィンガーのフルアクセスを許可", "メモなどで地球儀キーを押して切り替える"].enumerated()), id: \.offset) { i, text in
                    HStack(alignment: .top, spacing: 14) {
                        Text("\(i + 1)").font(.headline).frame(width: 30, height: 30).background(Pop.yellow, in: Circle())
                        Text(text).font(.subheadline.bold()).padding(.top, 4)
                    }
                }
                Text("フルアクセスはポイントと設定をアプリに共有するために使います。このバージョンでは入力文を外部へ送信しません。入力の確定を検出し、送信ボタンが押されたかどうかは判定しません。").font(.caption).foregroundStyle(.secondary)
                Button("iPhoneの設定を開く") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }.font(.headline).padding().frame(maxWidth: .infinity).foregroundStyle(.white).popPanel(Pop.purple)
            }.padding(24)
        }.background(Pop.paper).foregroundStyle(Pop.ink)
    }

    private func prizeView(_ id: String) -> some View {
        VStack(spacing: 20) {
            Text("HELLO, NEW FRIEND!").font(.system(.caption, design: .monospaced).bold()).tracking(2)
            Companion(index: Pop.index(id)).frame(height: 150)
            Text("\(Pop.names[Pop.index(id)])がやってきた！").font(.title2.bold())
            if let rarity = capsuleOdds.first(where: { $0.item_id == id })?.rarity {
                Text(rarity.title).font(.subheadline.bold()).padding(.horizontal, 14)
                    .padding(.vertical, 6).background(Pop.yellow, in: Capsule())
            }
            Text("ずかんから相棒に選べるよ。").font(.caption)
            Button("相棒にする") {
                Task {
                    do {
                        try await equipCompanion(id)
                        reveal = nil
                        tab = 0
                    } catch { self.error = error.localizedDescription }
                }
            }.disabled(cloud.busy).font(.headline).padding(16).frame(maxWidth: .infinity).foregroundStyle(.white).popPanel(Pop.purple)
            Button("ずかんを見る") { reveal = nil; tab = 2 }.font(.subheadline.bold())
        }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).background(Pop.paper).foregroundStyle(Pop.ink)
    }

    private func draw() {
        guard cloud.signedIn, !drawing, cloud.hasPendingDraw || !capsuleOdds.isEmpty else { return }
        drawing = true
        Task {
            defer { drawing=false }
            do {
                guard let id = try await cloud.drawCompanion() else { return }
                reveal = id
                Task { await cloud.sync(); refresh() }
            } catch { self.error = error.localizedDescription }
        }
    }
    private func refresh() {
        do { snapshot = try store.snapshot() }
        catch { self.error = "データを読み込めませんでした。アプリを開き直してください。" }
    }
    private func save(_ settings: PositiveActivityStore.Settings) {
        do { try store.updateSettings(settings); refresh() } catch { self.error = "設定を保存できませんでした。" }
    }
    private func eyebrow(_ text: String) -> some View { Text(text).font(.system(size: 11, weight: .black, design: .monospaced)).tracking(2).foregroundStyle(Pop.purple) }
    private func judgeCounter(_ key: String) -> Int {
        UserDefaults(suiteName: PositiveActivityStore.appGroupID)?.integer(forKey: key) ?? 0
    }
    private func companionGrowthStage(_ id: String) -> CompanionGrowthStage {
        CompanionGrowthStage(uses: cloud.state?.companion_growth?[id] ?? 0)
    }

    private var companionUses: Int {
        cloud.state?.companion_growth?[snapshot.equipped] ?? 0
    }

    private var companionProgress: Double {
        companionGrowthStage(snapshot.equipped).progress(uses: companionUses)
    }

    private var companionGrowthCaption: String {
        guard let next = companionGrowthStage(snapshot.equipped).next else { return "成長の姿がすべてそろったよ" }
        return "次の「\(next.title)」まで、ことばポイントの獲得あと\(next.minimum - companionUses)回"
    }
    private var roomBackground: Color {
        switch snapshot.equippedOutfit {
        case "sky": Pop.colors[1].opacity(0.16)
        case "sunset": Color(red: 1, green: 0.88, blue: 0.75)
        case "forest": Color(red: 0.9, green: 0.95, blue: 0.87)
        default: Pop.paper
        }
    }
    private var equippedTitleLabel: String {
        guard snapshot.equippedTitle != "none" else { return "HELLO!" }
        if let item = (cloud.state?.catalog ?? []).first(where: { $0.item_id == snapshot.equippedTitle }) {
            return item.name
        }
        return snapshot.equippedTitle == "wordfriend" ? "ことばの友" : snapshot.equippedTitle
    }
    private func reconcileKeyboardTheme() {
        guard let profile = cloud.state?.profile else { return }
        let target = profile.equipped_keyboard_theme ?? "default"
        let isOwned = (cloud.state?.inventory ?? []).contains { $0.item_id == target }
        KeyboardThemeStore.reconcile(profileTheme: target, isOwned: isOwned)
    }
    private var recentDays: [Date] { (-6...0).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: Date())) } }
    private var licenses: String { Bundle.main.url(forResource: "Acknowledgements", withExtension: "txt").flatMap { try? String(contentsOf: $0) } ?? "ライセンスを読み込めませんでした。" }
    private struct Prize: Identifiable { let id: String }
}

private struct FriendRoomView: View {
    @ObservedObject var cloud: PositiveCloud
    @Binding var invite: UUID?
    @Environment(\.dismiss) private var dismiss
    @State private var rooms: [PFFriendRoom] = []
    @State private var roomsLoaded = false
    @State private var roomName = ""
    @State private var inviteText = ""
    @State private var selectedRoomID: UUID?
    @State private var busy = false
    @State private var message: String?
    @State private var copied = false
    @State private var replacingInvite = false

    private static let imageContext = CIContext()
    private static let invitePage = "https://runrun128.github.io/PositiveFinger/friend-invite.html"

    var body: some View {
        NavigationStack {
            List {
                if invite != nil || !inviteText.isEmpty { joinSection }
                if let room = rooms.first(where: { $0.id == selectedRoomID }) {
                    roomSection(room)
                }
                Section("参加中のルーム") {
                    if !roomsLoaded && message == nil {
                        PositiveSkeleton(rows: 2, label: "ルームを読み込み中")
                    } else if roomsLoaded && rooms.isEmpty && !busy {
                        Text("参加中のルームはありません。").foregroundStyle(.secondary)
                    }
                    ForEach(rooms) { room in
                        Button {
                            selectedRoomID = room.id
                            copied = false
                        } label: {
                            Label(room.name, systemImage: selectedRoomID == room.id ? "checkmark.circle.fill" : "person.2")
                        }
                    }
                }
                Section("新しいルーム") {
                    TextField("ルーム名", text: $roomName)
                    Button("ルームを作る") {
                        let name = roomName.trimmingCharacters(in: .whitespacesAndNewlines)
                        run {
                            selectedRoomID = try await cloud.createFriendRoom(name: name)
                            roomName = ""
                        }
                    }
                    .disabled(busy || !(1...24).contains(roomName.trimmingCharacters(in: .whitespacesAndNewlines).count))
                }
                if invite == nil && inviteText.isEmpty { joinSection }
                if let message {
                    Text(message).font(.footnote).foregroundStyle(Pop.purple)
                }
                if busy { ProgressView().accessibilityLabel("読み込み中") }
            }
            .navigationTitle("フレンドルーム")
            .toolbar { Button("閉じる") { dismiss() } }
            .task {
                acceptIncoming(invite)
                await reload()
            }
            .onChange(of: invite) { acceptIncoming($0) }
            .refreshable { await reload() }
        }
    }

    private var joinSection: some View {
        Section("招待から参加") {
            TextField("招待リンクまたはコード", text: $inviteText)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Text("参加すると、ルーム内でニックネームと今日のことばポイントが表示されます。")
                .font(.caption).foregroundStyle(.secondary)
            Button("この招待で参加する") {
                guard let code = inviteCode(from: inviteText) else { return }
                run {
                    selectedRoomID = try await cloud.joinFriendRoom(code: code)
                    invite = nil
                    inviteText = ""
                }
            }
            .disabled(busy || inviteCode(from: inviteText) == nil)
        }
    }

    private func roomSection(_ room: PFFriendRoom) -> some View {
        Section(room.name) {
            Text("きょうのことばポイント").font(.caption).foregroundStyle(.secondary)
            ForEach(room.members.indices, id: \.self) { index in
                let member = room.members[index]
                HStack {
                    Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary)
                    Text(member.name + (member.is_me ? "（あなた）" : ""))
                    Spacer()
                    Text("\(member.points) pt").monospacedDigit()
                }
            }
            if room.is_owner {
                if let code = room.invite_code, let url = inviteURL(for: code) {
                    ShareLink(item: url) { Label("招待リンクを共有", systemImage: "square.and.arrow.up") }
                    Button {
                        UIPasteboard.general.string = url.absoluteString
                        copied = true
                    } label: { Label(copied ? "コピーしました" : "招待リンクをコピー", systemImage: "doc.on.doc") }
                    DisclosureGroup("招待QRコード") {
                        if let qr = qrImage(for: url) {
                            let image = Image(uiImage: qr)
                            image.interpolation(.none).resizable().scaledToFit()
                                .frame(width: 175, height: 175).padding(10)
                                .background(.white)
                                .accessibilityLabel("フレンドルームの招待QRコード")
                            ShareLink(item: image, preview: SharePreview("フレンドルームの招待QRコード", image: image)) {
                                Label("QR画像を共有", systemImage: "qrcode")
                            }
                        }
                    }
                    Text("作成から7日間使えます。招待を知っている人が参加できます。")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("新しい招待リンクを作る") { replacingInvite = true }
                        .disabled(busy)
                        .confirmationDialog("現在の招待リンクは使えなくなります。", isPresented: $replacingInvite) {
                            Button("新しい招待を作る") {
                                run { try await cloud.rotateFriendInvite(room: room.id); copied = false }
                            }
                        }
                } else {
                    Button("招待リンクを作る") { run { try await cloud.rotateFriendInvite(room: room.id) } }
                        .disabled(busy)
                }
            } else {
                Button("退出する", role: .destructive) {
                    run { try await cloud.leaveFriendRoom(room: room.id); selectedRoomID = nil }
                }
                .disabled(busy)
            }
        }
    }

    private func acceptIncoming(_ code: UUID?) {
        if let code { inviteText = code.uuidString }
    }

    private func inviteCode(from text: String) -> UUID? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let code = UUID(uuidString: value) { return code }
        guard let url = URL(string: value) else { return nil }
        if case let .friendInvite(code) = PositiveFingerRoute(url: url) { return code }
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "https", parts.host == "runrun128.github.io",
              parts.path == "/PositiveFinger/friend-invite.html",
              let code = parts.fragment ?? parts.queryItems?.first(where: { $0.name == "code" })?.value else { return nil }
        return UUID(uuidString: code)
    }

    private func inviteURL(for code: UUID) -> URL? {
        var parts = URLComponents(string: Self.invitePage)
        parts?.fragment = code.uuidString
        return parts?.url
    }

    private func qrImage(for url: URL) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let bounds = scaled.extent.insetBy(dx: -32, dy: -32)
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: bounds)
        let image = scaled.composited(over: white)
        guard let cgImage = Self.imageContext.createCGImage(image, from: bounds) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    @MainActor
    private func reload() async {
        do {
            rooms = try await cloud.friendRooms()
            roomsLoaded = true
            if !rooms.contains(where: { $0.id == selectedRoomID }) { selectedRoomID = rooms.first?.id }
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do { try await action(); await reload() }
            catch { message = error.localizedDescription }
        }
    }
}

struct PositivePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled && configuration.isPressed ? 0.8 : 1)
            .scaleEffect(enabled && configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private struct PositiveSkeleton: View {
    let rows: Int
    let label: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(0..<rows, id: \.self) { index in
                HStack(spacing: 12) {
                    Circle().frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 7) {
                        Capsule().frame(maxWidth: index.isMultiple(of: 2) ? 185 : 125).frame(height: 9)
                        Capsule().frame(maxWidth: index.isMultiple(of: 2) ? 110 : 155).frame(height: 7)
                    }
                    Spacer()
                }
                .padding(12)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .foregroundStyle(Pop.purple.opacity(pulse ? 0.11 : 0.2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .allowsHitTesting(false)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

extension View {
    func popPanel(_ color: Color, radius: CGFloat = 20) -> some View {
        self.background {
            RoundedRectangle(cornerRadius: radius).fill(color)
                .shadow(color: Pop.ink, radius: 0, x: 0, y: 3)
        }
        .overlay(RoundedRectangle(cornerRadius: radius).stroke(Pop.ink, lineWidth: 1.8))
    }
}
