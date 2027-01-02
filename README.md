# THERMOSIM AI — Scilab version

Native Scilab port of [THERMOSIM AI](https://github.com/Subodh-17/THERMOSIM-AI): transient heat conduction in 1D and 2D, solved with physics-informed neural
networks and checked against analytical and Crank–Nicolson references. No Python, browser or server is needed to run it.

## Start

Needs Scilab 2026.1 (no toolboxes).

```powershell
git clone https://github.com/Subodh-17/thermosim-AI-scilab.git
```

In the Scilab console, with the folder you cloned into:

```scilab
exec("C:\path\to\thermosim-AI-scilab\thermosim.sce", -1)
```

Without the window, after `exec("loader.sce", -1)`:

```scilab
r = ts_request("Case-2B");               // case, grid, mode, solver, training options
run = ts_run(r);                         // run.T(node, time), run.energy, run.assess
[run, c] = ts_compare(run, "auto");      // c.metrics, c.T_ref
```

Finished runs are stored in `runs/`.

## What is better than the original

| | Original | Here |
|---|---|---|
| Relative L2 error, Case-0 | 4.7e-4 | 3.8e-6 |
| Case-1A | 2.0e-3 | 1.6e-6 |
| Case-1B | 2.9e-4 | 8.0e-7 |
| Case-1C | no trained network | 1.1e-5 |
| Case-2A | 8.9e-4 | 4.1e-5 |
| Case-2B | 3.4e-3 | 3.6e-4 |
| Custom problems | never validated | network trained on the spot and checked live |
| Reference where no formula exists | Crank–Nicolson | spectral solver, exact in time |
| Unknown properties from measurements | not possible | fitted, with 95 % range |

1D errors are those of the default grids; 2D errors are measured for both networks on 51×51×21 against the spectral solver.

- **High-Accuracy PINN** (mode `"pinn_newton"`, the default in the window): Gauss–Newton training with the exact start-up
  layer of every wall that jumps at t = 0. The six cases use bundled networks; a custom problem trains for about 15 s (1D)
  or 80 s (2D). Every run is compared with the spectral solution and with the first law, start-up included.
- **Spectral solver** (solver `"spectral"`): Chebyshev in space, exact in time. Use it when only the temperature is needed.
- **Find Properties**: fits conductivity, heat capacity, convection, wall temperature or flux to a CSV of sensor readings.
  The first line is the header `x,t,T` (1D) or `x,y,t,T` (2D). It refuses values the data cannot determine.

```scilab
r = ts_request("Case-1A"); r.mode = "pinn_newton"; run = ts_run(r); run.validation_label
p = ts_case("Case-1A"); M = ts_read_measurements(p, "sensors.csv");
f = ts_identify(p, ["k" "h_right"], M); [f.value f.ci]
```

Limits: where walls of different fixed temperature meet in a corner the solution jumps there; the network is several percent
off and the run is marked "Live Verification Failed" (use the spectral solver). The 95 % range covers sensor noise only, not
errors in the values assumed known. The bundled networks are retrained with `tools/train_accurate.sce`.

## What is in it

| Original | Here |
|---|---|
| Cases 0, 1A, 1B, 1C, 2A, 2B and custom problems | `macros/physics.sci` |
| Analytical series, Crank–Nicolson with Rannacher start | `macros/reference.sci` |
| HeatPINN / StepLiftedHeatPINN, Adam + L-BFGS training | `macros/pinn.sci` (hand-written derivatives) |
| XPINN domain decomposition | `macros/domain_decomp.sci` (function only: `ts_dd_train`) |
| Energy audit, eight-axis validation verdict | `macros/conservation.sci`, `macros/validation.sci` |
| Simulation manager, history, comparison, export | `macros/backend.sci` |
| Live and recorded benchmarks | `macros/benchmark.sci`, `data/recorded_benchmarks.json` (measured with the original PyTorch program) |
| Web workbench | `macros/gui.sci`, `macros/gui_results.sci`, `macros/gui_tools.sci` |
| Trained networks | `checkpoints/`, converted from the original `.pt` files; the new ones are in `checkpoints/accurate/` |
| — | `macros/newton.sci` (Gauss–Newton training, live verdict), `macros/identify.sci` (property fitting) |

## Differences from the original

- Not ported: web server and API, sign-in, database, cloud/hybrid workers, CUDA, DDP and multi-process training, float32 mode.
- Everything runs in double precision on the CPU. Results of the original trained networks (mode `"pinn_pretrained"`) agree with the original to its float32 rounding.
- L-BFGS is Scilab's `optim`, and random numbers differ, so a newly trained network is not identical to one trained in
  the original with the same seed. The average accuracy is similar.
- The live benchmark and the thread backends need Windows; on Linux they are refused with a message. Everything else runs on both.
- While a job runs, Scilab handles no other click: only the Cancel box responds; everything else waits for the job to end.

## Tests

```powershell
powershell -ExecutionPolicy Bypass -File tests\run_tests.ps1
```

GitHub runs them on every pull request: all of them on Linux, and all but the window test on Windows. It also runs two tools,
which need only Python (and Scilab for the second one):

```powershell
python tools\lint.py
python tools\coverage.py --scilab "'C:/Program Files/scilab-2026.1.0/bin/WScilex-cli.exe'"
```

`lint.py` finds functions that are never called, defined twice or not defined at all, unused values and overlong lines.
`coverage.py` counts which lines of `macros/` the tests run. On 2 January 2027 it was 91.6% on Windows. The least tested file is
`domain_decomp.sci` (40.6%): its training loop is only started briefly.

`tests/expected_original.json` holds the numbers and verdicts of the original backend. After a change in the original,
renew the inputs with its own Python (`<original>` is its folder):

```powershell
<original>\.venv\Scripts\python.exe tools\export_checkpoints.py <original>
<original>\.venv\Scripts\python.exe tools\expected_from_original.py <original>
```
