"""Train an offline model of dataset labels. Do not use for clinical decisions."""
import argparse
import hashlib
import json
from collections import Counter
from pathlib import Path

import duckdb
import numpy as np
import sklearn
import xgboost as xgb
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix, log_loss
from sklearn.model_selection import StratifiedGroupKFold
from sklearn.tree import DecisionTreeClassifier

FEATURES = ["age", "systolic", "diastolic", "pulse"]
CLASSES = ["neither", "high", "low"]
STAGES = {
    "Normal": "neither",
    "Elevated": "neither",
    "Hypertension Stage 1": "high",
    "Hypertension Stage 2": "high",
    "Hypertensive Crisis": "high",
    "Hypotension (Low BP)": "low",
    "Invalid": None,
    "Pediatric evaluation required": None,
}
SEED = 42
FOLDS = 5
PARAMS = dict(objective="multi:softprob", num_class=len(CLASSES),
              eval_metric="mlogloss", n_estimators=120, max_depth=3,
              learning_rate=0.08, tree_method="hist", random_state=SEED, n_jobs=2)


def load_cases(paths):
    with duckdb.connect() as db:
        fields = ", ".join(FEATURES)
        rows = db.execute(
            f"SELECT DISTINCT {fields}, stage FROM read_parquet(?) ORDER BY {fields}, stage",
            [[str(path) for path in paths]],
        ).fetchall()
    cases = {}
    for *values, stage in rows:
        key = tuple(values)
        if key in cases and cases[key] != stage:
            raise ValueError("Identical inputs have different source labels; adjudicate before training.")
        if stage not in STAGES:
            raise ValueError("Unknown source stage; review the dataset before training.")
        cases[key] = stage

    x, y, excluded = [], [], Counter()
    for values, stage in cases.items():
        age, systolic, diastolic, pulse = values
        label = STAGES[stage]
        if label is None:
            excluded["invalid_or_pediatric_source_stage"] += 1
        elif age is None or not np.isfinite(age) or age < 18:
            excluded["missing_age_or_under_18"] += 1
        elif any(v is None or not np.isfinite(v) for v in (systolic, diastolic)):
            excluded["missing_or_nonfinite_pressure"] += 1
        elif pulse is not None and not np.isfinite(pulse):
            excluded["nonfinite_pulse"] += 1
        else:
            x.append(values)
            y.append(CLASSES.index(label))
    return np.asarray(x, dtype=np.float64), np.asarray(y), len(cases), dict(excluded)


def metrics(y, probabilities):
    ids = list(range(len(CLASSES)))
    predicted = probabilities.argmax(axis=1)
    return {
        "accuracy": accuracy_score(y, predicted),
        "multiclass_log_loss": log_loss(y, probabilities, labels=ids),
        "by_class": classification_report(y, predicted, labels=ids,
                                          target_names=CLASSES, output_dict=True,
                                          zero_division=0),
        "confusion_matrix": confusion_matrix(y, predicted, labels=ids).tolist(),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("train", type=Path)
    parser.add_argument("validation", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    paths = [args.train, args.validation]
    x, y, unique_count, excluded = load_cases(paths)
    ids = np.arange(len(CLASSES))
    if not np.array_equal(np.unique(y), ids):
        raise ValueError("All three research labels must be represented.")
    _, groups = np.unique(x[:, 1:3], axis=0, return_inverse=True)
    cv = StratifiedGroupKFold(n_splits=FOLDS, shuffle=True, random_state=SEED)
    probabilities = np.full((len(y), len(CLASSES)), np.nan)
    assigned = np.zeros(len(y), dtype=int)
    baseline_correct = 0
    shallow_tree_correct = 0
    folds = []
    for fit, test in cv.split(x, y, groups):
        if np.intersect1d(groups[fit], groups[test]).size:
            raise RuntimeError("Pressure pairs crossed a fold boundary.")
        if not np.array_equal(np.unique(y[fit]), ids):
            raise ValueError("Training fold is missing at least one research label.")
        model = xgb.XGBClassifier(**PARAMS).fit(x[fit], y[fit])
        raw = model.predict_proba(x[test]).astype(np.float64)
        np.testing.assert_allclose(raw.sum(axis=1), 1, atol=1e-6)
        # Correct float32 roundoff before scoring float64 log loss.
        probabilities[test] = raw / raw.sum(axis=1, keepdims=True)
        assigned[test] += 1
        baseline_correct += int(np.sum(y[test] == np.bincount(y[fit]).argmax()))
        tree = DecisionTreeClassifier(max_depth=3, random_state=SEED).fit(x[fit], y[fit])
        shallow_tree_correct += int(np.sum(tree.predict(x[test]) == y[test]))
        folds.append({"train_cases": len(fit), "test_cases": len(test),
                      "test_groups": int(np.unique(groups[test]).size),
                      "metrics": metrics(y[test], probabilities[test])})
    if not np.all(assigned == 1) or not np.isfinite(probabilities).all():
        raise RuntimeError("Invalid out-of-fold coverage.")
    np.testing.assert_allclose(probabilities.sum(axis=1), 1, atol=1e-6)

    # Refit for delivery after scoring. This artifact was not used to score the folds.
    model = xgb.XGBClassifier(**PARAMS).fit(x, y)
    args.output.mkdir(parents=True, exist_ok=True)
    model_path = args.output / "bp_stage_xgboost.json"
    model.get_booster().set_attr(
        intended_use="Offline dataset-label reproduction only; not for clinical decisions.",
        feature_order=json.dumps(FEATURES),
        class_order=json.dumps(CLASSES),
    )
    model.save_model(model_path)
    restored = xgb.XGBClassifier(n_jobs=2)
    restored.load_model(model_path)
    np.testing.assert_allclose(restored.predict_proba(x), model.predict_proba(x),
                               rtol=1e-6, atol=1e-7)

    report = {
        "intended_use": "Offline reproduction of dataset stage buckets only; not clinical.",
        "features_in_order": FEATURES,
        "feature_units": ["years", "mmHg", "mmHg", "bpm"],
        "classes_in_probability_order": CLASSES,
        "source_stage_mapping": STAGES,
        "inputs": [{"filename": p.name, "sha256": hashlib.sha256(p.read_bytes()).hexdigest()}
                   for p in paths],
        "versions": {"xgboost": xgb.__version__, "scikit-learn": sklearn.__version__,
                     "numpy": np.__version__, "duckdb": duckdb.__version__},
        "unique_inputs_before_filtering": unique_count,
        "excluded": excluded,
        "eligible_cases": len(y),
        "eligible_pressure_pairs": int(np.unique(groups).size),
        "class_counts": dict(zip(CLASSES, np.bincount(y).tolist())),
        "missing_pulse_eligible_cases": int(np.isnan(x[:, 3]).sum()),
        "parameters": PARAMS,
        "evaluation": "Fixed-parameter five-fold CV grouped by exact pressure pair, not patient.",
        "folds": folds,
        "out_of_fold": metrics(y, probabilities),
        "fold_majority_baseline_accuracy": baseline_correct / len(y),
        "depth_3_tree_baseline_accuracy": shallow_tree_correct / len(y),
        "model_sha256": hashlib.sha256(model_path.read_bytes()).hexdigest(),
        "reload_predictions_match": True,
    }
    (args.output / "evaluation.json").write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
    print(json.dumps({"cases": len(y), "class_counts": report["class_counts"],
                      "out_of_fold": report["out_of_fold"],
                      "baseline_accuracy": report["fold_majority_baseline_accuracy"]}, indent=2))


if __name__ == "__main__":
    main()
