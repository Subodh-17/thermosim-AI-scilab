// Live inference benchmark: the same pretrained network on 1 thread and on several.

function b = ts_benchmark(case_id, dense, report)
    if argn(2) < 3 then report = []; end
    r = ts_request(case_id); two = ts_case(case_id).dim == 2;
    if two then r.nt = 21; if dense then r.nx = 75; r.ny = 75; r.nt = 31; end
    else r.nt = 101; if dense then r.nx = 201; r.nt = 201; end, end
    b = struct("case_id", case_id, "grid", [r.nx r.ny * two r.nt], "points", r.nx * max(1, r.ny * two) * r.nt, "threads", ts_cores(), ..
        "measurements", list());
    base = [];
    for m = ["seq_cpu" "thread_cpu"]
        r.backend = m; run = ts_run(r, report);
        if run.status <> "completed" then error(run.error); end
        s = max(1e-4, run.timing.solve - run.timing.load);
        if base == [] then base = struct("T", run.T, "s", s); end
        d = run.T - base.T;
        b.measurements($ + 1) = struct("backend", m, "simulation_id", run.simulation_id, "inference_compute_s", s, ..
            "model_load_elapsed_s", run.timing.load, "energy_audit_elapsed_s", run.timing.audit, "total_elapsed_s", run.timing.total, ..
            "speedup_vs_seq", base.s / s, "rel_l2_vs_seq", sqrt(sum(d.^2)) / (sqrt(sum(base.T.^2)) + 1e-12), "l_inf_vs_seq", max(abs(d)));
    end
endfunction
