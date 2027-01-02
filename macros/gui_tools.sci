// Workbench window, continued: the Find Properties and Benchmarks pages (see gui.sci for the shared state).

// ---- find properties

function ui_page_identify(pg)
    global TS_G
    [q, p] = ui_request();
    u = ui_units(p);
    L = ts_unknowns(p);
    L(:, 3) = strsubst(strsubst(strsubst(L(:, 3), "^2", "²"), "^3", "³"), "*", "·");
    I = TS_G.ident;
    if typeof(I) == "st" then if I.tag <> toJSON(p) then I = []; end, end // data belong to one problem
    if typeof(I) <> "st" then I = struct("tag", toJSON(p), "keys", "k", "M", [], "src", "", "truth", [], "r", []); end, TS_G.ident = I;
    c = ui_card(pg, [18 6 1244 62]); ui_head(c, [12 5 600 20], "Find Properties from Measured Temperatures");
    ui_para(c, [12 26 1220 34], "Fits unknown material and boundary values to sensor readings. Everything not ticked is taken from the Simulation Workspace (" + p.case_id + ") as known. The ± range is the 95 % interval from sensor noise; it does not cover errors in the known values.", "text2", 10);
    c = ui_card(pg, [18 76 400 636]); ui_head(c, [12 8 370 20], "1. Unknown Values"); y = 34; h = [];
    for i = 1:size(L, 1)
        b = ui(c, "checkbox", [12 y 200 22], L(i, 2), "value", 1 * or(I.keys == L(i, 1)), "callback", "ui_ident_keys()"); h = [h b];
        ui_label(c, [216 y + 2 170 18], msprintf("start %.6g ", ts_unknown_get(p, L(i, 1))) + L(i, 3), "muted", "fontsize", 10); y = y + 25;
    end
    TS_G.h.unknown = h; y = y + 12;
    ui_head(c, [12 y 370 20], "2. Measurements");
    ui_para(c, [12 y + 24 376 50], "CSV file with a header line and the columns " + ui_if(p.dim == 2, "x, y, t, T", "x, t, T") + ..
        " in " + u.coord + ", " + u.time + " and " + u.temp + ". Example data are simulated from changed values with added noise.", ..
        "text2", 10);
    ui_button(c, [12 y + 78 182 28], "Load CSV File...", "ui_ident_load()");
    ui_button(c, [202 y + 78 186 28], "Use Example Data", "ui_ident_example()");
    s = "No measurements loaded.";
    if I.M <> [] then
        s = msprintf("%d measurements, %s", size(I.M, 1), I.src);
    end,
    ui_label(c, [12 y + 112 376 18], s, ui_if(I.M == [], "muted", "accent"));
    ui_head(c, [12 y + 142 370 20], "3. Fit");
    ui_button(c, [12 y + 168 376 32], "Find Values", "ui_ident_run()", "bg", "solid", "fg", "white", "enable", ..
        ui_if(I.M == [] | I.keys == [], "off", "on"));
    ui_para(c, [12 y + 208 376 80], ui_if(TS_G.msg == "", "", TS_G.msg), "fail");
    r = I.r;
    if typeof(r) <> "st" then
        c = ui_card(pg, [428 76 834 34]);
        ui_label(c, [12 8 800 18], "Tick the unknown values, load measurements and press Find Values.", "muted");
        return,
    end
    n = size(r.keys, "*");
    c = ui_card(pg, [428 76 834 222]);
    ui_head(c, [12 6 400 20], "Result");
    ui_button(c, [640 6 182 24], "Use in Workspace", "ui_ident_apply()");
    s = part("Quantity", 1:28) + part("Start", 1:14) + part("Found", 1:14) + part("± 95 %", 1:14) + part("Unit", 1:14) + ..
        ui_if(I.truth == [], "", "True (example)");
    v = [];
    for i = 1:n
        k = find(L(:, 1) == r.keys(i));
        q = part(L(k, 2), 1:28) + part(msprintf("%.6g", r.start(i)), 1:14) + part(msprintf("%.6g", r.value(i)), 1:14) + ..
            part(msprintf("%.3g", r.ci(i)), 1:14) + part(L(k, 3), 1:14);
        if I.truth <> [] then q = q + msprintf("%.6g", I.truth(i)); end, v = [v; q];
    end
    ui(c, "listbox", [12 38 810 146], [s; v]);
    ui_label(c, [12 192 810 18], msprintf("Typical deviation from the measurements: %.4g ", r.rms) + u.temp + ..
        msprintf(" (%.4g ", r.rms_start) + u.temp + msprintf(" with the starting values), %d steps.", r.steps), "text2");
    d = p.dim;
    pos = unique(r.M(:, 1:d), "r");
    m = min(4, size(pos, 1));
    col = ["line1" "lineref" "energy" "err"];
    t = linspace(0, p.t_max, 121)(2:$)';
    item = [];
    a = ui_chart(pg, [428 306 834 406], "Measured (dots) and Fitted (lines) Temperatures" + ..
        ui_if(size(pos, 1) > m, msprintf(", first %d of %d sensors", m, size(pos, 1)), ""), "t [" + u.time + "]", "T [" + u.temp + "]", ..
        [0 p.t_max], ui_pad(min(r.M(:, $)), max(r.M(:, $)), 0.01));
    for i = 1:m
        one = ones(size(r.M, 1), 1);
        k = find(and(r.M(:, 1:d) == one * pos(i, :), "c"));
        ui_line(a, t, ts_at_sensors(r.p, [ones(t) * pos(i, :) t 0 * t]), col(i), 1);
        sca(a);
        xpoly(r.M(k, d + 1), r.M(k, $), "marks");
        e = gce();
        e.mark_style = 9;
        e.mark_size_unit = "point";
        e.mark_size = 6;
        e.mark_foreground = ui_ci(col(i));
        e.mark_background = ui_ci(col(i));
        e.clip_state = "clipgrf";
        item = [item; col(i) "Sensor at " + strcat(msprintf("%.4g\n", pos(i, :)'), ", ") + " " + u.coord];
    end
    ui_legend(a, item);
endfunction

function ui_ident_keys()
    global TS_G
    [q, p] = ui_request(); L = ts_unknowns(p); k = []; for i = 1:size(L, 1), if TS_G.h.unknown(i).value == 1 then k = [k L(i, 1)]; end, end
    // example data were made for the old choice
    TS_G.ident.keys = k;
    TS_G.ident.r = [];
    TS_G.msg = "";
    if TS_G.ident.truth <> [] then
        TS_G.ident.M = [];
        TS_G.ident.truth = [];
    end
    ui_show();
endfunction

function ui_ident_data(M, src, truth)
    global TS_G
    TS_G.ident.M = M; TS_G.ident.src = src; TS_G.ident.truth = truth; TS_G.ident.r = []; TS_G.msg = ""; ui_show();
endfunction

function ui_ident_load()
    global TS_G
    [q, p] = ui_request(); f = uigetfile("*.csv", pwd(), "Measured temperatures"); if f == "" then return, end
    if execstr("M = ts_read_measurements(p, f);", "errcatch", "n") <> 0 then TS_G.msg = lasterror(); ui_show(); return, end
    ui_ident_data(M, fileparts(f, "fname") + fileparts(f, "extension"), []);
endfunction

function ui_ident_example()
    global TS_G
    [q, p] = ui_request(); if TS_G.ident.keys == [] then TS_G.msg = "Tick at least one unknown value first."; ui_show(); return, end
    [M, truth] = ts_example_measurements(p, TS_G.ident.keys); ui_ident_data(M, "example", truth);
endfunction

function ui_ident_run()
    global TS_G
    [q, p] = ui_request();
    r = [];
    TS_G.msg = "";
    if ts_validate(q) <> [] then
        TS_G.msg = "The Simulation Workspace has invalid values; correct them first.";
        ui_show();
        return,
    end
    if execstr("r = ts_identify(p, TS_G.ident.keys, TS_G.ident.M);", "errcatch", "n") <> 0 then TS_G.msg = lasterror(); end
    TS_G.ident.r = r; ui_show();
endfunction

function ui_ident_apply()
    // Takes the found values into the workspace as a custom problem.
    global TS_G
    r = TS_G.ident.r;
    F = TS_G.form;
    F.custom = "1";
    if F.mode_ == "pinn_pretrained" then
        F.mode_ = "pinn_newton";
    end,
    if F.solver == "analytical" then
        F.solver = "auto";
    end
    for i = 1:size(r.keys, "*")
        [tag, face] = ts_unknown_split(r.keys(i)); s = msprintf("%.6g", r.value(i));
        select tag
        case "h" then F("bh_" + face) = s;
        case "t_inf" then F("bt_" + face) = s;
        case "value" then F("bv_" + face) = s;
        else F(tag) = s; end
    end
    TS_G.form = F; TS_G.msg = ""; ui_show("workspace");
endfunction

// ---- benchmarks

function L = ui_bench_cases()
    L = []; for id = ts_case_ids(), if ~ts_gates(id).reference_only then L = [L; id]; end, end
endfunction

function ui_page_benchmarks(pg)
    global TS_G
    ids = ui_bench_cases(); id = ids(TS_G.bench_case); two = ts_case(id).dim == 2; busy = typeof(TS_G.job) == "st";
    c = ui_card(pg, [18 6 1244 76]); ui_head(c, [12 5 500 20], "Live Inference Benchmark (this session)");
    ui_para(c, [12 26 700 46], msprintf("Runs the pretrained PINN on seq_cpu (1 thread) and thread_cpu (%d threads) on this computer. Speedup compares inference time without model load. A value below 1× is a real slowdown, not an error.", ts_cores()), "text2", 10);
    TS_G.h.bcase = ui(c, "popupmenu", [740 24 110 24], ids, "value", TS_G.bench_case, "callback", "ui_bench_pick()", "tooltipstring", ..
        "Benchmark case");
    TS_G.h.bgrid = ui(c, "popupmenu", [860 24 190 24], ["Standard (" + ts_commas(ui_if(two, 54621, 10201)) + " pts)"; ..
        "Dense (" + ts_commas(ui_if(two, 174375, 40401)) + " pts)"], "value", TS_G.bench_dense, "callback", "ui_bench_pick()", ..
        "tooltipstring", "Grid density");
    if busy then
        TS_G.h.cancel = ui(c, "checkbox", [1062 21 170 30], "Stop Benchmark", "fg", "fail");
    else
        ui_button(c, [1062 21 170 30], "Run Live Benchmark", "ui_bench()", "bg", "solid", "fg", "white");
    end
    b = TS_G.bench;
    if typeof(b) <> "st" then
        c = ui_card(pg, [18 90 1244 34]);
        ui_label(c, [12 8 1200 18], ui_if(TS_G.msg == "", ..
            "Run the live benchmark to measure execution time, speedup against seq_cpu and numerical agreement between the two backends.", TS_G.msg), "muted");
        y = 132;
    else
        m = b.measurements; a1 = m(1); a2 = m(2); n = [a1.backend a2.backend];
        a = ui_chart(pg, [18 90 440 226], "Backend Execution Time — " + b.case_id, "", "Time [s]", [0.4 2.6], ..
            [0 1.15 * max(a1.total_elapsed_s, a2.total_elapsed_s)]);
        ui_bars(a, [a1.inference_compute_s a2.inference_compute_s], -0.32, "line1");
        ui_bars(a, [a1.total_elapsed_s a2.total_elapsed_s], 0.02, "lineref");
        a.x_ticks = tlist(["ticks" "locations" "labels"], [1; 2], n');
        ui_legend(a, ["line1" "Inference compute"; "lineref" "Total incl. energy audit"]);
        a = ui_chart(pg, [466 90 330 226], "Measured Inference Speedup (Higher = Faster)", "", "Speedup (×)", [0.4 2.6], ..
            [0 1.15 * max(1, a2.speedup_vs_seq)]);
        ui_bars(a, [1 a2.speedup_vs_seq], -0.15, "energy");
        a.x_ticks = tlist(["ticks" "locations" "labels"], [1; 2], n');
        c = ui_card(pg, [804 90 458 226]);
        ui_head(c, [12 6 300 20], msprintf("Measured Execution & Parity (%s pts)", ts_commas(b.points)));
        ui_button(c, [336 5 110 22], "Export JSON", "ui_bench_export()");
        s = [msprintf("%-22s %12s %12s", "", "seq_cpu", "thread_cpu"); msprintf("%-22s %12d %12d", "Threads", 1, b.threads); ..
            msprintf("%-22s %12.4f %12.4f", "Inference compute [s]", a1.inference_compute_s, a2.inference_compute_s); ..
            msprintf("%-22s %12.4f %12.4f", "Model load [s]", a1.model_load_elapsed_s, a2.model_load_elapsed_s)
             msprintf("%-22s %12.4f %12.4f", "Energy audit [s]", a1.energy_audit_elapsed_s, a2.energy_audit_elapsed_s);
             msprintf("%-22s %12.4f %12.4f", "Total elapsed [s]", a1.total_elapsed_s, a2.total_elapsed_s);
             msprintf("%-22s %11.2fx %11.2fx", "Speedup", 1, a2.speedup_vs_seq)
             msprintf("%-22s %12s %12.3e", "Rel L2 vs seq_cpu", "baseline", a2.rel_l2_vs_seq);
             msprintf("%-22s %12s %12.3e", "Max |dT| vs seq_cpu", "baseline", a2.l_inf_vs_seq)];
        ui(c, "listbox", [12 32 432 184], s); y = 324;
    end
    d = fromJSON(ts_root() + "data/recorded_benchmarks.json", "file"); h = 712 - y - 100; c = ui_card(pg, [18 y 1244 h]);
    ui_head(c, [12 6 700 20], "Recorded Benchmark Evidence (original PyTorch project, not this Scilab version)"); e = d.environment;
    ui_para(c, [12 26 1216 34], msprintf("Controlled offline runs, not re-measured here. Hardware: %s, %d physical / %d logical CPU cores, PyTorch %s, %s. Each row is the median of 5 warm samples; speedup is against the sequential CPU row of the same case.", e.gpu_name, e.physical_cores, e.logical_cores, e.torch, e.dtype), "text2", 10);
    ui(c, "listbox", [12 62 1218 h - 72], ui_recorded(d));
    c = ui_card(pg, [18 720 - 100 1244 96]); ui_head(c, [12 4 400 20], "Completed Workspace Runs Timing Log"); s = [];
    for i = 1:length(TS_G.hist),
        r = TS_G.hist(i);
        if r.status == "completed" then
            s = [s; part(r.simulation_id, 1:18) + part(r.p.case_id, 1:16) + part(ts_mode_label(r.request.mode), 1:22) + ..
                part(r.request.backend, 1:14) + msprintf("%9.3f s", r.timing.total)];
        end,
    end
    ui(c, "listbox", [12 26 1218 62], ui_if(s == [], "No completed runs yet.", s));
endfunction

function ui_bars(a, v, off, col)
    for i = 1:length(v)
        sca(a); xfrect(i + off, v(i), 0.3, v(i)); e = gce(); e.background = ui_ci(col); e.foreground = ui_ci(col);
        xstring(i + off, v(i), msprintf("%.3g", v(i))); e = gce(); e.font_foreground = ui_ci("text2"); e.font_size = 1;
    end
endfunction

function s = ui_recorded(d)
    // The original project's measured tables as text rows.
    n = ["seq_cpu" "Sequential CPU (baseline)"; "thread_cpu_w8_pcore" "Threads x 8 (P-cores)"; "thread_cpu_w16" "Threads x 16"; ..
        "mp_cpu_w4" "Processes x 4"; "mp_cpu_w8" "Processes x 8"; "cuda_gpu" "CUDA GPU"
         "train_seq_cpu" "Sequential CPU (baseline)";
         "train_ddp_cpu_w4" "DDP x 4 (Gloo)";
         "train_ddp_cpu_w8" "DDP x 8 (Gloo)";
         "train_cuda_gpu" "CUDA GPU"]; s = [];
    for cat_ = ["prediction" "training"]
        s = [s; ui_if(cat_ == "training", ["";"TRAINING: data-parallel PINN training"], "INFERENCE: parallel prediction of a trained PINN")
             part("Case", 1:10) + part("Workload", 1:36) + part("Backend", 1:28) + ..
                 msprintf("%12s %10s %18s %12s %12s", "Compute", "Speedup", "95% CI", "End-to-end", "Rel. L2")];
        for i = 1:size(d.parallel, "*")
            r = d.parallel(i); if r.category <> cat_ then continue, end
            w = ts_commas(r.n_points) + " grid points";
            if cat_ == "training" then
                w = msprintf("%d Adam steps, %s pts/step", r.workload_steps, ts_commas(r.n_points));
            end
            k = find(n(:, 1) == r.mode); b = r.mode; if k <> [] then b = n(k, 2); end
            s = [s; part(r.case_id, 1:10) + part(w, 1:36) + part(b, 1:28) + ..
                msprintf("%10.4f s %9.2fx %18s %11.2fx %11.3f%%", r.compute_median_s, r.speedup_compute, ..
                msprintf("[%.2f - %.2f]", r.speedup_ci95(1), r.speedup_ci95(2)), r.speedup_e2e, 100 * r.relative_l2_delta_t)];
        end
    end
    D = d.domain_decomposition;
    q = ["rel_l2_delta_t" "Rel. L2 (dT)"; "training_time_s" "Training time [s]"; "inference_time_s" "Inference, 101x101 grid [s]"; ..
        "max_energy_imbalance" "Max energy imbalance"];
    s = [s; ""; msprintf("DOMAIN DECOMPOSITION (experimental): %s, mean +/- std over %d seeds", D.case_id, D.xpinn.seeds)
         part("Metric", 1:36) + msprintf("%28s %28s", msprintf("XPINN/cPINN (%d params)", D.xpinn.params), ..
             msprintf("Single HeatPINN (%d params)", D.single_domain.params))];
    for i = 1:4,
        a = D.xpinn(q(i, 1));
        b = D.single_domain(q(i, 1));
        s = [s; part(q(i, 2), 1:36) + msprintf("%28s %28s", msprintf("%.5g +/- %.2g", a.mean, a.std), ..
            msprintf("%.5g +/- %.2g", b.mean, b.std))];
    end
endfunction

function ui_bench_pick()
    global TS_G
    TS_G.bench_case = TS_G.h.bcase.value; TS_G.bench_dense = TS_G.h.bgrid.value; TS_G.bench = []; TS_G.msg = ""; ui_show();
endfunction

function ui_bench()
    global TS_G
    ids = ui_bench_cases(); if ~ui_busy(ids(TS_G.bench_case), "benchmark") then return, end
    TS_G.bench = [];
    ui_show();
    b = [];
    e = execstr("b = ts_benchmark(ids(TS_G.bench_case), TS_G.bench_dense == 2, ui_progress);", "errcatch", "n");
    msg = lasterror();
    TS_G.job = [];
    if ~is_handle_valid(TS_G.f) then return, end
    if e <> 0 then TS_G.msg = "Benchmark stopped: " + strcat(msg, " "); else TS_G.bench = b; end
    TS_G.hist = ts_history(25); ui_show();
endfunction

function ui_bench_export()
    global TS_G
    path = uiputfile("*.json", pwd() + filesep() + "thermosim_benchmark_" + TS_G.bench.case_id + ".json", "Export benchmark");
    if path == "" then
        return,
    end
    if fileext(path) == "" then path = path + ".json"; end
    if execstr("mputl(toJSON(TS_G.bench), path)", "errcatch", "n") <> 0 then messagebox(lasterror(), "Export failed", "error", "modal"); end
endfunction
