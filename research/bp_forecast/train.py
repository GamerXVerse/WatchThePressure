"""Fit a research-only 60-second arterial-pressure forecast for one VitalDB case."""
import argparse
import csv
import gzip
import hashlib
import json
from pathlib import Path

import numpy as np
import xgboost as xgb

GRID, HISTORY, HORIZON = 10, 6, 6
PARAMS = dict(objective="reg:squarederror", n_estimators=80, max_depth=3,
              learning_rate=0.06, tree_method="hist", random_state=42, n_jobs=2)


def track(path):
    with gzip.open(path, "rt", encoding="utf-8-sig") as f:
        rows = csv.reader(f)
        next(rows)
        data = {float(t): float(v) for t, v in rows if t and v}
    return data


def make_examples(systolic, diastolic, demographics):
    # Only simultaneously recorded samples; median per completed interval.
    bins = {}
    for t in sorted(systolic.keys() & diastolic.keys()):
        s, d = systolic[t], diastolic[t]
        if np.isfinite(t) and t >= 0 and np.isfinite(s) and np.isfinite(d) and s > d > 0:
            bins.setdefault(int(t // GRID), []).append((s, d))
    values = {i: np.median(v, axis=0) for i, v in bins.items()}
    times, x, y = [], [], []
    for i in sorted(values):
        if i + HORIZON not in values or any(j not in values for j in range(i-HISTORY+1, i+1)):
            continue
        times.append(i)
        x.append([v for j in range(i-HISTORY+1, i+1) for v in values[j]] + demographics)
        y.append(values[i + HORIZON])
    return np.array(times), np.array(x, dtype=np.float32), np.array(y)


def fitted(x, y):
    return [xgb.XGBRegressor(**PARAMS).fit(x, y[:, i]) for i in range(2)]


def evaluate(models, x, y):
    predicted = np.column_stack([model.predict(x) for model in models])
    baseline = x[:, 2*(HISTORY-1):2*HISTORY]
    return predicted, {
        "samples": len(x),
        "model_mae_mmHg": np.abs(predicted-y).mean(axis=0).tolist(),
        "persistence_mae_mmHg": np.abs(baseline-y).mean(axis=0).tolist(),
    }


def export(model, path):
    model.save_model(path)
    learner = json.loads(path.read_text())["learner"]
    booster = learner["gradient_booster"]
    if booster["name"] != "gbtree" or learner["objective"]["name"] != "reg:squarederror":
        raise ValueError("Unexpected model objective or booster")
    trees = []
    for t in booster["model"]["trees"]:
        if any(t["split_type"]) or t["tree_param"]["size_leaf_vector"] != "1" or t["tree_param"]["num_deleted"] != "0":
            raise ValueError("Unsupported tree structure")
        trees.append(dict(left=t["left_children"], right=t["right_children"],
                          features=t["split_indices"], values=t["split_conditions"]))
    base = learner["learner_model_param"]["base_score"]
    return dict(base=float(base.strip("[]")), trees=trees)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("systolic", type=Path)
    p.add_argument("diastolic", type=Path)
    p.add_argument("case", type=Path)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--bundle", type=Path, required=True)
    args = p.parse_args()
    meta = json.loads(args.case.read_text())
    times, x, y = make_examples(track(args.systolic), track(args.diastolic),
                                [meta[k] for k in ["age", "height_cm", "weight_kg"]])
    if len(x) < 200 or not np.isfinite(x).all():
        raise ValueError("Need at least 200 eligible finite windows.")
    # Discard training windows whose labels could touch the evaluation history.
    def earlier_than(index):
        return times + HORIZON < index - HISTORY + 1

    cutoff = times[int(len(x)*0.75)]
    splits = [times[int(len(x)*f)] for f in (.30, .45, .60, .75)]
    folds = []
    for a, b in zip(splits, splits[1:]):
        fit = earlier_than(a)
        validation = (times >= a) & earlier_than(b)
        assert fit.sum() and validation.sum()
        _, stats = evaluate(fitted(x[fit], y[fit]), x[validation], y[validation])
        folds.append({"train": int(fit.sum()), **stats})
    fit, test = earlier_than(cutoff), times >= cutoff
    assert fit.sum() and test.sum()
    models = fitted(x[fit], y[fit])
    predictions, metrics = evaluate(models, x[test], y[test])
    args.output.mkdir(parents=True, exist_ok=True)
    exported = [export(model, args.output / f"{name}.json")
                for model, name in zip(models, ["systolic", "diastolic"])]
    split_counts = [{i: int(model.get_booster().get_score(importance_type="weight").get(f"f{i}", 0))
                     for i in range(HISTORY*2, HISTORY*2+3)} for model in models]
    report = dict(source="VitalDB 1.0.0, Solar8000 arterial pressure, one surgical case",
                  caseid=meta["caseid"], xgboost_version=xgb.__version__,
                  tracks={k: {"id": meta[k], "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
                          for k,path in [("systolic", args.systolic), ("diastolic",args.diastolic)]},
                  feature_order="6 systolic/diastolic pairs oldest first, then age, height_cm, weight_kg",
                  cadence_seconds=GRID, horizon_seconds=GRID*HORIZON, eligible_windows=len(x),
                  first_test_origin_seconds=int((cutoff+1)*GRID),
                  final_train_windows=int(fit.sum()), test=metrics, expanding_development_folds=folds,
                  demographic_split_counts=split_counts, parameters=PARAMS)
    (args.output / "evaluation.json").write_text(json.dumps(report, indent=2) + "\n")
    # Use the first held-out window as a reproducible, prerecorded example in the app.
    bundle = dict(version=1, example=x[test][0].tolist(),
                  referencePrediction=predictions[0].tolist(), actual=y[test][0].tolist(),
                  horizonSeconds=GRID*HORIZON, models=exported)
    args.bundle.write_text(json.dumps(bundle, separators=(",", ":")) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
