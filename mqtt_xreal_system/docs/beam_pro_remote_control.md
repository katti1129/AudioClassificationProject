# Beam ProからJetsonの検知を開始・停止する

対象：`Jetson_Final`と`BeamPro_Final`。既存の音響結果JSON・DOA補正・前後左右各90°の表示を維持し、別トピックで検知プロセスを制御する。

## 動作

```text
Jetson電源ON → Mosquitto + 制御サービス（待ち受けのみ）
Beam Pro本体のSTART → MQTT → モデル読込 → 音声取得・推論・通常MQTT送信 → RUNNING
Beam Pro本体のSTOP  → MQTT → 検知PythonへSIGTERM → 音声・CSV・MQTT終了 → IDLE
```

Jetsonの電源投入、ネットワーク接続、Brokerは必要。APKだけで電源OFFのJetsonは起動できない。Beam ProのWi-Fi切断やアプリ終了では検知を自動停止しない。再接続後、実際の状態を受信してから操作する。

## 最初の確認：Jetson

最新コードをJetsonへ反映し、以前の検知PythonはCtrl+Cで終了する。いつも推論が動く仮想環境を有効化して、リポジトリルートで実行する。TensorFlowの再インストールは不要。

```bash
cd ~/projects/AudioClassificationProject
# 普段使用しているPython仮想環境を有効化してから実行
python -m mqtt_xreal_system.Jetson_Final.control.service \
  --model ./model/best.keras --broker 127.0.0.1 --log-dir ./experiment_logs
```

この時点ではモデルもマイクも開かない。START後に同じPython実行ファイルで`realtime_xreal_system --headless`を起動する。CPU実行（子の`CUDA_VISIBLE_DEVICES=-1`）が既定。GPU対応環境を確認済みの場合のみ`--use-gpu`で継承環境を使う。

遅延計測は既定OFF。必要な実験時のみ`--measure-latency`を追加する（Unityの計測設定も必要）。PySide6は依存として残るが、headlessでは`QCoreApplication`を使い、GUI・デスクトップログイン・DISPLAYを必要としない。ReSpeakerのUSB権限とPortAudioは通常起動と同じ設定を使う。

## Beam Pro

最新の入力停止対策・診断ログ付きAPKは`unity/MQTT_BeamPro/BeamPro_Final/Builds/AmbulanceAR-PhoneControls-InputFix.apk`（2026-12-03）。現在のBroker設定は`133.49.27.137`。設定が合っていれば再ビルドせず、`adb install -r "<AmbulanceAR-PhoneControls-InputFix.apkの絶対パス>"`で更新する。本体ボタン初版`AmbulanceAR-PhoneControls.apk`と旧AR操作方式のRemoteControl／TouchFix APKも残している。

1. `AmbulanceARScene`を開き、Broker HostをJetsonのIPに設定して保存する。
2. `Ambulance System → Enable Remote Control`がONであることを確認する。
3. `Ambulance AR → 3. Build Beam Pro APK`で再ビルドし、`adb install -r`で上書きする。
4. Beam ProをJetsonへ到達できるWi-Fiに接続し、MyGlassesからアプリを開く。
5. **Beam Pro本体画面**の`JETSON: IDLE`を確認し、緑の`START DETECTION`を直接タップする。ARグラスにポインターを合わせる操作は不要。
6. `REQUEST SENT → STARTING → RUNNING`を確認する。
7. 終了時は本体画面の`STOP DETECTION`を直接タップし、`STOPPING → IDLE`を確認する。

XREAL初期入力はController、SDK付属XREALVirtualControllerを引き続き使用する。`JetsonPhoneControlPanel`が実行時に中央パッドとロゴを非表示にし、同じ場所に状態表示と大きな開始・停止ボタンを作る。APP／ホームは残す。SDKパッケージは変更しない。

本体画面にはSDKのUIカメラとScreen Space Camera Canvasを使用し、カメラのXR描画をOFFにする。ARグラス側の開始・停止パネルは生成せず、音響状態・警告・方向案内を表示する。操作に頭部追跡やARポインターは不要。UI Buttonに加えて本体Touchscreenも読み、同じ有効なボタン内で押して離した場合だけ操作する。OFFLINE時や応答待ちには操作を無効化する。

`AmbulanceSystemController.Start()`から生成するため、Scene再生成は不要。旧`JetsonControlPanel`／`JetsonControlTouchpad`のコードとテストは残るが、現在のScene実行では生成・使用しない。

Editor SimulationがONでPlayすると、Gameビュー右下に本体画面の`EDITOR DEMO`プレビューを表示し、マウスのSTART／STOPで疑似音響送信を開始・停止する。実機への指示は送らない。実通信をEditorから試す場合は、Play前にEditor SimulationをOFFにする。Play中のSimulation切替では制御クライアントを切り替えないので、Playをやり直す。

## 本体画面方式の検証（2026-12-02）

今回の変更はUnity側の操作画面のみ。既に動いているJetsonの制御サービス・MQTTトピック・起動設定は変更不要。

- 全体テスト82件の初回は81件成功、1件失敗。SDKロゴの配置階層を誤っていた箇所を修正し、本体画面の4件を再実行して全件成功。既存78件は全体実行で成功している。
- 本体用カメラのXR描画OFF、APP／ホームの維持、頭部・ポインターなしの開始／停止、押下と解放、領域外への移動・キャンセル・OFFLINE時の抑止を確認。
- Sceneの実行テストで本体用パネルの生成と旧AR操作パネルが生成されないことを確認。
- SDKの本体用カメラでIDLE／RUNNINGを描画し、開始・停止ボタンの配置を確認。AR側は警告と方向矢印のみであることを確認。
- Android ARM64ビルド成功（エラー0、警告7）。本体ボタン版APKは215,869,390 bytes、SHA256 `9036194CF4C24FF25EBD939A974CBE2428F0619ABA09CF636518586FC87B608E`。ログは検証コピーの`Artifacts/phone-controls-android.log`。アプリIDは従来と同じ`jp.research.ambulancear.complete`。

結果は検証コピー`unity/MQTT_BeamPro/BeamPro_Final/Artifacts/BehindArrowValidation/Artifacts/`の`phone-controls.xml`、`phone-controls-retest.xml`、プレビューは`phone-controls-idle.png`、`phone-controls-running.png`、`phone-controls-ar.png`。検証コピーはGit管理対象外。

Beam Pro実機へのインストール、本体画面の実際のタップ、実機からのSTART／STOPは未確認。以下の旧AR方式の検証・APKは過去の記録。

## 本体画面全体が反応しない場合の調査（2026-12-03）

実機報告：IDLEを表示するがSTARTを押しても色が変わらず、APP／ホームも反応しない。Jetsonの`control/command`購読には何も届かない。これは入力～指示送信側の問題を示唆するが、端末ログがないため原因確定ではない。

既定のInput Systemはフォーカスを失うとバックグラウンド入力に非対応のデバイスを無効にする。`PhoneInputRuntime`でAndroid起動時にInput Settingsの実行時コピーへ`IgnoreFocus`を設定し、Unity画面のフォーカスだけを理由に本体タッチを止めないようにした。Editorの設定アセットとXREAL SDKは変更しない。実機で改善するか確認が必要。

検証：既存82テスト成功。追加した`PhoneInputLifecycleTests`はテスト環境の仮想デバイスとEditor更新時の状態判定を調整した後、単独再実行で成功。既定設定で端末向けタッチ入力がフォーカス喪失時に無効になること、対策後は無効にならないこと、Input SystemのタッチイベントからEventSystem／UI Buttonを経由してSTART／STOPできることを確認した。ボタンの`onClick`直接呼出しや本体タッチの直接ポーリングに頼らず、EditorプレビューのUI入力経路を検証している。実機入力を再現しきったテストではない。

結果：検証コピーの`Artifacts/phone-input-focus.xml`（全体83件中82件成功、追加テストの初回失敗を含む）、`Artifacts/phone-input-focus-verified.xml`（追加1件成功）。

Android ARM64ビルド成功（エラー0、警告7）。APKは`Builds/AmbulanceAR-PhoneControls-InputFix.apk`、215,869,037 bytes、SHA256 `2CD71385F8D90C1B1567E878408396573F484D9569A42660F1C219A4F3033246`。ログは検証コピーの`Artifacts/phone-input-focus-android.log`。実機での原因確定・改善確認は未完了。Jetson側の更新は不要。

診断ログを追加：`[PhoneInput]`は起動時の入力設定・本体Canvas接続・フォーカス／一時停止・タップ座標／ヒット対象・ボタン確定、`[JetsonControl]`は指示の抑止・送信開始・送信完了／失敗を記録する。QoS 0の送信完了はJetsonの受理を保証せず、状態通知の応答で判定する。

反応しない場合は、APK更新後にアプリを開き直し、STARTをタップしてからPCで次を実行する。

```powershell
& $adb logcat -d -s Unity | Select-String 'PhoneInput|JetsonControl|Exception'
```

`Touch down`がなければ端末からUnityへの入力経路、`hit=none`なら座標・レイアウト、`Button submitted`があれば送信ログ、送信完了があればBroker側の受信を確認する。新たなログを得る前にJetsonのモデルやサービス設定を変更しない。

## Jetson起動時に待ち受けを自動実行

手動テストに成功したら、待ち受けをCtrl+Cで終了する。**同じ仮想環境のPythonで、sudoなしで**実行する。

```bash
python -m mqtt_xreal_system.Jetson_Final.control.install_service \
  --model ./model/best.keras --log-dir ./experiment_logs
```

現在のユーザー・Python・リポジトリ・モデルの絶対パスを埋め込んだ`/tmp/ambulance-control.service`を生成する。内容を確認して登録する。

```bash
sudo install -m 644 /tmp/ambulance-control.service /etc/systemd/system/ambulance-control.service
sudo systemctl daemon-reload
sudo systemctl enable --now mosquitto.service ambulance-control.service
systemctl status ambulance-control.service --no-pager
```

サービスは一般ユーザーで動く。起動するのは待ち受けだけで、電源投入・再接続によって推論を勝手に開始しない。仮想環境やリポジトリを移動した場合はユニットを再生成・再登録する。

```bash
# 待ち受けログ
journalctl -u ambulance-control.service -n 80 --no-pager
# 子のモデル読込・マイク・推論ログ
tail -n 80 experiment_logs/detector.log
# 自動起動解除（管理下の検知も終了）
sudo systemctl disable --now ambulance-control.service
```

## 状態

| 状態 | 意味 |
| --- | --- |
| OFFLINE | 接続不可、待ち受けなし、または状態更新が3秒以上ない |
| IDLE | 待機中。STARTが操作可能 |
| REQUEST SENT | 指示の応答待ち。二重送信を抑止 |
| STARTING | モデル・マイク起動中。STOPで中止可能 |
| RUNNING | 新鮮な音声・推論結果・MQTT送信をJetsonで確認 |
| STOPPING | 終了待ち。再START不可 |
| ERROR | 子の終了・起動失敗・準備に120秒超・開始後の音声／送信途絶 |

音響HUDの鮮度判定とは別。IDLE時の`AUDIO STATUS UNAVAILABLE`は正常。STOP後の古い警告は既存の1.5秒stale期限で消える。ERRORで子が生存していればSTOPし、停止後に再STARTする。音声復旧でRUNNINGへ戻ることもある。

START連打で子を重複起動しない。手動起動との二重実行はLinuxのファイルロックで拒否する（更新前の古い検知Pythonは事前に停止する）。STOPは管理下の子へSIGTERMを送り、10秒で終了しなければ強制終了する。サービス停止でも子を終了する。

## 制御プロトコル

通常の`research/ambulance/v1/state`は変更なし。その末尾へ以下を付けた独立トピックを使う。

- コマンド：`research/ambulance/v1/state/control/command`
- 状態：`research/ambulance/v1/state/control/status`
- QoS 0／retain false。状態は0.5秒周期。未接続中のコマンドを蓄積・自動再送しない。

```json
{"version":1,"session_id":"現在の状態通知から取得","request_id":"要求ごとのID","command":"start"}
```

```json
{"version":1,"session_id":"接続ごとのID","request_id":"最後に受け付けた要求ID","state":"running","detail":"Audio, inference and MQTT are active","process_running":true}
```

commandはstart／stopのみ。実行ファイル・引数・モデルはJetsonローカルで固定し、MQTTから任意コマンドは受け取らない。サービス起動・Broker再接続ごとにsession_idを変更する。古いセッション、不正JSON、過大メッセージ、保持メッセージとして再配信された要求、重複request_idを拒否する。MQTT 3.1.1では稼働中購読者への新規配信でretainフラグが落ちることがあるため、送信側も必ずretain falseにする。

5秒応答がなければ状態を決めつけず再操作可能にし、その後のheartbeatで子の状態を確認する。既存匿名Broker設定を継承するので、信頼できる実験LAN内で使用する。

## 検証

2026-12-02、開発PCの検証用コピーで確認：

- Python：既存分を含む27テスト成功。起動準備・停止待ち・重複指示・異常終了・不正要求・headless入口を確認。
- Unity：既存分を含むEditMode 74テスト成功、C#コンパイルエラー0。
- 実通信：Unityの制御クライアント→localhost MQTT→実際のPython待ち受け→検証用子プロセスのSTART／STOPを確認。Brokerプロセスを強制終了し、同一ポートへ再起動後、自動再接続・新しいセッション・再START／STOPまで成功。
- 表示：Sceneを描画し、IDLE／RUNNINGのボタン色、後方矢印と制御パネルの配置を確認。これはEditor描画で、実機の視野・操作感の確認ではない。
- Android：Unity 6000.0.55f1、IL2CPP／ARM64のAPK生成成功（エラー0、警告18）。既存APKを上書きせず、`unity/MQTT_BeamPro/BeamPro_Final/Builds/AmbulanceAR-RemoteControl.apk`へ保存。今回のAPKは現在のScene設定（Broker `133.49.27.137`、DOA offset 90°／Invert ON、前後左右各90°）を使用。

今回のAPKを使う場合は`adb install -r "<AmbulanceAR-RemoteControl.apkの絶対パス>"`で更新できる。IPなどの設定を変える場合はSceneを保存して再ビルドする。インストールと実機動作確認は未実施。

APK：191,989,934 bytes、SHA256 `A3B58CCACBE6F61F37B0A449C97A74332EF4071894899DB899DC8EF965D165FA`。

実通信テストの子はReSpeaker／TensorFlowの代わりにhealthを出す検証用Python。実際の音声取得・モデル読込、Beam Proのポインター・トリガー、Jetson再起動後のsystemdとWi-Fi復帰は実機確認が必要。

再実行用のUnity結果は`unity/MQTT_BeamPro/BeamPro_Final/Artifacts/BehindArrowValidation/Artifacts/remote-control-verified.xml`、表示は同フォルダの`remote-control-idle.png`／`remote-control-running.png`。検証用ファイルはGit管理対象外。

WindowsのUnity統合テストは`Jetson_Final/.venv-latency/Scripts/python.exe`を利用し、開発用環境にだけ`python -m pip install -r mqtt_xreal_system/Jetson_Final/tests/requirements-control.txt`を実行する。[aMQTT](https://amqtt.readthedocs.io/en/latest/references/broker/)を別プロセスのlocalhost Brokerとして使う。実運用のMosquittoやJetsonの依存は変更しない。

Pythonテスト：`python -m unittest discover -s mqtt_xreal_system/Jetson_Final/tests -p "test_*.py" -q`。UnityはTest Runnerで`AmbulanceAR.Tests`を実行する。

## 旧ARパネル方式のタップ入力改善（2026-12-02・過去の検証）

実機から「IDLEでSTARTが明るい緑になり、ポインターは合うが中央パッドのタップで反応しない」との報告を受け、SDKトリガー状態だけに依存していた確定入力を上記の経路に拡張した。端末の入力ログは未取得のため、実機で入力が失われた箇所の断定はしていない。

改善後のUnity EditModeは78件成功（既存74件＋入力4件）。SDK経由の通知なしでの中央パッド操作、短い押下、重複通知抑止、追跡なしでの入力破棄、SDK Prefab内で中央パッドだけに接続することを確認した。結果は検証コピーの`Artifacts/remote-control-touch.xml`。実機での操作再確認が必要。

修正版APKは`unity/MQTT_BeamPro/BeamPro_Final/Builds/AmbulanceAR-RemoteControl-TouchFix.apk`。Android ARM64ビルド成功（エラー0、警告7）、195,859,494 bytes。旧`AmbulanceAR-RemoteControl.apk`は残している。ビルドログは検証コピーの`Artifacts/remote-control-touch-android.log`。

`adb install -r "<AmbulanceAR-RemoteControl-TouchFix.apkの絶対パス>"`でBeam Proだけ更新する。Jetson側の設定変更は不要。アプリを開き直し、`JETSON: IDLE`でSTARTを明るい緑に合わせて中央パッドをタップし、`REQUEST SENT`／`STARTING`へ進むか確認する。修正版の実機動作は未確認。
