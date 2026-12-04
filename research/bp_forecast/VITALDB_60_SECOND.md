# Archived 60-second VitalDB experiment

**Research example only.** This predicts 60 seconds ahead in one intraoperative
arterial-pressure trace. It is not a home blood-pressure model and has no
connection to notifications, clinic routing, or the Guidance endpoint.

Source: [VitalDB open dataset](https://www.physionet.org/content/vitaldb/1.0.0/),
case 1, Solar8000 ART_SBP and ART_DBP. Lee, Jung et al., *Scientific Data* 9, 279
(2022), [doi:10.1038/s41597-022-01411-5](https://doi.org/10.1038/s41597-022-01411-5).
Source data attributed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The initial case selection was the lowest case ID with both tracks, a recording
duration of at least an hour, and available adult age, height, and weight; it was
not chosen by performance. Raw public tracks remain outside the repo. The former app bundle included models and one example window from the holdout.
The app now uses the separate five-day home-monitoring model.

## Evaluation

Median aligned values in completed 10-second bins; six consecutive history bins,
no interpolation across missing bins, target six bins later. Inputs: last six
SBP/DBP pairs plus age, height (cm), and weight (kg). Those demographic values
are constant in this case and **neither fitted model splits on them**. Independent
effects cannot be identified from a single person at one measurement period.

Two XGBoost regressors, one for SBP and one for DBP, use the same fixed
hyperparameters. Three expanding-window development folds and a later,
untouched holdout were evaluated. A gap discards training windows whose label
could overlap the first evaluation input window. Evaluation windows can overlap
each other in the same set; counts are windows, not independent patients.

| Holdout (240 windows) | SBP MAE | DBP MAE |
| --- | ---: | ---: |
| XGBoost forecast | 13.56 mmHg | 10.22 mmHg |
| Persistence (latest measurement) | 8.39 mmHg | 4.75 mmHg |

**XGBoost underperformed persistence.** It also underperformed both targets in
all three development folds. No tuning used the holdout. These results do not
support using predictions for personal health or clinical alerts.

## Reproduce

Use Python with the dependencies in `research/bp_xgboost/requirements.txt`
(the same XGBoost version previously used). From the repo root:

```sh
python research/bp_forecast/download_case.py /tmp/wtp-forecast-case
python research/bp_forecast/train.py \
  /tmp/wtp-forecast-case/systolic.csv /tmp/wtp-forecast-case/diastolic.csv \
  /tmp/wtp-forecast-case/selection.json \
  --output research/bp_forecast/artifacts \
  --bundle /tmp/WTP_VitalDB_60_second_model.json
```

This legacy artifact is not bundled in the app. See README.md for the five-day
XGBoost model and its parity tests.
