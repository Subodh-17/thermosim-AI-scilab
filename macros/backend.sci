// Request validation, job execution, reference comparison, run history and export.

function r = ts_root()
    global TS_ROOT
    r = TS_ROOT;
endfunction

function L = ts_limits()
    L = struct("max_total", 250000, "max_canonical_2d", 1030301, "max_spatial", 401, "max_time", 401, ..
        "max_adam", 2000, "max_collocation", 4096, "max_ram_mb", 512, "timeout_s", 120);
endfunction

function s = ts_now()
    // Wall clock in seconds; tic/toc has a single timer and cannot be nested.
    d = getdate(); s = 86400 * d(4) + 3600 * d(7) + 60 * d(8) + d(9) + d(10) / 1000;
endfunction

function ts_tick(frac, msg)
    // Called inside every long loop: stops cancelled or overdue jobs and reports progress.
    global TS_CANCEL TS_JOB
    if typeof(TS_JOB) <> "st" then return, end
    if TS_CANCEL then error(10001, "Simulation cancelled by request."); end
    now_s = ts_now();
    if now_s > TS_JOB.deadline then error(10002, msprintf("Simulation exceeded job_timeout_s=%ds.", ts_limits().timeout_s)); end
    if now_s - TS_JOB.shown > 0.2 & type(TS_JOB.report) == 13 then
        TS_JOB.shown = now_s; f = TS_JOB.report; f(frac, msg);
    end
endfunction

function n = ts_cores()
    // Threads for the multi-threaded backend. shortcut: half the logical CPUs, at most 8; raise it when a larger count is measured to help.
    n = max(1, min(8, floor(strtod(getenv("NUMBER_OF_PROCESSORS", "2")) / 2)));
endfunction

function ok = ts_threads(n)
    // Limits the maths library to n threads inside this Scilab process.
    ok = %t;
    if ~c_link("OMP_SET_NUM_THREADS") then
        ok = execstr("link(SCI + ""/bin/libiomp5md.dll"", ""OMP_SET_NUM_THREADS"", ""c"");", "errcatch", "n") == 0;
    end
    if ok then call("OMP_SET_NUM_THREADS", n, 1, "i", "out", [1, 1], 1, "i"); end
endfunction

function r = ts_request(case_id)
    // Default request for a canonical case. Set r.custom to a ts_custom struct to override the physics.
    p = ts_case(case_id);
    r = struct("case_id", case_id, "custom", [], "mode", "pinn_pretrained", "backend", "auto", "solver", "auto", "nx", 101, "ny", 0, ..
        "nt", 21, "train", struct("model_type", "mlp", "adam_steps", 300, "n_interior", 1024, "seed", 42));
    if p.dim == 2 then r.nx = 51; r.ny = 51; end
    if ts_gates(case_id).reference_only then r.mode = "reference"; end
endfunction

function tf = ts_odd(n, hi)
    tf = %f;
    if ts_num(n) <> [] then tf = n == round(n) & n >= 3 & n <= hi & modulo(n, 2) == 1; end
endfunction

function tf = ts_int(n, lo, hi)
    tf = %f;
    if ts_num(n) <> [] then tf = n == round(n) & n >= lo & n <= hi; end
endfunction

function tf = ts_pos(v)
    tf = %f;
    if ts_num(v) <> [] then tf = v > 0; end
endfunction

function tf = ts_real(v)
    tf = ts_num(v) <> [];
endfunction

function e = ts_validate(r)
    // All reasons why a request cannot run; empty when it can. Unparsable numbers arrive as %nan.
    e = []; L = ts_limits(); custom = typeof(r.custom) == "st";
    if custom then p = r.custom; else p = ts_case(r.case_id); end
    if ~ts_odd(r.nx, L.max_spatial) then e = [e; msprintf("nx must be an odd integer in [3, %d].", L.max_spatial)]; end
    if p.dim == 2 then
        if ~ts_odd(r.ny, L.max_spatial) then e = [e; msprintf("ny must be an odd integer in [3, %d].", L.max_spatial)]; end
    end
    if ~ts_odd(r.nt, L.max_time) then e = [e; msprintf("nt must be an odd integer in [3, %d].", L.max_time)]; end
    ny = 1; if p.dim == 2 then ny = r.ny; end
    if e == [] then
        n = r.nx * ny * r.nt; canon = ~custom & p.dim == 2 & r.mode <> "pinn_train" & max([r.nx ny r.nt]) <= 101;
        cap = L.max_total; s = "limit"; if canon then cap = L.max_canonical_2d; s = "canonical 2D limit"; end
        if n > cap then e = [e; "Total points (" + ts_commas(n) + ") exceeds " + s + " (" + ts_commas(cap) + ")."]; end
        ram = n * 40 / 1024^2 + 24;
        if ram > L.max_ram_mb then e = [e; msprintf("Estimated host RAM (%.1f MB) exceeds %d MB.", ram, L.max_ram_mb)]; end
    end
    if ~or(r.mode == ["pinn_pretrained" "pinn_train" "pinn_newton" "reference"]) then
        e = [e; "Unknown execution mode ''" + r.mode + "''."];
    end
    if ~or(r.backend == ["auto" "seq_cpu" "thread_cpu"]) then e = [e; "Unsupported parallel_backend ''" + r.backend + "''."]; end
    if ~or(r.solver == ["auto" "analytical" "crank_nicolson" "spectral"]) then
        e = [e; "Unknown reference solver ''" + r.solver + "''."];
    end
    if custom then
        if stripblanks(p.mat.name) == "" then e = [e; "Material name is required."]; end
        if ~(ts_pos(p.mat.k) & ts_pos(p.mat.rho) & ts_pos(p.mat.cp)) then e = [e; "Material k, rho, and cp must be > 0."]; end
        if ~ts_pos(p.Lx) then e = [e; "Geometry Lx must be > 0."]; end
        if p.dim == 2 then if ~ts_pos(p.Ly) then e = [e; "Geometry Ly must be > 0."]; end, end
        if ~ts_pos(p.t_max) then e = [e; "Duration t_max must be > 0."]; end
        c = p.ic;
        if ~(ts_real(c.t0) & ts_real(c.amp)) then
            e = [e; "Initial condition T0 and amplitude must be finite numbers."];
        else
            if c.t0 <= 0 then e = [e; "SI initial baseline temperature T0 must be > 0 K."]; end
            if c.kind <> "uniform" & c.t0 + min(0, c.amp) <= 0 then
                e = [e; "SI minimum initial temperature (T0 + min(0, amplitude)) must stay > 0 K."];
            end
        end
        if c.kind == "gaussian_hotspot" then
            if ~ts_pos(c.sigma) then e = [e; "Gaussian hotspot width sigma must be > 0."]; end
            if ~(ts_real(c.cx) & (p.dim == 1 | ts_real(c.cy))) then e = [e; "Gaussian hotspot coordinates must be finite numbers."]; end
        end
        for f = ts_faces(p)
            b = p.bcs(f); at = "Boundary ''" + f + "'' ";
            if b.kind == "robin" then
                bad = ~ts_real(b.h); if ~bad then bad = b.h < 0; end
                if bad then e = [e; at + "Robin coefficient h must be >= 0."]; end
                if ~ts_pos(b.t_inf) then e = [e; at + "ambient T∞ must be > 0 K."]; end
            elseif ~ts_real(b.value) then
                e = [e; at + "value must be a finite number."];
            elseif b.kind == "dirichlet" & b.value <= 0 then
                e = [e; at + "Dirichlet temperature must be > 0 K."];
            end
        end
        if r.mode == "pinn_pretrained" then
            e = [e; "Canonical pretrained weights cannot be applied to modified physical inputs; use On-Demand PINN Training or the Reference Solver."];
        end
        if r.mode == "reference" & r.solver == "analytical" then
            e = [e; "Analytical solver is only available for unmodified canonical cases; use Crank-Nicolson or Auto."];
        end
    else
        if r.mode == "pinn_pretrained" & ts_gates(r.case_id).reference_only then
            e = [e; "No canonical PINN checkpoint exists for ''" + r.case_id + "''; use the Reference Solver or On-Demand PINN Training."];
        end
        if r.mode == "reference" & r.solver == "analytical" & ~ts_has_analytical(r.case_id) then
            e = [e; "No analytical solution exists for ''" + r.case_id + "''; use Crank-Nicolson or Auto."];
        end
    end
    if r.mode == "pinn_train" then
        t = r.train;
        if ~ts_int(t.adam_steps, 10, L.max_adam) then e = [e; msprintf("Adam steps must be an integer in [10, %d].", L.max_adam)]; end
        if ~ts_int(t.n_interior, 64, 4096) then
            e = [e; "Interior collocation points must be an integer in [64, 4096]."];
        elseif t.n_interior + 128 * (1 + 2 * p.dim) > L.max_collocation then
            e = [e; msprintf("Collocation points (%d) exceed max_train_collocation_points=%d.", t.n_interior + 128 * (1 + 2 * p.dim), ..
                L.max_collocation)];
        end
        if ~ts_int(t.seed, 0, 100000) then e = [e; "PRNG seed must be an integer in [0, 100000]."]; end
        if t.model_type == "step_lifted" & e == [] then
            if execstr("ts_step_lift(p)", "errcatch", "n") <> 0 then e = [e; lasterror()]; end
        end
    end
endfunction

function s = ts_commas(n)
    s = msprintf("%d", n); k = length(s);
    while k > 3, k = k - 3; s = part(s, 1:k) + "," + part(s, k + 1:$); end
endfunction

function p = ts_custom(dim, name, k, rho, cp, Lx, Ly, t_max, ic, bcs)
    // Custom problem in SI units. The start-up step flag follows from the data: does any wall temperature differ from T0 there?
    p = ts_case("Case-1C"); // gives the field layout
    p.case_id = "custom-problem"; p.description = "Custom heat conduction setup"; p.dim = dim;
    p.mat = struct("name", name, "k", k, "rho", rho, "cp", cp, "source_citation", "User-supplied");
    p.Lx = Lx; p.Ly = []; if dim == 2 then p.Ly = Ly; end
    p.t_max = t_max; p.ic = ic; p.bcs = bcs; p.is_step = %f;
    p.ic_description = msprintf("Custom %s IC (T0=%g K, amp=%g K)", ic.kind, ic.t0, ic.amp);
    p.source_method = "Custom specification (unvalidated)";
    if ~and([ts_pos(Lx), dim == 1 | ts_pos(Ly)]) then return, end
    for f = ts_faces(p)
        b = bcs(f);
        if b.kind == "dirichlet" then
            [X, Y] = ts_face_points(p, f, 17); T0 = ts_ic(p, X, Y);
            if max(abs(T0 - b.value)) > 1e-6 * max([1; abs(T0); abs(b.value)]) then p.is_step = %t; end
        end
    end
endfunction

function k = ts_reference_kind(p, canonical, nx, ny, nt, name)
    k = "coarse_on_grid_cn";
    if strindex(name, "analytical") <> [] then
        k = "analytical_exact";
    elseif strindex(name, "Spectral") <> [] then
        k = "spectral_exact";
    elseif canonical & p.case_id == "Case-2B" & nx == 101 & ny == 101 & or(nt == [101 201]) then
        k = "validated_benchmark_exact";
    end
endfunction

function [m, err] = ts_evidence(case_id, sha)
    // Recorded metrics of a canonical case; err is set unless they belong to exactly this checkpoint.
    d = ts_root() + "checkpoints/" + case_id + "/"; m = []; err = "";
    if ~isfile(d + "metrics.json") then err = "metrics_missing"; return, end
    if execstr("m = fromJSON(d + ""metrics.json"", ""file"");", "errcatch", "n") <> 0 then err = "corrupt_json"; return, end
    if typeof(m) <> "st" then m = []; err = "invalid_metrics_schema"; return, end
    if ~isfile(d + "eval_manifest.json") then err = "eval_manifest_missing"; return, end
    v = [];
    if execstr("v = fromJSON(d + ""eval_manifest.json"", ""file"");", "errcatch", "n") <> 0 then err = "corrupt_json"; return, end
    s = ts_get(v, "checkpoint_sha256");
    if type(s) <> 10 then err = "checkpoint_hash_mismatch"; return, end
    if s <> sha then err = "checkpoint_hash_mismatch"; end
endfunction

function c = ts_catalog(case_id)
    // What the overview and workspace show about one canonical case.
    p = ts_case(case_id); g = ts_gates(case_id); val = ts_validated_grid(p);
    c = struct("p", p, "has_ckpt", %f, "model_type", "", "sha", "", "modes", ["pinn_newton" "pinn_train" "reference"], "metrics", [], ..
        "assess", [], "sci_ok", %f);
    mode_ = "reference"; ev = "";
    if ~g.reference_only then
        mode_ = "pinn_pretrained"; ev = "checkpoint_missing"; sha = "";
        if execstr("[net, sha] = ts_net_load(case_id);", "errcatch", "n") == 0 then
            c.has_ckpt = %t; c.sha = sha; c.modes = ["pinn_pretrained" c.modes];
            c.model_type = "mlp"; if net.lift <> [] then c.model_type = "step_lifted"; end
            [c.metrics, ev] = ts_evidence(case_id, sha);
        end
    end
    a = ts_assess_input(p, %t, mode_, "not_started", val(1), val(2), val(3));
    a.metrics = c.metrics; a.evidence_error = ev;
    [c.assess, c.sci_ok] = ts_assess(a);
endfunction

function s = ts_mode_label(m)
    select m
    case "pinn_pretrained" then s = "Pretrained PINN";
    case "pinn_train" then s = "On-demand training";
    case "pinn_newton" then s = "High-Accuracy PINN";
    case "reference" then s = "Reference solver";
    else s = m; end
endfunction

function s = ts_arch(model_type)
    s = "HeatPINN";
    if model_type == "step_lifted" then
        s = "StepLiftedHeatPINN";
    elseif model_type == "newton" then
        s = "Gauss-Newton PINN";
    end
endfunction

function run = ts_run(r, report)
    // Runs one simulation and stores it. Invalid requests raise; cancelled, overdue or failed jobs come back with that status.
    global TS_CANCEL TS_JOB
    if argn(2) < 2 then report = []; end
    e = ts_validate(r); if e <> [] then error(strcat(e, ascii(10))); end
    canonical = typeof(r.custom) <> "st"; if canonical then p = ts_case(r.case_id); else p = r.custom; end
    d = getdate(); t0 = ts_now();
    id = part(hash(msprintf("%s|%.3f|%.17g", p.case_id, t0, rand()), "sha256"), 1:16);
    run = struct("simulation_id", id, "schema", "thermosim-scilab.run.v1", "request", r, "p", p, "canonical", canonical, "status", ..
        "running", "submitted", msprintf("%04d-%02d-%02d %02d:%02d:%02d.%03d", d(1), d(2), d(6), d(7), d(8), d(9), d(10)), "error", "", ..
        "nx", r.nx, "ny", r.ny * (p.dim - 1), "nt", r.nt, "model_type", "", "checkpoint_sha256", "", "source_label", "", ..
        "reference_solver", "", "reference_quality_kind", "", "energy", [], "timing", ..
        struct("total", 0, "solve", 0, "load", 0, "audit", 0), "live", ..
        struct("ic", [], "eps", [], "pde", [], "bc", [], "dU_final", [], "E_scale", []), "history", [], "assess", [], "sci_ok", %f, ..
        "validation_status", "pending", "validation_label", "Pending Validation", "T", []);
    TS_CANCEL = %f; TS_JOB = struct("deadline", t0 + ts_limits().timeout_s, "shown", 0, "report", report);
    ierr = execstr("run = ts_execute(run);", "errcatch", "n"); [msg, n] = lasterror();
    TS_JOB = []; run.timing.total = ts_now() - t0;
    if ierr <> 0 then
        run.status = "failed"; if n == 10001 | ierr == 10001 then run.status = "cancelled"; end
        run.error = strcat(msg, " "); run.T = [];
        a = ts_assess_input(p, canonical, r.mode, run.status, run.nx, run.ny, run.nt); [run.assess, run.sci_ok] = ts_assess(a);
        run.validation_status = run.assess.overall_status; run.validation_label = run.assess.overall_label;
    end
    ts_save_run(run);
endfunction

function run = ts_execute(run)
    r = run.request; p = run.p; [x, y, t] = ts_axes(p, r.nx, r.ny, r.nt);
    n = ts_cores(); if r.backend == "seq_cpu" then n = 1; end
    if ~ts_threads(n) & r.backend <> "auto" then
        error("Cannot control the maths library''s thread count on this system; use the Engine Native backend.");
    end
    net = []; metrics = []; ev = ""; s0 = ts_now();
    select r.mode
    case "pinn_pretrained" then
        [net, run.checkpoint_sha256] = ts_net_load(p.case_id); run.timing.load = ts_now() - s0;
        run.model_type = "mlp"; if net.lift <> [] then run.model_type = "step_lifted"; end
        T = ts_predict(p, net, x, y, t);
        run.source_label = "PINN Prediction (" + ts_arch(run.model_type) + ")";
        [metrics, ev] = ts_evidence(p.case_id, run.checkpoint_sha256);
    case "pinn_train" then
        cfg = ts_pinn_config(p); o = r.train;
        cfg.model_type = o.model_type; cfg.hidden = [32 32]; cfg.adam_steps = o.adam_steps; cfg.n_interior = o.n_interior;
        cfg.n_ic = 128; cfg.n_bc = 128; cfg.seed = o.seed; cfg.lbfgs_mode = "never"; cfg.log_interval = max(1, round(o.adam_steps / 100));
        [net, run.history] = ts_train(p, cfg); run.model_type = o.model_type;
        T = ts_predict(p, net, x, y, t);
        run.source_label = "PINN Prediction (" + ts_arch(run.model_type) + ", on-demand trained)";
        c = ts_loss(net, ts_collocation(p, 256, 64, 64, 10042), cfg.w); run.live.pde = c.pde; run.live.bc = c.bc;
    case "pinn_newton" then
        run.model_type = "newton"; s = "trained now";
        if run.canonical then
            [net, run.checkpoint_sha256] = ts_net_load(p.case_id, %t);
            run.timing.load = ts_now() - s0;
            s = "bundled network";
        else [net, run.history] = ts_newton(p, ts_newton_config(p)); end
        T = ts_predict(p, net, x, y, t); run.source_label = "PINN Prediction (" + ts_arch(run.model_type) + ", " + s + ")";
        c = ts_loss(net, ts_collocation(p, 1024, 256, 256, 10042), [1 1 1]); run.live.pde = c.pde; run.live.bc = c.bc;
    case "reference" then
        [T, run.reference_solver] = ts_reference(p, x, y, t, r.solver);
        run.reference_quality_kind = ts_reference_kind(p, run.canonical, r.nx, r.ny, r.nt, run.reference_solver);
        run.source_label = "Reference Solver (" + run.reference_solver + ")";
    end
    run.timing.solve = ts_now() - s0; s0 = ts_now();
    a = ts_audit(p, net, x, y, t, T);
    if r.mode == "pinn_newton" then
        a.full = ts_first_law(p, net, t);
        a.win = a.full;
        a.start = 1;
        a.note = "full run, start-up included";
    end,
    run.timing.audit = ts_now() - s0;
    w = a.win;
    run.energy = struct("E_scale", w.E_scale, "max_imbalance", w.max_imbalance, "final_imbalance", w.ratio($), "window_note", a.note, ..
        "start", a.start, "full_interval_max_imbalance", a.full.max_imbalance, "dU", w.dU, "Q", w.Q, "ratio", w.ratio, ..
        "boundary_flux_mismatch", a.flux);
    [X, Y] = ts_nodes(x, y);
    run.live.ic = max(abs(T(:, 1) - ts_ic(p, X, Y))); run.live.eps = w.max_imbalance;
    run.live.dU_final = a.full.dU($); run.live.E_scale = a.full.E_scale;
    q = ts_assess_input(p, run.canonical, r.mode, "completed", run.nx, run.ny, run.nt);
    q.metrics = metrics;
    q.evidence_error = ev;
    q.ic = run.live.ic;
    q.eps = run.live.eps;
    q.pde = run.live.pde;
    q.bc = run.live.bc;
    q.ref_kind = run.reference_quality_kind;
    if r.mode == "pinn_newton" then
        m = ts_metrics(T, ts_spectral(p, x, y, t), ts_scaling(p).T_base); run.live.accuracy = m.relative_l2_delta_t;
        run.assess = ts_assess_live(p, run.canonical, ts_grid_text(run.nx, run.ny, run.nt), m, run.live.ic, run.live.eps, run.live.pde, ..
            run.live.bc);
        run.sci_ok = run.assess.overall_status <> "fail";
    else [run.assess, run.sci_ok] = ts_assess(q); end
    run.validation_status = run.assess.overall_status; run.validation_label = run.assess.overall_label;
    run.T = T; run.status = "completed";
endfunction

function P = ts_interp_weights(xnew, xold)
    // Sparse linear-interpolation matrix (new x old). Points that sit on a node reproduce it exactly.
    h = xold(2) - xold(1); n = length(xold); s = (xnew(:) - xold(1)) / h;
    i = min(max(floor(s + 1e-9), 0), n - 2); w = s - i; w(abs(w) < 1e-9) = 0; w(abs(w - 1) < 1e-9) = 1;
    k = (1:length(xnew))'; P = sparse([k i + 1; k i + 2], [1 - w; w], [length(xnew) n]);
endfunction

function [R, name, cfg] = ts_reference_2b(p, x, y, t)
    // The audited Case-2B reference (101x101, 201 steps) brought onto the requested grid.
    // Above 201 steps it is solved at the requested nt, because interpolating across the t = 0 wall step can be off by 25 K.
    global TS_REF2B
    nx = length(x); ny = length(y); nt = length(t); ns = max(201, nt); hit = %f;
    if typeof(TS_REF2B) == "st" then hit = TS_REF2B.nt == ns; end
    if ~hit then TS_REF2B = struct("nt", ns, "T", ts_crank_nicolson(p, 101, 101, ns)); end
    [xv, yv, tv] = ts_axes(p, 101, 101, ns);
    on = modulo(100, nx - 1) == 0 & modulo(100, ny - 1) == 0; ont = modulo(ns - 1, nt - 1) == 0;
    R = TS_REF2B.T;
    if ont then R = R(:, 1:(ns - 1) / (nt - 1):$); else R = R * ts_interp_weights(t, tv)'; end
    if nx <> 101 | ny <> 101 then R = (ts_interp_weights(y, yv) .*. ts_interp_weights(x, xv)) * R; end
    same = nx == 101 & ny == 101;
    if nt > 201 then
        kind = "non_authoritative_high_nt_cn"; name = msprintf("2D Sparse Crank-Nicolson (Non-Authoritative High-Nt 101x101x%d)", nt);
        how = "exact_time_high_nt_cn";
        if ~same then
            how = "exact_time_spatial_linear_high_nt_cn";
            if on then
                how = "exact_time_spatial_subgrid_high_nt_cn";
            end,
        end
    else
        name = "2D Sparse Crank-Nicolson (Validated 101x101x201 Methodology)";
        if same & or(nt == [101 201]) then kind = "validated_benchmark_exact"; how = "exact_identity";
        elseif on & ont then kind = "validated_benchmark_subgrid"; how = "exact_aligned_subgrid";
        else kind = "validated_benchmark_interpolated"; how = "linear interpolation (t, x, y)"; end
    end
    cfg = struct("nx", nx, "ny", ny, "nt", nt, "dt", t(2) - t(1), "ref_solve_nx", 101, "ref_solve_ny", 101, "ref_solve_nt", ns, ..
        "ref_solve_dt", tv(2), "rannacher_startup", %t, "interpolated_to_request_grid", ..
        ~or(how == ["exact_identity" "exact_time_high_nt_cn"]), "interpolation_method", how, "reference_kind", kind);
endfunction

function [run, c] = ts_compare(run, solver)
    // Pointwise and energy comparison with a reference solution; also updates the run's validation verdict.
    if run.status <> "completed" | run.T == [] then error("Only completed simulations with stored fields can be compared."); end
    p = run.p; [x, y, t] = ts_axes(p, run.nx, run.ny, run.nt); T = run.T; sc = ts_scaling(p);
    if solver == "analytical" & ~(run.canonical & ts_has_analytical(p.case_id)) then
        error("Analytical reference comparison is unavailable for this configuration; use ''crank_nicolson'' or ''auto''.");
    end
    live = run.request.mode == "pinn_newton"; if live & solver == "auto" then solver = "spectral"; end
    coarse = [];
    if p.case_id == "Case-2B" & run.canonical & solver <> "spectral" then
        [R, name, cfg] = ts_reference_2b(p, x, y, t); m = ts_metrics(T, R, sc.T_base);
        if or([run.nx run.ny run.nt] <> 101) then
            [G, gname] = ts_reference(p, x, y, t, solver); gm = ts_metrics(T, G, sc.T_base);
            coarse = struct("reference_method", gname, "relative_l2_delta_t", gm.relative_l2_delta_t, "l_inf", gm.l_inf, "gap", ..
                gm.relative_l2_delta_t - m.relative_l2_delta_t);
        end
    else
        [R, name] = ts_reference(p, x, y, t, solver); m = ts_metrics(T, R, sc.T_base);
        cfg = struct("nx", run.nx, "ny", run.ny, "nt", run.nt, "dt", t(2) - t(1), "ref_solve_nx", run.nx, "ref_solve_ny", run.ny, ..
            "ref_solve_nt", run.nt, "ref_solve_dt", t(2) - t(1), "rannacher_startup", p.is_step & strindex(name, "Crank") <> [], ..
            "interpolated_to_request_grid", %f, "interpolation_method", "exact_on_grid", "reference_kind", ..
            ts_reference_kind(p, run.canonical, run.nx, run.ny, run.nt, name));
    end
    kind = cfg.reference_kind;
    ra = ts_audit(p, [], x, y, t, R); pa = ts_energy(p, x, y, t, T, []);
    dr = ra.full.dU($); du_end = []; if abs(dr) > 1e-9 * run.live.E_scale then du_end = abs(run.live.dU_final - dr) / abs(dr); end
    du_max = []; k = find(abs(ra.full.dU) > 0.01 * ra.full.E_scale);
    if k <> [] then du_max = max(abs(pa.dU(k) - ra.full.dU(k)) ./ abs(ra.full.dU(k))); end

    grid = ts_grid_text(run.nx, run.ny, run.nt); lim = [];
    if ~run.canonical & ~live then
        lim = [lim; "Custom configuration: reference comparison measures numerical parity on the selected grid only; canonical acceptance gates do not apply."];
    end
    if p.is_step & ~live then
        lim = [lim; "Step-discontinuous boundary data: energy imbalance comparison uses post-step window t > 0 to exclude t^{-1/2} startup singularity quadrature artifact (ADR-020)."];
    end
    if cfg.interpolated_to_request_grid then
        lim = [lim; "Validated 101x101x201 Crank-Nicolson reference was mapped onto request grid " + grid + " via " + ..
            cfg.interpolation_method + "; see the coarse on-grid comparison for on-grid CN sensitivity."];
    end
    if kind == "coarse_on_grid_cn" then
        lim = [lim; msprintf("Coarse/on-grid Crank-Nicolson reference (%s, dt=%.2fs) includes discretization error and is NOT the validated canonical benchmark.", grid, cfg.dt)];
    end
    if kind == "non_authoritative_high_nt_cn" then
        lim = [lim; msprintf("High-Nt comparison (%s, dt=%.2fs) exceeds canonical 101x101x201 (dt=5.0s) validated methodology; solved CN directly at requested nt to avoid up to 25 K wall-step temporal interpolation error, and verdict is non-authoritative.", grid, cfg.dt)];
    end
    if run.request.mode == "reference" then
        lim = [lim; "Primary simulation itself was produced by a reference solver rather than a neural network prediction."];
    end
    if du_end == [] then
        lim = [lim; "delta_u_rel_diff_at_final is null because net stored-energy change of the reference is ~0 (adiabatic redistribution)."];
    end

    q = ts_assess_input(p, run.canonical, run.request.mode, run.status, run.nx, run.ny, run.nt); base = [];
    if run.canonical & run.request.mode == "pinn_pretrained" then
        [q.metrics, q.evidence_error] = ts_evidence(p.case_id, run.checkpoint_sha256); o = q.metrics; v = ts_validated_grid(p);
        s = ts_grid_text(v(1), v(2), v(3)); if p.case_id == "Case-2B" then s = s + " (CN nt=201)"; end
        base = struct("label", "Historical Canonical Artifact (" + p.case_id + "/metrics.json)", "validated_grid", s, ..
            "relative_l2_delta_t", ts_num(ts_get(o, "relative_l2_delta_t")), "l_inf", ts_num(ts_get(o, "l_inf")), "eps_e_nt401", ..
            ts_num(ts_get(o, "energy_convergence", "gated_value")));
    end
    q.ic = run.live.ic; q.eps = run.live.eps; q.pde = run.live.pde; q.bc = run.live.bc; q.cmp = m.relative_l2_delta_t; q.du = du_max;
    q.ref_kind = kind; if run.request.mode == "reference" then q.ref_kind = run.reference_quality_kind; end
    q.cmp_kind = kind;
    if live then as = run.assess; ok = run.sci_ok; else [as, ok] = ts_assess(q); end // a live verdict is complete already
    c = struct("simulation_id", run.simulation_id, "primary_source", run.source_label, "reference_method", name, "reference_config", ..
        cfg, "metrics", m, "energy", struct("primary_max_imbalance", run.live.eps, "reference_max_imbalance", ra.win.max_imbalance, ..
        "delta_u_final_primary", run.live.dU_final, "delta_u_final_reference", dr, "delta_u_rel_diff_at_final", du_end), "coarse", ..
        coarse, "baseline", base, "assess", as, "limitations", matrix(lim, 1, -1), "T_ref", R);

    // The stored verdict only gets stricter: a failure stays, and weak references never change it.
    if live | run.validation_status == "fail" | ~ts_authoritative(kind) then return, end
    if run.request.mode == "reference" & run.reference_quality_kind == "coarse_on_grid_cn" then
        as.overall_label = run.validation_label;
        ok = %f;
    end
    if as.overall_status <> "fail" then
        if run.validation_status == "insufficient_evidence" then
            as.overall_status = run.validation_status;
            as.overall_label = run.validation_label;
            ok = %f;
        elseif run.validation_status == "pass_with_limitations" & as.overall_status == "pass" then
            as.overall_status = run.validation_status;
            as.overall_label = run.validation_label;
        end
    end
    run.assess = as; run.sci_ok = ok; run.validation_status = as.overall_status; run.validation_label = as.overall_label;
    ts_save_run(run);
endfunction

// ---- history: runs/<id>.json holds everything but the field, runs/<id>.bin the field as float64

function d = ts_runs_dir()
    global TS_RUNS
    d = TS_RUNS; if d == [] then d = ts_root() + "runs/"; end
    if ~isdir(d) then mkdir(d); end
endfunction

function ts_save_run(run)
    // shortcut: old runs are never pruned (8 MB for a full 2D run), add a size cap when the runs folder grows too large.
    f = ts_runs_dir() + run.simulation_id;
    if run.T <> [] & ~isfile(f + ".bin") then
        [fd, e] = mopen(f + ".bin", "wb"); if e <> 0 then error("Cannot write " + f + ".bin"); end
        mput(run.T, "dl", fd); mclose(fd);
    end
    run.T = []; mputl(toJSON(run), f + ".json");
endfunction

function L = ts_history(n)
    // The newest n runs, newest first, without their fields.
    L = list(); f = findfiles(ts_runs_dir(), "*.json"); if f == [] then return, end
    [i, k] = gsort(fileinfo_time(ts_runs_dir() + f)); f = f(k); f = f(1:min(n, size(f, "*")));
    for i = 1:size(f, "*")
        r = []; if execstr("r = fromJSON(ts_runs_dir() + f(i), ""file"");", "errcatch", "n") == 0 & typeof(r) == "st" then L($ + 1) = r; end
    end
    if length(L) < 2 then return, end
    s = []; for i = 1:length(L), s = [s; L(i).submitted]; end // file times have whole seconds and change with a comparison
    [s, k] = gsort(s, "r", "d"); Q = L; for i = 1:length(L), L(i) = Q(k(i)); end
endfunction

function t = fileinfo_time(f)
    t = zeros(f); for i = 1:size(f, "*"), s = fileinfo(f(i)); t(i) = s(7); end
endfunction

function ts_check_id(id)
    // Ids become file names, so nothing but the generated form is accepted.
    if length(id) <> 16 | regexp(id, "/^[0-9a-f]{16}$/") == [] then error("Invalid simulation id."); end
endfunction

function run = ts_load_run(id)
    ts_check_id(id); f = ts_runs_dir() + id; run = fromJSON(f + ".json", "file"); run.T = [];
    for k = ["dU" "Q" "ratio"], if typeof(run.energy) == "st" then run.energy(k) = matrix(run.energy(k), 1, -1); end, end
    if run.status <> "completed" then return, end
    n = run.nx * max(1, run.ny) * run.nt;
    if ~isfile(f + ".bin") then error("Stored field of run " + id + " is missing."); end
    fd = mopen(f + ".bin", "rb"); v = mget(n, "dl", fd); mclose(fd);
    if length(v) <> n then error("Stored field of run " + id + " is incomplete."); end
    run.T = matrix(v, -1, run.nt);
endfunction

function ts_delete_run(id)
    ts_check_id(id); f = ts_runs_dir() + id;
    for e = [".json" ".bin"], if isfile(f + e) then mdelete(f + e); end, end
endfunction

// ---- export

function ts_export_csv(run, k, path)
    // One time frame as CSV with a provenance header.
    p = run.p; [x, y, t] = ts_axes(p, run.nx, run.ny, run.nt); [X, Y] = ts_nodes(x, y); u = ts_units(p);
    src = "run_id=" + run.simulation_id; if run.checkpoint_sha256 <> "" then src = src + ", checkpoint_sha256=" + run.checkpoint_sha256; end
    h = ["# THERMOSIM AI (Scilab) frame export"; "# case_id=" + p.case_id + ", mode=" + run.request.mode + ", source=" + ..
        run.source_label; "# " + src; "# validation=" + run.validation_label; ..
        msprintf("# frame=%d/%d, t=%.17g %s", k, run.nt, t(k), u.time)];
    if p.dim == 1 then
        b = ["x_" + u.coord + ",T_" + u.temp; msprintf("%.17g,%.17g\n", X, run.T(:, k))];
    else
        b = ["x_" + u.coord + ",y_" + u.coord + ",T_" + u.temp; msprintf("%.17g,%.17g,%.17g\n", X, Y, run.T(:, k))];
    end
    mputl([h; b], path);
endfunction

function ts_export_json(run, c, path)
    // Complete bundle: physics, provenance, coordinates, fields and the comparison when there is one.
    p = run.p; [x, y, t] = ts_axes(p, run.nx, run.ny, run.nt);
    b = struct("schema", "thermosim-scilab.export.v1", "simulation_id", run.simulation_id, "metadata", ts_manifest(p), "run", run, ..
        "coordinates", struct("x", x, "y", y, "t", t), "temperature_layout", ..
        "one row per node (x fastest, then y), one column per time step", "temperature_field", run.T, "metric_definitions", ..
        ts_metric_definitions(), "numerical_tolerances", ts_gates(p.case_id), "comparison", c);
    b.run.T = [];
    mputl(toJSON(b), path);
endfunction
