import SwiftUI
import Charts

enum Pop {
    static let ink = Color(red: 0.15, green: 0.13, blue: 0.23)
    static let paper = Color(red: 1, green: 0.98, blue: 0.92)
    static let pink = Color(red: 1, green: 0.43, blue: 0.62)
    static let yellow = Color(red: 1, green: 0.84, blue: 0.26)
    static let purple = Color(red: 0.45, green: 0.33, blue: 0.85)
    static let colors: [Color] = [pink, Color(red: 0.48, green: 0.78, blue: 1), yellow,
                                   Color(red: 0.44, green: 0.83, blue: 0.68), Color(red: 0.75, green: 0.63, blue: 1), Color(red: 1, green: 0.67, blue: 0.43),
                                   Color(red: 0.55, green: 0.82, blue: 0.98), Color(red: 1, green: 0.58, blue: 0.75),
                                   Color(red: 0.98, green: 0.79, blue: 0.28), Color(red: 0.96, green: 0.92, blue: 0.84)]
    static let names = ["もも", "ソーダ", "レモン", "ミント", "ライラック", "ピーチ", "そら", "はな", "ゆず", "もち"]
    static let notes = ["のんびり、きみのペースで。", "ちょっとひと息、しゅわっと。", "小さなできたを、ひとつずつ。", "いつものことばに、深呼吸。", "今日はどんなことばに会える？", "ありがとうって、あったかい。", "雲よりも高く、気分は晴れ。", "小さな花を、毎日に。", "すっぱくても、あったかい。", "ふわふわ、やさしい手ざわり。"]
    static func index(_ id: String) -> Int { PositiveActivityStore.characters.firstIndex(of: id) ?? 0 }
}

struct PositiveFingerHomeView: View {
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
    @State private var playMode = 0
    @State private var signingUp = false
    @State private var nickname = ""
    @State private var rankingOptIn = false
    @State private var backgroundChoice = "paper"
    @State private var titleChoice = "none"
    @State private var profileMessage: String?
    @State private var confirmingAccountDeletion = false
    @State private var deletingAccount = false
    @State private var showingNotifications = false
    @State private var showingRanking = false
    @State private var showingFriendRoom = false
    @State private var collectionMode = 0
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
            else if cloud.state == nil { connectionScreen }
            else if cloud.state?.profile.nickname_set != true { nicknameSetup }
            else { appTabs }
        }
        .tint(Pop.purple).preferredColorScheme(.light)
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
        .onChange(of: cloud.signedIn) { value in if !value { showingCloudAccount=false; showingRanking=false; showingNotifications=false; reveal=nil; nickname=""; password=""; tab=0 } }
        .sheet(isPresented: $showingNotifications) { notifications }
        .sheet(isPresented: $showingRanking) { ranking }
        .sheet(isPresented: $showingFriendRoom) { FriendRoomView(cloud: cloud) }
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
        .sheet(item: Binding(get: { reveal.map { Prize(id: $0) } }, set: { reveal = $0?.id })) { prize in
            prizeView(prize.id).presentationDetents([.medium, .large])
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
                    Text("きょうの相棒").font(.caption.bold())
                    Spacer()
                    Text("Lv.\(companionLevel)").font(.system(.caption, design: .monospaced).bold())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.white.opacity(0.7), in: Capsule())
                    Text("NO. \(String(format: "%02d", Pop.index(snapshot.equipped) + 1))").font(.system(.caption, design: .monospaced).bold())
                }
                Companion(index: Pop.index(snapshot.equipped)).frame(height: 155).padding(.vertical, 8)
                Text(Pop.notes[Pop.index(snapshot.equipped)]).font(.subheadline.bold()).padding(.bottom, 10)
                VStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.55))
                            Capsule().fill(Pop.purple.opacity(0.55)).frame(width: geo.size.width * companionProgress)
                        }
                    }.frame(height: 6)
                    Text(companionLevel >= 99 ? "いちばんの相棒" : "ことばを届けると、すこしずつ育つよ")
                        .font(.caption2).foregroundStyle(Pop.ink.opacity(0.55))
                        .frame(maxWidth: .infinity, alignment: .leading)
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
            }.buttonStyle(.plain)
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
            HStack { Text("相棒カプセル").font(.headline); Spacer(); Text("全10種").font(.caption.bold()).padding(8).background(.white, in: Capsule()) }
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
                HStack { Text(drawing ? "ころころ…" : "1回まわす").font(.headline); Spacer(); Text("25 pt").font(.headline) }
                    .padding(20).foregroundStyle(.white).popPanel(Pop.purple, radius: 20)
            }.disabled(drawing || snapshot.balance < 25)
                .opacity(snapshot.balance < 25 ? 0.5 : 1)
            Text(snapshot.balance < 25 ? "あと \(25 - snapshot.balance) pt でまわせるよ。" : "いま \(snapshot.balance) pt ／ 1回 25 pt")
                .font(.subheadline.bold()).frame(maxWidth: .infinity)
            Text("全10種・各10%。重複あり。出会った相棒はずかんに残ります。ポイントの購入はありません。")
                .font(.caption).foregroundStyle(.secondary)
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
                        do { try store.equip(id); refresh() } catch { self.error = "相棒を選べませんでした。" }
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
                            if unlocked { Companion(index: i).frame(height: 90) }
                            else { Image(systemName: "questionmark").font(.system(size: 36, weight: .black, design: .rounded)).frame(height: 90).opacity(0.3) }
                            Text(unlocked ? Pop.names[i] : "？？？").font(.headline)
                            Text(id == "momo" ? "はじめの相棒" : unlocked ? "\(snapshot.collection[id, default: 0])回出会った" : "カプセルで出会おう").font(.caption2)
                        }.padding(14).frame(maxWidth: .infinity).popPanel(unlocked ? Pop.colors[i].opacity(0.24) : .white, radius: 22)
                    }.buttonStyle(.plain).disabled(!unlocked)
                }
            }
        }
    }

    private var wordBook: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("ポジティブ\nことば図鑑").font(.system(size: 30, weight: .black, design: .rounded)).lineSpacing(2)
                Spacer()
                Text("\(PositiveWordBook.entries.count)語").font(.headline)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Pop.yellow, in: Capsule())
            }
            Text("読むだけで、すこし前向きになれることばを集めました。気になったことばを、今日の会話で使ってみてください。")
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
                        .buttonStyle(.plain)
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

    private var todayWord: PositiveWordEntry {
        let day = Int(serverDay.replacingOccurrences(of: "-", with: "")) ?? 0
        return PositiveWordBook.entries[day % PositiveWordBook.entries.count]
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

                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("きょうのミッション").font(.title3.bold())
                        Spacer()
                        Text("最大 30 pt")
                            .font(.caption.bold())
                            .foregroundStyle(Pop.purple)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Pop.purple.opacity(0.1), in: Capsule())
                    }
                    ForEach(["first_word", "five_words"], id: \.self) { id in
                        let target = id == "first_word" ? 1 : 5
                        let reward = id == "first_word" ? 10 : 20
                        let count = state.wallet.earned_day == serverDay ? state.wallet.daily_earned / 5 : 0
                        let claimed = state.missions.contains(id)
                        HStack(spacing: 12) {
                            Image(systemName: claimed ? "checkmark.circle.fill" : "bubble.left.and.bubble.right.fill")
                                .font(.title3)
                                .foregroundStyle(Pop.purple)
                                .frame(width: 38, height: 38)
                                .background(Pop.purple.opacity(0.1), in: Circle())
                            VStack(alignment: .leading, spacing: 6) {
                                Text("ことばを\(target)回届けよう").font(.subheadline.bold())
                                HStack(spacing: 8) {
                                    ProgressView(value: Double(min(count, target)), total: Double(target))
                                        .tint(Pop.purple)
                                    Text("\(min(count, target))/\(target)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Button(claimed ? "受取済み" : "+\(reward) pt") { cloudAction("mission", item: id) }
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(claimed ? Color.gray.opacity(0.12) : Pop.yellow, in: Capsule())
                                .disabled(cloud.busy || claimed || count < target)
                        }
                        .padding(12)
                        .background(Pop.paper, in: RoundedRectangle(cornerRadius: 16))
                    }
                }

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
                    .buttonStyle(.plain)

                    Button { showingFriendRoom = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.2.fill").font(.title3).foregroundStyle(Pop.purple)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("フレンドルーム").font(.subheadline.bold())
                                Text("今日のMVPと、3位までのメッセージ").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("試作").font(.caption2.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Pop.purple.opacity(0.1), in: Capsule())
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(14)
                        .background(Pop.purple.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
            if !snapshot.cloudEvents.isEmpty { Label("ポイントを同期しています", systemImage: "arrow.triangle.2.circlepath").font(.caption).foregroundStyle(.secondary) }
            if let message = cloud.message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(20)
        .background(.white, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Pop.ink.opacity(0.06)))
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
            }.navigationTitle("アカウント").toolbar { Button("閉じる") { showingCloudAccount=false } }
        }
    }
    private func authenticate(_ signUp: Bool) {
        let value=password; password=""
        Task { await cloud.authenticate(email:email,password:value,signUp:signUp); refresh(); if cloud.state != nil { showingCloudAccount=false } }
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

    private var welcome: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:24) {
                Text("POSITIVE FINGER").font(.system(.caption,design:.rounded).bold()).tracking(3)
                HStack { Text("いつものことばに、\n小さなごほうび。").font(.system(size:30,weight:.black,design:.rounded)); Spacer() }
                Companion(index:0).frame(height:130).frame(maxWidth:.infinity)
                Picker("アカウント",selection:$signingUp) { Text("ログイン").tag(false); Text("新規登録").tag(true) }.pickerStyle(.segmented)
                VStack(alignment:.leading,spacing:16) {
                    Text("メールアドレス").font(.caption.bold())
                    TextField("メールアドレスを入力",text:$email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().padding(14).background(Pop.paper,in:RoundedRectangle(cornerRadius:12))
                    Text("例：you@example.com").font(.caption2).foregroundStyle(.secondary)
                    Text("パスワード").font(.caption.bold())
                    SecureField(signingUp ? "8文字以上" : "パスワード",text:$password).textContentType(signingUp ? .newPassword : .password).padding(14).background(Pop.paper,in:RoundedRectangle(cornerRadius:12))
                    Button { authenticate(signingUp) } label: {
                        HStack { Spacer(); if cloud.busy { ProgressView().tint(.white) }; Text(signingUp ? "アカウントを作成" : "ログイン").font(.headline); Spacer() }.padding(17)
                    }.foregroundStyle(.white).background(Pop.purple,in:RoundedRectangle(cornerRadius:15))
                        .disabled(cloud.busy || email.trimmingCharacters(in:.whitespaces).isEmpty || password.count < (signingUp ? 8 : 1))
                    if signingUp { Text("確認メールが届いたら、メール内のリンクを開いてログインしてください。").font(.caption).foregroundStyle(.secondary) }
                    if !cloud.providers.isEmpty {
                        HStack { Rectangle().frame(height:1); Text("または").fixedSize(); Rectangle().frame(height:1) }.font(.caption).foregroundStyle(.secondary)
                        ForEach(cloud.providers,id:\.self) { provider in
                            Button { cloud.signIn(provider:provider) } label: {
                                HStack { if provider == "apple" { Image(systemName:"apple.logo") }; Text(provider == "apple" ? "Appleで続ける" : provider == "google" ? "Googleで続ける" : "LINEで続ける"); Spacer(); Image(systemName:"arrow.up.forward") }.font(.subheadline.bold()).padding(16).overlay(RoundedRectangle(cornerRadius:12).stroke(Pop.ink.opacity(0.18)))
                            }.disabled(cloud.busy)
                        }
                    }
                    if let message=cloud.message { Text(message).font(.subheadline).foregroundStyle(Pop.purple).accessibilityAddTraits(.updatesFrequently) }
                }.padding(22).background(.white,in:RoundedRectangle(cornerRadius:24))
                Text("ご利用にはアカウントが必要です。ポイントや相棒を安全に共有します。入力した文章は保存・送信しません。").font(.caption).foregroundStyle(.secondary).lineSpacing(4)
            }.padding(24)
        }.background(Pop.paper).foregroundStyle(Pop.ink)
    }
    private var connectionScreen: some View {
        VStack(spacing:22) {
            Image(systemName:"cloud").font(.system(size:44)).foregroundStyle(Pop.purple)
            Text("アカウントを確認しています").font(.title3.bold())
            if let message=cloud.message { Text(message).font(.subheadline).multilineTextAlignment(.center) }
            else { ProgressView() }
            Button("もう一度接続する") { Task { await cloud.sync(); refresh() } }.disabled(cloud.busy)
            Button("別のアカウントでログイン") { cloud.signOut() }
        }.padding(28).frame(maxWidth:.infinity,maxHeight:.infinity).background(Pop.paper)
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
            Section { HStack { Companion(index:Pop.index(snapshot.equipped)).frame(width:70,height:80); VStack(alignment:.leading,spacing:6) { Text(cloud.state?.profile.display_name ?? "").font(.title3.bold()); Text("会員ID：" + String((cloud.state?.profile.id ?? "").suffix(8))).font(.caption).textSelection(.enabled) } } }
            Section("ニックネーム") { TextField("2〜16文字",text:$nickname); Text("本名でなくても大丈夫。同じ名前の人がいる場合があります。").font(.caption) }
            Section("ランキング") {
                Toggle("ランキングに参加する",isOn:$rankingOptIn)
                Text("参加中はニックネームと累計のことばポイントを公開します。テスト付与やチェックイン分は順位に含めません。").font(.caption)
            }
            Section { Button("変更を保存") { saveProfile() }.disabled(cloud.busy || !validNickname) }
            Section("アカウント") {
                Button("アカウントを削除", role: .destructive) { confirmingAccountDeletion = true }
                    .disabled(cloud.busy || deletingAccount)
                Text("サーバー上のアカウント、ポイント、購入・獲得履歴、所有アイテム、ランキング情報を削除します。端末内の記録も削除されます。キーボードの追加と音などの端末設定は残ります。")
                    .font(.caption)
            }
            if let profileMessage { Text(profileMessage).font(.caption) }
        }
        .navigationTitle("マイページ")
        .onAppear { loadProfileDraft() }
        .confirmationDialog("アカウントを削除しますか？", isPresented: $confirmingAccountDeletion, titleVisibility: .visible) {
            Button("削除する", role: .destructive) {
                deletingAccount = true
                Task {
                    defer { deletingAccount = false }
                    do {
                        try await cloud.deleteAccount()
                    } catch {
                        profileMessage = error.localizedDescription
                    }
                }
            }
            Button("キャンセル", role: .cancel) { }
        } message: {
            Text("この操作は元に戻せません。ログインにも使えなくなります。")
        }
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
                else { ProgressView("ランキングを読み込んでいます") }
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

    private var settings: some View {
        Form {
            Section {
                NavigationLink { myPage } label: { Label("マイページ",systemImage:"person.crop.circle") }
                NavigationLink { appearance } label: { Label("称号・ルームの着せ替え",systemImage:"paintpalette") }
                Button { tab = 3 } label: { Label("キーボードの着せ替え",systemImage:"keyboard.badge.ellipsis") }
                Button { showingRanking=true } label: { Label("ランキング",systemImage:"chart.bar.xaxis") }
                Button { showingCloudAccount=true } label: { Label("アカウント",systemImage:"person.badge.key") }
            }
            Section("キーボード") {
                Button("キーボードの追加・使い方") { showSetup = true }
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
            Section("ことばの記録") {
                HStack { Text("これまでの検出"); Spacer(); Text("\(snapshot.detectionCount)回").bold() }
                Chart(recentDays, id: \.self) { date in
                    BarMark(x: .value("日", date, unit: .day), y: .value("回数", snapshot.dailyCounts[PositiveActivityStore.dayKey(date), default: 0])).foregroundStyle(Pop.purple).cornerRadius(3)
                }.chartYScale(domain: 0...max(1, recentDays.map { snapshot.dailyCounts[PositiveActivityStore.dayKey($0), default: 0] }.max() ?? 0)).frame(height: 130)
            }
            Section("ポイントについて") {
                Text("対象の表現を確定すると5 pt。1日100 ptまで。ガチャは25 pt、全10種が各10%で出ます。相棒の重複はずかんで確認できます。")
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
                        Text("legacy").tag("legacy")
                        Text("compare").tag("compare")
                        Text("v2").tag("v2")
                    }
                    Text("compareはlegacyが前向きと判断した短い入力だけを新判定と照合し、ポイントはlegacyで付与します。v2は200文字まで新しい判定を使います。保存されるのは集計カウンタだけで、入力文は保存しません。")
                        .font(.caption).foregroundStyle(.secondary)
                    LabeledContent("解析", value: "端末内・形態素解析（NLTagger）")
                        .font(.caption)
                    LabeledContent("比較した入力", value: "\(judgeCounter("pf_judge_samples")) 件").font(.caption)
                    LabeledContent("legacyとの不一致", value: "\(judgeCounter("pf_judge_disagreements")) 件").font(.caption)
                    LabeledContent("皮肉の可能性", value: "\(judgeCounter("pf_judge_sarcasm")) 件").font(.caption)
                    Text("否定・逆接・皮肉の手がかり・過去の出来事との類似度を端末内で見ています。カウンタはこの端末のApp Groupにだけ保存します。")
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
                .toolbar { Button("閉じる") { showSetup = false } }
        }
    }

    private func prizeView(_ id: String) -> some View {
        VStack(spacing: 20) {
            Text("HELLO, NEW FRIEND!").font(.system(.caption, design: .monospaced).bold()).tracking(2)
            Companion(index: Pop.index(id)).frame(height: 150)
            Text("\(Pop.names[Pop.index(id)])がやってきた！").font(.title2.bold())
            Text("\(snapshot.collection[id, default: 0])回目の出会い。ずかんから相棒に選べるよ。").font(.caption)
            Button("相棒にする") {
                do { try store.equip(id); refresh(); reveal = nil; tab = 0 } catch { self.error = "相棒を選べませんでした。" }
            }.font(.headline).padding(16).frame(maxWidth: .infinity).foregroundStyle(.white).popPanel(Pop.purple)
            Button("ずかんを見る") { reveal = nil; tab = 2 }.font(.subheadline.bold())
        }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).background(Pop.paper).foregroundStyle(Pop.ink)
    }

    private func draw() {
        guard cloud.signedIn, !drawing else { return }; drawing=true
        Task {
            defer { drawing=false }
            do { let id=try await cloud.perform("gacha"); refresh(); reveal=id }
            catch { self.error=error.localizedDescription }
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
    private var companionLevel: Int {
        max(1, min(99, snapshot.detectionCount / 25 + 1))
    }
    private var companionProgress: Double {
        companionLevel >= 99 ? 1 : Double(snapshot.detectionCount % 25) / 25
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

/// A small, vector-drawn finger companion; scales cleanly on iPhone 8 and Dynamic Type layouts.
struct Companion: View {
    let index: Int
    var body: some View {
        GeometryReader { geo in
            let h = min(geo.size.height, geo.size.width * 1.05)
            ZStack {
                Ellipse().fill(Pop.ink.opacity(0.12)).frame(width: h * 0.75, height: h * 0.09).offset(y: h * 0.43)
                Capsule().fill(Pop.colors[index]).frame(width: h * 0.57, height: h * 0.86)
                    .overlay(Capsule().stroke(Pop.ink, lineWidth: 2.5))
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
                if index == 9 {
                    HStack(spacing: h * 0.22) {
                        ForEach(0..<2) { _ in Ellipse().fill(Pop.pink.opacity(0.5)).frame(width: h * 0.1, height: h * 0.06) }
                    }.offset(y: h * 0.19)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityElement(children: .ignore).accessibilityLabel("相棒の" + Pop.names[index])
    }
}
private struct PositiveWordEntry: Identifiable {
    let id: String
    let word: String
    let reading: String
    let category: String
    let note: String
}

private enum PositiveWordBook {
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

private struct FriendRoomView: View {
    @ObservedObject var cloud: PositiveCloud
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pf.room.name") private var roomName = "ポジティブ研究会"
    @AppStorage("pf.room.mvpOptIn") private var optIn = false
    @AppStorage("pf.room.mvpMessage") private var savedMessage = ""
    @State private var draft = ""
    @State private var saved = false

    private var entries: [PFLeaderboard.Entry] { cloud.leaderboard?.entries ?? [] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    roomHeader
                    if let mvp = entries.first {
                        mvpCard(mvp)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            ProgressView()
                            Text("ランキングを読み込んでいます。").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                    }
                    if !entries.isEmpty { topThree }
                    messageEditor
                    Text("試作：メッセージはこの端末にだけ保存され、サーバーには送信されません。ほかの人のメッセージは自動生成です。ランキングへの掲載は本人の許可（オプトイン）が前提です。")
                        .font(.caption2).foregroundStyle(.secondary).lineSpacing(3)
                }.padding(20)
            }
            .background(Pop.paper)
            .navigationTitle("フレンドルーム")
            .toolbar { Button("閉じる") { dismiss() } }
            .task {
                draft = savedMessage
                await cloud.loadLeaderboard()
            }
        }
    }

    private var roomHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ROOM").font(.system(size: 10, weight: .black, design: .monospaced)).tracking(2).foregroundStyle(Pop.purple)
            TextField("ルーム名", text: $roomName)
                .font(.system(size: 26, weight: .black, design: .rounded))
                .textFieldStyle(.plain)
            Text("ランキング参加者の中から、今日いちばんことばを届けた人をMVPに。3位までのメッセージを表示します。")
                .font(.subheadline).foregroundStyle(Pop.ink.opacity(0.65)).lineSpacing(3)
        }
        .padding(18)
        .background(.white, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Pop.ink.opacity(0.06)))
    }

    private func mvpCard(_ mvp: PFLeaderboard.Entry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("TODAY'S MVP").font(.system(size: 10, weight: .black, design: .monospaced)).tracking(2).foregroundStyle(Pop.purple)
                Spacer()
                Text("自動メッセージ・試作").font(.caption2).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Image(systemName: "crown.fill").font(.title2).foregroundStyle(Pop.purple)
                Text(mvp.display_name).font(.title2.bold())
                Spacer()
                Text("\(mvp.points) pt").font(.headline)
            }
            Text(PositivePraise.mvpMessage(name: mvp.display_name, points: mvp.points))
                .font(.subheadline).lineSpacing(3)
        }
        .padding(18)
        .background(Pop.yellow.opacity(0.3), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Pop.ink.opacity(0.06)))
    }

    private var topThree: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("3位までのメッセージ").font(.headline)
            ForEach(Array(entries.prefix(3).enumerated()), id: \.offset) { index, entry in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(index + 1)")
                        .font(.headline)
                        .frame(width: 30, height: 30)
                        .background(index == 0 ? Pop.yellow : Pop.paper, in: Circle())
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(entry.display_name).font(.subheadline.bold())
                            if entry.is_me {
                                Text("あなた").font(.caption2.bold()).foregroundStyle(Pop.purple)
                            }
                            Spacer()
                            Text("\(entry.points) pt").font(.caption.bold())
                        }
                        Text(message(for: entry)).font(.subheadline).foregroundStyle(Pop.ink.opacity(0.8)).lineSpacing(3)
                        Text(entry.is_me && optIn && !savedMessage.isEmpty ? "あなたのメッセージ" : "\(entry.display_name)さんより・自動メッセージ")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .background(.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Pop.ink.opacity(0.06)))
            }
        }
    }

    private func message(for entry: PFLeaderboard.Entry) -> String {
        if entry.is_me, optIn, !savedMessage.isEmpty { return savedMessage }
        return PositivePraise.roomMessage(name: entry.display_name, place: entry.place)
    }

    private var messageEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ランキングに出すひとこと").font(.headline)
            Toggle("MVPメッセージをランキングに表示する", isOn: $optIn)
            TextField("例：今日もことばを届けてくれてありがとう！", text: $draft, axis: .vertical)
                .lineLimit(2...4)
                .padding(12)
                .background(Pop.paper, in: RoundedRectangle(cornerRadius: 12))
                .onChange(of: draft) { value in
                    if value.count > 40 { draft = String(value.prefix(40)) }
                }
                .disabled(!optIn)
            HStack {
                Text("\(draft.count)/40").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Button("保存する") {
                    savedMessage = draft
                    saved = true
                }
                .font(.subheadline.bold())
                .disabled(!optIn)
            }
            if saved {
                Text("保存しました（この端末のみ）").font(.caption2).foregroundStyle(Pop.purple)
            }
            Text("オフのときは、あなたのメッセージはランキングに表示されません。")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Pop.ink.opacity(0.06)))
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
