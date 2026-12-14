import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

enum PFDemoOfferKind: String, Decodable {
    case discount, benefit, exchange

    var label: String {
        switch self {
        case .discount: "割引券"
        case .benefit: "特典券"
        case .exchange: "交換券"
        }
    }
}

struct PFDemoOffer: Decodable, Identifiable {
    let id: UUID
    let title: String
    let kind: PFDemoOfferKind
    let partner: String
    let description: String
    let points: Int
    let remaining: Int
    let valid_hours: Int
}

struct PFDemoTicket: Decodable, Identifiable {
    let id: UUID
    let code: String
    let title: String
    let kind: PFDemoOfferKind
    let partner: String
    let points: Int
    let issued_at: String
    let expires_at: String
    let expired: Bool

    var expiryText: String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let dateWithFraction = formatter.date(from: expires_at)
        formatter.formatOptions = [.withInternetDateTime]
        guard let date = dateWithFraction ?? formatter.date(from: expires_at) else { return expires_at }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

struct PFDemoTicketBook: Decodable {
    let balance: Int
    let offers: [PFDemoOffer]
    let tickets: [PFDemoTicket]
}

struct PositiveTicketDemoView: View {
    @ObservedObject var cloud: PositiveCloud
    @State private var book: PFDemoTicketBook?
    @State private var chosenOffer: PFDemoOffer?
    @State private var presentedTicket: PFDemoTicket?
    @State private var message: String?
    @State private var working = false

    var body: some View {
        List {
            Section {
                Label("企業向けデモ", systemImage: "ticket")
                    .font(.headline)
                Text("専用のデモポイントで、提示用の割引券や交換券を発行できます。発行した券に金銭的な価値はなく、実際の引き換えには使えません。")
                    .font(.subheadline)
                if let book {
                    LabeledContent("デモ残高", value: "\(book.balance) pt")
                        .monospacedDigit()
                }
                if let message {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                    Button("再読み込み") { Task { await refresh() } }
                        .disabled(working)
                } else if book == nil {
                    ProgressView("交換品を読み込み中")
                }
            }

            if let pendingID = cloud.pendingDemoOfferID {
                Section {
                    Button("前回の発行結果を確認") { Task { await issue(pendingID) } }
                        .disabled(working || cloud.busy)
                }
            }

            if let book {
                Section("交換品") {
                    if book.offers.isEmpty { Text("発行できるデモチケットはありません。").foregroundStyle(.secondary) }
                    ForEach(book.offers) { offer in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(offer.kind.label + " · " + offer.partner).font(.caption).foregroundStyle(.secondary)
                            Text(offer.title).font(.headline)
                            if !offer.description.isEmpty { Text(offer.description).font(.subheadline) }
                            Text("残り \(offer.remaining)枚 · 発行から\(offer.valid_hours)時間")
                                .font(.caption).foregroundStyle(.secondary)
                            Button("\(offer.points) ptで発行") { chosenOffer = offer }
                                .buttonStyle(.borderedProminent)
                                .disabled(offer.remaining == 0 || book.balance < offer.points
                                    || working || cloud.busy || cloud.pendingDemoOfferID != nil)
                        }
                        .padding(.vertical, 5)
                    }
                }
                Section("マイチケット") {
                    if book.tickets.isEmpty { Text("発行したチケットはここに表示されます。").foregroundStyle(.secondary) }
                    ForEach(book.tickets) { ticket in
                        Button {
                            presentedTicket = ticket
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(ticket.title).font(.headline)
                                Text(ticket.expired ? "期限切れ" : "期限 \(ticket.expiryText)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("チケット交換デモ")
        .task { await refresh() }
        .refreshable { await refresh() }
        .alert("デモチケットを発行しますか？", isPresented: Binding(
            get: { chosenOffer != nil }, set: { if !$0 { chosenOffer = nil } }
        ), presenting: chosenOffer) { offer in
            Button("\(offer.points) ptで発行") { Task { await issue(offer.id) } }
            Button("キャンセル", role: .cancel) {}
        } message: { offer in
            Text("「\(offer.title)」を発行します。デモ残高から\(offer.points) ptを使います。")
        }
        .sheet(item: $presentedTicket) { ticket in
            PositiveDemoTicketCard(ticket: ticket)
        }
    }

    private func refresh() async {
        do {
            book = try await cloud.demoTicketBook()
            message = nil
        } catch {
            if !Task.isCancelled { message = "デモ交換所を読み込めませんでした。" }
        }
    }

    private func issue(_ id: UUID) async {
        guard !working else { return }
        working = true
        defer { working = false }
        do {
            presentedTicket = try await cloud.issueDemoTicket(offerID: id)
            await refresh()
        } catch {
            let issuanceError = error.localizedDescription
            await refresh()
            message = issuanceError
        }
    }
}

private struct PositiveDemoTicketCard: View {
    let ticket: PFDemoTicket
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    private static let context = CIContext()

    private var image: UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(ticket.code.utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let image = Self.context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }

    private var contactURL: URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "cango.office@gmail.com"
        components.queryItems = [.init(name: "subject", value: "PositiveFinger デモチケットのお問い合わせ"),
                                 .init(name: "body", value: "チケットコード：\(ticket.code)\n\nお問い合わせ内容：\n")]
        return components.url
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text("デモ・\(ticket.kind.label)").font(.subheadline.bold())
                    Text(ticket.title).font(.title2.bold()).multilineTextAlignment(.center)
                    Text(ticket.partner).foregroundStyle(.secondary)
                    if let image {
                        Image(uiImage: image).interpolation(.none)
                            .resizable().scaledToFit().frame(width: 168, height: 168)
                            .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 16))
                            .accessibilityLabel("デモチケットのQRコード")
                    }
                    Text(ticket.code).font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled).multilineTextAlignment(.center)
                    Text(ticket.expired ? "期限切れ" : "提示期限 \(ticket.expiryText)")
                        .font(.caption).foregroundStyle(.secondary)
                    Button(copied ? "コピーしました" : "コードをコピー") {
                        UIPasteboard.general.string = ticket.code
                        copied = true
                    }.buttonStyle(.borderedProminent)
                    if let contactURL {
                        Link("このチケットについて問い合わせる", destination: contactURL)
                    }
                    Text("デモ券です。正式な割引や商品の受け取りには使えません。")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.padding(24).frame(maxWidth: .infinity)
            }
            .navigationTitle("提示用チケット")
            .toolbar { Button("閉じる") { dismiss() } }
        }
    }
}
