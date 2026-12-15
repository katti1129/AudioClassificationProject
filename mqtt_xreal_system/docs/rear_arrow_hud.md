# 後方音源の折り返し矢印（BeamPro_Final）

`AmbulanceARScene`の後方サイレン通知は、`BEHIND YOU`の文字と小さな回転アイコンに代えて、大きな折り返し矢印を表示する。曲面・暗い裏面・太い下向きの先端をUIメッシュで描き、HUDとして頭部に追従する。色は既存の`AmbulanceAlertView.sirenColor`を使用する。画像ファイルや追加フォントは不要。

## 表示条件

- 後方のサイレン：警告見出しと大きな折り返し矢印。ワールド空間の音源矢印は非表示。
- 左右の視野外：従来の`TURN LEFT` / `TURN RIGHT`と小さな矢印。
- 音源が視野内：後方案内を消し、従来のワールド空間の3D矢印へ切り替える。
- silence / other / stale / MQTT切断 / DOA不明 / 頭部追跡不可：後方矢印は表示しない。

2026-12-01に前後左右を各90°へ変更した。頭部正面を0°、右を正として、前は−45°以上＋45°以下、右は＋45°超〜＋135°未満、左は−135°超〜−45°未満、後ろは絶対角度135°以上。斜め後ろの120°では左右案内、真後ろ付近では折り返し矢印となる。写真の折り返し形状は「後方」を表し、音源の高さが下にあることを示すものではない。

Sceneの`AmbulanceSystemController.visibleHalfAngle`とコード初期値は45。これは表示を切り替える角度で、グラスの光学的な視野角を広げる設定ではない。正面判定でも視野端で矢印が見えるかは実機確認が必要。Inspectorで45以外へ変更すると均等配分ではなくなる。DOAの補正・頭部姿勢・方向平滑化の計算は従来どおり。

## Inspectorでの調整

Hierarchyの`Ambulance HUD → Source Guidance → Direction Icon`にある`Hud Direction Icon`：

| 項目 | 初期値 | 意味 |
| --- | --- | --- |
| Behind Size | X=300, Y=280 | 後方矢印の幅・高さ（HUD座標） |
| Behind Position | X=0, Y=-150 | Source Guidanceからの相対位置 |

既存SceneとHUD Prefabにある同じコンポーネントを使用するため、Sceneの再生成やUpgradeメニューの実行は不要。既存のDOA Offset、Broker Host、計測設定は変更しない。Play中に調整した値は、Play停止後にInspectorへ再設定してSceneを保存する。

## 動作確認と端末への反映

Editor SimulationでFixed world sourceを有効にし、音源を後方に置く（または世界正面の音源に対してHead Yawを180°にする）。後方矢印を確認後、音源に顔を向けると通常の音源矢印に切り替わることを確認する。Unknown / Stop packets / 検出OFFでも後方矢印が消えることを確認する。

端末へ反映するには`Ambulance AR → 3. Build Beam Pro APK`で再ビルドし、同じ署名のAPKを`adb install -r`で上書きインストールする。グラスでの大きさ・見やすさは実機で確認する。

## 検証結果（2026-11-17）

- Unity 6000.0.55f1の検証用プロジェクトコピーでC#コンパイル成功。
- `AmbulanceAR.Tests`のEditModeテスト：56件成功、失敗0件。SceneをPlay Modeに入れて後方→左→正面の切り替えを確認するテスト、ローカルMQTT通信・Broker再起動後の再接続テストを含む。
- 後方メッシュの生成・サイズ・陰影、左右案内へのサイズ復帰、stale／追跡不可／方向不明／other／silenceでの非表示を検証。
- パッケージ取得の待機を避けるため、検証用コピーのみ既存Libraryにある同一バージョンのパッケージを使用。本体のPackages、Scene、Prefab、キャリブレーション設定は変更していない。
- 結果XML：`unity/MQTT_BeamPro/BeamPro_Final/Artifacts/BehindArrowValidation/Artifacts/rear-editmode.xml`（Git管理外）。
- Unityのカメラから後方・左・正面を描画し、折り返し形状、警告文との間隔、既存表示への切り替えを画像で確認。画像は同じArtifactsフォルダの`preview-Behind.png`、`preview-Left.png`、`preview-None.png`。検証用の単眼描画であり、グラス実機の録画ではない。
- 今回のAndroid APKビルド・Beam Pro／XREAL実機表示は未実施。

## 均等配分の検証（2026-12-01）

- 前後左右各90°の設定でUnity 6000.0.55f1のC#コンパイル成功。
- `AmbulanceAR.Tests`：71件成功、失敗0件、スキップ0件（前回の56件に境界・頭部回転の15件を追加）。
- ±45°と±135°の境界、その前後0.01°、頭部Yaw 0°／137°／359°での相対方向を確認。
- 保存済みSceneのPlay Modeテストで、180°の後方矢印→120°の左案内→40°の正面矢印への切り替えも確認。
- 同一バージョンのローカル依存パッケージを使う検証用コピーで実行。結果は`unity/MQTT_BeamPro/BeamPro_Final/Artifacts/BehindArrowValidation/Artifacts/equal-sectors-editmode.xml`（Git管理外）。
- 本体Sceneの既存Broker Host `133.49.27.137`、DOA Offset `90`、遅延計測コンポーネントの無効設定を保持。
- この変更のAPKビルドと実機確認は未実施。Unityを開いたまま変更を取り込む場合はSceneを再読み込みし、`Visible Half Angle = 45`を確認してからビルドする。
