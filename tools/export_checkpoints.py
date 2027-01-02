"""Export the original project's trained weights and evidence files to JSON that Scilab can read.

Run with the original project's Python (needs torch):
    <original>/.venv/Scripts/python.exe tools/export_checkpoints.py <original project folder>
"""
import hashlib
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

import torch

src, here = Path(sys.argv[1]), Path(__file__).resolve().parent.parent
for case in ("Case-0", "Case-1A", "Case-1B", "Case-2A", "Case-2B"):
    cdir, out = src / "experiments/pinn/outputs" / case, here / "checkpoints" / case
    out.mkdir(parents=True, exist_ok=True)
    state = torch.load(cdir / "model.pt", map_location="cpu", weights_only=True)
    manifest = json.loads((cdir / "manifest.json").read_text("utf-8"))
    pre = "residual_net." if any(k.startswith("residual_net.") for k in state) else ""
    idx = sorted({int(k.split(".")[-2]) for k in state if k.startswith(pre + "net.")})
    doc = {
        "case_id": case,
        "activation": manifest["pinn_config"]["activation"],
        "source_checkpoint_sha256": hashlib.sha256((cdir / "model.pt").read_bytes()).hexdigest(),
        "source_dtype": str(state[f"{pre}net.0.weight"].dtype),
        "sizes": [state[f"{pre}net.0.weight"].shape[1]] + [state[f"{pre}net.{i}.weight"].shape[0] for i in idx],
        # layer by layer: W column-major, then b (Scilab's native order)
        "params": [v for i in idx for v in
                   state[f"{pre}net.{i}.weight"].double().T.reshape(-1).tolist() + state[f"{pre}net.{i}.bias"].double().tolist()],
        "lift": {k: float(state[k]) for k in ("fo_max", "delta_theta_step", "step_axis", "step_coord_tilde", "dist_sign")} if pre else None,
    }
    text = json.dumps(doc)
    (out / "weights.json").write_text(text, "utf-8")
    (out / "weights.sha256").write_text(hashlib.sha256(text.encode()).hexdigest(), "utf-8")
    for f in ("metrics.json", "manifest.json", "eval_manifest.json", "history.json"):
        shutil.copyfile(cdir / f, out / f)
    print(case, doc["sizes"], len(doc["params"]), "lift" if pre else "")

ts = subprocess.run(["git", "-C", str(src), "show", "HEAD:frontend/src/data/recordedBenchmarks.ts"], capture_output=True, check=True).stdout.decode("utf-8")
body = re.search(r"RECORDED_BENCHMARKS = (\{.*\}) as const", ts, re.DOTALL).group(1)
(here / "data/recorded_benchmarks.json").write_text(json.dumps(json.loads(body)), "utf-8")
