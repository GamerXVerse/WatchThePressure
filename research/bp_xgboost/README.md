# Offline blood pressure label reproduction

This model reproduces three buckets of the attached files' `stage` labels.
It does not predict whether someone needs urgent care, validate a wristband,
or decide whether to send an alert. The iOS integration is a simulated-only
research preview, separate from clinical risk and alerts.

| Output class | Source labels | Unique eligible cases |
| --- | --- | ---: |
| neither | Normal, Elevated | 527 |
| high | Hypertension Stage 1, Hypertension Stage 2, Hypertensive Crisis | 441 |
| low | Hypotension (Low BP) | 67 |

“Neither” means neither of the other two dataset buckets; it does not mean
healthy. “High” combines several source stages and does not convey urgency.
Invalid and pediatric-stage records were excluded, as were any remaining
records with age under 18. Both pressures are required for training; missing
pulse is represented as NaN. This model is not a signal-quality check.

## Training and evaluation

The supplied validation split repeats almost all of its numeric cases in the
training split (see [dataset review](../../docs/BP_DATASET_REVIEW.md)).
The script pooled the files, collapsed exact numeric duplicates, checked
for label conflicts, and kept each systolic/diastolic pair in one of five
folds. The final model was fit on all eligible cases after evaluation.
No patient IDs were available, so this is not patient-level validation and
there is no independent clinical test set. Dialogue and comments were excluded.

- 5,410 source rows → 1,082 distinct numeric tuples → 1,035 eligible adult cases.
- Five-fold out-of-fold label agreement: 1,035/1,035 (100%).
- Same-fold majority baseline: 50.9%; depth-three decision tree: 1,034/1,035 (99.9%).
- Out-of-fold multiclass log loss: 0.00193. Model probabilities are not
  calibrated estimates of clinical risk.

The near-identical shallow tree result suggests the dataset labels are easy to
recover from the numeric fields. It does not establish that boosting adds
clinically useful information. Validate against independently adjudicated outcomes
and real wristband/reference data before considering any clinical workflow.

## Reproduce locally

Verified with Python 3.14 on Apple silicon. XGBoost on macOS may need OpenMP
(`brew install libomp` if its loader reports missing `libomp.dylib`).

```sh
python3.14 -m venv /tmp/wtp-bp-ml
/tmp/wtp-bp-ml/bin/python -m pip install -r research/bp_xgboost/requirements.txt
/tmp/wtp-bp-ml/bin/python research/bp_xgboost/train.py \
  "$HOME/Downloads/train-00000-of-00001.parquet" \
  "$HOME/Downloads/validation-00000-of-00001.parquet" \
  --output research/bp_xgboost/artifacts
```

- [Model JSON](artifacts/bp_stage_xgboost.json)
- [Evaluation and model metadata](artifacts/evaluation.json), including file
  hashes, versions, fold metrics, class mapping, and a reload verification.

For offline use, load the JSON with `xgboost.XGBClassifier().load_model(...)`.
Inputs are ordered age (years), systolic (mmHg), diastolic (mmHg), pulse (bpm).
The [multiclass soft-probability objective](https://xgboost.readthedocs.io/en/stable/parameter.html)
returns scores in order: neither, high, low. Only use inputs that meet the
training eligibility rules; the booster itself does not reject invalid inputs.

## iOS research preview

From the app, open **Profile → Local preview simulator**, start the simulator,
and generate a test measurement. The category also appears in the details of
saved simulated observations opened from Home or History. The preview uses a
fictional age of 45 and does not read the profile age. Device-labeled observations
are excluded. Only the category is displayed; no scores or alerts are sent.

After retraining, rerun the exporter in the training environment:

```sh
/tmp/wtp-bp-ml/bin/python research/bp_xgboost/export_ios.py
```

It exports the trained numeric trees and source SHA-256 to the app bundle,
and generates 108 reference predictions from Python XGBoost for the Swift
parity test. Unsupported model structures fail export rather than silently
switching behavior. Both generated JSON files should be updated together.

Simulator verification: the Swift suite passed (63 cases, one opt-in Firebase
emulator test skipped), including all 108 probability comparisons, category
mapping, missing pulse, invalid pressures/units, and rejection of device-labeled
inputs. UI acceptance and live Firebase were not part of this run.

## Leakage audit

The [leakage audit](../../docs/BP_MODEL_LEAKAGE_AUDIT.md) separates confirmed
cross-file input overlap from the pressure-defined target. The 100% is
internal label agreement only. A boundary-band holdout stress test scored
249/379 (65.7%); neither number estimates clinical performance.
