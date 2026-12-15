# CRNNの学習済みモデル（best.keras）推論利用ガイド

対象は、交差検証なしで学習した **CRNN＋・other/sirenの2クラス分類モデル**です。4-fold版の各foldのモデルとは区別します。

## 1. 使用するファイル

| ファイル | 用途 |
|---|---|
| `crnn_best.keras` | 最良Validation Accuracyのモデル。本体構造と重みを含む |


モデルを取り違えないための情報：

- ファイルサイズ：29,981,459 bytes（約30 MB）。optimizer状態等を含む保存ファイルのサイズであり、推論時のメモリ使用量ではありません。
- 保存ファイルのメタデータに記録されたKeras：3.10.0。
- `crnn_best.keras`のSHA-256：

```text
0cde4ac1a8be8c734d25f28e2e687faf8a2e22690f461aedfef256f109803489
```

他のfoldや、再学習したモデルのハッシュは異なります。この値は上記ファイルだけの識別情報です。

## 2. 入出力の仕様

| 項目 | 仕様 |
|---|---|
| 分類対象 | `other`、`siren` |
| 音声の前処理用サンプリング周波数 | 16,000 Hz |
| チャンネル | モノラル |
| 1回の判定に使う音声 | 1秒＝16,000サンプル |
| モデルへ渡すもの | 正規化したlog-melスペクトログラム。生波形やMFCCではない |
| モデル入力 | `float32`、`(batch, 128, 32, 1)` |
| モデル出力 | `(batch, 2)`のSoftmaxスコア |
| 総パラメータ数 | 2,487,555（optimizer状態を除く） |

ラベルは以下のように振り分けています．

```json
{"other": 0, "siren": 1}
```

したがって、`scores[0]`がother、`scores[1]`がsirenです。学習時のTest評価では、2クラスのうちスコアが最大のクラスを採用しています。

学習コードの「sirenのクラス重みを0.3倍」は損失関数の重み付けです。推論時の判定閾値が0.3という意味ではなく、推論スコアに再び0.3を掛ける処理も不要です。

**Softmaxスコアは、正答率や校正済みの信頼度ではありません。** 例えばsirenのスコアが0.9でも、「実際に90%の確率で正しい」と保証されるわけではありません。

## 3. 学習時と合わせる前処理

推論も同じ順序・設定で処理します。

1. 音声を16 kHz・モノラルで読み込む。
2. 1秒未満なら末尾をゼロ埋めし、1秒を超える場合は対象の1秒窓を切り出す。
3. 次の設定でパワーメルスペクトログラムを計算する。
4. `librosa.power_to_db(mel, ref=np.max)`でdB変換する。
5. **1つの窓内の全周波数・全フレーム**を対象に、平均と標準偏差で正規化する。
6. チャンネル軸とバッチ軸を追加する。

| パラメータ | 値 |
|---|---:|
| `n_mels` | 128 |
| `n_fft` | 1024 |
| `hop_length` | 512サンプル＝32 ms |
| `fmin` | 20 Hz |
| `fmax` | 8,000 Hz |
| `power` | 2.0 |
| `center` | True（学習コードで使うlibrosaの既定動作） |

```python
logmel = (logmel - logmel.mean()) / (logmel.std() + 1e-6)
```

メルフィルタやSTFTのその他の既定設定も、学習時と合わせてください。下の例では、学習コードと同じlibrosaの関数呼び出しを使います。1秒窓からの出力は`(128, 32)`です。

推論時にSpecAugment（時間・周波数マスク）は行いません。YAMNetの特徴量抽出も、このCRNNモデルには不要です。

## 4. 実行環境

必要なライブラリはTensorFlow、NumPy、librosa、soundfileです。モデルを読める既存環境があれば、再インストールする必要はありません。

このガイドの例を検証した組み合わせは、Python 3.12・TensorFlow 2.19.1・Keras 3.15.1・NumPy 2.1.3・librosa 0.11.0・soundfile 0.14.0です。保存時のKerasバージョンとは異なりますが、モデルの読み込みと推論を確認しています。

新しい専用の仮想環境を作る場合のインストール例です。既存の学習環境を無条件に変更するためのコマンドではありません。

```bash
python -m pip install "tensorflow==2.19.1" "keras==3.15.1" "numpy==2.1.3" "librosa==0.11.0" "soundfile==0.14.0"
python -m pip check
```

CPUでも推論できます。GPUの利用可否はTensorFlow・ドライバ・GPUの組み合わせに依存し、このモデルファイルだけでGPU対応が保証されるわけではありません。

## 5. 最小の推論コード

以下を任意の作業フォルダに`infer_crnn.py`として保存して使えます。**この例は、音声の先頭1秒だけを判定するコードです。長い音声全体の評価ではありません。**

モデルのAttention Poolingに独自レイヤー`ReduceSumLayer`を使っているため、モデルをロードする前に定義・登録します。推論では`compile=False`として、学習用optimizer等の復元を省きます。

```python
import argparse
import json
from pathlib import Path

import librosa
import numpy as np
import tensorflow as tf


@tf.keras.utils.register_keras_serializable(package="Custom")
class ReduceSumLayer(tf.keras.layers.Layer):
    def __init__(self, axis=1, **kwargs):
        super().__init__(**kwargs)
        self.axis = axis

    def call(self, inputs):
        return tf.reduce_sum(inputs, axis=self.axis)

    def get_config(self):
        return {**super().get_config(), "axis": self.axis}


def preprocess_audio(audio_path):
    y, sr = librosa.load(str(audio_path), sr=16000, mono=True)
    if len(y) == 0 or not np.isfinite(y).all():
        raise ValueError("音声が空、またはNaN/Infを含んでいます。")
    if len(y) < 16000:
        y = np.pad(y, (0, 16000 - len(y)))
    else:
        y = y[:16000]
    mel = librosa.feature.melspectrogram(
        y=y, sr=sr, n_fft=1024, hop_length=512,
        n_mels=128, fmin=20, fmax=8000, power=2.0,
    )
    logmel = librosa.power_to_db(mel, ref=np.max)
    logmel = (logmel - logmel.mean()) / (logmel.std() + 1e-6)
    x = logmel.astype(np.float32)[None, ..., None]
    if x.shape != (1, 128, 32, 1) or not np.isfinite(x).all():
        raise ValueError(f"入力特徴量が不正です: {x.shape}")
    return x


def main(argv=None):
    parser = argparse.ArgumentParser(description="CRNNで先頭1秒を分類")
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--audio", type=Path, required=True)
    parser.add_argument("--labels", type=Path)
    args = parser.parse_args(argv)
    labels_path = args.labels or args.model.parent / "label_map.json"
    for path in (args.model, args.audio, labels_path):
        if not path.is_file():
            raise FileNotFoundError(path)
    label_map = json.loads(labels_path.read_text(encoding="utf-8-sig"))
    if label_map != {"other": 0, "siren": 1}:
        raise ValueError("このガイドの対象モデルとクラス対応が異なります。")
    model = tf.keras.models.load_model(
        str(args.model), compile=False,
        custom_objects={"ReduceSumLayer": ReduceSumLayer},
    )
    if tuple(model.input_shape[1:]) != (128, 32, 1) or model.output_shape[-1] != 2:
        raise ValueError("このガイドの対象モデルと入出力形状が異なります。")
    x = preprocess_audio(args.audio)
    # Kerasの保存時の入力構造に合わせる。特徴量の軸を増やす処理ではない。
    model_input = [x] if isinstance(model.input, (list, tuple)) else x
    scores = model(model_input, training=False).numpy()[0]
    if not np.isfinite(scores).all():
        raise ValueError("モデル出力にNaN/Infが含まれています。")
    class_names = ["other", "siren"]
    result = {
        "scope": "first_1_second",
        "predicted_label": class_names[int(np.argmax(scores))],
        "scores": {name: float(scores[index]) for index, name in enumerate(class_names)},
    }
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
```

PowerShellからの実行例です。ここでは、このコードをプロジェクト直下に`infer_crnn.py`として保存した場合を示します。`--audio`の値は実在する音声に変更してください。

```powershell
python "C:\Users\cpsla\AudioClassificationProject\infer_crnn.py" --model "C:\Users\cpsla\AudioClassificationProject\CudaTrain\Result\runs_crnn_slidwindow_1p_holdout_2Class_mix\crnn_best.keras" --audio "C:\path\to\input.wav"
```

`label_map.json`をモデルとは別の場所に置いた場合は、`--labels`でその実ファイルを指定します。Ubuntuでは同じ引数にUbuntu上の実パスを指定してください。

## 6. 長い音声・リアルタイム入力で使う場合

上の最小例は先頭1秒だけです。長い音声を評価する場合は、1秒窓を0.5秒間隔などで切り出し、**各窓を個別に正規化して**同じモデルへ入力します。学習用データの切り出しは1秒窓・0.5秒間隔でした。

- モデルは最初に1回読み込み、その後の窓で使い回します。
- 各窓の開始時刻・終了時刻・sirenスコアを保存すると、検出タイミングを確認できます。
- 末尾の1秒未満の窓を捨てるかゼロ埋めするかは明示します。学習データの作成では短い末尾を捨てています。
- 音声全体の確率平均や「最大スコア」は窓単位の判定とは別の指標です。短いサイレンを長い区間で平均すると見逃す可能性があります。
- 平滑化や連続何窓で警報するかという後処理は、モデルそのものには含まれません。追加する場合はその条件と遅延を別途評価します。
- 1秒窓の収集、特徴量計算、推論、平滑化の待ち時間を区別してください。実測していない端末の推論速度は保証できません。

無音もモデルに入れれば2クラスのスコアが出ます。学習時に無音窓を除外していることと、推論時に無音を必ずotherと判定することは同義ではありません。無音ゲートや判定閾値を追加する場合は、Validationデータで検証し、TestやFold5の結果を見ながら調整しないでください。

## 7. 既存のテストコードを使う場合

既存の1ファイル用コードは次にあります。

```text
C:\Users\cpsla\AudioClassificationProject\ModelTesting\WavFile\OneAudioClassificationTest.py
```

このファイルも実動作は「先頭1秒の判定」です。利用する場合は`MODEL_PATH`と`TARGET_FILE`を実パスへ合わせます。

注意点として、現在のコメントには「1.5秒」「47フレーム」等の古い記述がありますが、定数と処理は1秒・32フレームです。このガイドは実際の定数・処理と保存モデルの入力形状に合わせています。今回、この既存コード自体は変更していません。

別のリアルタイムGUIや推論コードを使う場合も、サンプリング周波数だけでなく`fmin`・`fmax`・dB変換・窓ごとの正規化・軸順まで一致しているか確認してください。

## 8. モデルの学習・評価上の位置づけ

- 学習元：Mixed_US8K_ESC50の無音除外後データ。sirenはUrbanSound8K、otherは選択したESC-50カテゴリです。
- 使用データ：fold1～4。Fold5は使用していません。
- 元音源ID単位でTrain / Validation / Testを分離しています。
- Train：6,761窓／435元音源。Validation：1,149窓／49元音源。Test：2,326窓／121元音源。
- Adamの初期学習率：1e-3（0.001）。batch=32、最大50epoch、EarlyStoppingはval_accuracy・patience=5。
- 採用：3epoch目。学習停止：8epoch目。
- ホールドアウトTest：Accuracy 96.47%、Macro-F1 0.9647、サイレンPrecision 94.84%、サイレンRecall 98.38%。
- other 1,150窓中63窓が誤警報、siren 1,176窓中19窓が見逃しです。

これらはこのTest分割での成績であり、新しい録音環境や全ての種類の音で同じ性能になる保証ではありません。誤警報は風・カラス・電車・目覚まし時計・犬などの音種ラベルの音源で確認されています。4-fold平均やFold5の最終評価とは別に扱ってください。

## 9. よくある問題

| 症状 | 確認事項 |
|---|---|
| `Could not locate class 'ReduceSumLayer'` | ロード前に上記クラスを定義・登録し、`custom_objects`を渡す |
| 入力shapeが合わない | 生波形ではなく`(batch, 128, 32, 1)`を渡しているか確認。周波数軸と時間軸を入れ替えない |
| other/sirenが逆になる | `label_map.json`を確認。今回のモデルはother=0、siren=1 |
| ファイルが見つからない | `best.keras`という名前が実在するとは限らない。手元では`crnn_best.keras` |
| 読み込み時にoptimizer関連の警告が出る | 推論専用なら`compile=False`を使う |
| 保存形式・レイヤー引数の互換エラー | Keras 3のモデルを扱える環境か確認。`tf_keras`を使うYAMNet部分FT版と混同しない |
| 長い音声の後半にあるサイレンを検出しない | 最小例は先頭1秒のみ。窓分割して全区間を評価する |
| スコアが高いのに誤判定する | Softmaxスコアは正しさを保証しない。未知環境・誤警報音種・前処理の違いを確認する |

独自レイヤーを正しく登録して読み込むのが基本です。信頼できないモデルを読み込んだり、理由なく`safe_mode=False`へ変更したりすることは避けてください。

## 10. このガイドの確認範囲

掲載したPythonコードを抽出して、実際の`crnn_best.keras`で読み込み・推論を確認しました。otherとsirenの実データ、1秒未満の音声、48 kHzステレオの1秒超音声について、前処理が学習コードの関数と一致することを確認しています。空音声はエラーとして拒否します。既存の学習コード・テストコード・モデルファイルは変更していません。
