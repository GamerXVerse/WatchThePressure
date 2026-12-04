# XGBoost leakage audit

**The 100% is exact agreement with three buckets of the dataset's own labels.
It is not patient-level accuracy, detection of future events, or evidence that
an alert is appropriate.** This audit confirmed cross-file duplication and
found that the eligible collapsed target can be reconstructed exactly from
the same pressures supplied as features.

## Checks and results

| Check | Result | Interpretation |
| --- | --- | --- |
| Supplied split, raw rows | 1,072/1,082 validation rows repeat all four numeric features from train; every complete pressure pair repeats | The publisher split is not an independent numeric holdout. No full rows including dialogue were identical. |
| Fit supplied train only; evaluate supplied validation after per-file deduplication and current eligibility filters | 700/700 correct; 699/700 numeric tuples repeated; the one novel tuple still used a seen pressure pair | Removing text variants within each file does not cure overlap between files. No eligible novel pressure-pair cases remain. |
| Refit original five-fold grouped evaluation | 1,035/1,035 correct | No exact pressure pair crossed a fold; every observation received one prediction from a separately fit fold model. The final all-data model did not score its own training data for this result. |
| Pair-grouped XGBoost, pressures only | 1,035/1,035 correct | Age and pulse are unnecessary for this target. |
| Pair-grouped depth-three tree, pressures only | 1,034/1,035 correct | Boosting adds almost nothing to label reproduction. |
| Pair-grouped XGBoost, systolic only / diastolic only | 1,012/1,035 (97.8%) / 1,026/1,035 (99.1%) | Each pressure carries most of the label. |
| Pair-grouped XGBoost, age and pulse only | 484/1,035 (46.8%); 32.1% balanced accuracy | Removing pressure removes the perfect performance. |
| Pair-grouped missing-pulse indicator only | 527/1,035 (50.9%); 33.3% balanced accuracy | Matches majority class; no informative missing-pulse shortcut was found. |
| Pair-grouped, shuffled targets | 501/1,035 (48.4%); 33.6% balanced accuracy | Negative control: performance collapses once labels are disconnected from input. |
| Grouped by 10 × 10 mmHg cells | 1,035/1,035 correct | A coarse cell split can still expose the same rules and neighboring ranges. |
| All identical systolic values grouped / all identical diastolic values grouped | 1,034/1,035 (99.9%) / 1,018/1,035 (98.4%) | Splitting by one axis prevents exact value overlap on that axis only. |
| Hold out entire neighborhoods around the observed boundaries | 249/379 (65.7%); 77.1% balanced accuracy | Exploratory stress test, not a replacement accuracy estimate. Holding out systolic 127–133 or diastolic 57–63 or 77–83 reduces access to boundary-neighbor observations during training. The holdout was defined after observing the dataset. |

Near-duplicate pressure readings are common even when exact pairs are disjoint:
852/1,035 grouped test inputs have a training pair within 1 mmHg on both axes,
and 958/1,035 are within 2 mmHg. These distances show proximity, not common
patient identity. There are no patient/session IDs, temporal data, independently
adjudicated outcomes, or external data in the supplied files.

## Feature, target, and inference audit

- **Target reconstructed.** A post-hoc pressure rule scored 1,035/1,035 on the
  eligible rows: DBP below 60 maps to the dataset's Low bucket; otherwise SBP
  at least 130 or DBP at least 80 maps to High; the rest map to Neither/Medium.
  This describes the dataset only, including how its overlapping categories
  resolve. It is **not** a medical classification or an alert rule. The author’s
  exact labeling process is unverified. Reproducing pressure-defined categories
  from pressures is a legitimate rule-emulation task, but it is circular evidence
  for a claim that the model can predict clinical outcomes.
- **Feature flow.** The loader projects age, systolic, diastolic, and pulse as
  features. The source stage is only the target plus an eligibility filter.
  Comments, dialogue, row IDs, and labels do not enter the matrix. There is
  no fitted imputer, scaler, or preprocessing transform shared between folds.
  Source-stage filtering excludes Invalid and Pediatric labels; a separate
  check found no such unique rows that already passed the adult and finite
  pressure checks in these files. Missing or out-of-scope rows were not scored.
  Two complete pressure pairs had multiple raw stage strings before mapping
  and filtering; the eligible three-bucket target is nevertheless fully
  determined by those pressure rules.
- **Saved booster and app.** The 360-tree booster has 204 systolic and 404
  diastolic splits, and **zero** age or pulse splits. The bundled resource
  matches the source hash, objective, feature and class order, base margins,
  tree topology, split values, and missing-value routes. The Swift adapter
  consumes the numeric readings plus a fixed example age. Its existing Python
  parity fixtures test implementation equivalence, not model accuracy; the
  JSON recording fixtures test UI behavior, not generalization.
- **Provenance.** The [public dataset card](https://huggingface.co/datasets/FirasAbdeljaouad/blood_pressure_diagnoses)
  matches the file structure and shows text explanations that include the
  stage. It does not verify the source files’ labels as clinical outcomes.
  Were dialogue or comments used as model features, they could directly reveal
  the target; this pipeline does not use them.

## Decision

Report the historical number only as **1,035/1,035 dataset-label agreement on
internal cross-validation**. With these files, there is no defensible
independent estimate of clinical accuracy. Keep the current model restricted
to prerecorded examples. If the goal is simply to display defined categories,
a transparent rule is a better benchmark than a booster. If the goal is to
predict who should receive an alert, define independent outcomes and evaluation
windows, acquire patient/session-linked data, split development by patient, and
reserve a separate later or external test set. Compare against a simple baseline
and report both missed events and false alerts rather than just accuracy.

No deployed model or app behavior was changed. See
[aggregate audit results](../research/bp_xgboost/artifacts/leakage_audit.json)
and [the Python audit](../research/bp_xgboost/audit_leakage.py). To reproduce,
from the project root in the existing training environment:

```sh
python research/bp_xgboost/audit_leakage.py \
  "$HOME/Downloads/train-00000-of-00001.parquet" \
  "$HOME/Downloads/validation-00000-of-00001.parquet" \
  --output /tmp/wtp-leakage-audit.json
```
