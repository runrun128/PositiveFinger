import Foundation

/// PositiveFinger's built-in vocabulary. Everything is compiled into the app,
/// so judging never touches the network or a downloadable dictionary.
enum PositiveJudgeLexicon {
    static let positive = Set("幸せ 幸福 感謝 成功 最高 素敵 笑顔 希望 愛 喜び 楽しみ 安心 元気 上手 好き 大好き 綺麗 きれい 完璧 感動 魅力 勝利 満足 快適 平和 自由 優秀 祝福 誇り 幸運 充実 好調 親切 立派 見事 ありがとう おめでとう ハッピー ラッキー 嬉しい うれしい 楽しい たのしい 美しい 素晴らしい 優しい 面白い おいしい 美味しい 頼もしい 明るい かわいい 可愛い すごい 凄い ありがたい 良い 愛しい 力強い 心地よい 喜ぶ 楽しむ 笑う 輝く 癒す 微笑む 弾む 好む 褒める 恵まれる 満たされる 報われる 癒される いい エモい 尊い うまい 旨い 美味い 映える 推せる 萌える 神対応 神ゲー 神回 神曲 優勝 サイコー ナイス グッド ワクワク ウキウキ ほっこり ニコニコ ルンルン ありがたや 感謝感激 ご褒美 天才 最強".split(separator: " ").map(String.init))

    static let negative = Set("不安 失敗 最悪 嫌い 嫌 悲しみ 苦痛 絶望 怒り 不満 後悔 憂鬱 疲れ 問題 危険 孤独 恐怖 地獄 不幸 災害 無理 迷惑 残念 退屈 不調 ストレス トラブル ミス 悲しい 辛い つらい 苦しい 悪い 怖い 寂しい 淋しい ひどい 酷い 汚い 痛い 恐ろしい うるさい 暗い 悔しい つまらない くだらない ごめん 喜ばない きもい うざい ださい しんどい だるい めんどくさい うっとうしい 鬱陶しい 気持ち悪い 胸糞悪い しょぼい 小汚い むかつく やらかす ぼったくる 凹む 萎える 呆れる ゴミ クソ くそ 糞 クソゲー ブラック 炎上 地雷 詐欺 サイテー さいてー ガッカリ げんなり イライラ ムカムカ ドン引き クズ カス".split(separator: " ").map(String.init))

    static let slang = Set("きもい うざい ださい しんどい だるい めんどくさい うっとうしい 鬱陶しい 気持ち悪い 胸糞悪い しょぼい 小汚い むかつく やらかす ぼったくる 凹む 萎える 呆れる ゴミ クソ くそ 糞 クソゲー ブラック 炎上 地雷 詐欺 ぼったくり サイテー さいてー ガッカリ げんなり イライラ ムカムカ ドン引き クズ カス エモい 尊い かわいい 可愛い うまい 旨い 美味い 映える 推せる 萌える 神対応 神ゲー 神回 神曲 優勝 サイコー ナイス グッド ハッピー ワクワク ウキウキ ほっこり ニコニコ ルンルン ありがたや 感謝感激 ご褒美 天才 最強".split(separator: " ").map(String.init))

    static let negators = Set(["ない", "無い", "ぬ", "ん", "ず", "ません", "なかっ", "なく"])
    static let contrast = Set(["けど", "けれど", "けれども", "のに", "ものの"])

    static let verbBases: [String: Int] = [
        "喜ぶ": 1, "楽しむ": 1, "笑う": 1, "輝く": 1, "癒す": 1, "微笑む": 1, "弾む": 1, "好む": 1,
        "褒める": 1, "恵まれる": 1, "満たされる": 1, "報われる": 1, "癒される": 1,
        "悲しむ": -1, "泣く": -1, "怒る": -1, "嘆く": -1, "苦しむ": -1, "悩む": -1, "困る": -1,
        "失う": -1, "嫌う": -1, "憎む": -1, "恨む": -1, "焦る": -1, "落ち込む": -1, "疲れる": -1
    ]

    static let verbForms: [String: String] = {
        var forms: [String: String] = [:]
        let rows: [Character: [Character]] = ["う": Array("わいうえお"), "く": Array("かきくけこ"), "ぐ": Array("がぎぐげご"),
                                              "す": Array("さしすせそ"), "つ": Array("たちつてと"), "ぬ": Array("なにぬねの"),
                                              "ぶ": Array("ばびぶべぼ"), "む": Array("まみむめも"), "る": Array("らりるれろ")]
        let euphony: [Character: String] = ["う": "っ", "つ": "っ", "る": "っ", "む": "ん", "ぶ": "ん", "ぬ": "ん", "く": "い", "ぐ": "い", "す": "し"]
        for (base, _) in verbBases {
            let stem = String(base.dropLast())
            guard let last = base.last else { continue }
            var variants = [base]
            if base.hasSuffix("る") && ["れる", "える"].contains(where: { base.hasSuffix($0) }) {
                variants += [stem, stem + "れ", stem + "よ", stem + "て", stem + "た"]
            } else if let row = rows[last], let e = euphony[last] {
                variants += row.map { stem + String($0) }
                variants += [stem + e, stem + e + "て", stem + e + "た"]
                if ["む", "ぶ", "ぬ"].contains(last) {
                    variants += [stem + e + "で", stem + e + "だ"]
                } else {
                    variants += [stem + e + "て", stem + e + "た"]
                }
            }
            for form in variants { forms[form] = base }
        }
        return forms
    }()

    static let verbFormKeys = verbForms.keys.sorted { $0.count > $1.count }
    static let negatorsByLength = negators.sorted { $0.count > $1.count }
    static let contrastByLength = contrast.sorted { $0.count > $1.count }

    static let punctuation = CharacterSet.punctuationCharacters.union(.symbols)

    static let stopWords = Set("は が の を に へ と で も や か よ ね な ぞ ぜ て た だ だっ です でし ます まし たい れる られる せる させる する し いる い ある あり なる なっ できる こと もの ため ので から けど けれど のに ば ず".split(separator: " ").map(String.init))

    static let seedEvents = [
        "一人で文化祭をまわることが確定した", "待ち時間が長い", "満員電車に乗る", "残業が続く", "締め切りが迫る",
        "寝坊して遅刻する", "傘を忘れて雨に降られる", "財布を落とす", "テストで赤点を取る", "仕事が終わらない",
        "約束をドタキャンされる", "エスカレーターが止まっている"
    ]
}
