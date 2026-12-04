"""Export the verified numeric, scalar-leaf booster and Python parity fixtures."""
import hashlib
import itertools
import json
from pathlib import Path

import numpy as np
import xgboost as xgb

ROOT = Path(__file__).resolve().parents[2]
MODEL = Path(__file__).with_name("artifacts") / "bp_stage_xgboost.json"


def export():
    source = MODEL.read_bytes()
    artifact = json.loads(source)
    learner = artifact["learner"]
    booster = learner["gradient_booster"]
    model = booster["model"]
    params = learner["learner_model_param"]
    feature_order = json.loads(learner["attributes"]["feature_order"])
    class_order = json.loads(learner["attributes"]["class_order"])
    if (artifact["version"][:2] != [3, 4] or learner["objective"]["name"] != "multi:softprob"
            or booster["name"] != "gbtree" or params["num_target"] != "1"
            or params["num_feature"] != "4" or params["num_class"] != "3"
            or model["gbtree_model_param"]["num_parallel_tree"] != "1"
            or feature_order != ["age", "systolic", "diastolic", "pulse"]
            or class_order != ["neither", "high", "low"]
            or len(model["tree_info"]) != len(model["trees"])):
        raise ValueError("Unsupported XGBoost model structure.")
    trees = []
    for class_index, tree in zip(model["tree_info"], model["trees"]):
        if (any(tree["split_type"]) or tree["tree_param"]["size_leaf_vector"] != "1"
                or tree["tree_param"]["num_deleted"] != "0"):
            raise ValueError("Only numeric splits and scalar leaves are supported.")
        trees.append(dict(classIndex=class_index, left=tree["left_children"],
                          right=tree["right_children"], features=tree["split_indices"],
                          values=tree["split_conditions"], missingLeft=tree["default_left"]))
    bundle = dict(formatVersion=1, features=feature_order, classes=class_order,
                  sourceSHA256=hashlib.sha256(source).hexdigest(),
                  baseMargins=json.loads(params["base_score"]), trees=trees)
    (ROOT / "WatchThePressure/Analytics/BPResearchModel.json").write_text(
        json.dumps(bundle, separators=(",", ":"), allow_nan=False) + "\n")

    cases = list(itertools.product([18, 45, 85], [85, 120, 130, 180],
                                   [59, 60, 79, 80, 121], [None, 75]))
    cases = [case for case in cases if case[1] > case[2]]
    reference = xgb.XGBClassifier(n_jobs=2)
    reference.load_model(MODEL)
    scores = reference.predict_proba(np.array(cases, dtype=np.float32))
    fixtures = [dict(features=case, probabilities=row.tolist()) for case, row in zip(cases, scores)]
    (ROOT / "WatchThePressureTests/BPResearchParity.json").write_text(
        json.dumps(fixtures, separators=(",", ":"), allow_nan=False) + "\n")
    print(f"Exported {len(trees)} trees and {len(fixtures)} reference predictions.")


if __name__ == "__main__":
    export()
