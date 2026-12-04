"""Fetch the on-device OCR model packages from the project's generic package registry into the Pages models directory.

usage: fetch_ocr_models_glitch.py <output dir>
Verifies size and SHA-256 against tool/ocr_models_v1_glitch.json (the catalog built by export_ocr_models_glitch.py).
"""
import hashlib
import json
import os
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REGISTRY = "https://codeflation.com/api/v4/projects/326/packages/generic/ocr-models/1"


def main(output):
    output.mkdir(parents=True, exist_ok=True)
    catalog = json.loads((ROOT / "tool/ocr_models_v1_glitch.json").read_text())
    for name, spec in catalog.items():
        target = output / f"{name}.zip"
        if not (target.is_file() and target.stat().st_size == spec["size"] and hashlib.sha256(target.read_bytes()).hexdigest() == spec["sha256"]):
            request = urllib.request.Request(f"{REGISTRY}/{name}.zip")
            token = os.environ.get("CI_JOB_TOKEN")
            if token:
                request.add_header("JOB-TOKEN", token)
            with urllib.request.urlopen(request, timeout=300) as response, target.open("wb") as out:
                while chunk := response.read(1 << 20):
                    out.write(chunk)
            if target.stat().st_size != spec["size"] or hashlib.sha256(target.read_bytes()).hexdigest() != spec["sha256"]:
                target.unlink()
                raise SystemExit(f"{name}.zip does not match the catalog")
        print(f"{target.name}: {target.stat().st_size} bytes")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
