# 移動Source / Receiverと実WAVによる単一有限壁BTMS検証

## 位置づけ

この実装は**低Mach数・固定された単一薄壁に対する、遅延整列型の準静的BTMS近似**です。
静止版の4辺BTMS積分を再利用し、Source移動・Receiver移動・両者移動・加速を扱います。
移動波動方程式の厳密解ではなく、研究用データ生成に無条件で採用できる完成版でもありません。
`+acoustics`、`dataset_generator.m`、従来テストは変更していません。
既存BTMSカーネルには任意の遅延ビン原点を指定する小さな拡張を加えました。
未指定時の原点は従来どおり0で、従来の静止計算式・積分係数は保持しています。
前に検出したリサンプリング・補間誤差も、この作業で解消したとは扱いません。

## 実行

MATLAB R2025b、Signal Processing Toolbox（resample / hilbert / spectrogram）で実行します。

```matlab
cd('C:\Users\cpsla\AudioClassificationProject\Simulation\btms_validation');
result = main_moving_wall_audio_validation();
result.outputDir
result.checks(result.checks.Status=="FAIL",:)
```

条件変更は `moving_wall_audio_config.m` または返されたcfg構造体で行います。

```matlab
cfg = moving_wall_audio_config();
cfg.updateSec = 0.005; % s; 比較計算はさらに半分の間隔
result = main_moving_wall_audio_validation(cfg);
```

既定の実音源は `Simulation\data\input\ambulance.wav`（約8.8946875秒）全体です。
ループ・短縮なし。内部48 kHz、出力16 kHz、最大IR長80 msと末尾50 msを付加します。
速度[m/s]、加速度[m/s^2]、位置[m]は各 `cfg.cases` のsource/receiverで指定します。
既定値で6条件とそれぞれの更新間隔比較を実行するため、計算には時間がかかります。
ケース名は重複しないファイル名に使用可能な文字列にしてください。
境界通過数などの期待値はこの6つの既定ベンチマークに対する値です。
軌跡を変更する場合は、期待する境界通過回数などのテスト条件も合わせて確認してください。

## 出力ケース

全例で高さは1.5 m、壁はx=0、y=-2〜2 m、z=0〜3 mの地面から独立した剛な薄壁です。
底辺も自由端であり、地面接触モデルではありません。

| ケース | Source初期位置・速度 | Receiver初期位置・速度 | 目的 |
|---|---|---|---|
| SOURCE_APPROACH | (-8,6,1.5), (0.5,0,0) | (5,6,1.5), 静止 | 境界を跨がない接近 |
| SOURCE_SHADOW | (-5,-6,1.5), (0,1.4,0) | (5,0,1.5), 静止 | Source移動で影に入り、出る |
| RECEIVER_SHADOW | (-5,0,1.5), 静止 | (5,-6,1.5), (0,1.4,0) | Receiver移動で影に入り、出る |
| BOTH_SHADOW | (-5,-3.5,1.5), (0,0.9,0) | (5,-2.5,1.5), (0,0.5,0) | 両者移動、影境界2回 |
| RECEIVER_REFLECTION | (-5,0,1.5), 静止 | (-3,-5,1.5), (0,1.1,0) | 有限壁の鏡面反射領域に入り、出る |
| BOTH_ACCELERATING | (-5,-3.5,1.5), (0,0.5,0), 加速度(0,0.06,0) | (5,-2.5,1.5), (0,0.5,0) | 加速Sourceと移動Receiver |

最大Mach数0.05を超える条件は停止します。この上限は適用範囲の保護であり、誤差保証ではありません。
初期の検証を低速に限定しており、60 km/hでの妥当性は未検証です。

## 実装とモデル

1. 既存 `acoustics.computeTrajectory` で定加速度軌跡を生成。
2. 既存 `acoustics.solveDirectPath` により各受音時刻tについて
   `t = tau(t) + |R(t)-S(tau(t))|/c` を解く。
3. 更新時刻t_jの `S(tau_j), R(t_j)` で既存 `btms.screenResponse` を呼ぶ。
   直接音1本、鏡像法の有限面反射1本、4つの有限端部の符号付きBTMS応答を得る。
4. 原点 `o_j=d_j-d_0` を用い、物理遅延 `o_j+k/fs` のビンに**積分する前に**時間軸を整列する。
   量子化済みIRを後から移動する方式ではありません。次式を評価します。

```text
y_c(t) = r_ref * sum_j w_j(t) * sum_k h_j,c[k] * s(tau(t) + d_j - o_j - k/fs)
       = r_ref * sum_j w_j(t) * sum_k h_j,c[k] * s(tau(t) + d_0 - k/fs)
```

cは直接音、反射音、4辺のいずれか。w_jは隣接する時刻節点間の線形補間基底で、合計1。
直接経路のIRインデックスは一定になるため、距離変化だけで最近傍ビンを行き来する誤差を避けます。
静止条件ではo_j=0で従来静止IRに戻り、初期遅延のサンプル量子化誤差は残ります。
変化するtau(t)と残りの応答の時間変化から周波数変化が生じます。
完成した静止WAVを単純に連結する実装ではありません。局所FFT畳み込みと可変読出し時刻を使用します。
ただし**有限更新間隔での補間は近似であり、成分の立ち上がりも補間されます**。
連続に聞こえるだけで正しいと判断せず、更新間隔比較と静止極限を別に検査します。

4辺とGAの相殺を壊さないよう、全成分で同じ時間補間基底と読出し時刻を使用します。
追加の経験的フェード、独立したpitch shift、余分な1/r・遅延は適用しません。
距離減衰と伝搬時間は既存IRに含まれています。IRは積分面積の離散値[1/m]なので `/fs` は不要です。
圧力入力の基準距離r_ref[m]を1回だけ乗じます。

### 動的近似の限界（重要）

- 直接経路の放射時刻は解いていますが、**各回折積分点・反射経路ごとの異なる放射時刻を厳密には解いていません**。
  Sourceを基準放射時刻で凍結してIRを作るため、余剰遅延中のSource移動を近似します。
- `frames.csv`の`ExcessDelaySec`と`FrozenSourceDisplacementM`で凍結中の変化の規模を記録します。
  後者は節点速度×余剰遅延の一次指標で、加速時の厳密な上界や音響誤差ではありません。
- 移動体の体積速度から導かれる振幅Jacobian、指向性、流れ、相対論的効果はモデル化していません。
  入力は従来と同じ「基準距離での圧力波形」という音源規約です。
- 4辺の一次散乱近似であり、角点散乱・辺間の高次回折・厚み・透過・吸音・地面・複数壁は未実装。
- 静止IRの最近傍GA遅延ビン、読み出しの線形補間、resampleの帯域誤差は残っています。
- 壁面上、辺上、角点境界に正確に乗る未対応幾何は既存エラーで停止します。
- 今回のPASSはFDTD/BEM/実測による独立な物理検証や、主観的な音質合格を意味しません。

## 検査とファイル

新規出力先: `btms_validation\output\BTMS_MOVING_日時\`

| ファイル | 内容 |
|---|---|
| checks.csv | 静止極限、閉形式の放射時刻、400 Hz波形・周波数、DC境界、実WAV検査 |
| supplementChecks.csv | 遠ざかる場合、最近接点、低速極限、DC反射境界の追加検査 |
| convergence.csv | 各実WAVの10 ms対5 ms比較、凍結移動量、余剰遅延、Mach数 |
| boundaryEvents.csv | 境界通過時刻、前後100 msでの比較誤差、隣接サンプル差 |
| wavChecks.csv | 各WAVの再読込・圧力・長さ・Fs・クリッピング検査 |
| wavManifest.csv | 条件・成分・絶対パス・音圧スケール・サンプル数 |
| regressionChecks.csv | 変更していない有限壁・単一辺の静止回帰テスト |
| export_checks.csv | CSV・PNG・MATの再読込検査 |
| results.mat | 設定、検査テーブル、音源情報、環境 |
| input_calibrated.wav | 比較試聴用入力（共通スケール） |
| figures/*.png | 各ケースの軌跡、波形、スペクトログラム、基準Doppler倍率等 |

各 `cases\ケース名\audio\` に `direct / reflected / diffracted / final / edge_bottom / edge_right / edge_top / edge_left / ga_only` の9 WAV。
ケースフォルダには `frames.csv`、`kinematics.csv`、物理量MAT、5 ms再計算の`refinement.mat`も保存します。
基準Doppler倍率は直接経路の値であり、4辺全体を1つの倍率で厳密に表すものではありません。
符号付きの干渉があるため、成分を単独に聞いた印象と合成音の印象は異なる場合があります。

### 判定基準

- 速度ゼロ: 既存静止畳み込みとの相対誤差1e-10以内。
- 等速/加速の共線軌跡: 独立な閉形式放射時刻との差2e-10秒以内。
- 400 Hz: 理想波形との差4%以内、内部区間の位相傾き周波数差0.2 Hz以内。
  4%は既存の離散遅延ビン・線形補間を含む限定的な数値検査幅で、1%要求の置換ではありません。
- 更新間隔比較: 全波形と境界窓のNRMSE 1%以内。FAILはそのまま残します。
- DC入力の境界: 前後0.2秒内のサンプル差1e-3 Pa以内（入力1 Pa）。
- WAV圧力再読込: 相対誤差2e-7以内、サンプル数とFs一致、固定フルスケール0.99未満。
- 合成音の隣接サンプル差は診断値であり、実サイレン自体の変動も含むため単独の音割れ判定には使いません。

すべて同じ`PaPerFullScale=20e-6*10^(154/20)`で保存します。
136 dB SPL@1 mのRMS校正は測定値ではなく設定上の仮定です。ファイルごとの最大値正規化はありません。
音が小さくても比較時は同じ再生ゲインを使ってください。増幅時の耳・機器の保護にも注意してください。

## ファイルの役割・変更理由

- `moving_wall_audio_config.m`: 低速の6ケースと数値条件を一元化。
- `+btms/renderMovingAudio.m`: 既存遅延ソルバ・4辺IRを使う動的近似。二重遅延を避ける。
- `+btms/saveMovingAudioCase.m`: 本体WAV保存を再利用し、辺別出力・動的メタデータを追加。
- `+btms/saveMovingAudioFigures.m`: 軌跡・音・近似の規模を可視化。
- `tests/run_moving_wall_tests.m`: 理論値との比較と数値収束を分離した検査。
- `tests/run_moving_supplement_tests.m`: 遠ざかる時・最近接点と追加の極限・境界検査。
- `main_moving_wall_audio_validation.m`: 全実験、回帰、保存・再読込を実行。
- 既存 `edgeResponse.m` / `screenGeometricalResponse.m`: `irTimeOriginSec`（既定0）を追加。
  BTMS係数・理論は変更せず、積分する遅延区間を移動レンダラーから指定できるようにした。
- 既存 `renderStaticAudio.m`: 非ゼロ原点IRを誤って通常畳み込みに使うことを防ぐ検査を追加。

### 開発時の失敗を保存

初回の固定ビン積分後に整列する実装では、SOURCE_APPROACHの10 ms対5 ms誤差が2.8214%でFAILになりました。
`output\BTMS_MOVING_20261028_162250_980` はこの途中結果です。削除せず残しています。
この失敗を受けて、上記の積分前のビン原点整列へ修正し、別の日時フォルダに全体を再実行しました。
合格条件1%は変更していません。古い途中結果を最終成果物と混同しないでください。

## 2026-10-28 実行結果

最終確認済みフォルダ: `output\BTMS_MOVING_20261028_163131_439`
MATLAB実行は正常終了。入力1本＋6ケース×9成分の**55 WAV**、6 PNGを保存しました。
入力8.8946875秒、出力各9.0246875秒（144395サンプル、16 kHz）。

| 検査ファイル | PASS | FAIL | 未評価等 |
|---|---:|---:|---|
| checks.csv | 85 | 0 | 3未評価：独立波動場参照、高速・複数障害物、主観試聴 |
| supplementChecks.csv | 10 | 0 | なし |
| wavChecks.csv | 216 | 0 | 6×9 WAVそれぞれ4検査。入力WAVはchecks.csvで検査 |
| regressionChecks.csv | 159 | 0 | 従来スイート由来の8未評価・2 INFOをそのまま保持 |
| export_checks.csv | 14 | 0 | CSV・PNG・MATの再読込 |

「新規95項目」はchecks.csvの85 PASSとsupplementChecks.csvの10 PASSです。
既存回帰159項目やWAV再読込216項目と混同しないでください。

| 条件 | 10 ms対5 msの全波形NRMSE [%] |
|---|---:|
| SOURCE_APPROACH | 0.00436 |
| SOURCE_SHADOW | 0.08468 |
| RECEIVER_SHADOW | 0.08042 |
| BOTH_SHADOW | 0.07603 |
| RECEIVER_REFLECTION | 0.66020 |
| BOTH_ACCELERATING | 0.07837 |

すべて1%基準以内です。ただし反射境界7.45秒付近の局所誤差は**0.97836%**で基準に近く、
他の速度・条件への保証にはなりません。更新間隔のさらなる収束確認と、既知の補間・離散化誤差の検討が必要です。
静止極限は相対誤差約3.8e-14、125〜7800 Hzのビン原点変更による連続周波数応答差は約2.2e-14以下でした。
これらは実装整合性の確認であり、移動体の厳密な物理モデルを証明するものではありません。

## 出典と次の段階

- Svensson, Fred & Vanderkooy (1999), JASA 106, 2331–2344, DOI: 10.1121/1.428071.
- [Calamia, Svensson & Funkhouser (2005), GAと回折の統合・境界](https://dael.euracoustics.org/confs/acoustics2008/data/fa2005-budapest/paper/468-0.pdf)
- [Calamia & Svensson (2007), 時間領域の辺回折計算](https://asp-eurasipjournals.springeropen.com/counter/pdf/10.1155/2007/63560.pdf)

これらは静止端部・境界処理の根拠です。本実装の遅延整列・共通放射時刻近似が厳密であるという出典ではありません。
次段階は、FAILがあればその数値要因の切り分け、更新・内部Fs収束、経路別の放射時刻との比較、
独立な移動波動場参照、速度を上げた適用限界の検証です。その後に本体統合・複数障害物を検討します。
