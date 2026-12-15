# 障害物1個・救急車60 km/h・歩行者1.4 m/sのナイフエッジ検証

2026-10-29の[実行結果とWAV](../data/output/knife_edge_pedestrian/KE_PED_20261029_205027_004/RESULTS_JA.md)。

## 実行

```matlab
cd('C:\Users\cpsla\AudioClassificationProject\Simulation');
addpath('tests');
report = run_knife_edge_pedestrian_validation();
report.outputDir
report.checks(report.checks.Status=="FAIL",:)
```

MATLAB R2025b、Signal Processing Toolboxを想定。
設定：`knife_edge_pedestrian_config.m`。
本体`+acoustics`を変更せず、そのまま呼び出します。入力音源・本体コードのSHA-256を実行前後で記録します。

## 条件

| 項目 | 設定 |
|---|---|
| Source | 初期位置(-5,-3.5,1.5) m、速度(0,60/3.6,0) m/s |
| Receiver | 初期位置(5,-2.5,1.5) m、速度(0,1.4,0) m/s |
| 加速度 | 両者0 |
| 障害物 | 1個、x=-0.5〜0.5、y=-2〜2、z=0〜3 m |
| 材質 | 圧力反射係数+1、固定直方体 |
| 反射 | 障害物面反射ON、地面反射OFF |
| 回折 | 既存の経路等価ナイフエッジ近似・分岐別レンダラー |
| Fresnel | 本体既定の候補選別ON |
| 実WAV | Simulation/data/input/ambulance.wav全長、ループなし |
| Fs | 内部48 kHz、出力16 kHz |
| 観測時間 | 入力長＋1.2秒＋0.05秒（既存音源では10.1446875秒） |
| 更新間隔 | 10 ms、5 ms、2.5 ms。3本とも全長を計算 |
| 保存 | 共通154 dB SPLフルスケール、ファイル別の最大値正規化なし |

BTMSの両者移動ケースの初期位置と＋y方向を維持し、Receiverを歩行速度へ変更。
両者は対向移動ではありません。初期位置を維持するため、影の通過は入力序盤になります。
136 dB SPL@1mの音源RMS校正は設定上の仮定で、録音の実測音圧ではありません。
WOLAは既存の512サンプル窓・384重複・512 FFTを3本で共通に使います。

## BTMSと同じ検査基準

- 全長合成音：10/5 msと5/2.5 msの相対L2差をそれぞれ1%基準で判定。
- 局所合成音：影境界イベントの中心±50 ms、合計100 msを同じ1%基準で比較。
- 10 msの遮蔽状態が変わる直前のフレーム時刻を窓中心に使用。BTMSテストと同じ規約。
  これは幾何学的な境界の厳密な通過時刻ではありません。
- 2つの更新間隔比較で同じ窓を使用。位相合わせ・遅延合わせ・利得フィットはしません。
- 直接・反射・回折の成分別全長差も1%基準で評価し、合成音を分母とした差を併記。
- 参照成分がゼロなら相対差を定義できないためNOT_EVALUATED。PASSに数えません。
- 400 Hzの自由音場対照：放射時刻2e-10 s、周波数0.2 Hz、波形差4%。
  4%はBTMSと同じ単音対照基準であり、更新収束の1%基準とは別です。
- 遅延方程式残差、時間の単調性、境界2回、末尾、実際の速度、障害物数を確認。
- 既存の`measure_signal_and_path_quality`で切替・分岐時間伸縮などを診断。
- WAVの圧力再読込、Fs、長さ、クリッピングを確認。CSV・MAT・PNGも再読込。
- 既存`run_validation_tests`を変更せず再実行。

NRMSE = norm(y_coarse-y_fine)/norm(y_fine)。CSVでは比率で保存し、%表示は100倍。
細かい側も真値ではなく、実測に対する誤差ではありません。FAIL/WARNはそのまま保存します。

## 出力

`Simulation/data/output/knife_edge_pedestrian/KE_PED_日時/` に新規保存。

- `checks.csv`：主検査（数値FAIL・未評価を含む）。
- `convergence.csv`：2組の全長比較。
- `boundaryEvents.csv`：共通100 ms窓の境界比較。
- `componentConvergence.csv`：成分別の相対差・RMS [Pa]。
- `boundaryComponents.csv`：影境界の100 ms窓を成分別に分解し、窓内の反射切替回数も記録。
- `reflectionBoundaryChecks.csv`、`reflectionBoundaryConvergence.csv`：側面反射の切替時刻を中心とする100 ms窓の追加検査。影境界と重なる場合もあり、反射だけの誤差ではありません。
- `path_diagnostics.csv`：既存診断のPASS/WARN/FAIL/NOT_EVALUATED。
- `wavChecks.csv`、`wavManifest.csv`：保存検査・音声パスと固定スケール。
- `conditions.csv`、`settings.mat`：条件。
- `legacy_unit.csv`：既存単体回帰テスト。
- `code_inventory_before.csv`、`code_inventory_after.csv`：入力・本体コードのハッシュ。
- 各更新間隔のフォルダ：直接・反射・回折・合成の4 WAV、物理量MAT、可視性・回折経路・切替CSV。
- `geometry_waveforms.png`、`spectrograms.png`、`boundary_convergence.png`。
- `RUN_REPORT.md`、`report.mat`：結果概要と比較表。

3間隔×4成分＝12 WAV。最も細かい2.5 msの合成音も保存しますが、収束不十分なら合格音声とは扱いません。

## 同じ検査でも、同じ物理モデルではない

BTMSは厚みゼロ・下辺も自由な単一スクリーン。本実験は厚み1 mのAABBで、底面を回る経路は本体の仕様上含めません。
地面反射をOFFにしても、この経路選択の規約は変わりません。
回折は4辺の符号付きBTMS応答の和ではなく、支配的経路の余剰長から求める周波数依存の損失です。
したがって、今回は同じ収束診断を適用した試験で、同一障害物によるBTMS/ナイフエッジの精度優劣比較ではありません。
BTMSの辺別成分や補間重みの検査は、この別モデルにそのまま適用していません。
独立な波動解・実測比較、主観的音質判定は未評価です。
