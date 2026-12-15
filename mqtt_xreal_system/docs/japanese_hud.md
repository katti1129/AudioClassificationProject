# 被験者向け日本語AR表示（2026-12-03）

対象は`unity/MQTT_BeamPro/BeamPro_Final`。ARグラスの音響状態・警告・方向案内・接続状態を日本語化する。本体の操作ボタン、MQTTプロトコル、Jetsonの推論、方向計算、状態安定時間は変更しない。

| 状況 | 表示 |
| --- | --- |
| silence | 周囲は静かです |
| other | 周囲で音を検知しています |
| サイレン検知 | 救急車／サイレンを検知しました |
| 前方の矢印が表示される | 矢印の方向を確認してください |
| 左・右の視界外 | 左を向いてください／右を向いてください |
| 後方 | 従来の大きな折り返し矢印。文字は重ねない |
| DOA不明 | 音の方向を確認できません |
| 頭部追跡なし | 頭の向きを取得できません |
| 未接続・stale | 音響情報を取得できません |

接続欄も「音響情報を受信中」「音響情報の受信待ち」「接続中」「再接続中」などに置き換える。研究用数値をONにした場合は「信頼度」「音の方向」と表示する。既定では研究用数値は非表示。

`Ambulance HUD`の`AmbulanceAlertView → Use Japanese`は既定ON。OFFにすると従来の英語文言に戻る。シーンやPrefabの再生成は不要。実行時に日本語フォントを適用する。

## Jetsonから手動起動する場合

手動送信した音響結果の受信と、START／STOP制御サービスは独立している。Jetsonのターミナルで従来どおり起動すれば、本体ボタンを使わずにAR表示できる。

```bash
cd ~/projects/AudioClassificationProject
source .venv-tf219/bin/activate
CUDA_VISIBLE_DEVICES=-1 python -m mqtt_xreal_system.Jetson_Final.app.realtime_xreal_system \
  --model ./model/best.keras \
  --broker 127.0.0.1 \
  --log-dir ./experiment_logs
```

SSHなど画面なしの環境では`--headless`を追加する。既に別の検知プロセスが動いている場合は終了してから起動する。待ち受けサービスがIDLEであれば検知プロセスは動いていないため、サービスの再設定は不要。

手動起動は制御サービスの管理対象外なので、本体の制御欄がIDLEのままでも正常。ARは通常の音響MQTTを受信して表示する。手動起動した検知はターミナルのCtrl+Cで終了する。Beam ProとBrokerへのネットワーク接続、APK内のBroker IPの一致は必要。

## フォント

[Noto Sans CJK JP Medium](https://github.com/notofonts/noto-cjk/tree/main/Sans/OTF/Japanese)を使用する。文字を事前収録した静的TMPフォントを`Assets/AmbulanceAR/Resources/AmbulanceJapaneseHUD.asset`に保存し、端末のフォント環境に依存しないようにする。表示中に日本語の字形を動的生成しない。

元フォントは`Assets/AmbulanceAR/Fonts/NotoSansCJKjp-Medium.otf`、ライセンスと著作権表示はResourcesの`NotoSansJP-OFL.txt`と`NotoSansJP-NOTICE.txt`。初回生成用メニューは`Ambulance AR → Prepare Japanese HUD font`。収録済みフォントは通常のビルドでそのまま利用できる。

文言は`HudJapaneseText.cs`、表示は`AmbulanceAlertView.cs`。新しい日本語文字を追加した場合はフォントの収録文字も更新し、`JapaneseHudTests`で欠落がないことを確認する。

## 検証・APK

- Unity EditMode：既存分を含め90件すべて成功。結果は検証コピー`BeamPro_Final/Artifacts/BehindArrowValidation/Artifacts/japanese-hud-final.xml`。
- 日本語の静音・通常音・サイレン・方向不明・接続表示、フォントの全使用文字収録、実シーンの表示遷移を確認。英語オプションの既存テストも維持。
- 8状態のEditor描画を確認。文字のはみ出しチェック成功。画像は検証コピーの`Artifacts/japanese-*.png`。
- Android ARM64 APK生成成功：エラー0、警告7。ログは`Artifacts/japanese-hud-android.log`。
- 実機へのインストール、装着時の文字サイズ・読みやすさは未確認。

APK：`unity/MQTT_BeamPro/BeamPro_Final/Builds/AmbulanceAR-JapaneseHUD.apk`。現在のBroker Hostは`133.49.27.137`。アプリIDは従来と同じ`jp.research.ambulancear.complete`。旧APKを残して別名で保存した。

215,877,115 bytes、SHA256 `B7D410C059B979F438AC8651616C923288FB8E9B2F426C0B19B8EA291A662CA1`。

```powershell
$adb = "C:\Program Files\Unity\Hub\Editor\6000.0.55f1\Editor\Data\PlaybackEngines\AndroidPlayer\SDK\platform-tools\adb.exe"
& $adb install -r "C:\Users\cpsla\AudioClassificationProject\unity\MQTT_BeamPro\BeamPro_Final\Builds\AmbulanceAR-JapaneseHUD.apk"
```
