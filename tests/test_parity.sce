// Every number and verdict of the original backend on the same requests (expected_original.json) against this port.
exec(get_absolute_file_path("test_parity.sce") + "setup.sci", -1);
X = fromJSON(TS_ROOT + "tests/expected_original.json", "file");
ax = ["model_validation" "initial_condition_compliance" "boundary_condition_compliance" "pde_residual_compliance" ..
    "energy_conservation_compliance" "reference_comparison_quality" "configuration_validity" "execution_status"];
function same_verdict(a, b, what)
    v = []; for k = ax, v = [v a(k).status]; end
    L = b.limitations; if L <> [] then L = L(:); end
    same = a.overall_status == b.overall_status & a.overall_label == b.overall_label;
    check(same, what + " verdict: " + a.overall_label + " / " + b.overall_label);
    bad = find(v <> matrix(b.axes, 1, -1)); s = ""; if bad <> [] then s = strcat(ax(bad) + "=" + v(bad), ", "); end
    check(bad == [], what + " eight axes " + s);
    check(size(a.disclosed_limitations, "*") == size(L, "*"), msprintf("%s limitations %d / %d", what, ..
        size(a.disclosed_limitations, "*"), size(L, "*")));
endfunction
for i = 1:length(X)
    e = X(i);
    q = e.request; id = q.case_id;
    if id == [] then
        c = q.initial_temperature;
        amp = c.amplitude_k;
        cx = 0;
        sg = 0.05;
        if c.kind == "gaussian_hotspot" then
            cx = c.center_x_m;
            sg = c.sigma_m;
        end
        b = struct();
        for f = fieldnames(q.boundary_conditions)',
            z = q.boundary_conditions(f);
            if z.kind == "robin" then
                b(f) = ts_bc("robin", z.h, z.t_inf);
            else
                b(f) = ts_bc(z.kind, z.value);
            end,
        end
        r = ts_request("Case-1A"); Ly = []; if q.dimension == 2 then r = ts_request("Case-2A"); Ly = q.geometry.Ly; end
        r.custom = ts_custom(q.dimension, q.material.name, q.material.k, q.material.rho, q.material.cp, q.geometry.Lx, Ly, q.t_max, ..
            ts_ic_spec(c.kind, c.t0_k, amp, cx, 0, sg), b);
        id = "custom";
    else r = ts_request(id); end
    r.nx = q.nx; r.nt = q.nt; if isfield(q, "ny") then r.ny = q.ny; end
    if isfield(q, "execution_mode") then r.mode = q.execution_mode; end
    if isfield(q, "reference_solver") then r.solver = q.reference_solver; end
    n = msprintf("%s %s %dx%d", id, r.mode, r.nx, r.nt); mprintf("%s\n", n);
    run = ts_run(r); check(run.status == "completed", "completed " + run.error); if run.status <> "completed" then continue, end
    if r.mode <> "pinn_train" then same_verdict(run.assess, e.before, "before compare"); end
    [run, c] = ts_compare(run, "auto"); z = e.compare;
    if r.mode == "pinn_train" then // other random numbers, so only the level of accuracy can be compared
        mprintf("  relative L2 after 300 steps: %.3g here, %.3g original\n", c.metrics.relative_l2_delta_t, z.rel_l2);
        check(c.metrics.relative_l2_delta_t < 0.23, "training accuracy lies in the original''s range over seeds 42-47 (0.039 to 0.224)");
        same_verdict(c.assess, z.verdict, "after compare");
        continue
    end
    // The original predicts in float32 on the engine-native backend; that noise sets the tolerance.
    dT = max(run.T) - min(run.T); rt = 1e-9; at = 1e-9 * dT; if r.mode == "pinn_pretrained" then rt = 2e-3; at = 1e-5 * dT; end
    near(min(run.T), e.T_min, 1e-9, max(at, 1e-9), "T min"); near(max(run.T), e.T_max, 1e-9, max(at, 1e-9), "T max");
    near(run.energy.max_imbalance, e.max_imbalance, rt, 1e-5, "energy imbalance");
    near(run.energy.dU($), e.dU_final, rt, 1e-5 * run.energy.E_scale, "final dU");
    near(run.energy.Q($), e.Q_final, rt, 1e-5 * run.energy.E_scale, "final Q");
    check(run.energy.window_note == strsubst(e.window_note, ".0]", "]"), ..  // Python prints 1000 as 1000.0
         "energy window: " + run.energy.window_note);
    near(c.metrics.relative_l2_delta_t, z.rel_l2, rt, 1e-6, "relative L2");
    near(c.metrics.l_inf, z.l_inf, rt, max(at, 1e-9), "L_inf");
    near(c.metrics.rmse, z.rmse, rt, max(at, 1e-9), "RMSE");
    near(c.metrics.mae, z.mae, rt, max(at, 1e-9), "MAE");
    near(c.energy.primary_max_imbalance, z.primary_max_imbalance, rt, 1e-5, "imbalance of the run");
    near(c.energy.reference_max_imbalance, z.reference_max_imbalance, 1e-6, 1e-9, "imbalance of the reference");
    near(c.energy.delta_u_rel_diff_at_final, z.du_rel_diff, rt, 1e-5, "final dU difference");
    g = [];
    if typeof(c.coarse) == "st" then
        g = c.coarse.relative_l2_delta_t;
    end,
    near(g, z.coarse_rel_l2, rt, 1e-6, "coarse on-grid relative L2");
    // only the library name differs
    check(c.reference_config.reference_kind == z.kind, "reference kind " + c.reference_config.reference_kind + " / " + z.kind);
    solver = strsubst(strsubst(strsubst(z.reference_method, "splu, ", ""), "splu", "UMFPACK"), "solve_banded", "UMFPACK");
    check(c.reference_method == solver, "reference " + c.reference_method + " / " + z.reference_method);
    check(size(c.limitations, "*") == size(z.limitations, "*"), msprintf("limitations %d / %d", size(c.limitations, "*"), ..
        size(z.limitations, "*")));
    same_verdict(c.assess, z.verdict, "after compare");
    check(run.validation_status == e.job_status & run.validation_label == e.job_label, ..
        "job label: " + run.validation_label + " / " + e.job_label);
end
finish();
