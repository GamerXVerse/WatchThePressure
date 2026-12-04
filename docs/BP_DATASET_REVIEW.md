# Blood pressure dataset review — November 13, 2026

**Decision:** Use the supplied files as offline examples of the proposed reading
format and as parser/UI fixtures. Do not use the supplied split to estimate
out-of-sample model performance or to justify patient/provider alerts.

## What the files contain

Both files have the same schema: numeric `age`, `systolic`, `diastolic`, and
`pulse`; text `stage` and `comment`; and a `conversations` list of role/content
pairs. Every row has a user/model conversation pair. Those messages are dataset
content, not project instructions, independent outcomes, or clinical advice to
reuse. The public [Hugging Face dataset card](https://huggingface.co/datasets/FirasAbdeljaouad/blood_pressure_diagnoses)
matches the schema and displayed train size, but that match does not verify the
local files' provenance, collection protocol, or how their labels were produced.

| File-provided stage | Train | Validation |
| --- | ---: | ---: |
| Normal | 1,316 | 329 |
| Elevated | 796 | 199 |
| Hypertension Stage 1 | 988 | 247 |
| Hypertension Stage 2 | 636 | 159 |
| Hypertensive Crisis | 152 | 38 |
| Hypotension (Low BP) | 276 | 69 |
| Invalid | 148 | 37 |
| Pediatric evaluation required | 16 | 4 |
| Total | 4,328 | 1,082 |

## Why the split does not validate an alert model

- **1,072 / 1,082 validation rows (99.1%)** match a training row on all four
  numeric inputs, treating missing values as equal. The same 1,072 also match
  its stage. All **1,045 validation rows with both pressures present** share
  their systolic/diastolic pair with training.
- There are **1,082 distinct four-field input tuples** across the 5,410 rows.
  No full row (including dialogue and comment) is identical across files.
  The structure is consistent with text variants of repeated numeric cases;
  it does not establish that cases came from independent participants.
- At least one numeric feature is missing in 560 train and 135 validation rows.
  One or both pressures are missing in 148 train and 37 validation rows.
  There are also 41 train and 9 validation rows with age below 18. Invalid
  readings and people outside the intended population need explicit handling.
- There are no participant/session IDs, timestamps, device or cuff metadata,
  signal-quality indicators, paired reference measurements, symptoms, or
  adjudicated clinical outcomes in the schema. As a result these files cannot
  establish subject independence, wristband accuracy, or whether an alert
  would have helped. A file's stage is a label, not an adjudicated action.

Audit performed locally with DuckDB. For each validation row, the overlap
query checked whether any training row had `IS NOT DISTINCT FROM` equality
on `age`, `systolic`, `diastolic`, and `pulse`. It counted matched validation
rows, not join pairs. No raw rows, trained model, or alerts were exported.

## Recommended research path

1. **Identify what the band produces.** If firmware returns systolic/diastolic
   in mmHg and pulse in bpm, use these files to exercise the numeric interface.
   If it returns a pressure waveform, these scalar rows cannot train the
   waveform-to-BP estimator. Collect paired wristband readings/signals and
   accepted reference measurements on the intended population. Record
   pseudonymous participant/session IDs, timestamps, measurement conditions,
   quality flags and device/firmware versions. Evaluate wrist position,
   motion and repeatability. Determine whether this is an inflatable wrist
   cuff or a cuffless device before selecting its validation protocol.
   See the [FDA blood pressure device safety communication](https://www.fda.gov/medical-devices/safety-communications/do-not-use-unauthorized-devices-measuring-blood-pressure-fda-safety-communication)
   and, if cuffless, the [FDA draft clinical performance guidance](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/cuffless-non-invasive-blood-pressure-measuring-devices-clinical-performance-testing-and-evaluation).
2. **Define the endpoint before fitting.** If high/low only describes a
   valid, already measured BP relative to a clinician-approved definition,
   start with transparent rules; XGBoost would mostly approximate the
   definition. If predicting a clinically actionable event, use independent
   clinician-adjudicated labels for a defined time window and intended
   population. A reading category and the decision to seek urgent care are
   distinct; symptoms and context matter for both
   [high BP](https://www.heart.org/en/health-topics/high-blood-pressure/understanding-blood-pressure-readings/when-to-call-911-for-high-blood-pressure)
   and [low BP](https://www.heart.org/en/health-topics/high-blood-pressure/the-facts-about-high-blood-pressure/low-blood-pressure-when-blood-pressure-is-too-low).
   Keep unreadable, out-of-scope, and ambiguous cases distinct from normal.
3. **Evaluate XGBoost offline if justified.** For mutually exclusive, vetted
   high/low/neither labels, [XGBoost `multi:softprob`](https://xgboost.readthedocs.io/en/stable/parameter.html)
   is a reasonable multiclass objective. Decide how mixed high/low readings
   are handled before assigning classes; overlapping endpoints may need
   separate models. Never train on `comment` or `conversations`: they can
   reveal the target and won't exist at inference. If benchmarking these
   fixtures, group numeric duplicates in the same fold and call the result
   label-reproduction performance only. On real data, use patient-grouped
   cross-validation within development data for tuning/calibration, and lock
   a separate patient-disjoint test set, preferably collected later or at
   another site. Compare with the rule baseline; report per-class sensitivity,
   precision, calibration, missed events, false alerts per monitored
   person-time, and subgroup results with uncertainty.
4. **Keep escalation separate from the model.** Start with simulated alerts
   or prospective silent evaluation. Before any live workflow, require device
   and clinical validation, clinician-approved escalation and user wording,
   privacy/regulatory review, and explicit consent for sharing. Use an enrolled
   care partner with an agreed recipient, response window, acknowledgment and
   delivery-failure path. Geographic proximity does not imply monitoring or
   willingness to accept patient data. Do not present a clinic notification
   as emergency dispatch or make urgent care depend on a clinic reply.

The existing `MeasurementSource` and `RiskEvaluating` seams can remain in place.
No production risk evaluation, patient messaging or provider integration is
enabled by this review.
