import SwiftUI

/// First-launch privacy gate. There is intentionally no "decline and continue" path:
/// the app cannot offer points or local detection without this consent.
struct PrivacyConsentView: View {
    let onAccept: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingPolicy = false

    private struct Point: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let detail: String
    }

    private let points: [Point] = [
        .init(id: "send", symbol: "paperplane.slash.fill",
              title: "入力した文章は送りません",
              detail: "入力文・入力履歴・変換前後の全文を、外部サーバーへ送信したり保存したりしません。"),
        .init(id: "device", symbol: "iphone.gen3",
              title: "判定は端末の中だけで",
              detail: "ことばの判定はiPhone内で完結します。判定のために文章を外部へ送ることはありません。"),
        .init(id: "cloud", symbol: "externaldrive.badge.checkmark",
              title: "運営に必要なものだけ",
              detail: "アカウント、ニックネーム、ポイント、購入・獲得履歴、所有アイテム、設定をSupabaseに保存します。ことば図鑑は有効にした場合に同期します。"),
        .init(id: "eyes", symbol: "eye.slash.fill",
              title: "入力内容は見ません",
              detail: "運営があなたの文章を閲覧することはありません。ことば図鑑をオンにした場合、検出した辞書内のポジティブ語だけをアカウントで同期します。"),
        .init(id: "secure", symbol: "lock.shield.fill",
              title: "機密入力は対象外",
              detail: "パスワード・ワンタイムコード・クレジットカード番号などの機密入力欄は解析しません。")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 12) {
                    Image("BrandMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Pop.ink.opacity(0.08)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("PositiveFinger").font(.system(size: 18, weight: .black, design: .rounded))
                        Text("ポジティブフィンガー").font(.caption2).foregroundStyle(.secondary)
                    }
                }

                Text("PRIVACY FIRST")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .tracking(3)
                    .foregroundStyle(Pop.purple)

                Text("はじめに、\nプライバシーについて")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(Pop.ink)
                    .accessibilityAddTraits(.isHeader)

                Text("PositiveFingerは、いつもの入力に小さなごほうびを添えるアプリです。安心して使っていただくために、扱う情報を説明します。")
                    .font(.subheadline)
                    .foregroundStyle(Pop.ink.opacity(0.78))
                    .lineSpacing(4)

                VStack(spacing: 14) {
                    ForEach(points) { point in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: point.symbol)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(Pop.purple)
                                .frame(width: 42, height: 42)
                                .background(Pop.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))

                            VStack(alignment: .leading, spacing: 5) {
                                Text(point.title).font(.subheadline.bold())
                                Text(point.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineSpacing(3)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                        .accessibilityElement(children: .combine)
                    }
                }

                Button {
                    showingPolicy = true
                } label: {
                    HStack {
                        Label("プライバシーポリシーを読む", systemImage: "doc.text.magnifyingglass")
                            .font(.subheadline.bold())
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .foregroundStyle(Pop.ink)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Pop.ink.opacity(0.14)))
                }

                VStack(spacing: 12) {
                    Button {
                        PrivacyConsent.accept()
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                            onAccept()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            Text("同意する").font(.headline)
                            Spacer()
                        }
                        .padding(17)
                        .foregroundStyle(.white)
                        .background(Pop.purple, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .accessibilityHint("同意してアプリを使い始めます")

                    Text("同意した日時は端末内に保存します。同意しない場合、ポイントやキーボードの検出は利用できません。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                Text("版 1 ・ 2026年12月10日")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(24)
        }
        .background(Pop.paper)
        .preferredColorScheme(.light)
        .sheet(isPresented: $showingPolicy) {
            PrivacyPolicyView()
        }
    }
}

enum PositiveFingerSupport {
    static let email = "cango.office@gmail.com"
    static let mailURL = URL(string: "mailto:\(email)?subject=PositiveFinger")!
}

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    private var externalURL: URL? {
        guard let string = Bundle.main.object(forInfoDictionaryKey: "PFPrivacyPolicyURL") as? String,
              !string.isEmpty else { return nil }
        return URL(string: string)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("PositiveFinger プライバシーポリシー")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("最終更新日：2026年12月12日")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    section("1. 取得する情報",
                            "アカウントのメールアドレスと認証ID、ニックネーム、ポイント残高、購入・獲得履歴、所有アイテム、称号・背景・キーボードテーマなどの設定、ランキングへの参加可否、検出回数と日別回数を取得します。ことば図鑑を有効にした場合は、検出した辞書内のポジティブ語を同期します。")
                    section("2. 取得しない情報",
                            "入力した文章、変換前後の全文、入力履歴、クリップボードの内容、連絡先は取得・保存・送信しません。判定は端末内で行い、入力文を外部へ送ることはありません。")
                    section("3. 利用目的",
                            "本アプリの提供、ポイントと購入の管理、所有アイテムと設定の同期、ランキングの表示、不正利用の防止、お問い合わせ対応のために利用します。")
                    section("4. 保存場所",
                            "アカウント情報、ポイント、購入履歴、所有アイテム、設定はSupabaseに保存します。認証情報は端末のKeychainに保存します。端末内には設定、検出回数、重複判定用の短期ハッシュを保存します。")
                    section("5. 第三者提供",
                            "法令に基づく場合を除き、取得した情報を第三者へ販売・提供しません。決済や認証など、サービス提供に必要な事業者を利用する場合は、必要な範囲に限ります。")
                    section("6. 安全管理",
                            "通信はHTTPSを使用し、サーバー側の残高更新は認証済みの処理に限定します。端末内の入力文は保存しません。")
                    section("7. 保存期間と削除",
                            "アカウント情報と利用データは、アカウントが有効な間保存します。削除をご希望の場合は、アプリ内のサポート窓口または運営までご連絡ください。")
                    section("8. 未成年の利用",
                            "未成年の方が利用する場合は、保護者の方の同意を得たうえでご利用ください。")
                    section("9. ポリシーの変更",
                            "内容を実質的に変更する場合は、アプリ内で再同意をお願いすることがあります。重要な変更がある場合は、アプリ内でお知らせします。")
                    section("10. Webの情報モラル学習",
                            "ログイン時はアカウントIDにひも付けて課題のクリア記録と最高正答率をSupabaseに保存します。ことばラボで入力した文章はブラウザ内で扱い、入力した文章や回答の本文は外部に送信しません。")

                    section("11. お問い合わせ",
                            "本ポリシーに関するお問い合わせは、開発チーム CAN GO→ までメールでご連絡ください。")
                    Link(PositiveFingerSupport.email, destination: PositiveFingerSupport.mailURL)

                    if let externalURL {
                        Link(destination: externalURL) {
                            Label("外部サイトでポリシーを開く", systemImage: "safari")
                                .font(.subheadline.bold())
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(22)
                .textSelection(.enabled)
            }
            .background(Pop.paper)
            .foregroundStyle(Pop.ink)
            .navigationTitle("プライバシーポリシー")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.light)
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.headline)
            Text(body)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineSpacing(4)
        }
    }
}

#Preview {
    PrivacyConsentView(onAccept: {})
}
