# 起動アニメーション・アイコン・サウンド

更新日 2026-12-15

開発チーム制作のiOS用起動素材は2026-10-26に組み込んだ。制作工程では、Illustratorをロゴ・アイコン、After EffectsとPremiere Proをアニメーション・動画、Logic Proをサウンドに使用した。

| 素材 | リポジトリ内の場所 |
| --- | --- |
| アプリアイコン | [AppIcon.appiconset](../PositiveFinger/Assets.xcassets/AppIcon.appiconset) |
| 起動動画と音 | [Startup.mp4](../PositiveFinger/Resources/Startup/Startup.mp4) |
| 静止画 | [StartupPoster.png](../PositiveFinger/Resources/Startup/StartupPoster.png)・[StartupStill.png](../PositiveFinger/Resources/Startup/StartupStill.png) |
| 表示・再生処理 | [PositiveFingerApp.swift](../PositiveFinger/PositiveFingerApp.swift) |

1024pxのアイコン用データを書き出し、起動動画は元動画の冒頭約1.8秒を同梱した。音は動画に収録されたものを再生する。アプリ起動時にセーフエリアを含む画面いっぱいに表示し、画面比率の違いは中央から切り取って合わせる。再生終了、再生異常、または最長約4秒で次画面へ進む。「視差効果を減らす」がオンの場合は約0.35秒の静止ロゴを表示する。

実機では、ロゴの切り取り、起動音とサイレントモード、再生後の画面遷移を確認する。制作に使った個別素材の条件は[第三者ライセンスと出典](../THIRD_PARTY_NOTICES.md)を参照。
