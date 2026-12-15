# 60 km/hの実WAV検証

## 実行方法

```matlab
cd('C:\Users\cpsla\AudioClassificationProject\Simulation\btms_validation');
result = main_moving_wall_60kmh_validation();
result.outputDir
result.checks(result.checks.Status=="FAIL",:)
focusedChecks = main_moving_60kmh_refinement(result.outputDir);
```

MATLAB R2025bとSignal Processing Toolboxを使用。設定は `moving_wall_60kmh_config.m`。
前回の低速設定・出力は上書きせず、本番のdataset_generatorも変更していません。

## 条件

前回提示した3つのWAVと同じ初期位置、単一剛薄壁（幅4 m・高さ3 m）、高さ1.5 m、＋y方向を維持。

| ケース | Source | Receiver |
|---|---|---|
| SOURCE_SHADOW_V060 | 60 km/h | 静止 |
| RECEIVER_SHADOW_V060 | 静止 | 60 km/h |
| BOTH_SHADOW_V060 | 60 km/h | 60 km/h |

60 km/h = 16.6666667 m/s。すべて等速、加速度0。両者移動は同じ＋y方向であり、対向移動ではありません。
同速度の両者移動では直接経路のDoppler倍率は1になりますが、静止壁を経由する回折経路は時間変化します。
初期位置を変えていないため、影境界の通過は約0.07〜0.63秒付近に集中します。
フル音源の中央に通過時刻を移すような別の条件変更はしていません。

入力 `data/input/ambulance.wav` は約8.8946875秒を全長使用し、ループしません。
内部48 kHz、出力16 kHz。音源RMS校正136 dB SPL@1 mは測定ではなく仮定です。
全出力共通の154 dB SPLフルスケール。個別最大値正規化はせず、クリッピング時は停止します。

60 km/hでは約148 m移動するため、伝搬時間の予算を80 msから1.2秒に延長し、さらに50 msの末尾余白を設けました。
出力長は約10.1446875秒。IRの物理的な最終到達時刻が1.2秒を超えたら、既存の検査で停止します。
maxMach=0.05の制限は変更せず、今回の速度はMach約0.04859です。上限内であることは精度保証ではありません。

## 検査

- 実際の60 km/hを用いた400 Hzの自由音場対照：Source接近、Receiver接近、両者同速度、Source遠ざかり。
  放射時刻を閉形式解と比較（2e-10秒）、周波数を理論値と比較（0.2 Hz）、波形誤差4%。
  許容値は低速試験と同じであり、4%は従来の遅延ビン・補間を含む単音数値検査幅です。
- 実WAVを10 msと5 msの更新間隔でそれぞれ計算。全波形と境界前後100 msのNRMSEを1%基準で判定。
  全長の平均だけで短い境界異常を見落とさないよう、局所窓を別判定します。
- 速度、放射時刻の単調性、遅延方程式残差、成分合成、末尾、有限値、境界通過数を検査。
- 既存の静止BTMS159項目も再実行。
- WAVの圧力・サンプル数・Fs・クリッピング、CSV/PNG/MAT再読込を検査。

FAILがあっても検査表に残し、PASSにするための閾値緩和は行いません。
10 ms対5 msの一致は数値的な更新収束の指標で、独立な物理モデルの正しさを保証しません。

## 出力

`btms_validation/output/BTMS_V060_日時/` に保存。

- `checks.csv`：主検査（`checks_progress.csv`は途中保存）。
- `convergence.csv`：全波形誤差、更新間隔、最大Mach数、凍結中のSource移動量の指標。
- `boundaryEvents.csv`：境界付近の時刻と局所誤差。
- `conditions.csv`：速度・初期位置・遅延窓。
- `wavChecks.csv`、`wavManifest.csv`：WAV読込検査と全パス・共通スケール。
- `regressionChecks.csv`、`export_checks.csv`：従来静止回帰と保存検査。
- `cases/ケース名/audio/`：直接・反射・回折・合成・4辺・GAのみの9 WAVと、比較用`final_5ms.wav`。
  既定の`final.wav`は10 ms更新、`final_5ms.wav`は5 ms更新です。
- 各ケースの`frames.csv`、`kinematics.csv`、物理量MAT、5 ms出力の`refinement.mat`。
- `figures/`：配置・波形・スペクトログラム・Doppler等のPNG。

追加の `main_moving_60kmh_refinement` は、境界付近の5 ms対2.5 ms比較を
`focusedRefinementChecks.csv`、`focusedRefinement.csv`、`focusedRefinement.mat` に保存します。
同じ校正済み実WAVの先頭1秒と200 msのIR窓を使い、比較対象は0〜0.8秒に限定します。
まず5 ms計算が保存済みのフル音源5 ms計算と一致することを1e-10基準で検査するため、
音源短縮・窓変更による誤差隠しとは区別できます。不一致なら停止します。
主実験のフルWAVや10 ms対5 msのFAILは書き換えません。
この追加実験は境界付近だけの検査で、全長の2.5 ms WAVを生成したものではありません。
同時に、保存済み全長信号の直接音・回折音・4辺それぞれについて10 ms対5 msの相対誤差を1%基準で検査し、
`componentConvergence.csv` に記録します。存在しない反射音は相対誤差が定義できないためINFOとします。
成分自身を基準とした誤差と、合成音を基準とした誤差を併記し、微小成分の誤差と最終音への寄与を区別します。

## 実装変更

- 新規 `moving_wall_60kmh_config.m`：元の3ケースを60 km/hへ変更した専用設定。
- 新規 `main_moving_wall_60kmh_validation.m`：実験・回帰・保存・再読込の入口。
- 新規 `tests/run_moving_60kmh_tests.m`：高速条件専用の期待値と検査。
- 新規 `main_moving_60kmh_refinement.m`：同じ境界窓をさらに細かい時間更新で比較。
- 既存 `renderMovingAudio.m` に任意の `trimConvolutionZeros` を追加。
  各成分の厳密にゼロの前後タップだけを削り、読出し時刻で添字ずれを補償する計算量削減です。
  微小値の切捨て・フェード・物理係数の追加ではありません。未指定の従来動作を保持し、6成分の一致を1e-10基準で検査します。

## 未解決の物理的限界

モデルは引き続き、共通の基準放射時刻でSource位置を凍結する準静的な4辺BTMSです。
各端部・反射経路ごとの異なる放射時刻を厳密に解いていません。
速度上昇や長い回折経路では、この近似誤差が増える可能性があります。
`MaxFrozenSourceDisplacementM`は速度×余剰遅延であり、音響誤差そのものでも精度保証でもありません。
両者同速度の場合も、直接経路が一定でも壁を回る経路は長くなるため注意が必要です。
独立した移動波動場・実測との比較、主観試聴、厚い障害物・複数障害物は未評価です。
元モデルの数式と出典は [MOVING_WALL_AUDIO_README.md](MOVING_WALL_AUDIO_README.md) を参照してください。

## 2026-10-29 実行結果

保存先: `output/BTMS_V060_20261029_033252_351`
主実験・追加実験ともMATLABは正常終了。31 WAV（入力1＋3条件×10）、3 PNGを保存しました。
受音WAVは162315サンプル、16 kHz、10.1446875秒です。

**判定：60 km/hでは境界付近の数値収束が不十分で、現状のまま全面合格とはできません。**

| 条件 | 全波形10/5 ms差 [%] | 境界10/5 ms最大差 [%] | 境界5/2.5 ms最大差 [%] |
|---|---:|---:|---:|
| Sourceのみ60 km/h | 0.4492 | 1.4052（FAIL） | 0.8245（PASS） |
| Receiverのみ60 km/h | 0.3951 | 1.2789（FAIL） | 0.7370（PASS） |
| 両者60 km/h | 0.7460 | 6.1425（FAIL） | 2.3324（FAIL） |

主検査 `checks.csv`: 49 PASS、5 FAIL、2 NOT_EVALUATED。
5 FAILは境界窓の比較（Source 0.15/0.63秒、Receiver 0.11秒、両者0.07/0.31秒）。
WAV再読込120 PASS、既存静止回帰159 PASS、主実験の保存検査11 PASS、いずれもFAILなし。
既存回帰の8未評価・2 INFOは従来のまま残しています。

追加 `focusedRefinementChecks.csv`: 15 PASS、15 FAIL、3 INFO。
FAILの内訳は、今回追加した成分別10/5 ms比較13項目と、両者移動の境界5/2.5 ms比較2項目です。
3 INFOは反射音が存在しないため相対誤差を定義できない項目です。
先頭区間の短縮計算と全長計算の一致は約1e-15〜3.4e-14で確認しました。

回折音自身を基準にした全長10/5 ms差は、Sourceのみ10.157%、Receiverのみ10.080%、両者44.665%。
これは実測に対する誤差ではなく、更新間隔の異なる2計算の差です。
特に両者の回折音はRMS約0.202 Paで、回折音の差を合成音基準で測ると約0.770%です。
直接音と回折音の差は合成時に相殺される場合もあり、成分別FAILをそのまま「音割れが発生した」と解釈してはいけません。
一方、合成音全長だけのPASSでは局所的な精度や成分精度を保証できないことが分かりました。

音源凍結中の移動量指標の最大値はSourceのみ約0.357 m、Receiverのみ0 m、両者約15.827 mでした。
これは観測区間全体の最大指標（末尾も含む）であり、音響誤差の測定値ではありません。
特に両者移動で長くなる回折経路について、共通放射時刻でSourceを凍結する近似の物理的検証が別途必要です。

単音対照の周波数はSource接近420.429 Hz、Receiver接近419.436 Hz、同速度の両者400 Hz、Source遠ざかり381.464 Hzで理論値と一致。
この成功は自由音場の対照であり、移動BTMSの散乱成分全体の保証ではありません。

今回、FAILをなくすための物理モデル修正・基準緩和は行っていません。
次段階では境界/経路の時間更新と経路別遅延の扱いを検討し、より細かな更新間隔で収束を調べるとともに、
経路別の放射時刻や独立な波動場参照で準静的近似そのものを検証する必要があります。
