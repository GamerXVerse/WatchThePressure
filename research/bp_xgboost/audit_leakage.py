"""Read-only diagnostic re-evaluation; never writes or replaces a model."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path

import duckdb
import numpy as np
from sklearn.metrics import balanced_accuracy_score, confusion_matrix
from sklearn.model_selection import StratifiedGroupKFold
from sklearn.tree import DecisionTreeClassifier, export_text
import xgboost as xgb

from train import CLASSES, FEATURES, FOLDS, PARAMS, SEED, STAGES, load_cases

ROOT = Path(__file__).resolve().parents[2]
ARTIFACT = ROOT / "research/bp_xgboost/artifacts/bp_stage_xgboost.json"
BUNDLE = ROOT / "WatchThePressure/Analytics/BPResearchModel.json"


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def feature_key(row):
    return tuple(None if np.isnan(value) else float(value) for value in row)


def score(y, predicted):
    return {
        "n": len(y),
        "correct": int(np.sum(y == predicted)),
        "accuracy": float(np.mean(y == predicted)) if len(y) else None,
        "balanced_accuracy": float(balanced_accuracy_score(y, predicted)) if len(np.unique(y)) == len(CLASSES) else None,
        "confusion_matrix": confusion_matrix(y, predicted, labels=range(len(CLASSES))).tolist() if len(y) else [],
    }


def evaluate(x, y, splits, groups, *, tree=False, truth=None):
    real = y if truth is None else truth
    preds = np.full(len(y), -1)
    folds = []
    for fit, test in splits:
        if np.intersect1d(groups[fit], groups[test]).size or np.any(preds[test] >= 0):
            raise RuntimeError("A test group crossed folds or was scored twice.")
        if len(np.unique(y[fit])) != len(CLASSES):
            raise RuntimeError("At least one class is absent from a training fold.")
        model = (DecisionTreeClassifier(max_depth=3, random_state=SEED) if tree
                 else xgb.XGBClassifier(**PARAMS))
        preds[test] = model.fit(x[fit], y[fit]).predict(x[test])
        folds.append({"train": len(fit), **score(real[test], preds[test])})
    used = preds >= 0
    return {"aggregate": score(real[used], preds[used]), "folds": folds}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("train", type=Path)
    parser.add_argument("validation", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    opts = parser.parse_args()
    paths = [opts.train, opts.validation]
    with duckdb.connect() as db:
        for i, path in enumerate(paths):
            db.read_parquet(str(path)).create_view(f"split{i}")
        fields = ", ".join(FEATURES)
        source = [db.execute(f"SELECT {fields}, stage FROM split{i}").fetchall() for i in range(2)]
        row_overlap = db.execute(
            "SELECT count(*) FROM (SELECT * FROM split0 INTERSECT SELECT * FROM split1)"
        ).fetchone()[0]
        columns = [row[0] for row in db.execute("DESCRIBE split0").fetchall()]
    train_rows, validation_rows = source
    seen_features = {r[:4] for r in train_rows}
    seen_pairs = {r[1:3] for r in train_rows}
    rows = {tuple(row) for row in train_rows + validation_rows}
    pair_labels = {}
    for row in rows:
        pair_labels.setdefault(row[1:3], set()).add(row[4])
    eligible_by_inputs = [
        row for row in rows if row[0] is not None and row[0] >= 18
        and all(v is not None and np.isfinite(v) for v in row[1:3])
    ]
    eligible_x, y, original_count, excluded = load_cases(paths)
    x = np.asarray(eligible_x, dtype=np.float32)
    eligible_train, train_y, *_ = load_cases(paths[:1])
    eligible_validation, validation_y, *_ = load_cases(paths[1:])
    original_model = xgb.XGBClassifier(**PARAMS).fit(eligible_train, train_y)
    original_predictions = original_model.predict(eligible_validation)
    eligible_training_float = {feature_key(row) for row in eligible_train.astype(np.float32)}
    unseen = np.array([feature_key(row) not in eligible_training_float
                       for row in eligible_validation.astype(np.float32)])
    _, pairs = np.unique(x[:, 1:3], axis=0, return_inverse=True)
    _, cells = np.unique(np.floor(x[:, 1:3] / 10), axis=0, return_inverse=True)

    def grouped(groups):
        return list(StratifiedGroupKFold(n_splits=FOLDS, shuffle=True, random_state=SEED)
                    .split(x, y, groups))

    exact = grouped(pairs)
    # The largest nearby-distance statistic is informative even on exact-pair-disjoint folds.
    nearest = []
    for fit, test in exact:
        distances = np.max(np.abs(x[test, None, 1:3] - x[None, fit, 1:3]), axis=-1)
        nearest.extend(distances.min(axis=1).tolist())
    nearest = np.array(nearest)

    experiments = {
        "grouped_all_features": evaluate(x, y, exact, pairs),
        "grouped_pressure_only": evaluate(x[:, 1:3], y, exact, pairs),
        "grouped_age_pulse_only": evaluate(x[:, [0, 3]], y, exact, pairs),
        "grouped_systolic_only": evaluate(x[:, [1]], y, exact, pairs),
        "grouped_diastolic_only": evaluate(x[:, [2]], y, exact, pairs),
        "grouped_missing_pulse_only": evaluate(np.isnan(x[:, [3]]).astype(float), y, exact, pairs),
        "grouped_pressure_only_depth_3_tree": evaluate(x[:, 1:3], y, exact, pairs, tree=True),
        "grouped_10mmHg_pressure_cells": evaluate(x, y, grouped(cells), cells),
        "grouped_systolic_values": evaluate(x, y, grouped(x[:, 1]), x[:, 1]),
        "grouped_diastolic_values": evaluate(x, y, grouped(x[:, 2]), x[:, 2]),
    }
    # Stress an unseen neighborhood. These bands are diagnostic, not clinical thresholds.
    boundary = ((x[:, 2] >= 57) & (x[:, 2] <= 63)) | ((x[:, 2] >= 77) & (x[:, 2] <= 83)) | ((x[:, 1] >= 127) & (x[:, 1] <= 133))
    experiments["held_out_boundary_bands"] = evaluate(x, y, [(np.flatnonzero(~boundary), np.flatnonzero(boundary))], pairs)
    shuffled = np.random.default_rng(SEED).permutation(y)
    experiments["grouped_shuffled_label_negative_control"] = evaluate(x, shuffled, exact, pairs)

    # Descriptive reverse engineering on the full data, not out-of-sample or clinical rules.
    rule = np.where(x[:, 2] < 60, 2, np.where((x[:, 1] >= 130) | (x[:, 2] >= 80), 1, 0))
    shallow = DecisionTreeClassifier(max_depth=3, random_state=SEED).fit(x[:, 1:3], y)
    booster = xgb.Booster()
    booster.load_model(ARTIFACT)
    bundle = json.loads(BUNDLE.read_text())
    learner = json.loads(ARTIFACT.read_text())["learner"]
    deployed = learner["gradient_booster"]["model"]
    export_matches = (
        bundle["sourceSHA256"] == sha(ARTIFACT)
        and bundle["formatVersion"] == 1
        and learner["objective"]["name"] == "multi:softprob"
        and bundle["features"] == FEATURES and bundle["classes"] == CLASSES
        and bundle["baseMargins"] == json.loads(learner["learner_model_param"]["base_score"])
        and len(bundle["trees"]) == len(deployed["trees"])
        and all(
            (tree["classIndex"], tree["left"], tree["right"], tree["features"], tree["values"], tree["missingLeft"])
            == (index, native["left_children"], native["right_children"], native["split_indices"], native["split_conditions"], native["default_left"])
            for tree, native, index in zip(bundle["trees"], deployed["trees"], deployed["tree_info"])
        )
    )
    counts = booster.get_score(importance_type="weight")
    report = {
        "source_columns": columns,
        "source_hashes": {p.name: sha(p) for p in paths},
        "raw_rows": [len(source[0]), len(source[1])],
        "raw_identical_full_rows_across_files": row_overlap,
        "validation_rows_repeating_all_features": sum(row[:4] in seen_features for row in validation_rows),
        "validation_rows_repeating_pressure_pair": sum(row[1:3] in seen_pairs for row in validation_rows),
        "validation_complete_pressure_pairs": sum(None not in row[1:3] for row in validation_rows),
        "distinct_numeric_inputs": original_count,
        "complete_pressure_pairs_with_conflicting_raw_stages": sum(None not in pair and len(labels) > 1 for pair, labels in pair_labels.items()),
        "source_label_filter_excluded_among_otherwise_eligible": dict(Counter(row[4] for row in eligible_by_inputs if STAGES[row[4]] is None)),
        "excluded_in_training_pipeline": excluded,
        "original_split_eligible_cases": {"train": len(train_y), "validation": len(validation_y)},
        "original_split_after_per_file_dedup": score(validation_y, original_predictions),
        "original_split_unseen_numeric_tuples_only": score(validation_y[unseen], original_predictions[unseen]),
        "original_split_unseen_pressure_pair_cases": sum(tuple(row[1:3]) not in seen_pairs for row in eligible_validation),
        "pair_disjoint_test_cases_with_train_pair_within_1mmHg_on_both_axes": int(np.sum(nearest <= 1)),
        "pair_disjoint_test_cases_with_train_pair_within_2mmHg_on_both_axes": int(np.sum(nearest <= 2)),
        "experiments": experiments,
        "descriptive_post_hoc_pressure_rule": score(y, rule),
        "descriptive_full_fit_depth_3_tree": export_text(shallow, feature_names=FEATURES[1:3]),
        "saved_model_split_counts_by_feature": {name: int(counts.get(f"f{i}", 0)) for i, name in enumerate(FEATURES)},
        "bundled_export_matches_saved_model": export_matches,
        "saved_model_sha256": sha(ARTIFACT),
    }
    if not export_matches:
        raise RuntimeError("Bundled export does not match saved booster.")
    opts.output.parent.mkdir(parents=True, exist_ok=True)
    opts.output.write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
    print(json.dumps({name: result["aggregate"] for name,result in experiments.items()}, indent=2))


if __name__ == "__main__":
    main()
