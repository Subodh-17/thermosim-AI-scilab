"""Run the original project's backend and store its answers as tests/expected_original.json (used by tests/test_parity.sce).

    <original>/.venv/Scripts/python.exe tools/expected_from_original.py <original project folder>
Nothing is written to the original project.
"""

import json
import sys
import tempfile
import time
from pathlib import Path

sys.dont_write_bytecode = True
src, here = Path(sys.argv[1]), Path(__file__).resolve().parent.parent
sys.path.insert(0, str(src / "src"))
from thermosim.backend.core import BackendRuntime, BackendSettings
from thermosim.backend.schemas import CompareRequest, SimulationRunRequest
from thermosim.backend.services import SimulationManager

m = SimulationManager(BackendRuntime(BackendSettings(outputs_dir=src / "experiments/pinn/outputs", runs_dir=Path(tempfile.mkdtemp()))))
steel = {"name": "Steel", "k": 45.0, "rho": 7800.0, "cp": 480.0}
bc = lambda kind, **k: {"kind": kind, **k}
C1 = {
    "case_id": None,
    "execution_mode": "reference",
    "dimension": 1,
    "geometry": {"Lx": 0.25},
    "t_max": 800.0,
    "material": steel,
    "nx": 81,
    "nt": 61,
    "initial_temperature": {"kind": "gaussian_hotspot", "t0_k": 310.0, "amplitude_k": 60.0, "center_x_m": 0.1, "sigma_m": 0.04},
    "boundary_conditions": {"left": bc("dirichlet", value=360.0), "right": bc("robin", h=180.0, t_inf=295.0)},
}
C2 = {
    "case_id": None,
    "execution_mode": "reference",
    "dimension": 2,
    "geometry": {"Lx": 0.3, "Ly": 0.2},
    "t_max": 600.0,
    "material": steel,
    "nx": 41,
    "ny": 31,
    "nt": 41,
    "initial_temperature": {"kind": "sine", "t0_k": 320.0, "amplitude_k": 40.0},
    "boundary_conditions": {
        "left": bc("neumann", value=5000.0),
        "right": bc("dirichlet", value=320.0),
        "bottom": bc("robin", h=90.0, t_inf=300.0),
        "top": bc("neumann", value=0.0),
    },
}
runs = [{"case_id": c, "nx": 101, "nt": 21} for c in ("Case-0", "Case-1A", "Case-1B")]
runs += [{"case_id": c, "nx": 101, "nt": 21, "execution_mode": "reference"} for c in ("Case-0", "Case-1A", "Case-1B", "Case-1C")]
runs += [{"case_id": c, "nx": 51, "ny": 51, "nt": 21} for c in ("Case-2A", "Case-2B")]
runs += [
    {"case_id": "Case-2B", "nx": 51, "ny": 51, "nt": 21, "execution_mode": "reference"},
    {"case_id": "Case-1A", "nx": 101, "nt": 51},
    {"case_id": "Case-1A", "nx": 101, "nt": 201},
    {"case_id": "Case-2B", "nx": 41, "ny": 61, "nt": 31},
    {"case_id": "Case-2B", "nx": 21, "ny": 21, "nt": 401},
    {"case_id": "Case-1C", "nx": 101, "nt": 201, "execution_mode": "reference", "reference_solver": "crank_nicolson"},
    C1,
    C2,
    {
        "case_id": "Case-1B",
        "nx": 101,
        "nt": 21,
        "execution_mode": "pinn_train",
        "training_options": {"adam_steps": 300, "n_interior": 1024, "seed": 42},
    },
]
AX = [
    "model_validation",
    "initial_condition_compliance",
    "boundary_condition_compliance",
    "pde_residual_compliance",
    "energy_conservation_compliance",
    "reference_comparison_quality",
    "configuration_validity",
    "execution_status",
]


def verdict(a):
    return (
        None
        if a is None
        else {
            "overall_status": a.overall_status,
            "overall_label": a.overall_label,
            "limitations": a.disclosed_limitations or None,
            "axes": [getattr(a, k).status for k in AX],
            "labels": [getattr(a, k).label for k in AX],
        }
    )


out = []
for r in runs:
    req = SimulationRunRequest(device="cpu", **{"execution_mode": "pinn_pretrained", **r})
    sid = m.submit_simulation(req).simulation_id
    while (st := m.get_status(sid)).status not in ("completed", "failed", "cancelled"):
        time.sleep(0.02)
    assert st.status == "completed", st
    res = m.get_results(sid)
    before = verdict(res.metadata.validation_assessment)
    e = res.energy_metrics
    c = m.compare_with_reference(sid, CompareRequest())
    g = c.coarse_reference_comparison
    out.append(
        {
            "request": r,
            "T_min": res.temperature_field.temperature_min,
            "T_max": res.temperature_field.temperature_max,
            "max_imbalance": e.max_imbalance,
            "dU_final": e.delta_U_J[-1],
            "Q_final": e.Q_bdry_net_J[-1],
            "window_note": e.window_note,
            "before": before,
            "compare": {
                "reference_method": c.reference_method,
                "kind": c.reference_config["reference_kind"],
                "rel_l2": c.metrics.relative_l2_delta_t,
                "l_inf": c.metrics.l_inf,
                "rmse": c.metrics.rmse,
                "mae": c.metrics.mae,
                "primary_max_imbalance": c.energy_comparison.primary_max_imbalance,
                "reference_max_imbalance": c.energy_comparison.reference_max_imbalance,
                "du_rel_diff": c.energy_comparison.delta_u_rel_diff_at_final,
                "coarse_rel_l2": g.metrics.relative_l2_delta_t if g else None,
                "limitations": c.limitations or None,
                "verdict": verdict(c.validation_assessment),
            },
            "job_status": c.job_validation_status,
            "job_label": c.job_validation_label,
        }
    )
    print(r["case_id"], r.get("execution_mode", "pinn"), out[-1]["job_status"], c.metrics.relative_l2_delta_t, flush=True)
(here / "tests/expected_original.json").write_text(json.dumps(out, indent=1), "utf-8")
m.shutdown()
