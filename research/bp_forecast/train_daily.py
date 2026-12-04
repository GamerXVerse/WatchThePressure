"""Research-only day +5 XGBoost regression on one longitudinal home BP series."""
import argparse
from collections import defaultdict
import csv
from datetime import date, timedelta
import hashlib
import json
from pathlib import Path

import numpy as np
import xgboost as xgb

HORIZON = 5
LAGS = (0, 1, 2, 3, 7)
LOOKBACK = max(LAGS)
PARAMS = dict(objective="reg:squarederror", n_estimators=50, max_depth=2,
              learning_rate=0.05, tree_method="hist", random_state=42, n_jobs=2)
FEATURES = [f"{channel}_lag_{lag}d" for lag in LAGS for channel in ("sbp", "dbp")]
FEATURES += ["sbp_mean_7d", "dbp_mean_7d", "days_observed_7d"]


def load_daily(path):
    by_day = defaultdict(list)
    with path.open(encoding="utf-8-sig", newline="") as source:
        for row in csv.DictReader(source, delimiter="\t"):
            day = date.fromisoformat(row["Date"])
            sbp, dbp = float(row["Sys(mmHg)"]), float(row["Dias(mmHg)"])
            if np.isfinite(sbp) and np.isfinite(dbp) and sbp > dbp > 0:
                by_day[day].append((sbp, dbp))
    return {day: np.median(readings, axis=0) for day, readings in by_day.items()}, sum(map(len, by_day.values()))


def build_examples(daily):
    origins, inputs, outcomes = [], [], []
    for day, values in sorted(daily.items()):
        target = day + timedelta(days=HORIZON)
        recent = [daily[d] for offset in range(7) if (d := day - timedelta(days=offset)) in daily]
        if target not in daily or len(recent) < 3:
            continue
        row = [v for lag in LAGS for v in daily.get(day - timedelta(days=lag), (np.nan, np.nan))]
        row.extend([*np.mean(recent, axis=0), len(recent)])
        origins.append(day.toordinal())
        inputs.append(row)
        outcomes.append(daily[target])
    return np.array(origins), np.array(inputs, dtype=np.float32), np.array(outcomes)


def train(x, y):
    return [xgb.XGBRegressor(**PARAMS).fit(x, y[:, i]) for i in range(2)]


def evaluate(models, x, y):
    pred = np.column_stack([m.predict(x) for m in models])
    stats = {}
    for name, values in [("xgboost", pred), ("persistence", x[:, :2]), ("trailing_mean_7d", x[:, -3:-1])]:
        stats[name] = np.abs(values - y).mean(axis=0).tolist()
    return pred, {"windows": len(x), "mae_mmHg": stats}


def export(model, path):
    model.save_model(path)
    l = json.loads(path.read_text())["learner"]
    b = l["gradient_booster"]
    if l["objective"]["name"] != "reg:squarederror" or b["name"] != "gbtree":
        raise ValueError("Unsupported iOS export")
    trees = []
    for t in b["model"]["trees"]:
        if any(t["split_type"]) or t["tree_param"]["size_leaf_vector"] != "1" or t["tree_param"]["num_deleted"] != "0":
            raise ValueError("Unsupported tree")
        trees.append(dict(left=t["left_children"], right=t["right_children"],
                          features=t["split_indices"], values=t["split_conditions"],
                          missingLeft=[bool(v) for v in t["default_left"]]))
    return dict(base=float(l["learner_model_param"]["base_score"].strip("[]")), trees=trees)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("data", type=Path)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--bundle", type=Path, required=True)
    opt = p.parse_args()
    daily, count = load_daily(opt.data)
    days, x, y = build_examples(daily)
    if len(days) < 65:
        raise ValueError("Too few day +5 windows for this research split.")
    start_test = days[int(.75 * len(days))]
    folds = []
    fit, test = days + HORIZON < start_test - LOOKBACK, days >= start_test
    dev_cutoffs = [days[int(fraction * len(days))] for fraction in (.40, .55, .75)]
    for start, end in zip(dev_cutoffs, dev_cutoffs[1:]):
        valid = (days >= start) & (days < end) & fit
        dev_fit = days + HORIZON < start - LOOKBACK
        if dev_fit.sum() < 12 or valid.sum() < 3:
            raise ValueError("Too few purged development windows.")
        _, stats = evaluate(train(x[dev_fit], y[dev_fit]), x[valid], y[valid])
        folds.append({"training_windows": int(dev_fit.sum()),
                      "first_evaluation_day": date.fromordinal(int(start)).isoformat(),
                      "last_evaluation_target": date.fromordinal(int(days[valid][-1]+HORIZON)).isoformat(),
                      **stats})
    if fit.sum() < 12 or test.sum() < 12:
        raise ValueError("Insufficient purged training or holdout.")
    models = train(x[fit], y[fit])
    pred, stats = evaluate(models, x[test], y[test])
    opt.output.mkdir(parents=True, exist_ok=True)
    models_json = [export(m, opt.output / f"{name}.json")
                   for m, name in zip(models, ("systolic", "diastolic"))]
    report = dict(
        source="Harvard Dataverse 10.7910/DVN/EA1SAP, Blood_Pressure.tab",
        source_sha256=hashlib.sha256(opt.data.read_bytes()).hexdigest(), xgboost_version=xgb.__version__,
        valid_readings=count, observed_days=len(daily), first_day=min(daily).isoformat(),
        last_day=max(daily).isoformat(), horizon_days=HORIZON, eligible_windows=len(days),
        target="Paired daily median on exactly origin date + 5 days",
        features=FEATURES, parameters=PARAMS, development=folds, test=stats,
        demographics="Not recorded; no demographics merged from unrelated participants",
        test_first_origin=date.fromordinal(int(start_test)).isoformat(),
        last_training_target=date.fromordinal(int(days[fit][-1]+HORIZON)).isoformat(),
        first_holdout_history_date=date.fromordinal(int(start_test-LOOKBACK)).isoformat(),
        final_train_windows=int(fit.sum()), purged_windows=int((~fit & ~test).sum()),
    )
    (opt.output / "evaluation.json").write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
    # Inspect automatically selected endpoints and midpoint; no cherry-picking.
    examples = [dict(features=[None if np.isnan(v) else float(v) for v in x[test][i]],
                     actual=y[test][i].tolist(), referencePrediction=pred[i].tolist())
                for i in (0, len(pred)//2, len(pred)-1)]
    bundle = dict(version=2, horizonDays=HORIZON, featureCount=len(FEATURES),
                  examples=examples, models=models_json, evaluation=stats)
    opt.bundle.write_text(json.dumps(bundle, separators=(",", ":"), allow_nan=False) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
