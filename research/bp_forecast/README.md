# Five-day XGBoost forecast

This research model estimates the systolic and diastolic **daily median exactly
five calendar days after the last input day**. It does not forecast five
successive days, estimate a clinical risk, or trigger alerts.

## Source selection and attachment audit

The supplied Dryad archive ([dataset description](https://datadryad.org/dataset/doi%3A10.5061/dryad.qjq2bvqpk))
describes approximately 24-hour monitoring per participant. Reading the
timestamped blood-pressure workbook inside the archive yielded 1,623 rows
across 30 participants. The longest individual span was about 25.18 hours.
There were **zero within-participant day +5 target pairs**. Combining different
people's records or using the correction log's edit times as measurement times
would not create valid future observations. `Participant_Information.csv`
contains age and BMI, but no separate measurements of height and weight.
`correction_log_public_v2.csv` contains 373 field corrections with audit
timestamps and record IDs; it is not a dated time series and lacks a documented
mapping to the workbook's participant/date keys. No corrections were
silently joined and no participant metadata was merged across datasets.

The app instead uses a public, single-person home monitoring series:
[Harvard Dataverse, doi:10.7910/DVN/EA1SAP](https://dataverse.harvard.edu/dataset.xhtml?persistentId=doi:10.7910/DVN/EA1SAP)
(CC0 1.0 per the public metadata), also described by the
[CRAN dataset reference](https://search.r-project.org/CRAN/refmans/bp/html/bp_jhs.html).
The download had 222 valid paired readings on 98 observed dates, spanning 108
calendar days from first to last. The source has no age, height, or weight
columns. No profile values are invented or pulled into these models. Even
when present, static demographic fields cannot explain variation in one
person’s pressure series or establish their effects across people.

## Modeling and validation

- Reduce each observed date to the median systolic and median diastolic values.
  Use observed daily medians at days 0, −1, −2, −3, and −7; add a trailing
  seven-calendar-day mean and valid-day count. Require at least three observed
  dates in that trailing window. Missing lags stay missing, and dates with
  no day +5 observation are unscored. No future readings are inputs.
- Fit two fixed-parameter XGBoost regressors with squared-error loss, using two
  expanding development folds and the final 21 eligible origins as the holdout.
  Training and development targets are purged before the first holdout history
  window, and every development fold purges its training targets before that
  fold’s evaluation history. There were 82 eligible windows: 49 final training,
  12 purged, and 21 holdout. Nearby windows within the same block overlap.
  On-device parity checks cover the first, middle, and last holdout windows.
- Clinical generalization is unknown. Differences on this small, single-person
  holdout are not evidence of a reliable improvement over the baselines.

| Later holdout: mean absolute error | Systolic | Diastolic |
| --- | ---: | ---: |
| XGBoost | 6.07 mmHg | 6.70 mmHg |
| Latest day’s reading | 6.36 mmHg | 6.71 mmHg |
| Trailing seven-day mean | 6.12 mmHg | 6.44 mmHg |

The former [60-second VitalDB experiment](VITALDB_60_SECOND.md) remains archived.
The Forecast tab now computes features from the current example recording and
runs the five-day regressors offline. It shows the latest played reading and
rounds each final prediction to the nearest 2 mmHg. The study's held-out
examples are retained for inference parity tests. A short recording can produce
a preview using missing-lag routing. Histories with fewer than three observed
days in the last seven were outside the evaluation and those previews have no
established accuracy.

## Reproduce

Install the pinned core dependencies in `research/bp_xgboost/requirements.txt`.
Run from the repository root:

```sh
curl -fL https://dataverse.harvard.edu/api/access/datafile/3979240 -o /tmp/wtp-home-bp.tab
python research/bp_forecast/train_daily.py /tmp/wtp-home-bp.tab \
  --output research/bp_forecast/artifacts/day5 \
  --bundle WatchThePressure/Features/Forecast/BPForecastModel.json
(cd research/bp_forecast && python -m unittest test_train_daily)
```

See [the evaluation JSON](artifacts/day5/evaluation.json) for file provenance,
the feature order, development folds, date boundaries, and holdout scores.

## Verification

Python calendar alignment and missing-day tests passed; a second training run
reproduced the export and evaluation byte for byte. An isolated Swift parity
run matched both outputs for each of the three held-out examples, including
one with a missing lag pair. The focused iPhone simulator UI test passed and
rendered the forecast. The broader hosted Swift suite was blocked by a
Firestore LevelDB cache lock during app startup.
