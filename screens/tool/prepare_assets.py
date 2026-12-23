"""Refresh the Android model bundle and nine replay fixtures from repository outputs."""
import csv
import json
import shutil
from pathlib import Path

APP_DIR = Path(__file__).resolve().parents[1]
MODEL_DIR = APP_DIR.parent / "backend/model"
ARTIFACTS = MODEL_DIR / "artifacts_phone_black_box"
ASSETS = APP_DIR / "android/app/src/main/assets"


def main():
    config = json.loads((ARTIFACTS / "model_config.json").read_text())
    scaler = json.loads((ARTIFACTS / "scaler_params.json").read_text())
    features = config["input_features"]
    assert len(features) == 62 and scaler["features"] == features
    examples = {}
    with (MODEL_DIR / "dataset/master_dataset/test.csv").open() as source:
        for row in csv.DictReader(source):
            examples.setdefault(row["class_name"], {
                "id": row["sample_id"],
                "features": [float(row[field]) for field in features],
            })
    assert set(examples) == set(config["classes"].values())
    ASSETS.mkdir(parents=True, exist_ok=True)
    for filename in ("scaler_params.json", "driving_event_classifier.onnx"):
        shutil.copyfile(ARTIFACTS / filename, ASSETS / filename)
    for filename, data in (("replay.json", examples), ("classes.json", config["classes"])):
        (ASSETS / filename).write_text(json.dumps(data))


if __name__ == "__main__":
    main()
