# CRNN vs 固定YAMNet＋LSTM：学習元音源数に対する学習曲線

`TrainDataEfficiencyComparison.py`で、利用可能なTrainの25%・50%・75%・100%を使う比較を実行します。既存の学習済みモデル・4-fold／ホールドアウト結果は上書きしません。

## 実験の定義

- 比較モデルは既存のCRNN＋Attentionと、**固定YAMNet特徴量＋2段BiLSTM**です。YAMNet部分ファインチューニング版ではありません。
- 対象は無音除外後のfold1～4です。**Fold5は最終評価用に温存**し、この実験では使いません。
- CRNNホールドアウトの保存済み`split_manifest.csv`を再利用します。見つからない環境では従来と同じ共有関数・seed=42で生成します。明示した分割が必要なら`--split-manifest`を指定してください。
- **ValidationとTestは、全データ量・全モデル・全繰り返しで固定**します。変えるのは利用可能なTrain内部の音源選択と学習乱数だけです。
- 各繰り返しでother/siren別に元音源IDをシャッフルし、その先頭25%→50%→75%→100%を取ります。小さい集合は必ず大きい集合に含まれます。選んだ元音源の窓はすべて使います。
- 割合は**窓数ではなく元音源数**に対するものです。クラスごとに切り上げるため、厳密な総数と要求割合に端数差があり得ます。other内の音種別に層化する設計ではありません。
- 既定は5回です。音源選択seedは42～46、学習seedは10042～10046です。同じ繰り返しでは両モデル・全データ量で同じ学習seedを使います。
- **毎回新しくモデルを構築**します。25%で学習した重みを50%へ引き継ぎません。既存のホールドアウトモデルも初期値に使いません。
- 100%では5回とも同じ全Train元音源を使い、学習乱数だけが異なります。

手元の保存分割では、利用可能なTrainは435元音源です。この場合の段階は109・218・327・435元音源になります。窓数は選択した元音源によって変わるため、各計画と結果へ記録します。

## 学習条件

| 設定 | CRNN | 固定YAMNet＋LSTM |
|---|---|---|
| モデル・入力前処理 | 既存CRNNと同じ構造・1秒log-mel | 既存と同じ固定1024次元埋め込み・2段BiLSTM |
| 更新対象 | CRNN全体 | LSTM分類器のみ。YAMNet本体は固定 |
| Adam学習率 | 1e-3 | 1e-4 |
| 最大epoch | 50 | 100 |
| batch size | 32 | 32 |
| クラス重み | 各Train部分集合でbalancedを計算し、sirenのみ0.3倍 | なし |
| データ拡張 | 従来と同じ範囲のSpecAugment、適用確率0.5 | なし |
| 採用基準 | **Validation loss最小** | **Validation loss最小** |
| EarlyStopping | patience=5 | patience=5 |
| 学習率スケジューラ | なし（一定学習率） | なし（一定学習率） |

重要：比較実験版では、旧CRNNの`val_accuracy`監視を**共通の`val_loss`監視へ変更**し、旧CRNNのReduceLROnPlateauは使いません。元の学習スクリプトは変更しません。このため、100%の結果が過去のホールドアウト結果と完全に一致するとは限りません。

CRNNのSpecAugmentは窓ID・epoch・学習seedに基づく乱数を使い、同じbatchの再取得で結果が変わらないようにしています。Validation・Testには拡張しません。予測は両者ともargmaxで、Testで閾値調整しません。

モデル間で学習率・更新範囲・拡張などは異なるため、結論は「この学習手順におけるデータ量への応答」です。純粋なアーキテクチャだけの効果とは言えません。また、epoch上限が固定でもデータ量によって更新ステップ数は変わります。

## 実行

Ubuntu等のTensorFlow学習環境で、`CudaTrain/Train/AudioClassificationTrain`を作業フォルダにします。必要なものはTensorFlow（Keras 3）、NumPy、scikit-learn、librosa、soundfile、matplotlib、seabornです。YAMNetのNPZが準備済みなら、この実験の学習中にHubモデルをロードする必要はありません。

まず計画だけ作成します。TensorFlow・特徴量キャッシュはロードせず、学習やTest推論も行いません。

```bash
python TrainDataEfficiencyComparison.py --plan-only
```

`YAMNetFeatures/fold1.npz`～`fold4.npz`が必要です。Ubuntu側にまだなければ、既存の抽出コードで準備します。

```bash
python ExtractYAMNetFeatures.py
```

計画を確認後、同じ保存先で実行します。

```bash
python TrainDataEfficiencyComparison.py --resume
```

既定では**40回（2モデル×4段階×5回）の新規学習**です。本番実行には相応の時間と保存容量が必要です。中断後も同じコマンドで再開できます。完了済み試行をスキップし、未完了試行は新規初期値からやり直します。epoch途中のoptimizer状態を引き継ぐ再開ではありません。

モデル別に実行することもできます。計画は常に両モデル分を作り、実行対象だけを絞ります。

```bash
python TrainDataEfficiencyComparison.py --resume --models crnn
python TrainDataEfficiencyComparison.py --resume --models yamnet
```

回数やepoch上限を変える場合は新しい実験フォルダを指定し、計画作成時と学習時で同じ引数を使ってください。

```bash
python TrainDataEfficiencyComparison.py --result-dir ../../Result/data_efficiency_trial2 --repeats 5 --crnn-epochs 50 --yamnet-epochs 100
```

同じ保存先の再開時には、計画・音源所属・設定・関連ソースコードのハッシュを検証します。学習開始時には音声内容・使用するYAMNet特徴量キャッシュのSHA-256も検証し、変更された入力や異なるライブラリ版の試行を黙って混ぜません。引数・データ・コードを変更した実験は新しい保存先にしてください。

`--deterministic`でTensorFlowの決定論的演算を要求できます。ただし、速度低下や機器による未対応があり得ます。seedをそろえても異なるCPU/GPU間のビット単位の一致を保証するものではありません。

## 保存内容

既定出力：`CudaTrain/Result/runs_data_efficiency_crnn_yamnet`

- `experiment_config.json`、`plan.json`：設定・コードの識別情報と全試行の選択元音源。
- `fixed_split_manifest.csv`：固定したTrain候補・Validation・Testの音声所属。
- `subsets/repeat_XX/train_p025.csv`等：両モデル共通の選択済み学習窓。5回×4段階で20ファイル。
- `audio_sha256.csv`：入力音声の内容ハッシュ。
- `trials/repeat_XX/p025/crnn/`等：best.keras、epoch履歴、採用epoch、評価指標、混同行列、音声別予測。
- `completed.json`：その試行が最後まで正常終了した印。最良重みの復元後にTestを評価した結果のみ集計します。
- `trial_metrics.csv`：完了した全試行。
- `learning_curve_summary.csv`：モデル×データ量ごとの平均と標準偏差。
- `learning_curve_accuracy.png`、`learning_curve_siren_recall.png`、`learning_curve_false_alarm_rate.png`：横軸が実際の学習元音源数、縦軸が評価値。帯は平均±母標準偏差。
- `improvements_25_to_100.csv`：各繰り返し・各モデルの100%−25%の差。
- `paired_improvements.csv`：同じ繰り返し内でのΔCRNN−ΔYAMNet。
- `improvement_summary.json`：改善幅とその差の平均・標準偏差・CRNN側の改善が大きかった回数。

YAMNet側の`best.keras`はLSTM分類器のみです。推論には別途、同じ固定YAMNetによる特徴抽出が必要です。結果中の`total_params`・`trainable_params`も分類器についての値で、YAMNet特徴抽出器を含むシステム全体のパラメータ数ではありません。

図と集計は1試行完了ごとに更新します。途中では完了回数が5未満の点があり得るため、CSVの`n_repeats`を確認してください。集計だけやり直す場合：

```bash
python TrainDataEfficiencyComparison.py --summarize-only
```

## 指標・解釈

- 横軸・部分集合の選択単位は元音源ですが、以下の評価指標は従来と同じ**1秒音声窓単位**で計算します。元音源ごとに予測を平均したAccuracyではありません。評価する窓の集合は全条件で固定です。
- Accuracy＝(TP+TN)/(TP+TN+FP+FN)
- サイレンRecall＝TP/(TP+FN)
- **誤警報率＝FP/(TN+FP)**：otherのうちsirenと判定した割合。`1−Precision`ではありません。
- CSVのスコアは0～1、グラフは%表示です。差に100を掛けるとパーセントポイントになります。
- ばらつきは固定した評価セット上の、音源選択・学習乱数による繰り返し間SD（ddof=0）です。交差検証のfold間SDや95%信頼区間ではありません。1回しか完了していない点のSD=0は、安定性が証明されたという意味ではありません。
- ΔAccuracyは各モデルの100%−25%。ΔCRNN−ΔYAMNetが正なら、その繰り返しではCRNNの改善幅が大きかったことを表します。誤警報率のΔは正なら悪化です。
- 5回とも同じ評価音声を使うため、5つの独立した評価データセットで検証したことにはなりません。重複窓を独立した音源数として扱わないでください。
- 評価結果を見て条件を変更する段階では、このTestは開発中の固定評価セットです。Fold5での最終評価は別に残します。
- この実験だけで「CRNNは今後も必ず伸びる」「YAMNetより本質的に優れる」とは言えません。まずは「この範囲・この手順で、CRNNのデータ増加による改善幅が大きかったか」を記述します。

参考：[scikit-learnの学習曲線の説明](https://scikit-learn.org/stable/modules/learning_curve.html#learning-curve)。この実装は元音源単位の選択と固定評価に対応する独自の実験ループで、`learning_curve()`をそのまま呼ぶものではありません。

## テスト

```bash
python -m unittest test_data_efficiency -v
DATA_EFFICIENCY_SMOKE=1 python -m unittest test_data_efficiency -v
```

通常テストは入れ子・層化・再現性・固定評価との分離・再開条件・指標・改善幅を確認します。後者はCPUの小さな合成特徴量で実際のCRNNとLSTM分類器を各1回学習し、最良重み・評価・保存・集計を確認する追加テストです。実データ40試行をテストが代わりに実行することはありません。
