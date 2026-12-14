# iOS版の第三者ライセンスと出典

> iOSの機能とデータの扱いは[現行仕様](docs/SPEC.md)、配布担当者の作業手順は[実機・配布ガイド](docs/DEVICE_RUN.md)にまとめています。

配布元の公開条件を2026年12月15日に確認しました。この文書はiOS版および関連することば図鑑の配布・利用状況を記録します。

## 日本語評価極性辞書

iOS本体・キーボード拡張に、東北大学 乾・岡崎研究室（Inui-Okazaki Laboratory, Tohoku University）の「日本語評価極性辞書」用言編・名詞編 ver.1.0（2008年12月版）を加工した [TSV](PositiveFinger/Resources/positive_judge_dictionary.tsv) を同梱しています。原本の `wago.121808.pn` と `pn.csv.m3.120408.trim` をもとに、表記を正規化し、極性を +1・−1 に変換しています。中立・保留等を除外し、独自の追加語彙を併用しています。[東北大学の公式配布ページ](https://www.cl.ecei.tohoku.ac.jp/Open_Resources-Japanese_Sentiment_Polarity_Dictionary.html)

**利用条件** — 配布元は、著作者のクレジットを明記すれば商用利用も可能と案内しています。用言編と名詞編にはそれぞれ指定の引用文献があります。著作者、配布元、参考文献、加工の説明は [Acknowledgements.txt](Acknowledgements.txt) に収録しています。iOS版の「設定 → オープンソースライセンス」でも閲覧できます。[東北大学 自然言語処理グループの公開資源一覧](https://www.nlp.ecei.tohoku.ac.jp/research/open-resources/)

- **用言編** — 小林のぞみ、乾健太郎、松本裕治、立石健二、福島俊一（2005）「意見抽出のための評価表現の収集」『自然言語処理』12(3)、203–222頁。
- **名詞編** — 東山昌彦、乾健太郎、松本裕治（2008）「述語の選択選好性に着目した名詞評価極性の獲得」『言語処理学会第14回年次大会論文集』584–587頁。

**確認が残っている範囲** — 公式ページでは、加工した辞書の再配布を明示する記載を確認できませんでした。App Store・TestFlightのアプリへの同梱や、加工済みTSVを含むGitHub・研究用ZIPでの配布については、配布元に確認する事項として記録します。Supabaseの[ことば図鑑用マイグレーション](supabase/migrations/202612140002_personal_word_book.sql)にも、判定用辞書などから抽出した登録対象語が含まれます。この語彙一覧のソース配布とサーバー利用も確認範囲に含めます。

## キーボードと変換辞書

| 同梱項目 | 条件と出典 |
| --- | --- |
| azooKey v3.1.1 | MIT。[同梱ライセンス](Vendor/azooKey/LICENSE) |
| AzooKeyKanaKanjiConverter | MIT。[同梱ライセンス](Vendor/azooKey/AzooKeyKanaKanjiConverter/LICENSE) |
| azooKey かな漢字変換辞書 | Apache License 2.0。[同梱ライセンス](Vendor/azooKey/AzooKeyKanaKanjiConverter/Sources/KanaKanjiConverterModuleWithDefaultDictionary/azooKey_dictionary_storage/LICENSE) |

コード・辞書の利用条件はそれぞれの同梱文書と [azooKeyの公式案内](https://azookey.com/OpenSource) を参照してください。配布物に含まれるSwiftの依存ライブラリの著作権表示とライセンスは [Acknowledgements.txt](Acknowledgements.txt) に収録しています。

### 絵文字検索・変換用データ

拡張機能内の絵文字一覧と検索・変換では、azooKeyのパッケージに同梱される絵文字辞書を使用します。上流の出典一覧には、Mozcの読みデータ（BSD 3-Clause）、Unicodeの絵文字データとCLDRの日本語注釈、azooKey独自の追加データ（MIT）が記載されています。[azooKeyの絵文字データ出典](https://github.com/azooKey/azooKey_emoji_dictionary_storage/blob/main/data/README.md)

同梱ソースには上流の出典一覧があります。アプリ内で表示する `Acknowledgements.txt` では、Unicode・CLDRとMozcの個別の著作権表示・許諾文を確認できていません。Unicodeはコピーまたは付随文書に著作権表示・許諾文を掲載する条件です。配布するビルドで表示の収録先と該当版の許諾文を確認します。[Unicodeの許諾文](https://www.unicode.org/license.txt)・[CLDRのライセンス](https://github.com/unicode-org/cldr/blob/main/LICENSE)・[Mozcのライセンス](https://github.com/google/mozc/blob/master/LICENSE)

## ロゴ・アニメーション・サウンド

iOS版に組み込んだ制作素材の来歴は [起動アニメーション・アイコン](docs/STARTUP_ASSETS.md) に記録しています。書き出し済みの画像・動画からは、制作時に使用した個別の音源・フォント・素材と、その利用条件までは確認できません。

- **Logic Pro付属のサンプル** — Appleはオリジナルのサウンドトラックの制作・配布に使用できると案内しています。付属素材の単体配布や効果音素材としての再包装には制限があります。[Appleの利用案内](https://support.apple.com/en-us/101908)
- **Adobe Fontsや外部素材** — 使用した場合は、書き出したロゴや動画に含める利用と、フォントや素材ファイルをアプリに同梱する利用について、それぞれの条件を確認します。[Adobe Fontsの利用条件](https://helpx.adobe.com/fonts/web/font-licensing/font-licensing.html)

## PositiveJudgeSwift

PositiveJudgeSwift由来とされる実装や語彙の追加利用は、配布ライセンスの確認が必要です。現在の端末内判定はPositiveFingerの判定実装・組み込み語彙と、上記の日本語評価極性辞書を加工したTSVを使用しています。
