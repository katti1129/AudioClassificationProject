# AR表示の好み比較（オフライン）

## Wi-FiでPCのキーボードから操作する新しい比較

2026-12-08：比較画面を `BeamPro_Final` の実装に合わせました。白い救急車アイコン、日本語HUD、正面3D矢印、左右案内、後方の折り返し矢印を基準にしています。検知アプリ本体は変更していません。デザイン変更前の回答CSVとは区別して集計してください。

表示形式・通知位置・矢印サイズ・矢印位置・後方案内の15組を比較する場合は、[Wi-Fi比較の手順](WIFI_DESIGN_STUDY.md)を参照してください。Sceneは `DesignStudyScene.unity`、ビルドメニューは **5. Build Wi-Fi design comparison APK** です。以下は従来の比較画面の説明です。

Unity 6000.0.55f1 / XREAL SDK 3.0.0-pre.4 / Beam Pro + XREAL Air 2 Ultra用の独立プロジェクトです。既存の `BeamPro_Final` は変更しません。MQTT、Jetsonへの接続、録音、実際のサイレン検出はありません。

## 操作

### PCのUnity Editorでキーボード操作（2026-12-07追加）

Playを押してGameビューにフォーカスを置き、以下のキーで操作します。
比較表示を中央に、本体操作画面のプレビューを右下に表示します。

| キー | 操作 |
|---|---|
| 1 / テンキー1 | アイコン＋短い文字 |
| 2 / テンキー2 | アイコン |
| 3 / テンキー3 | 文字 |
| Enter / テンキーEnter | 選択中の表示で回答を保存して次の場面へ |

3条件をすべて表示するまではEnterでも進みません。キーを押し続けても連続送信しません。Inspectorの `StudyApp > Keyboard Controls` で有効・無効を切り替えられます。
キーボード操作中はUI標準のナビゲーション決定を止め、Enterで選択中の別ボタンまで押される競合を防いでいます。マウスのクリックは引き続き使えます。

2026-12-07：全14テスト成功（`Artifacts/keyboard-tests.xml`、`Artifacts/keyboard-verified.log`）。キーによる3条件切替、全条件確認前の回答抑止、Enterでの保存・場面進行、選択中のUIボタンとの競合回避を確認しました。

この変更だけでは、PCのキー入力はBeam Proへ転送されません。PCから実機を操作する方法は別途設定が必要です。現時点で配布済みAPKには、この追加は含まれていません。

### 本体ボタンによる操作

1. Unity Hubからこのフォルダを開き、`Assets/Study/Scenes/PreferenceStudyScene.unity` を開きます。
2. Playでは実機と同じVirtual Controller Prefabを読み込みます。グラス側の表示はScene内のMain Cameraでも確認できます。
3. 実機ではBeam Pro本体のパッド領域に表示する3つのボタンを直接タップします。グラス上のポインターで選ぶ方式ではありません。
4. 「アイコン＋短い文字」「アイコン」「文字」を切り替え、グラスで比較します。3種類をすべて表示すると回答ボタンが有効になります。
5. 好みの条件を表示した状態で「この表示を選んで次へ」をタップします。静か・周囲に音・サイレン・情報なしの4場面に回答すると終了です。
6. 次の被験者ではアプリを終了して再起動します。前の回答は上書きされません。

アイコンと色は場面ごとに共通です。「文字」条件でも「アイコン＋短い文字」と同じ短いラベルを使います。サイレン場面の正面矢印は3条件共通で、方向案内自体は比較対象にしません。実際の音源や頭部回転に応じた方向推定は行いません。グラスの表示は頭部に追従します。これは好みの比較であり、検出性能や理解の正確さを測る試験ではありません。

## Inspector

Scene内の `Offline Preference Study` の `StudyApp` で以下を調整できます。

- Order Index（0～5）：3条件のボタン配置・初期表示順。被験者間で0～5を均等に割り当てると順序の偏りを減らせます。現在のアプリ内から変更する機能はありません。
- Hud Distance：グラス上の表示距離（初期値1.4m）。
- Quiet / Sound / Siren / Unavailable Color：状態の色。3条件で共通。

同じ場面の3条件を比べる際は、距離・色・音源方向などを変えないでください。

## ビルドとインストール

Unityの `AR Preference Study > 3. Build Beam Pro APK` を選びます。出力先は `Builds/ARPreferenceStudy.apk` です。初回Scene・フォント生成は `2. Prepare scene and Japanese font` で行えます。Sceneが存在する場合は作り直しません。

パッケージ名は `jp.research.ambulancear.preference`。既存の検知アプリと共存します。

```powershell
& $adb devices -l
& $adb -s "端末のシリアル番号" install -r "APKのフルパス\ARPreferenceStudy.apk"
```

インストール後はMy Glassesから `AR Preference Study` を起動します。表示比較にWi-FiやJetsonは不要です。

## 回答ファイル

端末内 `Application.persistentDataPath/Preferences/preference-日時-ランダムID.csv` に保存します。1場面につき1行です。

```powershell
& $adb -s "端末のシリアル番号" pull /sdcard/Android/data/jp.research.ambulancear.preference/files/Preferences ./preference-results
```

列：`session_id`, `utc_timestamp`, `state`, `preferred_condition`, `button_order`, `view_order`。

- state：Quiet / Sound / Siren / Unavailable
- preferred_condition：IconAndText / Icon / Text
- button_order：0=アイコン＋文字、1=アイコン、2=文字
- view_order：その場面で表示した条件の順序（初期表示を含む）

氏名は保存しません。必要なら実験担当者が匿名の被験者番号とファイルを別途対応付けてください。保存失敗時は次の場面に進まずエラーを表示します。途中終了した場合は回答済みの場面だけ残ります。新規インストールやアンインストール前にCSVを取り出してください。

## 構成

- `StudySession.cs`：比較順、閲覧済み条件、回答、CSV。
- `StudyApp.cs`：グラスの3条件表示、場面進行、重複タップ防止。
- `StateIcon.cs`：マイク・音・救急車・情報なしのUIメッシュ。
- `StudyPhonePanel.cs`：Prefab内ボタンのOnClickを受け、SceneのStudyAppを呼ぶ管理スクリプト。独自のタッチ座標ポーリングは使用しません。
- `PhoneInputRuntime.cs`：XREALの画面切替時に入力が無効化される問題への対策。
- `StudyProjectSetup.cs`：Android/XREAL設定、Scene・日本語フォント作成、APKビルド。

フォントはNoto Sans CJK JP Medium（SIL Open Font License）。`Assets/Study/Resources/NotoSansJP-OFL.txt` とNOTICEを同梱しています。

## 検証

2026-12-05確認：公式Prefab構成でAndroidビルド成功（エラー0、警告2）。出力APKは199,588,966 bytes、ARM64、Android最小API 29です。

APK SHA-256: `967E5855650997DA3DC08F228FF577FDB72654E4794D3ED6C020E7CF80FD4EF1`

自動テスト13件すべて成功。Prefab内OnClickの保存、Triggerより手前のボタン判定、フォーカス喪失中の模擬タッチによる切替、4場面の回答保存を確認しています。結果は `Artifacts/prefab-tests.xml`、ログは `Artifacts/prefab-verified.log`、ビルドログは `Artifacts/prefab-build.log`。実機の操作成功は未確認です。

自動テストは `Assets/Study/Tests` にあります。Unity Test RunnerのEditModeから実行できます。SceneをPlay状態にするテストも含みます。実行結果・ビルド結果は `Artifacts` に保存します。

実機では本体タップが届くこと、3条件の表示、回答の保存、APP/Homeの動作、日本語の大きさを確認してください。過去の検知アプリで本体入力に問題があったため、Editorで成功しても実機の操作成功とは扱いません。


## 2026-12-05：公式のUI Button構成への変更

XREAL公式のController / Add a New UI Buttonの構成に合わせました。
https://docs.xreal.com/Input%20and%20Interactions/Controller#customize-controller-ui

- `Assets/Study/Prefabs/StudyVirtualController.prefab` はSDK標準Prefabを元に作成した専用Prefabです。SDK本体は編集していません。
- `Buttons/Study pad` を最後の子に配置し、標準Triggerより手前に比較用UIを描画します。標準Trigger・APP・Homeは維持しています。
- 各ButtonのInspectorのOnClickに、同じPrefab内のStudyPhonePanelの公開メソッドを保存しています。実行時にボタンを生成しません。
- XREALSettingsのVirtual ControllerとSceneのStudyAppの参照を専用Prefabに変更しています。AndroidではSDKが読み込み、Editorでは同じPrefabを生成します。
- `StudyControllerSetup.cs` がPrefabの初回生成を行います。存在するPrefabではボタンを再生成せず、Inspectorで編集した内容を保持します。SDKのEditor専用レイアウトコンポーネントだけを無効にします（ScreenSpaceCameraで画面外へ配置されるのを避け、実機と同じ配置で確認するため）。

入力が反応しない場合、ADBで `adb logcat -s Unity` を実行してボタンを押してください。`[StudyInput] OnClick condition=` は表示切替、`[StudyInput] OnClick confirm; ready=True` は回答可能な状態で次へが押されたことを示します。これは公式構成への変更であり、実機不具合の解消を保証するものではありません。
