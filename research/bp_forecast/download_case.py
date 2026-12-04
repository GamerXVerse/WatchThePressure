"""Fetch the pinned public VitalDB case and two tracks into a local directory."""
import argparse
import csv
import gzip
import io
import json
from pathlib import Path
from urllib.request import urlopen

BASE = "https://api.vitaldb.net/"
CASE_ID = "1"
TRACKS = {"systolic": "69128c2f14c14d5a74170946ea88e8d5d8ef0bfa",
          "diastolic": "22f7c87e40887e437db5e0f6bde5e3df254d79f5"}


def fetch(segment):
    with urlopen(BASE + segment, timeout=40) as response:
        return response.read()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    args.directory.mkdir(parents=True, exist_ok=True)
    rows = csv.DictReader(io.StringIO(gzip.decompress(fetch("cases")).decode("utf-8-sig")))
    row = next(r for r in rows if r["caseid"] == CASE_ID)
    case = dict(caseid=int(CASE_ID), age=float(row["age"]), height_cm=float(row["height"]),
                weight_kg=float(row["weight"]), **TRACKS)
    (args.directory / "selection.json").write_text(json.dumps(case) + "\n")
    for name, track in TRACKS.items():
        (args.directory / f"{name}.csv").write_bytes(fetch(track))


if __name__ == "__main__":
    main()
