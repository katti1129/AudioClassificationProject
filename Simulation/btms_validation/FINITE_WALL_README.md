# 単一有限壁：4辺の一次BTMS回折を合成する検証

## この段階で実装したもの

幅・高さが有限の、厚さゼロの剛な長方形スクリーンを自由空間に置きます。上下左右の4辺を、それぞれ有限長の半平面端部（外部開口角 2π）として扱い、既存 `btms.edgeResponse` で一次回折応答を計算します。

直接音と鏡面反射音は、**端部ごとではなく、壁全体について一度だけ**計算します。その後、4辺の符号付き応答を加算します。

```
total = direct + reflected + bottom + right + top + left
```

これは「幾何音響＋4辺の一次BTMS寄与」による近似です。有限壁の厳密解、高次回折、端部同士の相互作用、独立した角の散乱解を実装したものではありません。テストPASSは対応範囲内の内部整合性・数値精度の確認であり、実測／FEM／BEMとの一致を意味しません。

## 実行

```matlab
cd('C:\Users\cpsla\AudioClassificationProject\Simulation\btms_validation')
result = main_finite_wall_validation();
```

MATLAB R2025b、追加Toolboxなしで動作確認しました。既存の単一端部テスト `run_btms_tests` も同時に実行します。

既存入口 `main_btms_validation` は変更していません。既存の `+acoustics`、`dataset_generator.m`、データセットも変更しません。

設定変更は `finite_wall_config.m` または次のように行います。

```matlab
cfg = finite_wall_config();
cfg.screen.widthM = 6;
cfg.screen.heightM = 4;
cfg.quadratureOrder = 128;
result = main_finite_wall_validation(cfg);
```

ただしテスト群は標準の有限壁検証用です。極端な寸法・短い時間窓・異常な座標などで既定の検査前提が成立しなくなる場合があります。設定変更後もPASSを確認し、未評価範囲を別途検討してください。

## 既定条件と物理的な意味

| 項目 | 設定 |
| --- | --- |
| 壁の中心 | `[0, 0, 1.5]` m |
| 幅方向・高さ方向 | 世界座標の y 軸・z 軸 |
| 寸法 | 幅4 m、高さ3 m |
| 厚さ・境界条件 | 厚さゼロ、両側とも剛、透過なし |
| 地面・他障害物 | なし |
| 基本例のSource | `[-5, 0, 1.5]` m、静止点音源 |
| 基本例のReceiver | `[5, 0.8, 1.8]` m、静止受音点 |
| 音速・IR時間窓 | 343 m/s、0.08 s |
| 内部サンプリング | 48 kHz（WAV出力周波数ではない） |
| 検査周波数 | 125, 500, 1000, 2000, 4000 Hz |
| 既定積分次数 | 既存設定と同じ64点 |

壁の下端が z=0 にあるのは座標の選択だけです。z=0 に地面は存在しないので、下端も自由な回折端部です。地面に立つ建物モデルにそのまま適用してはいけません。

壁の向きは互いに直交する単位ベクトル `axisU` と `axisV` で指定できます。法線は `cross(axisU,axisV)` です。Source/Receiverは壁面上にない点に限定します。

## 既存計算の再利用と新規ファイル

| ファイル | 内容 |
| --- | --- |
| `finite_wall_config.m` | 既存 `btms_config` を利用した有限壁設定 |
| `main_finite_wall_validation.m` | 新規検証、既存回帰検証、保存・再読込 |
| `+btms/rectangleScreen.m` | 四頂点と四つの有向端部を生成 |
| `+btms/screenEdgeGeometry.m` | 世界座標から既存BTMS関数用の円筒座標へ変換 |
| `+btms/screenGeometricalResponse.m` | 有限長方形を用いたLOSと鏡面反射判定 |
| `+btms/screenResponse.m` | 4辺の既存BTMS応答と壁全体のGAを合成 |
| `+btms/referenceFiniteEdgeTransfer.m` | 端部位置zを直接積分する別形式の数値参照 |
| `+btms/saveFiniteWallFigures.m` | 科学的確認用のPNG4種類 |
| `tests/run_finite_wall_tests.m` | 定量検査・境界走査・角付近の診断 |

`edgeResponse`、`gaussRule`、`validate`、既存の `researchtest.check/row` を再利用しています。無限ウェッジ専用の `geometricalResponse` / `totalResponse` を有限壁のGAとして誤用せず、有限長方形の判定を別関数に実装しました。

## 幾何と音場の合成

四辺は `bottom -> right -> top -> left` の向きで保持します。端部の局所基底は `(壁の内向き, 壁の法線, 端部の接線)` の右手系です。辺の向き・局所角度を統一し、回折応答の符号を保持します。

直接経路では、SourceとReceiverが壁の反対側にある場合に線分と壁面の交点を求め、交点が長方形内部にある場合だけ遮蔽します。無限平面と交差したという理由だけで遮蔽しません。

鏡面反射では、同じ側にあるSource/Receiverについて鏡像音源を用い、反射点が長方形内にある場合だけ剛境界の反射を加算します。反対側へ透過する鏡面反射は作りません。

辺の中央付近の境界上ではGAを1/2重みとし、既存BTMSの対称極限と組み合わせます。人工的なフェード幅はありません。座標の分類に使う許容差は機械丸め誤差程度です。

**四隅ちょうどの交点には、未検証の一律1/4重みを与えません。** 専用の角の極限処理が必要なので `btms:screenCorner` エラーとします。角に近づく計算は診断CSVへ保存しますが、その物理精度をPASSと認定しません。

IRの値は時間ビン内で積分した `1/m`、複素応答Hも `1/m` です。波形の最大値正規化は行いません。既存と同様に、Hは各積分点の実際の遅延を含む積分であり、面積サンプリングしたIRのFFTと厳密には同じではありません。

## テストと判定基準

- 四辺の座標系：直交・右手系、内部の架空の対角線なし。
- 各辺の複素応答：変数変換した既存積分と、端部zを直接積分した参照の比較。`1/R`で規格化した誤差 ≤ 1e-8。
- 到達前と有限端部の最終到達後の応答がゼロ、時間窓に全応答が収まること。
- 直接音／反射音の可視性、剛壁係数+1と自由音場1/Rの振幅、成分の一度だけの加算。
- 左右・上下・表裏の対称性、音源と受音者の交換に対する相反性、世界座標の回転・平行移動への不変性。
- 全4辺で、影境界と反射境界の二側極限を検査。壁面交点を辺から ±1e-2～±1e-6 mずらし、実際の受音位置は交点条件から計算する。
- 境界の最終複素差・IR差 ≤ 1e-3（境界経路の1/L基準）、境界上と二側平均の差 ≤ 1e-4。GA単独を負の対照として、不連続が検出されることも確認する。
- 64点対128点の複素差 ≤ 1e-5（1/R基準）。基準を結果に合わせて緩めない。
- 一つの辺だけを近くに残して他辺を遠ざけたとき、保持時間窓内で既存の無限半平面応答へ一致すること。これは**有限時間内の因果的な極限**であり、無限時間の周波数応答の一致を意味しない。
- 既存の単一端部回帰テストを変更せず再実行する。

一連の位置走査は静止配置の集合であり、移動時のDopplerや時間変動畳み込みを検証するものではありません。

## 出力

毎回 `output/FINITE_WALL_日時/` を新規作成し、上書きしません。日時はAsia/Tokyoです。

| 出力 | 内容 |
| --- | --- |
| `checks.csv` | 有限壁の測定値、期待値、許容差、判定と未評価範囲 |
| `boundary_scan.csv` | 境界両側・境界上の複素成分、受音位置、直接／反射重み |
| `boundary_metrics.csv` | 全4辺×2種類の境界での二側差とGA単独との差 |
| `edge_responses.csv` | 4辺別の到達区間、周波数別の実部・虚部・振幅・位相 |
| `corner_diagnostics.csv` | 角への接近サンプル。正しさの認定ではない |
| `regression_checks.csv` | 既存単一端部検証の結果 |
| `export_checks.csv` | 生成CSV・MAT・PNGの再読込検査 |
| `results.mat` | 全IR、複素応答、幾何、設定、実行環境、結果 |
| `geometry.png` | 有限壁と4辺。点線は各辺の最初の到達経路で、積分を一点に限定する意味ではない |
| `boundary_continuity.png` | 全4辺の影・反射境界の収束 |
| `edge_responses.png` | 四辺それぞれの符号付き複素応答と合計 |
| `impulse_components.png` | 四辺別IR、直接・反射・回折・合計の比較 |

## 実行結果（2026-10-26）

結果フォルダ：`output/FINITE_WALL_20261026_211137_263/`

| 区分 | PASS | FAIL | その他 |
| --- | ---: | ---: | --- |
| 新規有限壁検査 | 99 | 0 | INFO 1、NOT_EVALUATED 4 |
| 既存単一端部回帰検査 | 60 | 0 | INFO 1、NOT_EVALUATED 4 |
| 保存・再読込 | 11 | 0 | CSV6件、PNG4件、MAT1件 |

- MATLAB Code Analyzer：フォルダ内のMATLABファイル19本、指摘0件。
- 別の端部z直接積分との最大規格化差：`3.90208e-14`（許容値1e-8）。
- 最終位置差 ±1e-6 mでの影境界の最大複素差：`5.48267e-5`（境界経路1/L基準）。
- 同じ条件での反射境界の最大複素差：`5.09443e-4`（許容値1e-3）。
- 積分次数64対128の最大検出差：`1.80118e-6`（1/R基準、許容値1e-5）。
- 四隅ちょうどの呼出しは明示的に拒否。角付近は診断値だけを保存し、物理精度の合格判定に含めていない。
- PNG4件は保存後の再読込に加えて表示内容も確認した。
- 実行ログ：`finite_wall_validation_20261026.log`。

変更は新規MATLABファイル9本と、この説明書および既存READMEへの案内追記です。既存のBTMS計算・回帰テスト、`+acoustics`、データセット生成器は変更していません。新しい物理モデルの精度を測る目的で追加したテストであり、従来の判定基準は変更していません。

## 次の段階と制限

有限壁の独立したBEM/FEM/実測参照との比較、低周波や角付近での一次近似の限界、高次回折は未評価です。地面・厚み・吸音・複数障害物・実サイレンWAV・移動音源はこの実装の範囲に含めていません。

したがって既存本体へ直ちに置換するのではなく、有限壁近似の適用範囲を明らかにした後、静止した実WAVの処理へ進めます。

## 参考文献

- Svensson, Fred & Vanderkooy (1999), JASA 106, 2331–2344. https://doi.org/10.1121/1.428071
- Calamia, Svensson & Funkhouser (2005), *Integration of edge-diffraction calculations and geometrical-acoustics modeling*. https://dael.euracoustics.org/confs/acoustics2008/data/fa2005-budapest/paper/468-0.pdf
- Calamia & Svensson (2007), *Fast Time-Domain Edge-Diffraction Calculations for Interactive Acoustic Simulations*. https://doi.org/10.1155/2007/63560

文献の有限端部の線積分とGA統合の考え方を用いた実装です。本コードの全条件を文献が検証済みである、という主張ではありません。
