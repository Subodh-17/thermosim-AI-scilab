// Canonical acceptance gates and the 8-axis scientific validation assessment.
// Missing evidence never counts as a pass.

function g = ts_gates(case_id)
    g = struct("rel_l2_max", 0.02, "eps_e_max", 0.01, "pde_max", 0.01, "bdry_flux_rmse_max", [], "ic_diag_warn", 2, "du_rel_diag_warn", ..
        0.02, "reference_only", %f);
    select case_id
    case "Case-0" then g.rel_l2_max = 0.01; g.ic_diag_warn = 0.05; // dimensionless case, |dT| = 1
    case "Case-1A" then
    case "Case-1B" then g.eps_e_max = 0.005; g.bdry_flux_rmse_max = 15; g.du_rel_diag_warn = []; // stored energy does not change
    case "Case-1C" then g.rel_l2_max = []; g.pde_max = []; g.reference_only = %t;
    case "Case-2A" then
    case "Case-2B" then g.rel_l2_max = 0.03; g.eps_e_max = 0.015;
    else // custom problems have no gates
        g = struct("rel_l2_max", [], "eps_e_max", [], "pde_max", [], "bdry_flux_rmse_max", [], "ic_diag_warn", 2, "du_rel_diag_warn", ..
            [], "reference_only", %f);
    end
endfunction

function d = ts_metric_definitions()
    d = struct("relative_l2_delta_t", ..
        "||T_pred - T_ref||_2 / ||T_ref - T_base||_2 (relative L2 error over temperature excursion Delta T)", "relative_l2_abs", ..
        "||T_pred - T_ref||_2 / ||T_ref||_2 (relative L2 error over absolute temperature magnitude)", "rmse", ..
        "sqrt(mean((T_pred - T_ref)^2)) over evaluation grid", "mae", "mean(|T_pred - T_ref|) over evaluation grid", "l_inf", ..
        "max(|T_pred - T_ref|) pointwise worst-case absolute error", "max_energy_imbalance", ..
        "max_t |Delta U(t) - Q_net(t)| / max(|Delta U(t)|, 0.01 * E_scale) via composite Simpson quadrature (post-step window on step-Dirichlet cases per ADR-020)");
endfunction

function r = ts_validated_grid(p)
    // [nx ny nt] the canonical evidence was audited on; ny = 0 in 1D.
    r = [101 0 201]; if p.dim == 2 then r = [101 101 101]; end
endfunction

function s = ts_grid_text(nx, ny, nt)
    s = msprintf("%dx%d", nx, nt);
    if ny > 0 then s = msprintf("%dx%dx%d", nx, ny, nt); end
endfunction

function tf = ts_authoritative(kind)
    tf = or(kind == ["spectral_exact" "analytical_exact" "validated_benchmark_exact" "validated_benchmark_subgrid" ..
        "validated_benchmark_interpolated"]);
endfunction

function v = ts_num(x)
    // A finite real scalar, else [].
    v = [];
    if type(x) == 1 & size(x, "*") == 1 then
        if isreal(x) & ~isnan(x) & ~isinf(x) then v = x; end
    end
endfunction

function v = ts_get(s, varargin)
    // Nested field of a parsed JSON document, [] when anything on the way is missing.
    v = s;
    for k = varargin
        if typeof(v) <> "st" then v = []; return, end
        if ~isfield(v, k) then v = []; return, end
        v = v(k);
    end
endfunction

function a = ts_axis(status, label, summary, scope, value, limit, unit)
    if argn(2) < 7 then unit = ""; end
    if argn(2) < 6 then limit = []; end
    if argn(2) < 5 then value = []; end
    a = struct("status", status, "label", label, "summary", summary, "evidence_scope", scope, "measured_value", value, "threshold", ..
        limit, "units", unit);
endfunction

function [st, val, why] = ts_energy_refinement(ec)
    // Independent check of the Nt = 201 versus 401 refinement evidence: "ok", "fail" or "insufficient_evidence".
    st = "insufficient_evidence"; val = []; why = "";
    if typeof(ec) <> "st" then why = "missing/invalid energy_convergence object"; return, end
    flag = ts_get(ec, "converged");
    if type(flag) <> 4 then why = "missing/non-boolean energy_convergence.converged flag"; return, end
    if ~flag then
        st = "fail"; val = ts_num(ts_get(ec, "gated_value"));
        why = "Canonical energy_convergence.converged is False; refinement convergence gate failed."; return
    end
    for f = ["rel_tol" "abs_tol"]
        cap = 0.1; if f == "abs_tol" then cap = 1e-3; end
        if isfield(ec, f) then
            v = ts_num(ec(f)); bad = v == []; if ~bad then bad = v < 0 | v > cap + 1e-12; end
            if bad then why = msprintf("energy_convergence.%s violates ADR-020 cap %g.", f, cap); return, end
        end
    end
    lv = ts_get(ec, "nt_levels"); im = ts_get(ec, "max_imbalance");
    ok = type(lv) == 1 & length(lv) >= 2;
    if ok then ok = and(lv == round(lv)) & and(diff(lv(:)) > 0) & or(lv == 201) & lv($) == 401; end
    if ~ok then
        why = "missing/unverified 201-vs-401 temporal refinement (strictly increasing nt_levels with 201 and finest level 401 required)";
        return,
    end
    if type(im) <> 1 | length(im) <> length(lv) then
        why = "missing/mismatched energy_convergence.max_imbalance per-level results";
        return,
    end
    if or(isnan(im)) | or(isinf(im)) | or(im < 0) then why = "non-finite or negative value in energy_convergence.max_imbalance"; return, end
    v2 = im(find(lv == 201)); v4 = im($); g = ts_num(ts_get(ec, "gated_value")); bad = g == [];
    if ~bad then bad = abs(g - v4) > max(1e-12 * v4, 1e-15); end
    if bad then why = "energy_convergence.gated_value is missing or does not match the Nt=401 max_imbalance"; return, end
    val = v4; lim = max(0.1 * v4, 1e-3); ch = abs(v4 - v2);
    if ch > lim then
        st = "fail";
        why = msprintf("Nt=201 vs Nt=401 energy refinement disagreed: |%.4f%% - %.4f%%| = %.4f pp > max(10%% rel, 0.1 pp) = %.4f pp.", ..
            v4 * 100, v2 * 100, ch * 100, lim * 100);
        return
    end
    st = "ok";
endfunction

function a = ts_assess_input(p, canonical, mode_, status, nx, ny, nt)
    // Inputs of ts_assess; live values stay [] when they were not measured.
    a = struct("case_id", p.case_id, "canonical", canonical, "mode", mode_, "status", status, "nx", nx, "ny", ny, "nt", nt, "val", ..
        ts_validated_grid(p), "unit", ts_units(p).temp, "metrics", [], "ic", [], "eps", [], "pde", [], "bc", [], "cmp", [], "du", [], ..
        "evidence_error", "", "ref_kind", "", "cmp_kind", "");
endfunction

function [r, sci_ok] = ts_assess(a)
    // a: see ts_assess_input. sci_ok is true only for a canonical PINN whose evidence is complete and passing.
    g = ts_gates(a.case_id); u = a.unit; lim = []; failed = %f; sci_ok = %f;
    here = ts_grid_text(a.nx, a.ny, a.nt);
    at_val = a.canonical & and([a.nx a.ny a.nt] == a.val);
    pinn = a.canonical & a.mode == "pinn_pretrained" & ~g.reference_only;
    ref = a.canonical & a.mode == "reference";
    ev = a.evidence_error; hist = typeof(a.metrics) == "st" & ev == ""; M = []; if hist then M = a.metrics; end
    done = a.status == "completed"; Status = convstr(part(a.status, 1), "u") + part(a.status, 2:$);

    // 1. Configuration
    if ~a.canonical then
        cfg = ts_axis("unvalidated", "Custom Configuration (Unvalidated)", ..
            "Physical parameters or BCs differ from canonical presets; benchmark gates do not apply.", "current_run");
    elseif g.reference_only then
        cfg = ts_axis("pass", "Canonical Reference-Only Preset", ..
            a.case_id + " matches canonical reference specification (no canonical PINN checkpoint).", "current_run");
    elseif ref then
        cfg = ts_axis("pass", "Canonical Preset (Reference Mode)", ..
            a.case_id + " matches canonical physical specification (evaluated with reference solver).", "current_run");
    else
        s = " (preview grid " + here + ")."; if at_val then s = " at validated grid resolution."; end
        cfg = ts_axis("pass", "Canonical Preset (Locked)", a.case_id + " matches canonical physical specification" + s, "current_run");
    end

    // 2. Execution
    select a.status
    case "completed" then
        ex = ts_axis("pass", "Execution: Completed", "Simulation backend status is ''completed''.", "current_run");
    case "not_started" then
        ex = ts_axis("not_run", "Preset Ready (Not Executed)", "Canonical preset catalog inspection (no live simulation job executed).", ..
            "none");
    else
        if or(a.status == ["failed" "cancelled"]) then
            failed = %t;
            ex = ts_axis("fail", "Execution: " + Status, "Simulation backend status is ''" + a.status + "''.", "current_run");
        else
            ex = ts_axis("warning", "Execution: " + Status, "Simulation backend status is ''" + a.status + ..
                "''; validation awaits completion.", "current_run");
        end
    end
    if pinn & ~at_val & a.status <> "not_started" then
        lim = [lim; "Executed at preview grid (" + here + "); historical canonical gates were audited at " + ..
            ts_grid_text(a.val(1), a.val(2), a.val(3)) + "."];
    elseif ref & done & a.ref_kind == "coarse_on_grid_cn" then
        lim = [lim; "Coarse/on-grid Crank-Nicolson discretization (" + here + ..
            "): numerical discretization accuracy differs from analytical/validated canonical benchmark."];
    end

    // 3. Initial condition
    w = g.ic_diag_warn; v = ts_num(a.ic); W = msprintf("%g %s", w, u);
    if a.ic <> [] & v == [] then
        failed = %t; lim = [lim; "Live simulation produced non-finite values at t=0."];
        ic = ts_axis("fail", "IC Non-Finite Error", "Live t=0 initial-condition field contains non-finite (NaN/Inf) values.", ..
            "current_run", [], w, u);
    elseif v <> [] then
        if v > w then
            if a.mode == "reference" then
                ic = ts_axis("warning", "IC Discrete Notice", msprintf("Measured t=0 reference grid delta is %.3f %s (> %s).", v, u, W), ..
                    "current_run", v, w, u);
            elseif a.case_id == "Case-1A" & pinn & v <= 15 then
                ic = ts_axis("warning", "IC Corner Limitation", ..
                    msprintf("Worst t=0 error is %.2f %s (localized at incompatible IC/Robin corner; diagnostic threshold %s).", v, u, ..
                    W), "current_run", v, w, u);
                lim = [lim; msprintf("Initial-condition corner discrepancy: max |T(x,0) - T0| = %.2f %s (diagnostic threshold %s).", v, ..
                    u, W)];
            elseif pinn then
                failed = %t;
                ic = ts_axis("fail", "IC Threshold Exceeded", msprintf("Worst t=0 error is %.3f %s (exceeds %s diagnostic threshold).", ..
                    v, u, W), "current_run", v, w, u);
                lim = [lim; msprintf("Initial-condition failure: max |T(t=0) - T0| = %.3f %s (> %s).", v, u, W)];
            else
                ic = ts_axis("warning", "IC Diagnostic Warning", ..
                    msprintf("Worst t=0 error is %.3f %s (exceeds %s diagnostic threshold).", v, u, W), "current_run", v, w, u);
            end
        elseif a.case_id == "Case-2B" & a.mode <> "reference" & v > 0.5 then
            ic = ts_axis("pass_with_limitations", "IC Within Bounds (Startup Smoothing)", ..
                msprintf("Peak t=0 hotspot/step-corner error is %.3f %s (<= %s).", v, u, W), "current_run", v, w, u);
            lim = [lim; msprintf("Case-2B initial-condition hotspot/wall smoothing L_inf = %.3f %s.", v, u)];
        else
            s = "unvalidated"; if a.canonical | a.mode == "reference" then s = "pass"; end
            ic = ts_axis(s, "IC Compliant", msprintf("Initial-condition L_inf error is %.4f %s.", v, u), "current_run", v, w, u);
        end
    else
        // Not measured live: fall back to the recorded evidence, never mixing up RMSE and L_inf.
        kind = "none"; h = ts_num(ts_get(M, "ic_linf_K")); if h <> [] then kind = "ic_linf"; end
        if kind == "none" & a.case_id == "Case-1A" then h = ts_num(ts_get(M, "l_inf")); if h <> [] then kind = "global_linf_proxy"; end, end
        if kind == "none" then
            r0 = ts_get(M, "temporal_rmse_start_mid_end");
            if type(r0) == 1 & r0 <> [] then h = ts_num(r0(1)); if h <> [] then kind = "t0_rmse"; end, end
        end
        if kind == "global_linf_proxy" & pinn then
            if h > 15 then
                failed = %t;
                ic = ts_axis("fail", "Historical L_inf Proxy Exceeded", ..
                    msprintf("Historical global L_inf proxy is %.2f %s (> 15.0 %s).", h, u, u), "historical_canonical", h, w, u);
            else
                ic = ts_axis("warning", msprintf("Historical Global L_inf Proxy (%.2f %s)", h, u), ..
                    msprintf("Historical metrics.json global L_inf proxy = %.2f %s (localized at t=0 corner; true live L_inf evaluated on execution).", h, u), "historical_canonical", h, w, u);
                lim = [lim; msprintf("Initial-condition corner discrepancy (historical global L_inf proxy): %.2f %s (diagnostic threshold %s).", h, u, W)];
            end
        elseif a.status == "not_started" & pinn then
            if kind == "t0_rmse" then
                ic = ts_axis("not_run", "Live t=0 L_inf Pending (Hist RMSE Available)", ..
                    msprintf("Historical t=0 RMSE diagnostic = %.4f %s; true pointwise L_inf is measured on job execution.", h, u), ..
                    "historical_canonical", h, [], u);
            elseif kind == "ic_linf" then
                ic = ts_axis("not_run", "Live t=0 L_inf Pending (Hist L_inf Available)", ..
                    msprintf("Historical t=0 L_inf diagnostic = %.4f %s; true pointwise L_inf is measured on job execution.", h, u), ..
                    "historical_canonical", h, w, u);
            else
                ic = ts_axis("not_run", "Live t=0 L_inf Pending", "True pointwise t=0 L_inf is measured on job execution.", "none", [], ..
                    w, u);
            end
        elseif pinn & done then
            ic = ts_axis("insufficient_evidence", "IC Evidence Unavailable", ..
                "Run-time initial-condition L_inf error was not measured on this completed run.", "none", [], w, u);
        else
            s = "unvalidated"; if a.canonical then s = "not_run"; end
            ic = ts_axis(s, "IC Not Evaluated", "Run-time initial-condition check was not provided.", "none");
        end
    end

    // 4. Boundary conditions
    v = ts_num(a.bc);
    if a.bc <> [] & v == [] then
        failed = %t;
        bc = ts_axis("fail", "BC Non-Finite Error", "Live held-out boundary residual is non-finite (NaN/Inf).", "current_run");
    elseif a.mode == "reference" then
        s = "unvalidated"; if a.canonical then s = "pass"; end
        bc = ts_axis(s, "BCs Enforced (Reference Solver)", ..
            "Boundary conditions enforced directly by analytical series or Crank-Nicolson discretization.", "current_run");
    elseif pinn then
        res = ts_num(ts_get(M, "heldout_residuals", "bc")); fl = g.bdry_flux_rmse_max;
        fx = []; missing = %f;
        if fl <> [] then
            for f = ["left" "right"]
                q = ts_num(ts_get(M, "boundary_flux_rmse", f)); if q == [] then missing = %t; else fx = [fx q]; end
            end
        end
        over = %f; if fl <> [] & fx <> [] then over = max(fx) > fl; end
        if over then
            failed = %t;
            bc = ts_axis("fail", "BC Flux Gate Failed", msprintf("Canonical boundary flux RMSE %.2f exceeds gate %.1f.", max(fx), fl), ..
                "historical_canonical", max(fx), fl);
        elseif ev <> "" | res == [] | missing then
            s = ev; if s == "" then s = "missing heldout_residuals.bc"; if missing then s = "missing boundary_flux_rmse faces"; end, end
            bc = ts_axis("insufficient_evidence", "BC Evidence Unavailable", ..
                "Canonical boundary evidence incomplete (" + s + "); cannot verify compliance.", "none");
        elseif or(a.case_id == ["Case-1A" "Case-2B"]) then
            bc = ts_axis("pass_with_limitations", "BC Evidence Present (Step/Flux Caveat)", ..
                msprintf("Diagnostic held-out BC residual = %.2e; boundary flux RMSE reflects t=0 step singularity corners.", res), ..
                "historical_canonical", res);
        else
            s = ""; if fl <> [] then s = msprintf(", max flux RMSE = %.2f (<= %.1f)", max(fx), fl); end
            bc = ts_axis("pass", "BC Evidence Present (Diagnostic)", msprintf("Canonical held-out BC residual = %.2e%s.", res, s), ..
                "historical_canonical", res, fl);
        end
    elseif v <> [] then
        bc = ts_axis("unvalidated", "BCs Unvalidated (On-Demand)", ..
            msprintf("On-demand held-out BC residual = %.2e (no canonical gate).", v), "current_run", v);
    else
        bc = ts_axis("unvalidated", "BCs Unvalidated (On-Demand)", ..
            "On-demand training boundary residuals are not gated against canonical benchmarks.", "none");
    end

    // 5. PDE residual
    v = ts_num(a.pde); pl = g.pde_max;
    if a.pde <> [] & v == [] then
        failed = %t;
        pde = ts_axis("fail", "PDE Non-Finite Error", "Live held-out PDE residual is non-finite (NaN/Inf).", "current_run", [], pl);
    elseif a.mode == "reference" then
        pde = ts_axis("not_applicable", "PDE Residual N/A (Reference)", ..
            "Analytical/FDM reference solvers do not evaluate neural PDE residuals.", "current_run");
    elseif pinn then
        h = ts_num(ts_get(M, "heldout_residuals", "pde")); bad = %f; if h <> [] then bad = ~(h < pl); end
        if bad then
            failed = %t;
            pde = ts_axis("fail", "PDE Gate Failed", msprintf("Canonical held-out PDE residual %.3e >= %g.", h, pl), ..
                "historical_canonical", h, pl);
        elseif ev <> "" | h == [] then
            s = ev; if s == "" then s = "missing/null heldout_residuals.pde"; end
            pde = ts_axis("insufficient_evidence", "PDE Evidence Unavailable", ..
                "Canonical held-out PDE residual unavailable (" + s + ").", "none", [], pl);
        else
            pde = ts_axis("pass", "PDE Residual Compliant", msprintf("Historical canonical held-out Sobol PDE residual = %.3e (< %g).", ..
                h, pl), "historical_canonical", h, pl);
        end
    elseif v <> [] then
        s = "unvalidated"; if pl <> [] then if v >= pl then s = "warning"; end, end
        pde = ts_axis(s, "On-Demand PDE Residual", msprintf("Live held-out PDE residual = %.3e (unvalidated bounded training).", v), ..
            "current_run", v, pl);
    else
        pde = ts_axis("unvalidated", "On-Demand PDE Residual", "On-demand training PDE residual not evaluated on held-out grid.", ..
            "none", [], pl);
    end

    // 6. Energy conservation
    e = ts_num(a.eps); du = ts_num(a.du); el = g.eps_e_max; dl = g.du_rel_diag_warn;
    if (a.eps <> [] & e == []) | (a.du <> [] & du == []) then
        failed = %t;
        en = ts_axis("fail", "Energy Non-Finite Error", "Live energy conservation audit produced non-finite (NaN/Inf) values.", ..
            "current_run", [], el, "ratio");
    elseif ref | (a.canonical & g.reference_only) then
        if e <> [] then
            en = ts_axis("not_applicable", "Reference Energy Audit (Informational)", ..
                msprintf("Measured on-grid Simpson energy imbalance = %.3f%% (PINN surrogate gate %.2f%% does not apply to reference solver).", e * 100, el * 100), "current_run", e, [], "ratio");
        else
            en = ts_axis("not_run", "Reference Energy Audit Not Run", "On-grid Simpson energy audit was not computed.", "none", [], [], ..
                "ratio");
        end
    elseif pinn then
        raw = ts_num(ts_get(M, "energy_convergence", "gated_value"));
        if ev == "" then [rs, rv, why] = ts_energy_refinement(ts_get(M, "energy_convergence"));
        else rs = "insufficient_evidence"; rv = []; why = ev; end
        h = []; if rs == "ok" then h = rv; end
        rawdu = ts_get(M, "delta_u_vs_ref_max_rel"); hdu = ts_num(rawdu);
        baddu = hist & hdu == [] & (dl <> [] | rawdu <> []);
        livefail = %f; if e <> [] & at_val then livefail = e > el; end
        histfail = %f; if raw <> [] then histfail = raw > el; end
        off = %f; if ~at_val & e <> [] then off = e > el; end
        D = max([du hdu 0]); caveat = %f; if dl <> [] then caveat = D > dl; end
        if rs == "fail" then
            failed = %t;
            en = ts_axis("fail", "Energy Convergence Failed", why, "historical_canonical", rv, el, "ratio");
        elseif livefail | histfail then
            failed = %t; b = raw; sc = "historical_canonical"; if livefail then b = e; sc = "current_run"; end
            en = ts_axis("fail", "Energy Gate Failed", msprintf("Energy imbalance %.3f%% exceeds gate %.2f%%.", b * 100, el * 100), sc, ..
                b, el, "ratio");
        elseif h == [] then
            sc = "none"; s = "Canonical 201-vs-401 converged energy conservation evidence is unavailable (" + why + ").";
            if e <> [] then
                sc = "current_run";
                s = msprintf("Run on-grid imbalance = %.3f%%, but canonical 201-vs-401 refinement evidence is unavailable (%s).", ..
                    e * 100, why);
            end
            en = ts_axis("insufficient_evidence", "Energy Evidence Unavailable", s, sc, e, el, "ratio");
        elseif baddu then
            sc = "none"; if e <> [] then sc = "current_run"; end
            en = ts_axis("insufficient_evidence", "Delta-U Baseline Unavailable", ..
                "Required canonical delta_u_vs_ref_max_rel baseline is missing, null, or non-finite; stored-energy consistency cannot be verified.", sc, e, el, "ratio");
        elseif off then
            en = ts_axis("warning", "Off-Grid Energy Imbalance Elevated", ..
                msprintf("Coarse/preview grid imbalance = %.3f%% exceeds canonical %.2f%% threshold (due to coarse quadrature grid).", ..
                e * 100, el * 100), "hybrid", e, el, "ratio");
            lim = [lim; msprintf("Off-grid preview Simpson imbalance is %.3f%% (> %.2f%% canonical gate evaluated on refined grid).", ..
                e * 100, el * 100)];
        elseif caveat then
            s = []; if du <> [] then s = msprintf("live max-over-time |Delta U - Delta U_ref| = %.2f%%", du * 100); end
            if hdu <> [] then s = [s msprintf("canonical baseline peak = %.2f%%", hdu * 100)]; end
            lim = [lim; msprintf("Early-window stored-energy discrepancy vs reference reaches %.2f%% (diagnostic warning threshold %.1f%%; %s).", D * 100, dl * 100, strcat(s, "; "))];
            b = h; sc = "historical_canonical"; if e <> [] then b = e; sc = "hybrid"; end
            en = ts_axis("pass_with_limitations", "Energy Gate Passed (Delta U Caveat)", ..
                msprintf("Run imbalance = %.3f%% <= %.2f%% (historical Nt=401: %.3f%%); |Delta U - Delta U_ref| peaks at %.2f%%.", ..
                b * 100, el * 100, h * 100, D * 100), sc, b, el, "ratio");
        elseif e <> [] then
            s = "pass"; sc = "current_run"; if ~at_val then s = "pass_with_limitations"; sc = "hybrid"; end
            en = ts_axis(s, "Energy Conservation Compliant", ..
                msprintf("Run imbalance = %.3f%% on requested grid (canonical Nt=401: %.3f%%) <= %.2f%%.", e * 100, h * 100, el * 100), ..
                sc, e, el, "ratio");
        else
            en = ts_axis("pass", "Energy Conservation Compliant", ..
                msprintf("Canonical converged imbalance (Nt=401) = %.3f%% <= %.2f%%.", h * 100, el * 100), "historical_canonical", h, ..
                el, "ratio");
        end
    elseif e <> [] then
        en = ts_axis("unvalidated", "Unvalidated Energy Audit", ..
            msprintf("Measured on-grid imbalance = %.3f%% (custom/on-demand run; no canonical gate).", e * 100), "current_run", e, [], ..
            "ratio");
    else
        en = ts_axis("unvalidated", "Unvalidated Energy Audit", "Energy imbalance was not measured (custom/on-demand run).", "none", [], ..
            [], "ratio");
    end

    // 7. Reference comparison
    rl = g.rel_l2_max; v = ts_num(a.cmp); h = ts_num(ts_get(M, "relative_l2_delta_t"));
    K = a.cmp_kind; if K == "" then K = a.ref_kind; end, if K == "" then K = "analytical_exact"; end
    histbad = %f; if h <> [] & rl <> [] then histbad = h > rl; end
    if a.cmp <> [] & v == [] then
        failed = %t;
        cm = ts_axis("fail", "Comparison Non-Finite Error", ..
            "Live reference comparison produced non-finite (NaN/Inf) relative L2 error.", "current_run", [], rl, "ratio");
    elseif v <> [] then
        if ref | g.reference_only then
            cm = ts_axis("not_applicable", "Reference Discretization Parity", ..
                msprintf("Reference-vs-reference relative L2 = %.4f%% (%s; PINN surrogate gates do not apply).", v * 100, K), ..
                "current_run", v, [], "ratio");
        elseif ~a.canonical | a.mode == "pinn_train" then
            cm = ts_axis("unvalidated", "Custom / On-Demand Parity", ..
                msprintf("Live comparison relative L2 = %.3f%% (%s; exploratory metric, no canonical acceptance gate).", v * 100, K), ..
                "current_run", v, [], "ratio");
        elseif K == "coarse_on_grid_cn" then
            cm = ts_axis("warning", "Coarse On-Grid CN Parity (Not Validated Benchmark)", ..
                msprintf("On-grid Crank-Nicolson comparison relative L2 = %.3f%% includes coarse CN discretization error and is not the validated canonical benchmark.", v * 100), "current_run", v, rl, "ratio");
            lim = [lim; msprintf("Reference comparison used coarse on-grid Crank-Nicolson (rel L2 = %.3f%%), not analytical/validated benchmark truth.", v * 100)];
        elseif K == "non_authoritative_high_nt_cn" then
            cm = ts_axis("warning", "Non-Authoritative High-Nt CN (Unaudited nt > 201)", ..
                msprintf("Comparison at nt > 201 (%s, relative L2 = %.4f%%) exceeds canonical 101x101x201 (dt=5.0s) methodology and is non-authoritative.", K, v * 100), "current_run", v, rl, "ratio");
            lim = [lim; msprintf("High-Nt comparison (%s, rel L2 = %.4f%%) exceeds the canonical 101x101x201 (dt=5.0s) validated methodology (temporal upsampling across the t=0 wall step is avoided); verdict is informational/non-authoritative only.", K, v * 100)];
        elseif v > rl then
            failed = %t;
            cm = ts_axis("fail", "Reference Accuracy Gate Failed", ..
                msprintf("Live comparison relative L2 %.3f%% (%s) exceeds canonical threshold %.2f%%.", v * 100, K, rl * 100), ..
                "current_run", v, rl, "ratio");
        elseif histbad then
            failed = %t;
            cm = ts_axis("fail", "Canonical Accuracy Gate Failed", ..
                msprintf("Historical canonical relative L2 %.3f%% exceeds threshold %.2f%%.", h * 100, rl * 100), ..
                "historical_canonical", h, rl, "ratio");
        elseif K == "validated_benchmark_interpolated" then
            cm = ts_axis("pass_with_limitations", "Validated Ref Parity (Interpolated)", ..
                msprintf("Live comparison against interpolated 101x101x201 validated reference yields relative L2 = %.4f%%.", v * 100), ..
                "current_run", v, rl, "ratio");
        else
            cm = ts_axis("pass", "Reference Comparison Compliant", ..
                msprintf("Live comparison against authoritative reference (%s) yields relative L2 = %.4f%%.", K, v * 100), ..
                "current_run", v, rl, "ratio");
        end
    elseif pinn then
        if histbad then
            failed = %t;
            cm = ts_axis("fail", "Canonical Accuracy Gate Failed", ..
                msprintf("Historical canonical relative L2 %.3f%% exceeds threshold %.2f%%.", h * 100, rl * 100), ..
                "historical_canonical", h, rl, "ratio");
        elseif ev <> "" | h == [] then
            s = ev; if s == "" then s = "missing/null relative_l2_delta_t"; end
            cm = ts_axis("insufficient_evidence", "Accuracy Baseline Unavailable", ..
                "Canonical baseline relative L2 evidence unavailable (" + s + ").", "none", [], rl, "ratio");
        else
            cm = ts_axis("pass", "Canonical Baseline Verified (Live Pending)", ..
                msprintf("Historical canonical relative L2 = %.4f%% (<= %.2f%%); live run-level compare not yet triggered.", h * 100, ..
                rl * 100), "historical_canonical", h, rl, "ratio");
        end
    else
        cm = ts_axis("not_run", "Comparison Not Run", ..
            "Execute Reference Comparison to compute pointwise accuracy against reference solver.", "none");
    end

    // 8. Overall verdict
    scope = "historical_canonical"; if done then scope = "hybrid"; end
    coarse = a.ref_kind == "coarse_on_grid_cn";
    if or(a.status == ["queued" "running"]) then
        ov = "pending"; ol = "Pending Execution Completion";
        md = ts_axis("not_run", "Validation Pending Execution", ..
            "Scientific validation is evaluated only after simulation execution completes.", "none");
    elseif or(a.status == ["failed" "cancelled"]) then
        ov = "fail"; ol = "Not Validated (Execution " + Status + ")";
        md = ts_axis("fail", "Execution " + Status, "Simulation ended with status ''" + a.status + ..
            "''; incomplete or failed runs are never validated.", "current_run");
    elseif ~a.canonical | a.mode == "pinn_train" then
        ov = "unvalidated"; ol = "Unvalidated Custom / On-Demand";
        md = ts_axis("unvalidated", "Unvalidated Model Run", ..
            "Custom physical specification or bounded on-demand training is not canonically validated.", "current_run");
    elseif failed then
        ov = "fail"; ol = "Canonical Validation Failed";
        md = ts_axis("fail", "Model Validation Failed", ..
            "One or more required canonical acceptance gates or live checks failed; do not treat as validated.", scope);
    elseif ref | g.reference_only then
        ov = "reference_only"; ol = "Canonical Reference Solver"; s = "Canonical Reference Run";
        if coarse then ol = ol + " (Coarse Grid)"; s = s + " (Coarse Grid)"; end
        if g.reference_only then s = "Reference-Only (No Canonical PINN)"; end
        sc = "current_run"; if a.status == "not_started" then sc = "none"; end
        md = ts_axis("not_applicable", s, ..
            "Executed analytical/Crank-Nicolson reference solver (PINN validation gates do not apply; scientifically_validated=False).", ..
            sc);
    else
        st = [cfg.status bc.status pde.status en.status cm.status]; if done then st = [st ic.status]; end
        if ev <> "" | or(st == "insufficient_evidence") | or(st == "not_run") | or(st == "unvalidated") then
            ov = "insufficient_evidence"; ol = "Insufficient Canonical Evidence";
            s = "One or more required canonical axes lack verified evidence; cannot assert validation.";
            if ev <> "" then s = "Required canonical evidence is missing, incomplete, or mismatched (" + ev + ")."; end
            md = ts_axis("insufficient_evidence", ol, s, "none");
        else
            sci_ok = %t; st = [ic.status bc.status pde.status en.status cm.status];
            if lim <> [] | or(st == "warning") | or(st == "pass_with_limitations") then
                ov = "pass_with_limitations"; ol = "Canonical Gates Passed (With Disclosed Limitations)";
                md = ts_axis(ov, "Canonical Gates Passed (Caveats)", ..
                    "Required canonical L2, energy, PDE, and BC checks hold, with explicitly disclosed diagnostic limitations.", scope);
            else
                ov = "pass"; ol = "Canonical Validated — All Gates & Diagnostics Clean";
                md = ts_axis("pass", "Canonical Validated", "All canonical acceptance gates and diagnostic checks hold cleanly.", scope);
            end
        end
    end
    if a.status == "not_started" then
        note = "Evaluated purely against canonical metrics.json & eval_manifest.json benchmark artifacts (no job executed yet).";
    elseif pinn then
        note = "Combines canonical benchmark artifact gates with live metrics measured on this " + here + " run.";
    else
        note = "All metrics originate strictly from this newly executed simulation run (PINN canonical gates do not apply).";
    end
    lim = matrix(lim, 1, -1);
    r = struct("overall_status", ov, "overall_label", ol, "is_canonical_resolution", at_val, "historical_vs_live_note", note, ..
        "disclosed_limitations", lim, "model_validation", md, "initial_condition_compliance", ic, "boundary_condition_compliance", bc, ..
        "pde_residual_compliance", pde, "energy_conservation_compliance", en, "reference_comparison_quality", cm, ..
        "configuration_validity", cfg, "execution_status", ex);
endfunction
