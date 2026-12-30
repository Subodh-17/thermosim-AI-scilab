// THERMOSIM AI workbench window: Overview, Simulation Workspace, Results & Visualisation, Benchmarks.
// TS_G holds the interface state, TS_V the opened run and its display data.

function thermosim()
    global TS_G TS_V
    if typeof(TS_G) == "st" then if is_handle_valid(TS_G.f) then delete(TS_G.f); end, end
    TS_V = [];
    TS_G = struct("f", [], "body", [], "h", struct(), "page", "overview", "theme", "dark", "case_id", "Case-2B", "cat", list(), "form", struct(), "job", [], ..
        "hist", list(), "msg", "", "sub", "field", "k", 1, "playing", %f, "speed", 3, "lut", 1, "view3d", %f, "ys", 1, "xs", 1, "cmp_solver", 1, "ident", [], "bench", [], "bench_case", 1, "bench_dense", 1);
    TS_G.f = figure("figure_name", "THERMOSIM AI - Scilab", "default_axes", "off", "menubar", "none", "toolbar", "none", "infobar_visible", "off", "dockable", "off", ..
        "position", [40 20 1280 800], "resize", "on", "closerequestfcn", "ui_close()");
    TS_G.f.auto_resize = "on";
    for id = ts_case_ids(), TS_G.cat($ + 1) = ts_catalog(id); end
    TS_G.hist = ts_history(25); ui_form_case(); ui_show();
endfunction

function ui_close()
    global TS_G TS_CANCEL
    TS_CANCEL = %t; TS_G.playing = %f; delete(TS_G.f);
endfunction

// ---- look: colour names map to a slot of the figure's colour map; the three heat maps follow them

function c = ui_palette(theme)
    c = struct("canvas", "#0d0f12", "header", "#111418", "surface", "#14181d", "subtle", "#101317", "border", "#252b33", "strong", "#3b4450", "text", "#e9edf2", "text2", "#bcc5d0", ..
        "muted", "#8e99a6", "accent", "#a3c8f0", "solid", "#3a74b4", "pass", "#86d9b3", "warn", "#ecc87a", "fail", "#f3a3aa", "line1", "#7aaae0", "lineref", "#e0a85a", "linemuted", "#8e99a6", "energy", "#5cc69b", "err", "#ef8790", "white", "#ffffff");
    if theme == "light" then
        c = struct("canvas", "#f3f4f6", "header", "#ffffff", "surface", "#ffffff", "subtle", "#f3f4f6", "border", "#d9dde3", "strong", "#a9b1bc", "text", "#13171c", "text2", "#3a414b", ..
            "muted", "#586170", "accent", "#1d5590", "solid", "#1f5f9e", "pass", "#1d5e41", "warn", "#7a5410", "fail", "#8f2330", "line1", "#1f5f9e", "lineref", "#a5620f", "linemuted", "#6b7480", "energy", "#2a7d58", "err", "#b33a46", "white", "#ffffff");
    end
endfunction

function rgb = ui_rgb(hex)
    rgb = [hex2dec(part(hex, 2:3)) hex2dec(part(hex, 4:5)) hex2dec(part(hex, 6:7))] / 255;
endfunction

function c = ui_hex(name)
    global TS_G
    p = ui_palette(TS_G.theme); c = p(name);
endfunction

function c = ui_col(name)
    c = ui_rgb(ui_hex(name));
endfunction

function i = ui_ci(name)
    global TS_G
    i = find(fieldnames(ui_palette(TS_G.theme)) == name);
endfunction

function map = ui_colormap()
    global TS_G
    p = ui_palette(TS_G.theme); map = [];
    for f = fieldnames(p)', map = [map; ui_rgb(p(f))]; end
    stops = ["#000004 #160b39 #420a68 #6a176e #932667 #bc3754 #dd513a #f37819 #fca50a #f6d746 #fcffa4"
             "#00224e #123570 #3b496c #575d6d #707173 #8a8678 #a59c74 #c3b369 #e1cc55 #fee838 #fee838"
             "#440154 #482878 #3e4989 #31688e #26828e #1f9e89 #35b779 #6ece58 #b5de2b #e2e418 #fde725"];
    for i = 1:3
        s = tokens(stops(i), " "); v = [];
        for j = 1:size(s, "*"), v = [v; ui_rgb(s(j))]; end
        L = []; for j = 1:3, L = [L interp1(linspace(0, 1, 11)', v(:, j), linspace(0, 1, 64)', "linear")]; end
        map = [map; L];
    end
endfunction

function M = ui_index(T, lo, hi, lut)
    // Temperatures to colour-map slots.
    M = 20 + 64 * (lut - 1) + 1 + min(63, max(0, floor((T - lo) / max(hi - lo, 1e-30) * 64)));
endfunction

function h = ui(parent, style, pos, str, varargin)
    // One control; pos = [x y w h] in design pixels from the parent's top-left corner, so everything scales with the window.
    s = [1280 800]; if parent.type == "uicontrol" then s = parent.user_data; end
    n = [pos(1) / s(1), 1 - (pos(2) + pos(4)) / s(2), pos(3) / s(1), pos(4) / s(2)];
    bg = "surface"; fg = "text"; extra = list();
    select style
    case "frame" then extra = list("relief", "flat", "user_data", pos(3:4));
    case "pushbutton" then bg = "subtle"; extra = list("relief", "flat");
    case "listbox" then bg = "subtle"; fg = "text2"; extra = list("fontname", "Consolas", "relief", "flat");
    end
    if style == "text" | style == "checkbox" then bg = parent.tag; end
    if parent.type == "uicontrol" & style == "checkbox" then bg = parent.tag; end
    k = 1; tag = "";
    while k <= length(varargin) // colours may be given by name
        if varargin(k) == "bg" then bg = varargin(k + 1); varargin(k) = null(); varargin(k) = null();
        elseif varargin(k) == "fg" then fg = varargin(k + 1); varargin(k) = null(); varargin(k) = null();
        else k = k + 2; end
    end
    if style == "frame" then tag = bg; end
    if style == "edit" | style == "popupmenu" then
        // These two ignore dark colours, so they stay light in both themes.
        h = uicontrol(parent, "style", style, "units", "normalized", "position", n, "fontunits", "points", "fontsize", 11, "fontname", "Segoe UI", ..
            "backgroundcolor", [1 1 1], "foregroundcolor", ui_rgb("#13171c"), "string", str, varargin(:));
    else
        if style == "listbox" then varargin = lstcat(extra, varargin); else varargin = lstcat(list("fontname", "Segoe UI"), extra, varargin); end
        h = uicontrol(parent, "style", style, "units", "normalized", "position", n, "fontunits", "points", "fontsize", 11, ..
            "backgroundcolor", ui_col(bg), "foregroundcolor", ui_col(fg), "string", str, varargin(:));
    end
    if tag <> "" then h.tag = tag; end
endfunction

function fr = ui_card(parent, pos, varargin)
    // A bordered panel.
    fr = ui(parent, "frame", pos, "", varargin(:), "border", createBorder("line", ui_hex("border"), 1));
endfunction

function h = ui_label(parent, pos, str, fg, varargin)
    h = ui(parent, "text", pos, str, "fg", fg, varargin(:));
endfunction

function h = ui_head(parent, pos, str)
    h = ui(parent, "text", pos, str, "fontweight", "bold", "fontsize", 14);
endfunction

function fr = ui_para(parent, pos, str, fg, sz)
    // Wrapped text: a frame with one label per line, because text controls do not wrap.
    if argn(2) < 5 then sz = 11; end
    fr = ui(parent, "frame", pos, "", "bg", parent.tag); ui_fill(fr, str, fg, sz);
endfunction

function ui_fill(fr, str, fg, sz)
    if fr.children <> [] then delete(fr.children); end
    s = fr.user_data; L = ui_wrap(str, floor(s(1) / (sz * 0.5))); h = sz + 5; n = min(size(L, "*"), max(1, floor(s(2) / h)));
    if n < size(L, "*") then L(n) = L(n) + " …"; end
    for i = 1:n, ui_label(fr, [0 (i - 1) * h s(1) h], L(i), fg, "fontsize", sz, "tooltipstring", ui_if(n < size(L, "*"), strcat(str, " "), "")); end
endfunction

function L = ui_wrap(str, n)
    // Splits text at spaces into lines of at most n characters.
    L = [];
    for i = 1:size(str, "*")
        w = strsplit(str(i), " "); cur = w(1);
        for j = 2:size(w, "*")
            if length(cur) + 1 + length(w(j)) > n then L = [L; cur]; cur = w(j); else cur = cur + " " + w(j); end
        end
        L = [L; cur];
    end
endfunction

function h = ui_button(parent, pos, str, cb, varargin)
    h = ui(parent, "pushbutton", pos, str, "callback", cb, "callback_type", 0, varargin(:));
endfunction

function h = ui_tab(parent, pos, str, cb, on)
    c = "text2"; b = "subtle"; if on then c = "accent"; b = "border"; end
    h = ui_button(parent, pos, str, cb, "fg", c, "bg", b);
endfunction

function c = ui_tone(status)
    select status
    case "pass" then c = "pass";
    case "fail" then c = "fail";
    case "insufficient_evidence" then c = "fail";
    case "reference_only" then c = "accent";
    case "not_run" then c = "muted";
    case "not_applicable" then c = "muted";
    case "pending" then c = "muted";
    else c = "warn"; end
endfunction

function u = ui_units(p)
    // Units as printed text.
    u = ts_units(p); for f = fieldnames(u)', u(f) = strsubst(strsubst(u(f), "^2", "²"), "*", "·"); u(f) = strsubst(u(f), "^3", "³"); end
endfunction

// ---- navigation

function ui_show(page)
    // (Re)draws the current page.
    global TS_G
    if argn(2) == 1 then
        if page == "results" & typeof(TS_V_run()) <> "st" then return, end
        TS_G.page = page; if page <> "results" then TS_G.playing = %f; end
    end
    f = TS_G.f; scf(f); f.immediate_drawing = "off";
    f.color_map = ui_colormap(); f.background = ui_ci("surface"); // shows around every plot
    if TS_G.body <> [] then if is_handle_valid(TS_G.body) then delete(TS_G.body); end, end
    TS_G.h = struct();
    root = ui(f, "frame", [0 0 1280 800], "", "bg", "canvas"); TS_G.body = root;
    nav = ui(root, "frame", [0 0 1280 48], "", "bg", "header");
    ui_label(nav, [18 5 200 22], "THERMOSIM AI", "text", "fontweight", "bold", "fontsize", 16);
    ui_label(nav, [18 27 330 16], "Physics-Informed Heat Transfer Simulation", "muted", "fontsize", 10);
    n = ["overview" "Overview"; "workspace" "Simulation Workspace"; "results" "Results & Visualisation"; "identify" "Find Properties"; "benchmarks" "Benchmarks"]; x = 400;
    for i = 1:5
        w = 34 + 7 * length(n(i, 2)); h = ui_tab(nav, [x 9 w 30], n(i, 2), "ui_show(""" + n(i, 1) + """)", TS_G.page == n(i, 1)); x = x + w + 8;
        if n(i, 1) == "results" & typeof(TS_V_run()) <> "st" then h.enable = "off"; h.tooltipstring = "Run a simulation first, or open one from the history"; end
    end
    s = "Light theme"; if TS_G.theme == "light" then s = "Dark theme"; end
    ui_button(nav, [1160 9 104 30], s, "ui_theme()");
    ui_strip(root);
    pg = ui(root, "frame", [0 76 1280 724], "", "bg", "canvas");
    execstr("ui_page_" + TS_G.page + "(pg)");
    f.immediate_drawing = "on";
endfunction

function r = TS_V_run()
    global TS_V
    r = []; if typeof(TS_V) == "st" then r = TS_V.run; end
endfunction

function ui_theme()
    global TS_G
    if TS_G.theme == "dark" then TS_G.theme = "light"; else TS_G.theme = "dark"; end
    ui_read(); ui_show();
endfunction

function ui_strip(root)
    // Selected case, active run, its status and validation.
    global TS_G
    b = ui(root, "frame", [0 48 1280 27], "", "bg", "subtle"); r = TS_V_run();
    ui_label(b, [18 4 180 18], "Selected case  " + TS_G.case_id, "text2");
    if typeof(TS_G.job) == "st" then
        ui_label(b, [220 4 330 18], "Active run  " + TS_G.job.case_id + " · " + ts_mode_label(TS_G.job.mode), "text2");
        TS_G.h.status = ui_label(b, [560 4 520 18], "Status  running", "accent");
    elseif typeof(r) == "st" then
        ui_label(b, [220 4 330 18], "Active run  " + part(r.simulation_id, 1:8) + "… · " + r.p.case_id + " · " + ts_mode_label(r.request.mode), "text2");
        ui_label(b, [560 4 150 18], "Status  " + r.status, "pass");
        ui_label(b, [720 4 540 18], ui_badge(r), ui_tone(r.validation_status));
    else
        ui_label(b, [220 4 330 18], "No active run", "muted");
    end
endfunction

function s = ui_badge(r)
    // Short validation label used in the history and the context strip.
    if r.status == "cancelled" then s = "Cancelled (Not Validated)"; return, end
    if r.status == "failed" then s = "Failed (Not Validated)"; return, end
    if r.request.mode == "pinn_newton" then
        s = "Verified Live"; if r.validation_status == "fail" then s = "Verification Failed"; elseif r.validation_status <> "pass" then s = "Verified Live (Limited)"; end
        return
    end
    select r.validation_status
    case "pass" then s = "Canonical Validated";
    case "pass_with_limitations" then s = "Validated (Caveats)";
    case "reference_only" then s = "Reference Solver"; if r.reference_quality_kind == "coarse_on_grid_cn" then s = "Reference (Coarse Grid)"; end
    case "fail" then s = "Validation Failed";
    case "insufficient_evidence" then s = "Insufficient Evidence";
    case "unvalidated" then s = "Custom / Unvalidated";
    else s = "Pending Validation"; end
endfunction

// ---- overview

function ui_page_overview(pg)
    global TS_G
    ui_label(pg, [18 6 300 26], "THERMOSIM AI", "text", "fontweight", "bold", "fontsize", 20);
    ui_label(pg, [18 32 700 18], "Physics-informed temperature prediction and heat-transfer simulation.", "accent", "fontsize", 13);
    ui_para(pg, [18 52 760 36], "Simulate transient heat conduction, predict temperature distributions and evaluate physical consistency using PINNs and numerical reference solvers.", "text2");
    ui_label(pg, [18 88 500 18], "Governing equation: ρ · cₚ · ∂T/∂t = ∇·(k ∇T)", "muted", "fontname", "Segoe UI Symbol");
    ui_button(pg, [900 16 170 34], "New Simulation", "ui_show(""workspace"")", "bg", "solid", "fg", "white");
    ui_button(pg, [1082 16 180 34], "Performance Benchmarks", "ui_show(""benchmarks"")");
    L = ts_limits();
    s = ["Compute Engine" "Scilab " + strsubst(getversion(), "scilab-", ""); "Compute Device" msprintf("CPU · %s logical cores", getenv("NUMBER_OF_PROCESSORS", "?")); "Model Architectures" "mlp, step_lifted"
         "Grid & Resource Limits" msprintf("%s pts max / 2D preset %s · timeout %ds · train ≤ %s", ts_commas(L.max_total), ts_commas(L.max_canonical_2d), L.timeout_s, ts_commas(L.max_adam))];
    x = 18; w = [230 230 230 520];
    for i = 1:4
        c = ui_card(pg, [x 112 w(i) 50]); x = x + w(i) + 11.3;
        ui_label(c, [12 5 w(i) - 20 16], s(i, 1), "muted", "fontsize", 10); ui_label(c, [12 23 w(i) - 16 20], s(i, 2), "text");
    end
    ui_head(pg, [18 168 400 22], "Physical Benchmark Configurations");
    for i = 1:length(TS_G.cat)
        d = TS_G.cat(i); p = d.p; u = ui_units(p);
        c = ui_card(pg, [18 + 415 * modulo(i - 1, 3), 194 + 158 * floor((i - 1) / 3), 405, 150]);
        ui_label(c, [12 8 80 20], p.case_id, "accent", "fontweight", "bold", "fontsize", 14); ui_label(c, [92 10 30 16], msprintf("%dD", p.dim), "muted");
        select d.assess.overall_status
        case "pass" then b = ts_arch(d.model_type);
        case "pass_with_limitations" then b = ts_arch(d.model_type) + " (Caveats)";
        case "reference_only" then b = "Reference Only";
        case "fail" then b = "Validation Failed";
        else b = "Insufficient Evidence"; end
        ui_label(c, [150 9 240 18], b, ui_tone(d.assess.overall_status), "horizontalalignment", "right", "tooltipstring", d.assess.overall_label);
        ui_para(c, [12 30 380 34], p.description, "text2");
        g = msprintf("Lx = %g", p.Lx); if p.dim == 2 then g = msprintf("%g × %g", p.Lx, p.Ly); end
        un = "SI (m, s, K)"; if ts_dimless(p) then un = "Dimensionless"; else g = g + " m"; end
        tm = msprintf("%g", p.t_max); if ~ts_dimless(p) then tm = tm + " s"; end
        ui_label(c, [12 66 240 17], "Material  " + stripblanks(strtok(p.mat.name, "(")), "muted"); ui_label(c, [258 66 135 17], "Units  " + un, "muted");
        ui_label(c, [12 84 240 17], "Domain  " + g, "muted"); ui_label(c, [258 84 135 17], "Duration  " + tm, "muted");
        ui_label(c, [12 102 385 17], "Modes  " + strcat(ui_modes(d.modes), ", "), "muted", "fontsize", 9);
        ui_button(c, [300 121 92 23], "Configure", "ui_pick(""" + p.case_id + """)", "fg", "accent", "tooltipstring", "Open " + p.case_id + " in the workspace");
    end
    c = ui_card(pg, [18 512 1244 204]);
    ui_head(c, [12 6 300 20], "Session Simulation History");
    if length(TS_G.hist) == 0 then
        ui_para(c, [12 40 1180 40], "No simulations executed yet. Select a canonical preset above or open the Simulation Workspace to run a PINN or reference simulation.", "muted"); return
    end
    ui_label(c, [14 30 1200 17], ui_history_row(["ID" "Case" "Mode" "Architecture" "Backend" "Validation" "Status" "Submitted" "Elapsed"]), "muted", "fontname", "Consolas");
    s = [];
    for i = 1:length(TS_G.hist)
        r = TS_G.hist(i); a = "—"; if r.model_type <> "" then a = ts_arch(r.model_type); end
        s = [s; ui_history_row([part(r.simulation_id, 1:8) + "…" r.p.case_id ts_mode_label(r.request.mode) a r.request.backend ui_badge(r) r.status part(r.submitted, 1:19) msprintf("%.3f s", r.timing.total)])];
    end
    TS_G.h.hist = ui(c, "listbox", [12 49 1218 148], s, "value", 1);
    ui_button(c, [1040 5 90 22], "Inspect", "ui_inspect()", "fg", "accent"); ui_button(c, [1140 5 90 22], "Delete", "ui_delete()", "fg", "fail");
endfunction

function s = ui_history_row(v)
    w = [11 16 20 20 12 27 11 21 10]; s = "";
    for i = 1:9, s = s + part(v(i), 1:w(i)); end
endfunction

function s = ui_modes(m)
    s = m; for i = 1:size(m, "*"), s(i) = ts_mode_label(m(i)); end
endfunction

function ui_pick(id)
    global TS_G
    TS_G.case_id = id; ui_form_case(); ui_show("workspace");
endfunction

function r = ui_selected_run()
    global TS_G
    r = []; k = TS_G.h.hist.value; if k <> [] then if k(1) > 0 then r = TS_G.hist(k(1)); end, end
endfunction

function ui_inspect()
    global TS_G
    r = ui_selected_run(); if typeof(r) <> "st" then return, end
    if r.status <> "completed" then
        s = r.error; if s == "" then s = "This run did not finish."; end
        messagebox(s, "Run " + r.status, "info", "modal"); return
    end
    v = [];
    if execstr("v = ts_load_run(r.simulation_id);", "errcatch", "n") <> 0 then messagebox(lasterror(), "Cannot open this run", "error", "modal"); return, end
    ui_open(v); ui_show("results");
endfunction

function ui_delete()
    global TS_G TS_V
    r = ui_selected_run(); if typeof(r) <> "st" then return, end
    if messagebox(["Delete run " + r.simulation_id + " (" + r.p.case_id + ")?"; "Its stored result cannot be recovered."], "Delete run", "question", ["Delete" "Keep"], "modal") <> 1 then return, end
    ts_delete_run(r.simulation_id); v = TS_V_run();
    if typeof(v) == "st" then if v.simulation_id == r.simulation_id then TS_V = []; end, end
    TS_G.hist = ts_history(25); ui_show();
endfunction

// ---- workspace

function ui_form_case()
    // Fills the form from the selected canonical case.
    global TS_G
    p = ts_case(TS_G.case_id); d = TS_G.cat(find(ts_case_ids() == TS_G.case_id)); q = ts_request(TS_G.case_id); F = struct(); s = "%.10g";
    F.custom = "0"; F.mode_ = "pinn_newton"; F.backend = "auto"; F.solver = "auto"; if p.case_id == "Case-2B" then F.solver = "crank_nicolson"; end
    F.nx = msprintf(s, q.nx); F.ny = msprintf(s, max(51, q.ny)); F.nt = msprintf(s, q.nt); F.t_max = msprintf(s, p.t_max);
    F.arch = "mlp"; if d.model_type == "step_lifted" then F.arch = "step_lifted"; end
    F.steps = "300"; F.nint = "1024"; F.seed = "42";
    F.name = p.mat.name; F.k = msprintf(s, p.mat.k); F.rho = msprintf(s, p.mat.rho); F.cp = msprintf(s, p.mat.cp);
    F.Lx = msprintf(s, p.Lx); F.Ly = "0.3"; if p.dim == 2 then F.Ly = msprintf(s, p.Ly); end
    // The form knows three shapes; other canonical fields (Case-1B's cosine, Case-0's sine) start from their minimum and range.
    [X, Y] = ts_nodes(linspace(0, p.Lx, 101), ui_if(p.dim == 2, linspace(0, F_num(F.Ly), 101), [])); T0 = ts_ic(p, X, Y);
    F.ic = "uniform"; F.t0 = msprintf(s, min(T0)); F.amp = "0"; F.cx = msprintf(s, p.Lx / 2); F.cy = msprintf(s, F_num(F.Ly) / 2); F.sigma = "0.05";
    if p.ic.kind == "gaussian_hotspot" then F.ic = p.ic.kind; F.t0 = msprintf(s, p.ic.t0); F.amp = msprintf(s, p.ic.amp);
    elseif max(T0) - min(T0) > 1e-9 then F.ic = "sine"; F.amp = msprintf(s, max(T0) - min(T0)); end
    for f = ts_faces(p)
        b = p.bcs(f); F("bk_" + f) = b.kind; F("bv_" + f) = "0"; F("bh_" + f) = "250"; F("bt_" + f) = "300";
        if b.kind == "robin" then F("bh_" + f) = msprintf(s, b.h); F("bt_" + f) = msprintf(s, b.t_inf); else F("bv_" + f) = msprintf(s, b.value); end
    end
    TS_G.form = F; TS_G.msg = "";
endfunction

function v = ui_if(c, a, b)
    v = b; if c then v = a; end
endfunction

function v = F_num(s)
    // Text to number; anything that is not entirely a number gives %nan.
    s = stripblanks(s); v = %nan; if s == "" then return, end
    [v, rest] = strtod(s); if rest <> "" then v = %nan; end
endfunction

function ui_read()
    // Copies the visible inputs into the form.
    global TS_G
    if TS_G.page <> "workspace" then return, end
    for k = fieldnames(TS_G.h)'
        if part(k, 1:2) == "e_" then TS_G.form(part(k, 3:$)) = TS_G.h(k).string; end
        if part(k, 1:2) == "p_" then v = TS_G.h(k).user_data; TS_G.form(part(k, 3:$)) = v(TS_G.h(k).value); end
    end
endfunction

function [r, p] = ui_request()
    // The form as a simulation request; p is the physics it describes.
    global TS_G
    F = TS_G.form; r = ts_request(TS_G.case_id); p = ts_case(TS_G.case_id);
    r.mode = F.mode_; r.backend = F.backend; r.solver = F.solver; r.nx = F_num(F.nx); r.nt = F_num(F.nt); if p.dim == 2 then r.ny = F_num(F.ny); end
    r.train = struct("model_type", F.arch, "adam_steps", F_num(F.steps), "n_interior", F_num(F.nint), "seed", F_num(F.seed));
    if F.custom == "1" then
        for f = ts_faces(p)
            if F("bk_" + f) == "robin" then b(f) = ts_bc("robin", F_num(F("bh_" + f)), F_num(F("bt_" + f))); else b(f) = ts_bc(F("bk_" + f), F_num(F("bv_" + f))); end
        end
        ic = ts_ic_spec(F.ic, F_num(F.t0), F_num(F.amp), F_num(F.cx), F_num(F.cy), F_num(F.sigma));
        p = ts_custom(p.dim, F.name, F_num(F.k), F_num(F.rho), F_num(F.cp), F_num(F.Lx), F_num(F.Ly), F_num(F.t_max), ic, b); r.custom = p;
    end
endfunction

function ui_field(parent, pos, key, label, unit, on)
    // Label above a text input bound to form(key).
    global TS_G
    ui_label(parent, [pos(1) pos(2) pos(3) - 80 * (unit <> "") 16], label, "muted", "fontsize", 10);
    if unit <> "" then ui_label(parent, [pos(1) + pos(3) - 78 pos(2) 78 16], unit, "muted", "fontsize", 10, "horizontalalignment", "right"); end
    TS_G.h("e_" + key) = ui(parent, "edit", [pos(1) pos(2) + 17 pos(3) 24], TS_G.form(key), "enable", ui_if(on, "on", "off"), "callback", "ui_changed()", "tooltipstring", label);
endfunction

function ui_choice(parent, pos, key, label, opts, on)
    // Label above a menu bound to form(key); opts rows: value, text.
    global TS_G
    if label <> "" then ui_label(parent, [pos(1) pos(2) pos(3) 16], label, "muted", "fontsize", 10); end
    k = find(opts(:, 1) == TS_G.form(key)); if k == [] then k = 1; TS_G.form(key) = opts(1, 1); end
    TS_G.h("p_" + key) = ui(parent, "popupmenu", [pos(1) pos(2) + 17 pos(3) 24], opts(:, 2), "value", k, "user_data", opts(:, 1), "enable", ui_if(on, "on", "off"), "callback", "ui_read(); ui_show()");
endfunction

function ui_page_workspace(pg)
    global TS_G
    d = TS_G.cat(find(ts_case_ids() == TS_G.case_id)); p = d.p; cust = TS_G.form.custom == "1"; busy = typeof(TS_G.job) == "st";
    u = ui_units(p); if cust then u = ui_units(ts_case("Case-1A")); end
    c = ui_card(pg, [18 8 1244 58]); names = [];
    for i = 1:length(TS_G.cat), q = TS_G.cat(i).p; names = [names; msprintf("%s (%dD • %s)", q.case_id, q.dim, q.mat.name)]; end
    ui_head(c, [12 4 200 20], "Simulation Workspace");
    TS_G.h.case_ = ui(c, "popupmenu", [12 27 300 24], names, "value", find(ts_case_ids() == TS_G.case_id), "callback", "ui_case_changed()", "tooltipstring", "Canonical preset");
    ui_button(c, [324 27 270 24], ui_if(cust, "Custom Overrides Active (Unvalidated)", "Canonical Configuration (Locked)"), "ui_custom()", "fg", ui_if(cust, "warn", "pass"), "tooltipstring", "Switch between the locked canonical physics and your own values");
    if cust then ui_button(c, [604 27 140 24], "Reset to Canonical", "ui_form_case(); ui_show()"); end
    if busy then
        // Scilab runs no callback during a job, but the state of a checkbox can be read
        TS_G.h.cancel = ui(c, "checkbox", [1000 14 100 32], "Cancel", "fg", "fail"); ui_button(c, [1110 14 122 32], "Running...", "", "enable", "off");
    else
        TS_G.h.run = ui_button(c, [1090 14 142 32], "Run Simulation", "ui_run()", "bg", "solid", "fg", "white");
    end
    m = "No canonical checkpoint (reference only)"; if d.has_ckpt then m = ts_arch(d.model_type) + "   •   SHA-256: " + part(d.sha, 1:12); end
    if TS_G.form.mode_ == "pinn_newton" then m = ts_arch("newton"); end
    ui_label(pg, [20 70 1240 18], p.case_id + "  " + p.description + "   •   Model: " + m, "text2");
    if cust then ui_label(pg, [20 88 1240 16], "Custom Configuration Warning: results of modified material, geometry, initial temperature or boundaries are not covered by the canonical evidence. Only the High-Accuracy PINN checks them, live against an independent solution.", "warn", "fontsize", 10); end

    c = ui_card(pg, [18 108 408 608]); ui_head(c, [12 8 380 20], "1. Solver, Device & Grid Resolution");
    o = ["pinn_newton" "High-Accuracy PINN (Gauss–Newton, Verified Live)"]; if d.has_ckpt & ~cust then o = [o; "pinn_pretrained" "Canonical Pretrained PINN (Original Project)"]; end
    o = [o; "reference" "Reference Solver (Analytical / Crank–Nicolson)"; "pinn_train" "On-Demand PINN Training (Bounded)"];
    ui_choice(c, [12 34 382 40], "mode_", "Execution Mode", o, ~busy);
    ui_label(c, [12 84 180 16], "Compute Device", "muted", "fontsize", 10); ui(c, "popupmenu", [12 101 184 24], ["CPU"; "CUDA (not available in Scilab)"], "value", 1, "enable", "off", "tooltipstring", "Scilab runs on the CPU only");
    ui_choice(c, [210 84 184 40], "backend", "Parallel Backend", ["auto" "Engine Native"; "seq_cpu" "Sequential CPU (seq_cpu)"; "thread_cpu" "Multi-Threaded CPU (thread_cpu)"], ~busy);
    y = 134;
    select TS_G.form.mode_
    case "reference" then
        o = ["auto" "Auto (Analytical if available, else Crank–Nicolson)"; "crank_nicolson" "Sparse Crank–Nicolson (FDM)"; "spectral" "Spectral (Exact in Time)"];
        if ~cust & ts_has_analytical(p.case_id) then o = [o; "analytical" "Closed-Form Analytical Series"]; end
        ui_choice(c, [12 y 382 40], "solver", "Reference Solver", o, ~busy);
    case "pinn_newton" then
        ui_para(c, [12 y 382 90], ui_if(cust, msprintf("Trains a new network for these values with the Gauss–Newton method (about %s), then checks it against an independent spectral solution.", ui_if(p.dim == 2, "80 seconds", "15 seconds")), "Uses the network trained in this Scilab version and checks it live against an independent spectral solution."), "text2", 10);
    case "pinn_train" then
        o = ["mlp" "HeatPINN (MLP)"]; if execstr("[r, q] = ui_request(); ts_step_lift(q);", "errcatch", "n") == 0 then o = [o; "step_lifted" "StepLiftedHeatPINN"]; end
        ui_choice(c, [12 y 184 40], "arch", "Architecture", o, ~busy); ui_field(c, [210 y 184 40], "steps", "Adam steps (10–2000)", "", ~busy);
        ui_field(c, [12 y + 48 184 40], "nint", "Interior points (64–4096)", "", ~busy); ui_field(c, [210 y + 48 184 40], "seed", "PRNG seed", "", ~busy);
    end
    y = 242; ui_label(c, [12 y 200 18], "Discretization & Time Horizon", "text2", "tooltipstring", "Odd grid sizes >= 3 are required by the composite Simpson First-Law energy quadrature.");
    v = ts_validated_grid(p); g = strsubst(ts_grid_text(v(1), v(2), v(3)), "x", "×");
    if ~cust then ui_button(c, [204 y - 3 190 22], "Use Validated Grid (" + g + ")", "ui_validated_grid()", "fg", "accent", "enable", ui_if(busy, "off", "on")); end
    ui_field(c, [12 y + 24 184 40], "nx", "Spatial nx (odd)", "", ~busy); if p.dim == 2 then ui_field(c, [210 y + 24 184 40], "ny", "Spatial ny (odd)", "", ~busy); end
    ui_field(c, [12 y + 72 184 40], "nt", "Time steps nt (odd)", "", ~busy); ui_field(c, [210 y + 72 184 40], "t_max", "Duration t_max", u.time, cust & ~busy);
    TS_G.h.budget = ui_label(c, [12 y + 122 382 18], "", "accent");
    TS_G.h.errors = ui_para(c, [12 y + 146 382 206], "", "fail");

    c = ui_card(pg, [436 108 408 608]); ui_head(c, [12 8 300 20], "2. Material, Geometry & Initial Field"); on = cust & ~busy;
    if ~cust then ui_label(c, [300 10 94 16], "Locked to preset", "muted", "fontsize", 10, "horizontalalignment", "right"); end
    ui_field(c, [12 34 382 40], "name", "Material name", "", on);
    ui_field(c, [12 82 184 40], "k", "Thermal cond. k", u.k, on); ui_field(c, [210 82 184 40], "rho", "Density ρ", u.rho, on);
    ui_field(c, [12 130 184 40], "cp", "Specific heat cₚ", u.cp, on);
    ui_label(c, [210 130 184 16], "Diffusivity α = k / (ρ cₚ)", "muted", "fontsize", 10); TS_G.h.alpha = ui_label(c, [210 150 184 20], "", "accent");
    ui_field(c, [12 178 184 40], "Lx", "Length Lₓ", u.coord, on); if p.dim == 2 then ui_field(c, [210 178 184 40], "Ly", "Height L_y", u.coord, on); end
    ui_choice(c, [12 230 382 40], "ic", "Initial condition profile", ["uniform" "Uniform Baseline Temperature"; "gaussian_hotspot" "Gaussian Hotspot"; "sine" "Sinusoidal Mode"], on);
    ui_field(c, [12 278 184 40], "t0", "Baseline T₀", u.temp, on);
    if TS_G.form.ic <> "uniform" then ui_field(c, [210 278 184 40], "amp", "Amplitude ΔT", u.temp, on); end
    if TS_G.form.ic == "gaussian_hotspot" then
        ui_field(c, [12 326 120 40], "cx", "Center x [" + u.coord + "]", "", on); if p.dim == 2 then ui_field(c, [143 326 120 40], "cy", "Center y [" + u.coord + "]", "", on); end
        ui_field(c, [274 326 120 40], "sigma", "Width σ [" + u.coord + "]", "", on);
    end
    TS_G.h.schema = ui(c, "frame", [12 380 382 216], "");

    c = ui_card(pg, [854 108 408 608]); ui_head(c, [12 8 380 20], "3. Thermal Boundary Conditions");
    ui_para(c, [12 30 382 34], "Neumann prescribes inward flux q'''' (0 = adiabatic); Robin models convection h(T − T∞).", "muted", 10);
    k = 0; o = ["dirichlet" "Dirichlet (Fixed T)"; "neumann" "Neumann (Inward Flux q'''')"; "robin" "Robin (Convection h, T∞)"];
    for f = ts_faces(p)
        b = ui_card(c, [12 72 + 132 * k 382 124], "bg", "subtle"); k = k + 1;
        ui_label(b, [10 6 200 18], convstr(f, "u") + " boundary", "text", "fontweight", "bold");
        ui_choice(b, [10 24 360 40], "bk_" + f, "", o, on);
        select TS_G.form("bk_" + f)
        case "robin" then ui_field(b, [10 72 172 40], "bh_" + f, "h", u.h, on); ui_field(b, [198 72 172 40], "bt_" + f, "T∞", u.temp, on);
        case "neumann" then ui_field(b, [10 72 360 40], "bv_" + f, "Inward flux q''''", u.flux, on);
        else ui_field(b, [10 72 360 40], "bv_" + f, "Prescribed T", u.temp, on); end
    end
    ui_changed();
endfunction

function ui_changed()
    // Re-reads the form and refreshes everything derived from it.
    global TS_G
    ui_read(); [r, p] = ui_request(); e = ts_validate(r); L = ts_limits(); u = ui_units(p); H = TS_G.h;
    ny = 1; if p.dim == 2 then ny = r.ny; end
    n = r.nx * ny * r.nt; cap = L.max_total; if typeof(r.custom) <> "st" & p.dim == 2 & r.mode <> "pinn_train" & max([r.nx ny r.nt]) <= 101 then cap = L.max_canonical_2d; end
    if isnan(n) then s = "—"; else s = ts_commas(n); end
    H.budget.string = "Evaluation budget: " + s + " / " + ts_commas(cap) + " pts"; H.budget.foregroundcolor = ui_col(ui_if(isnan(n) | n > cap, "fail", "accent"));
    a = p.mat.k / (p.mat.rho * p.mat.cp); if isnan(a) | isinf(a) then s = "—"; else s = msprintf("%.4e ", a) + u.alpha; end
    H.alpha.string = s;
    s = TS_G.msg; if e <> [] then s = e; end
    ui_fill(H.errors, s, "fail", 11);
    if isfield(H, "run") then H.run.enable = ui_if(e == [], "on", "off"); end
    ui_schematic(H.schema, p, u);
endfunction

function ui_case_changed()
    global TS_G
    ids = ts_case_ids(); TS_G.case_id = ids(TS_G.h.case_.value); ui_form_case(); ui_show();
endfunction

function ui_custom()
    global TS_G
    if TS_G.form.custom == "1" then ui_form_case();
    else ui_read(); TS_G.form.custom = "1"; if TS_G.form.mode_ == "pinn_pretrained" then TS_G.form.mode_ = "reference"; end
        if TS_G.form.solver == "analytical" then TS_G.form.solver = "auto"; end, end
    ui_show();
endfunction

function ui_validated_grid()
    global TS_G
    ui_read(); v = ts_validated_grid(ts_case(TS_G.case_id)); TS_G.form.nx = string(v(1)); TS_G.form.nt = string(v(3)); if v(2) > 0 then TS_G.form.ny = string(v(2)); end
    ui_show();
endfunction

function ui_schematic(fr, p, u)
    // The domain with its initial field, coloured boundaries and their values.
    if fr.children <> [] then delete(fr.children); end
    if ~and([ts_pos(p.Lx), p.dim == 1 | ts_pos(p.Ly)]) then return, end
    ui_label(fr, [8 4 366 16], msprintf("Physical Domain & Boundary Schematic (%dD)", p.dim), "text2", "fontsize", 10);
    g = ui(fr, "frame", [0 20 382 176], ""); a = ui_axes(g, [0 0 1 1]); a.margins = [0 0 0 0]; a.axes_visible = "off"; a.box = "off"; a.data_bounds = [0 0; 382 176];
    w = 150; h = 40; if p.dim == 2 then h = max(76, min(120, w * p.Ly / p.Lx)); end
    x0 = 116; y0 = 88 - h / 2; x = linspace(0, p.Lx, 41); y = []; if p.dim == 2 then y = linspace(0, p.Ly, 31); end
    [X, Y] = ts_nodes(x, y); T0 = ts_ic(p, X, Y); lo = min(T0); hi = max(T0);
    if ~(hi - lo > 1e-9) then M = ui_ci("border") * ones(2, 2); else M = matrix(ui_index(T0, lo, hi, 1), 41, -1)'; M = M($:-1:1, :); end
    Matplot1(M, [x0 y0 x0 + w y0 + h]);
    for f = ts_faces(p)
        b = p.bcs(f);
        if b.kind == "dirichlet" then c = "warn"; s = msprintf("T = %g ", b.value) + u.temp;
        elseif b.kind == "robin" then c = "accent"; s = [msprintf("h = %g", b.h); msprintf("T∞ = %g ", b.t_inf) + u.temp];
        else c = "pass"; s = msprintf("q'''' = %g", b.value); if b.value == 0 then c = "muted"; s = ["q'''' = 0"; "(Adiabatic)"]; end, end
        select f
        case "left" then xx = [x0 x0]; yy = [y0 y0 + h]; at = [6 88];
        case "right" then xx = [x0 x0] + w; yy = [y0 y0 + h]; at = [x0 + w + 8 88];
        case "bottom" then xx = [x0 x0 + w]; yy = [y0 y0]; at = [x0 y0 - 26];
        else xx = [x0 x0 + w]; yy = [y0 y0] + h; at = [x0 y0 + h + 6]; end
        xpoly(xx, yy, "lines"); e = gce(); e.foreground = ui_ci(c); e.thickness = 4;
        if at(1) == x0 then s = strcat(s, " "); end
        xstring(at(1), at(2) - 14 * (size(s, "*") > 1) * (at(1) <> x0), strcat([convstr(f, "u"); s], ui_if(at(1) == x0, "  ", ascii(10)))); 
        e = gce(); e.font_foreground = ui_ci(c); e.font_size = 1; if at(1) <> x0 then e.text = [convstr(f, "u"); s]; end
    end
    s = msprintf("Rod length Lx = %g ", p.Lx) + u.coord; if p.dim == 2 then s = msprintf("Lx = %g × Ly = %g ", p.Lx, p.Ly) + u.coord; end
    if isnan(lo) then ui_label(fr, [8 196 366 16], s, "muted", "fontsize", 10); return, end
    ui_label(fr, [8 196 366 16], s + msprintf("   •   T₀ in [%.5g, %.5g] ", lo, hi) + u.temp, "muted", "fontsize", 10);
endfunction

// ---- running

function ui_progress(frac, msg)
    global TS_G TS_CANCEL
    if ~is_handle_valid(TS_G.f) then TS_CANCEL = %t; return, end
    if isfield(TS_G.h, "status") then if is_handle_valid(TS_G.h.status) then TS_G.h.status.string = msprintf("Status  running · %3d%%  ", round(100 * frac)) + msg; end, end
    drawnow();
    if isfield(TS_G.h, "cancel") then if is_handle_valid(TS_G.h.cancel) then TS_CANCEL = TS_G.h.cancel.value == 1; end, end
endfunction

function ok = ui_busy(case_id, mode_)
    // Claims the single job slot; false while another job is running.
    global TS_G
    ok = typeof(TS_G.job) <> "st";
    if ok then TS_G.playing = %f; TS_G.msg = ""; TS_G.job = struct("case_id", case_id, "mode", mode_); end
endfunction

function ui_run()
    global TS_G
    ui_read(); [r, p] = ui_request(); if ts_validate(r) <> [] then ui_changed(); return, end
    if ~ui_busy(p.case_id, r.mode) then return, end
    ui_show(); run = []; e = execstr("run = ts_run(r, ui_progress);", "errcatch", "n"); msg = lasterror(); TS_G.job = [];
    if ~is_handle_valid(TS_G.f) then return, end
    if e <> 0 then TS_G.msg = msg; ui_show(); return, end
    TS_G.hist = ts_history(25);
    if run.status == "completed" then ui_open(run); ui_show("results");
    else TS_G.msg = "Simulation " + run.status + ": " + run.error; ui_show("workspace"); end
endfunction

function ui_open(run)
    // Makes a stored or fresh run the one shown on the results page.
    global TS_G TS_V
    [x, y, t] = ts_axes(run.p, run.nx, run.ny, run.nt); n = size(run.T, 1); c = (run.nx + 1) / 2; if run.p.dim == 2 then c = c + (run.ny - 1) / 2 * run.nx; end
    TS_V = struct("run", run, "x", x, "y", y, "t", t, "lo", min(run.T), "hi", max(run.T), "mins", min(run.T, "r"), "maxs", max(run.T, "r"), "mid", run.T(c, :), "cmp", [], "err", []);
    TS_G.k = 1; TS_G.sub = "field"; TS_G.view3d = %f; TS_G.xs = (run.nx + 1) / 2; TS_G.ys = max(1, (run.ny + 1) / 2); TS_G.case_id = ui_if(run.canonical, run.p.case_id, TS_G.case_id);
    TS_G.cmp_solver = 1;
endfunction

// ---- charts

function a = ui_axes(fr, box_)
    // Empty themed axes inside a frame; box_ = [x y w h] as fractions of the frame.
    a = newaxes(fr); a.axes_bounds = box_; a.filled = "on"; a.background = ui_ci("surface"); a.foreground = ui_ci("strong"); a.font_color = ui_ci("text2"); a.font_size = 1;
    a.box = "on"; a.axes_visible = "on"; a.auto_clear = "off"; a.auto_scale = "off"; a.tight_limits = "on"; a.clip_state = "clipgrf"; a.sub_ticks = [0 0];
endfunction

function a = ui_chart(parent, pos, ttl, xl, yl, xr, yr)
    // Axes and text controls cannot share a frame, so the plot gets its own above the legend line.
    fr = ui_card(parent, pos); h = pos(4) - 24; g = ui(fr, "frame", [1 1 pos(3) - 2 h], ""); a = ui_axes(g, [0 0 1 1]);
    a.margins = [64 / pos(3), 18 / pos(3), 30 / h, 46 / h]; a.grid = ui_ci("border") * [1 1];
    if ~(yr(2) - yr(1) > 1e-12 * max(1, max(abs(yr)))) then yr = yr + [-1 1] * max(0.5, 0.01 * abs(yr(1))); end
    a.data_bounds = [xr(1) yr(1); xr(2) yr(2)]; ui_titles(a, ttl, xl, yl); a.user_data = fr;
endfunction

function ui_titles(a, ttl, xl, yl)
    a.title.text = ttl; a.x_label.text = xl; a.y_label.text = yl; a.title.font_foreground = ui_ci("text"); a.title.font_size = 2;
    a.x_label.font_foreground = ui_ci("muted"); a.y_label.font_foreground = ui_ci("muted"); a.x_label.font_size = 1; a.y_label.font_size = 1;
endfunction

function e = ui_line(a, x, y, col, style)
    sca(a); xpoly(x(:), y(:), "lines"); e = gce(); e.foreground = ui_ci(col); e.thickness = 2; e.line_style = style; e.clip_state = "clipgrf";
endfunction

function ui_legend(a, items)
    // items rows: colour, text. Written under the plot in the line's own colour.
    fr = a.user_data; s = fr.user_data; n = size(items, 1); w = (s(1) - 70) / n;
    for i = 1:n, ui_label(fr, [64 + (i - 1) * w s(2) - 20 w - 4 16], "— " + items(i, 2), items(i, 1), "fontsize", 10); end
endfunction

function e = ui_heat(parent, pos, ttl, xl, yl, x, y, F, lo, hi, lut, unit, equal)
    // Heat map with colour bar; F(ix, iy). Each grid node is one cell. Returns the image, whose data ui_image refreshes.
    fr = ui_card(parent, pos); w = pos(3); h = pos(4); m = [60 100 30 46]; bw = w - m(1) - m(2); bh = h - m(3) - m(4);
    if equal then // same scale on both axes: shrink the plot box
        rat = (y($) - y(1)) / (x($) - x(1)); s = min(bw, bh / rat); dx = (bw - s) / 2; dy = (bh - s * rat) / 2; m = m + [dx dx dy dy];
    end
    a = ui_axes(fr, [0 0 1 1]); a.margins = [m(1) / w m(2) / w m(3) / h m(4) / h]; a.data_bounds = [x(1) y(1); x($) y($)]; ui_titles(a, ttl, xl, yl);
    hx = (x(2) - x(1)) / 2; hy = (y(2) - y(1)) / 2; sca(a); Matplot1(ui_image(F, lo, hi, lut), [x(1) - hx, y(1) - hy, x($) + hx, y($) + hy]); e = gce(); e.clip_state = "clipgrf";
    if ~(hi > lo) then hi = lo + 1; end
    b = ui_axes(fr, [0 0 1 1]); b.filled = "off"; b.margins = [1 - (m(2) - 14) / w, (m(2) - 28) / w, m(3) / h, m(4) / h]; b.data_bounds = [0 lo; 1 hi]; b.y_location = "right";
    b.axes_visible = ["off" "on" "off"]; Matplot1((20 + 64 * lut:-1:21 + 64 * (lut - 1))', [0 lo 1 hi]); b.title.text = unit; b.title.font_foreground = ui_ci("muted"); b.title.font_size = 1;
    sca(a);
endfunction

function M = ui_image(F, lo, hi, lut)
    M = ui_index(F, lo, hi, lut)'; M = M($:-1:1, :);
endfunction

// ---- results

function ui_page_results(pg)
    global TS_G TS_V
    r = TS_V.run; a = r.assess; u = ui_units(r.p); H = ui_card(pg, [18 6 1244 106]);
    ui_label(H, [12 5 120 20], r.p.case_id, "accent", "fontweight", "bold", "fontsize", 15);
    ui_label(H, [136 7 330 18], r.source_label, "text"); ui_label(H, [470 7 330 18], a.overall_label, ui_tone(a.overall_status), "fontweight", "bold", "tooltipstring", a.overall_label);
    ui_label(H, [12 27 780 16], msprintf("Sim ID: %s  •  Device: cpu (%s)  •  Elapsed: %.3f s  •  Grid: %s", r.simulation_id, r.request.backend, r.timing.total, ts_grid_text(r.nx, r.ny, r.nt)), "muted", "fontsize", 10, "tooltipstring", a.historical_vs_live_note);
    s = ["field" "Heatmap & Animation"; "charts" "Scientific Charts"; "compare" "PINN vs Reference"; "meta" "Metadata & Export"]; x = 806;
    for i = 1:4, w = [128 108 112 0](min(i, 4)); if i == 4 then w = 76; s(4, 2) = "Metadata"; end, ui_tab(H, [x 6 w 26], s(i, 2), "ui_sub(""" + s(i, 1) + """)", TS_G.sub == s(i, 1)); x = x + w + 3; end
    // The eight validation axes; hovering shows the full finding.
    n = ["model_validation" "Model Validation"; "initial_condition_compliance" "Initial Condition"; "boundary_condition_compliance" "Boundary Condition"; "pde_residual_compliance" "PDE Residual"
         "energy_conservation_compliance" "Energy Conservation"; "reference_comparison_quality" "Ref Comparison"; "configuration_validity" "Configuration"; "execution_status" "Execution"];
    for i = 1:8
        v = a(n(i, 1)); b = ui(H, "frame", [12 + 306 * modulo(i - 1, 4), 47 + 28 * floor((i - 1) / 4), 300, 25], "", "bg", "subtle");
        ui_label(b, [6 4 104 16], n(i, 2), "muted", "fontsize", 10, "tooltipstring", v.summary); ui_label(b, [110 4 189 16], v.label, ui_tone(v.status), "fontsize", 10, "tooltipstring", v.summary);
    end
    if TS_G.sub <> "meta" then ui_timeline(pg); end
    execstr("ui_sub_" + TS_G.sub + "(pg)"); if TS_G.sub <> "meta" then ui_frame(); end
endfunction

function ui_sub(s)
    global TS_G
    TS_G.sub = s; ui_show();
endfunction

function ui_timeline(pg)
    global TS_G TS_V
    b = ui_card(pg, [18 118 1244 38]);
    TS_G.h.play = ui_button(b, [8 6 62 25], ui_if(TS_G.playing, "Pause", "Play"), "ui_play()", "bg", "solid", "fg", "white");
    ui_button(b, [76 6 34 25], "|<", "ui_seek(1)", "tooltipstring", "First frame"); ui_button(b, [114 6 34 25], "<", "ui_seek(TS_G.k - 1)", "tooltipstring", "Previous frame"); ui_button(b, [152 6 34 25], ">", "ui_seek(TS_G.k + 1)", "tooltipstring", "Next frame");
    TS_G.h.slider = ui(b, "slider", [196 9 380 20], "", "min", 1, "max", TS_V.run.nt, "sliderstep", [1 max(1, round(TS_V.run.nt / 10))], "value", TS_G.k, "callback", "ui_seek(round(gcbo.value))", "tooltipstring", "Time frame");
    TS_G.h.time = ui_label(b, [588 9 250 18], "", "text", "fontname", "Consolas");
    ui_label(b, [842 9 42 18], "Speed", "muted"); ui(b, "popupmenu", [886 7 60 24], ["0.5x"; "1x"; "2x"; "4x"], "value", TS_G.speed - 1, "callback", "global TS_G; TS_G.speed = gcbo.value + 1", "tooltipstring", "Playback speed");
    ui(b, "popupmenu", [954 7 134 24], ["Inferno"; "Cividis (CVD-Safe)"; "Viridis"], "value", TS_G.lut, "callback", "global TS_G; TS_G.lut = gcbo.value; ui_show()", "tooltipstring", "Colour map");
    if TS_G.sub == "field" & TS_V.run.p.dim == 2 then ui_button(b, [1096 6 140 25], ui_if(TS_G.view3d, "Switch to 2D Heatmap", "Switch to 3D Surface"), "global TS_G; TS_G.view3d = ~TS_G.view3d; ui_show()"); end
endfunction

function ui_seek(k)
    global TS_G TS_V
    TS_G.playing = %f; TS_G.h.play.string = "Play"; TS_G.k = modulo(k - 1 + TS_V.run.nt, TS_V.run.nt) + 1; ui_frame();
endfunction

function ui_play()
    global TS_G TS_V
    TS_G.playing = ~TS_G.playing; TS_G.h.play.string = ui_if(TS_G.playing, "Pause", "Play"); if ~TS_G.playing then return, end
    TS_G.token = rand(); ui_step(TS_G.token); // the token stops an older chain after a quick Pause and Play
endfunction

function ui_step(me)
    // One frame, then queues the next one behind any waiting click: a loop here would block every other button.
    global TS_G TS_V
    if typeof(TS_G) <> "st" then return, end
    if ~is_handle_valid(TS_G.f) | ~TS_G.playing | TS_G.token <> me then return, end
    s = ts_now(); TS_G.k = modulo(TS_G.k, TS_V.run.nt) + 1; ui_frame();
    sleep(max(5, 250 / [0.5 1 2 4](TS_G.speed - 1) - 1000 * (ts_now() - s)));
    jimport org.scilab.modules.action_binding.InterpreterManagement;
    InterpreterManagement.putCommandInScilabQueue(msprintf("ui_step(%.17g)", me));
endfunction

function ui_stats(pg, y, s)
    // Row of number tiles; s rows: label, value.
    global TS_G
    n = size(s, 1); w = (1244 - 10 * (n - 1)) / n;
    for i = 1:n
        c = ui_card(pg, [18 + (i - 1) * (w + 10) y w 46]); ui_label(c, [12 4 w - 16 15], s(i, 1), "muted", "fontsize", 10);
        TS_G.h("stat" + string(i)) = ui_label(c, [12 20 w - 16 22], s(i, 2), "text", "fontsize", 14, "fontname", "Consolas");
    end
endfunction

function r = ui_pad(lo, hi, least)
    d = max((hi - lo) * 0.08, least); r = [lo - d hi + d];
endfunction

function ui_sub_field(pg)
    global TS_G TS_V
    V = TS_V; r = V.run; u = ui_units(r.p); k = TS_G.k;
    ui_stats(pg, 162, ["Frame Min T" ""; "Frame Max T" ""; "Center Probe T" ""; "Energy Imbalance max ε_E" msprintf("%.3f%%", 100 * r.energy.max_imbalance)]);
    if r.p.dim == 1 then ui_profile(pg, [18 214 617 502]);
        TS_G.h.st = ui_heat(pg, [645 214 617 502], "Spatiotemporal Evolution T(x, t)", "x [" + u.coord + "]", "t [" + u.time + "]", V.x, V.t, r.T, V.lo, V.hi, TS_G.lut, "T [" + u.temp + "]", %f);
        TS_G.h.now = ui_line(gca(), V.x([1 $]), [0 0], "line1", 8);
    elseif TS_G.view3d then
        TS_G.h.surf = ui_card(pg, [18 214 1244 502]);
    else
        TS_G.h.img = ui_heat(pg, [18 214 1244 502], " ", "x [" + u.coord + "]", "y [" + u.coord + "]", V.x, V.y, matrix(r.T(:, k), r.nx, -1), V.lo, V.hi, TS_G.lut, "T [" + u.temp + "]", %t);
        TS_G.h.main = gca();
    end
endfunction

function ui_profile(pg, pos)
    global TS_G TS_V
    V = TS_V; r = V.run; u = ui_units(r.p); a = ui_chart(pg, pos, " ", "x [" + u.coord + "]", "Temperature [" + u.temp + "]", V.x([1 $]), ui_pad(V.lo, V.hi, ui_if(ts_dimless(r.p), 0.05, 2)));
    ui_line(a, V.x, r.T(:, 1), "linemuted", 3); TS_G.h.prof = ui_line(a, V.x, r.T(:, 1), "line1", 1); TS_G.h.main = a;
    ui_legend(a, ["line1" "T(x, t)"; "linemuted" "Initial T(x, 0)"]);
endfunction

function ui_sub_charts(pg)
    global TS_G TS_V
    V = TS_V; r = V.run; u = ui_units(r.p); t = V.t; e = r.energy; W = 617; hh = 272; T = " [" + u.temp + "]"; te = t(e.start:$);
    a = ui_chart(pg, [18 164 W hh], "Temperature Evolution T(t)", "t [" + u.time + "]", "Temperature" + T, t([1 $]), ui_pad(V.lo, V.hi, 0.01));
    ui_line(a, t, V.maxs, "lineref", 1); ui_line(a, t, V.mid, "line1", 1); ui_line(a, t, V.mins, "linemuted", 3); TS_G.h.now = ui_line(a, [0 0], [V.lo V.hi], "linemuted", 8); TS_G.h.now_v = %t;
    ui_legend(a, ["lineref" "Domain Max T"; "line1" "Center Probe T"; "linemuted" "Domain Min T"]);
    if r.p.dim == 1 then ui_profile(pg, [645 164 W hh]);
    else
        a = ui_chart(pg, [645 192 W hh - 28], " ", "Coordinate [" + u.coord + "]", "Temperature" + T, [0 max(r.p.Lx, r.p.Ly)], ui_pad(V.lo, V.hi, 0.01)); TS_G.h.main = a;
        TS_G.h.cutx = ui_line(a, V.x, 0 * V.x, "line1", 1); TS_G.h.cuty = ui_line(a, V.y, 0 * V.y, "lineref", 1); ui_legend(a, ["line1" "T(x, y-slice)"; "lineref" "T(x-slice, y)"]);
        TS_G.h.ysl = ui_label(pg, [647 166 150 20], "", "text2", "fontsize", 10); TS_G.h.xsl = ui_label(pg, [959 166 150 20], "", "text2", "fontsize", 10);
        ui(pg, "slider", [797 166 150 20], "", "min", 1, "max", r.ny, "value", TS_G.ys, "sliderstep", [1 5], "callback", "global TS_G; TS_G.ys = round(gcbo.value); ui_frame()", "tooltipstring", "y position of the cut");
        ui(pg, "slider", [1109 166 150 20], "", "min", 1, "max", r.nx, "value", TS_G.xs, "sliderstep", [1 5], "callback", "global TS_G; TS_G.xs = round(gcbo.value); ui_frame()", "tooltipstring", "x position of the cut");
    end
    en = " [" + u.energy + "]"; b = [e.dU e.Q];
    a = ui_chart(pg, [18 444 W hh], "First-Law Energy Balance (" + e.window_note + ")", "t [" + u.time + "]", "Energy" + en, t([1 $]), ui_pad(min(b), max(b), 0));
    ui_line(a, te, e.dU, "line1", 1); ui_line(a, te, e.Q, "energy", 8); ui_legend(a, ["line1" "Stored Energy ΔU" + en; "energy" "Net Boundary Heat Q_bdry" + en]);
    fl = e.boundary_flux_mismatch; F = []; v = [];
    if typeof(fl) == "st" then
        for f = fieldnames(fl)', q = fl(f); if typeof(q) == "st" then q = ts_get(q, "rmse"); end, q = ts_num(q); if q <> [] then F = [F f]; v = [v q]; end, end
    end
    if F <> [] then
        n = length(v); a = ui_chart(pg, [645 444 W hh], "Boundary Flux Residual RMSE by Face", "Boundary Face", "Flux RMSE [" + u.flux + "]", [0.4 n + 0.6], [0 max(v) * 1.15 + (max(v) == 0)]);
        for i = 1:n, sca(a); xfrect(i - 0.3, v(i), 0.6, v(i)); q = gce(); q.background = ui_ci("line1"); q.foreground = ui_ci("line1"); xstring(i - 0.1, v(i), msprintf("%.4g", v(i))); q = gce(); q.font_foreground = ui_ci("text2"); q.font_size = 1; end
        a.x_ticks = tlist(["ticks" "locations" "labels"], (1:n)', F');
    else
        s = "Energy Imbalance ε_E(t) [%] (No Neumann/Robin Flux Faces)"; if r.request.mode == "reference" then s = "Energy Imbalance ε_E(t) [%] (Network Flux N/A for Reference)"; end
        a = ui_chart(pg, [645 444 W hh], s, "t [" + u.time + "]", "Imbalance [%]", t([1 $]), [0 max(1e-9, 105 * max(e.ratio))]); ui_line(a, te, 100 * e.ratio, "energy", 1);
    end
endfunction

function ui_frame()
    // Moves everything on the results page to the current time frame.
    global TS_G TS_V
    H = TS_G.h; V = TS_V; r = V.run; k = TS_G.k; T = r.T(:, k); u = ui_units(r.p); f = TS_G.f; s = msprintf("t = %.2f ", V.t(k)) + u.time; two = r.p.dim == 2;
    f.immediate_drawing = "off";
    H.time.string = msprintf("t = %.2f / %.2f %s (frame %d/%d)", V.t(k), V.t($), ui_if(ts_dimless(r.p), "", u.time), k, r.nt); H.slider.value = k;
    select TS_G.sub
    case "field" then
        H.stat1.string = msprintf("%.2f ", V.mins(k)) + u.temp; H.stat2.string = msprintf("%.2f ", V.maxs(k)) + u.temp; H.stat3.string = msprintf("%.2f ", V.mid(k)) + u.temp;
        if ~two then H.prof.data = [V.x(:) T]; H.main.title.text = "1D Spatial Temperature Profile (" + s + ")"; H.now.data = [V.x([1 $])' V.t([k k])'];
        elseif TS_G.view3d then ui_surface(H.surf, T, s);
        else H.img.data = ui_image(matrix(T, r.nx, -1), V.lo, V.hi, TS_G.lut); H.main.title.text = "2D Temperature Heatmap (" + s + ")"; end
    case "charts" then
        H.now.data = [V.t([k k])' [V.lo; V.hi]];
        if two then
            T = matrix(T, r.nx, -1); H.cutx.data = [V.x' T(:, TS_G.ys)]; H.cuty.data = [V.y' T(TS_G.xs, :)']; H.main.title.text = "2D Line-Cut Profiles (" + s + ")";
            H.ysl.string = msprintf("y-slice (%.3f %s)", V.y(TS_G.ys), u.coord); H.xsl.string = msprintf("x-slice (%.3f %s)", V.x(TS_G.xs), u.coord);
        else H.prof.data = [V.x(:) T]; H.main.title.text = "1D Spatial Temperature Profile (" + s + ")"; end
    case "compare" then
        if typeof(V.cmp) == "st" then
            R = V.cmp.T_ref(:, k); E = abs(T - R);
            if two then H.i1.data = ui_image(matrix(T, r.nx, -1), V.cmp.lo, V.cmp.hi, TS_G.lut); H.i2.data = ui_image(matrix(R, r.nx, -1), V.cmp.lo, V.cmp.hi, TS_G.lut);
                H.i3.data = ui_image(matrix(E, r.nx, -1), 0, V.cmp.emax, 3);
            else H.l1.data = [V.x' T]; H.l2.data = [V.x' R]; H.l3.data = [V.x' E]; end
        end
    end
    f.immediate_drawing = "on";
endfunction

function ui_surface(fr, T, s)
    global TS_G TS_V
    V = TS_V; r = V.run; u = ui_units(r.p); if fr.children <> [] then delete(fr.children); end
    F = matrix(T, r.nx, -1); a = ui_axes(fr, [0.1 0 .8 1]); a.margins = [.1 .1 .1 .12]; a.box = "back_half";
    [xx, yy, zz] = genfac3d(V.x, V.y, F); plot3d(xx, yy, list(zz, ui_index(zz, V.lo, V.hi, TS_G.lut))); e = gce(); e.color_flag = 3; e.color_mode = -1;
    a.view = "3d"; a.cube_scaling = "on"; a.rotation_angles = [55 235]; a.data_bounds = [0 0 V.lo; r.p.Lx r.p.Ly max(V.hi, V.lo + 1e-9)];
    ui_titles(a, "3D Temperature Surface T(x, y, " + s + ")", "x [" + u.coord + "]", "y [" + u.coord + "]"); a.z_label.text = "T [" + u.temp + "]"; a.z_label.font_foreground = ui_ci("muted");
endfunction

function s = ui_solver_options(r)
    s = ["auto" "Auto"; "crank_nicolson" "Crank–Nicolson FDM"; "spectral" "Spectral (Exact)"]; if r.canonical & ts_has_analytical(r.p.case_id) then s = [s; "analytical" "Analytical Series"]; end
endfunction

function ui_sub_compare(pg)
    global TS_G TS_V
    V = TS_V; r = V.run; u = ui_units(r.p); c = V.cmp; o = ui_solver_options(r);
    b = ui_card(pg, [18 162 1244 38]); ui_label(b, [12 9 640 18], "Compare this simulation with an analytical, spectral or Crank–Nicolson solution on the same grid.", "text2");
    ui_label(b, [720 9 110 18], "Reference Solver:", "muted"); TS_G.h.solver = ui(b, "popupmenu", [832 7 170 24], o(:, 2), "value", TS_G.cmp_solver, "callback", "global TS_G; TS_G.cmp_solver = gcbo.value", "tooltipstring", "Reference solver");
    ui_button(b, [1012 6 222 25], ui_if(typeof(TS_G.job) == "st", "Comparing...", "Run Reference Comparison"), "ui_compare()", "bg", "solid", "fg", "white");
    if typeof(c) <> "st" then ui_label(pg, [30 216 1200 20], ui_if(TS_G.msg == "", "Run a reference comparison to see pointwise errors (L2, RMSE, MAE, L∞), the energy comparison and side-by-side error maps.", TS_G.msg), "muted"); return, end
    m = c.metrics; e = c.energy; s = "N/A (Adiabatic ~0)"; if e.delta_u_rel_diff_at_final <> [] then s = msprintf("%.3f%%", 100 * e.delta_u_rel_diff_at_final); end
    ui_stats(pg, 206, ["Relative L2 (ΔT)" msprintf("%.4f%%", 100 * m.relative_l2_delta_t); "RMSE" msprintf("%.4f ", m.rmse) + u.temp; "MAE" msprintf("%.4f ", m.mae) + u.temp; "Max Abs Error L_inf" msprintf("%.3g ", m.l_inf) + u.temp
        ui_if(r.request.mode == "pinn_newton", "Energy Imbalance", "Energy Imbalance (Prim / Ref)") ui_if(r.request.mode == "pinn_newton", ui_pct(e.primary_max_imbalance, 4), msprintf("%.3f%% / %.3f%%", 100 * e.primary_max_imbalance, 100 * e.reference_max_imbalance)); "Final ΔU Rel Diff" s]);
    g = c.reference_config; s = ui_if(ts_authoritative(g.reference_kind), "Authoritative", "Non-Authoritative") + " Comparison Reference: " + c.reference_method;
    s = s + msprintf(" (solve_grid=%s, dt=%g%s, interp=%s, rannacher=%s)", ts_grid_text(g.ref_solve_nx, g.ref_solve_ny, g.ref_solve_nt), g.ref_solve_dt, ui_if(ts_dimless(r.p), "", " s"), g.interpolation_method, ui_if(g.rannacher_startup, "true", "false"));
    s = [s; "Assessment (" + c.assess.reference_comparison_quality.label + "): " + c.assess.reference_comparison_quality.summary];
    if typeof(c.coarse) == "st" then s = [s; msprintf("Coarse On-Grid Crank-Nicolson (includes coarse CN discretization error, not the validated benchmark): Rel L2 = %.4f%%, L_inf = %.3f %s, differing by %.4f pp.", 100 * c.coarse.relative_l2_delta_t, c.coarse.l_inf, u.temp, 100 * c.coarse.gap)]; end
    if typeof(c.baseline) == "st" then q = c.baseline; s = [s; q.label + msprintf(": grid=%s, Rel L2=%s, L_inf=%s %s, Nt=401 eps_E=%s", q.validated_grid, ui_pct(q.relative_l2_delta_t, 4), ui_if(q.l_inf == [], "N/A", msprintf("%.3f", q.l_inf)), u.temp, ui_pct(q.eps_e_nt401, 3))]; end
    if c.limitations <> [] then s = [s; "• " + c.limitations(:)]; end
    b = ui_card(pg, [18 258 1244 128]); ui_para(b, [10 4 1220 120], s, "text2", 10);
    tu = " [" + u.temp + "]"; x = "x [" + u.coord + "]"; n1 = ui_if(r.request.mode == "reference", "Primary Reference", "PINN Prediction"); n2 = ui_if(strindex(c.reference_method, "nalytical") <> [], "Analytical Solution", ui_if(strindex(c.reference_method, "Spectral") <> [], "Spectral Solution", "Crank–Nicolson FDM"));
    if r.p.dim == 2 then
        y = "y [" + u.coord + "]"; F = zeros(r.nx, r.ny); w = 408;
        TS_G.h.i1 = ui_heat(pg, [18 392 w 326], n1, x, y, V.x, V.y, F, c.lo, c.hi, TS_G.lut, "T" + tu, %t); TS_G.h.i2 = ui_heat(pg, [436 392 w 326], n2, x, y, V.x, V.y, F, c.lo, c.hi, TS_G.lut, "T" + tu, %t);
        TS_G.h.i3 = ui_heat(pg, [854 392 w 326], "Absolute Error |ΔT|", x, y, V.x, V.y, F, 0, c.emax, 3, "|ΔT|" + tu, %t);
    else
        a = ui_chart(pg, [18 392 617 326], n1 + " vs " + n2, x, "T" + tu, V.x([1 $]), ui_pad(c.lo, c.hi, 0.01)); TS_G.h.l1 = ui_line(a, V.x, 0 * V.x, "line1", 1); TS_G.h.l2 = ui_line(a, V.x, 0 * V.x, "lineref", 8);
        ui_legend(a, ["line1" n1; "lineref" n2]);
        a = ui_chart(pg, [645 392 617 326], "Pointwise Absolute Error", x, "|Error|" + tu, V.x([1 $]), [0 max(1e-12, 1.05 * c.emax)]); TS_G.h.l3 = ui_line(a, V.x, 0 * V.x, "err", 1);
    end
endfunction

function s = ui_pct(v, n)
    s = "N/A"; if v <> [] then s = msprintf("%.*f%%", n, 100 * v); end
endfunction

function ui_compare()
    global TS_G TS_V
    o = ui_solver_options(TS_V.run); s = o(TS_G.h.solver.value, 1); if ~ui_busy(TS_V.run.p.case_id, "comparison") then return, end
    ui_show(); run = []; c = []; e = execstr("[run, c] = ts_compare(TS_V.run, s);", "errcatch", "n"); msg = lasterror(); TS_G.job = [];
    if ~is_handle_valid(TS_G.f) then return, end
    if e <> 0 then TS_G.msg = "Comparison failed: " + strcat(msg, " ");
    else c.lo = min([TS_V.lo min(c.T_ref)]); c.hi = max([TS_V.hi max(c.T_ref)]); c.emax = max(1e-12, c.metrics.l_inf); TS_V.run = run; TS_V.cmp = c; TS_G.hist = ts_history(25); end
    ui_show();
endfunction

function ui_sub_meta(pg)
    global TS_G TS_V
    V = TS_V; r = V.run; p = r.p; u = ui_units(p); b = ui_card(pg, [18 118 1244 40]);
    ui_label(b, [12 10 600 18], "Export results and complete scientific provenance metadata.", "text2");
    ui_button(b, [920 7 160 26], msprintf("Export Frame %d CSV", TS_G.k), "ui_export(""csv"")"); ui_button(b, [1090 7 144 26], "Export Full JSON", "ui_export(""json"")", "fg", "accent");
    m = ui_if(r.model_type == "", "N/A (Reference Solver)", r.model_type); sha = ui_if(r.checkpoint_sha256 == "", "N/A", r.checkpoint_sha256); q = r.timing;
    s = ["Simulation ID" r.simulation_id; "Data Source / Method" r.source_label; "Execution Mode" r.request.mode; "Model Architecture" m; "Checkpoint SHA-256" sha; "Compute Device / Precision" "cpu (" + r.request.backend + ") / float64"
         "Total / Solve / Load / Audit" msprintf("%.3fs / %.3fs / %.3fs / %.3fs", q.total, q.solve, q.load, q.audit)];
    ui_table(pg, [18 164 617 250], "Model & Compute Provenance", s, 210);
    g = msprintf("Lx = %g ", p.Lx) + u.coord; if p.dim == 2 then g = msprintf("Lx = %g, Ly = %g ", p.Lx, p.Ly) + u.coord; end
    s = ["Case / Description" p.case_id + " — " + p.description; "Material" p.mat.name + msprintf(" (k=%g, ρ=%g, cₚ=%g)", p.mat.k, p.mat.rho, p.mat.cp); "Geometry" g; "Initial Condition" ts_manifest(p).initial_temperature.description];
    for f = ts_faces(p), c = p.bcs(f); if c.kind == "robin" then v = msprintf("robin, h=%g, T∞=%g", c.h, c.t_inf); else v = c.kind + msprintf(", %g", c.value); end, s = [s; "BC " + f v]; end
    s = [s; "Time / Resolution" msprintf("[0, %g] ", p.t_max) + u.time + ", " + ts_grid_text(r.nx, r.ny, r.nt); "Source Method" p.source_method];
    ui_table(pg, [645 164 617 250], "Physical Configuration & Dataset Metadata", s, 150);
    d = ts_metric_definitions(); s = []; for f = fieldnames(d)', s = [s; f d(f)]; end
    ui_table(pg, [18 422 760 296], "Evaluation Metric Definitions", s, 170);
    d = ts_gates(p.case_id); s = []; for f = fieldnames(d)', v = d(f); if v == [] then v = "—"; elseif type(v) == 4 then v = ui_if(v, "true", "false"); else v = msprintf("%g", v); end, s = [s; f v]; end
    ui_table(pg, [788 422 474 296], "Canonical Acceptance Thresholds", s, 200);
endfunction

function ui_table(pg, pos, ttl, s, w)
    c = ui_card(pg, pos); ui_head(c, [12 6 pos(3) - 24 20], ttl); n = size(s, 1); h = min(36, (pos(4) - 34) / n);
    for i = 1:n
        ui_label(c, [12 30 + (i - 1) * h w 15], s(i, 1), "muted", "fontsize", 10); ui_para(c, [12 + w 30 + (i - 1) * h pos(3) - w - 30 h], s(i, 2), "text", 10);
    end
endfunction

function ui_export(kind)
    global TS_G TS_V
    r = TS_V.run; n = "thermosim_" + r.p.case_id; if kind == "csv" then n = n + msprintf("_frame_%d.csv", TS_G.k); else n = n + "_" + r.simulation_id + ".json"; end
    path = uiputfile("*." + kind, pwd() + filesep() + n, "Export"); if path == "" then return, end
    if fileext(path) == "" then path = path + "." + kind; end
    if kind == "csv" then e = execstr("ts_export_csv(r, TS_G.k, path)", "errcatch", "n"); else e = execstr("ts_export_json(r, TS_V.cmp, path)", "errcatch", "n"); end
    if e <> 0 then messagebox(lasterror(), "Export failed", "error", "modal"); else messagebox("Saved " + path, "Export", "info", "modal"); end
endfunction

// ---- find properties

function ui_page_identify(pg)
    global TS_G
    [q, p] = ui_request(); u = ui_units(p); L = ts_unknowns(p); L(:, 3) = strsubst(strsubst(strsubst(L(:, 3), "^2", "²"), "^3", "³"), "*", "·"); I = TS_G.ident;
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
    ui_head(c, [12 y 370 20], "2. Measurements"); ui_para(c, [12 y + 24 376 50], "CSV file with a header line and the columns " + ui_if(p.dim == 2, "x, y, t, T", "x, t, T") + " in " + u.coord + ", " + u.time + " and " + u.temp + ". Example data are simulated from changed values with added noise.", "text2", 10);
    ui_button(c, [12 y + 78 182 28], "Load CSV File...", "ui_ident_load()"); ui_button(c, [202 y + 78 186 28], "Use Example Data", "ui_ident_example()");
    s = "No measurements loaded."; if I.M <> [] then s = msprintf("%d measurements, %s", size(I.M, 1), I.src); end, ui_label(c, [12 y + 112 376 18], s, ui_if(I.M == [], "muted", "accent"));
    ui_head(c, [12 y + 142 370 20], "3. Fit"); ui_button(c, [12 y + 168 376 32], "Find Values", "ui_ident_run()", "bg", "solid", "fg", "white", "enable", ui_if(I.M == [] | I.keys == [], "off", "on"));
    ui_para(c, [12 y + 208 376 80], ui_if(TS_G.msg == "", "", TS_G.msg), "fail");
    r = I.r; if typeof(r) <> "st" then c = ui_card(pg, [428 76 834 34]); ui_label(c, [12 8 800 18], "Tick the unknown values, load measurements and press Find Values.", "muted"); return, end
    n = size(r.keys, "*"); c = ui_card(pg, [428 76 834 222]); ui_head(c, [12 6 400 20], "Result"); ui_button(c, [640 6 182 24], "Use in Workspace", "ui_ident_apply()");
    s = part("Quantity", 1:28) + part("Start", 1:14) + part("Found", 1:14) + part("± 95 %", 1:14) + part("Unit", 1:14) + ui_if(I.truth == [], "", "True (example)"); v = [];
    for i = 1:n
        k = find(L(:, 1) == r.keys(i)); q = part(L(k, 2), 1:28) + part(msprintf("%.6g", r.start(i)), 1:14) + part(msprintf("%.6g", r.value(i)), 1:14) + part(msprintf("%.3g", r.ci(i)), 1:14) + part(L(k, 3), 1:14);
        if I.truth <> [] then q = q + msprintf("%.6g", I.truth(i)); end, v = [v; q];
    end
    ui(c, "listbox", [12 38 810 146], [s; v]); ui_label(c, [12 192 810 18], msprintf("Typical deviation from the measurements: %.4g ", r.rms) + u.temp + msprintf(" (%.4g ", r.rms_start) + u.temp + msprintf(" with the starting values), %d steps.", r.steps), "text2");
    d = p.dim; pos = unique(r.M(:, 1:d), "r"); m = min(4, size(pos, 1)); col = ["line1" "lineref" "energy" "err"]; t = linspace(0, p.t_max, 121)(2:$)'; item = [];
    a = ui_chart(pg, [428 306 834 406], "Measured (dots) and Fitted (lines) Temperatures" + ui_if(size(pos, 1) > m, msprintf(", first %d of %d sensors", m, size(pos, 1)), ""), "t [" + u.time + "]", "T [" + u.temp + "]", [0 p.t_max], ui_pad(min(r.M(:, $)), max(r.M(:, $)), 0.01));
    for i = 1:m
        one = ones(size(r.M, 1), 1); k = find(and(r.M(:, 1:d) == one * pos(i, :), "c")); ui_line(a, t, ts_at_sensors(r.p, [ones(t) * pos(i, :) t 0 * t]), col(i), 1);
        sca(a); xpoly(r.M(k, d + 1), r.M(k, $), "marks"); e = gce(); e.mark_style = 9; e.mark_size_unit = "point"; e.mark_size = 6; e.mark_foreground = ui_ci(col(i)); e.mark_background = ui_ci(col(i)); e.clip_state = "clipgrf";
        item = [item; col(i) "Sensor at " + strcat(msprintf("%.4g\n", pos(i, :)'), ", ") + " " + u.coord];
    end
    ui_legend(a, item);
endfunction

function ui_ident_keys()
    global TS_G
    [q, p] = ui_request(); L = ts_unknowns(p); k = []; for i = 1:size(L, 1), if TS_G.h.unknown(i).value == 1 then k = [k L(i, 1)]; end, end
    TS_G.ident.keys = k; TS_G.ident.r = []; TS_G.msg = ""; if TS_G.ident.truth <> [] then TS_G.ident.M = []; TS_G.ident.truth = []; end // example data were made for the old choice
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
    [q, p] = ui_request(); r = []; TS_G.msg = ""; if ts_validate(q) <> [] then TS_G.msg = "The Simulation Workspace has invalid values; correct them first."; ui_show(); return, end
    if execstr("r = ts_identify(p, TS_G.ident.keys, TS_G.ident.M);", "errcatch", "n") <> 0 then TS_G.msg = lasterror(); end
    TS_G.ident.r = r; ui_show();
endfunction

function ui_ident_apply()
    // Takes the found values into the workspace as a custom problem.
    global TS_G
    r = TS_G.ident.r; F = TS_G.form; F.custom = "1"; if F.mode_ == "pinn_pretrained" then F.mode_ = "pinn_newton"; end, if F.solver == "analytical" then F.solver = "auto"; end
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
    TS_G.h.bcase = ui(c, "popupmenu", [740 24 110 24], ids, "value", TS_G.bench_case, "callback", "ui_bench_pick()", "tooltipstring", "Benchmark case");
    TS_G.h.bgrid = ui(c, "popupmenu", [860 24 190 24], ["Standard (" + ts_commas(ui_if(two, 54621, 10201)) + " pts)"; "Dense (" + ts_commas(ui_if(two, 174375, 40401)) + " pts)"], "value", TS_G.bench_dense, "callback", "ui_bench_pick()", "tooltipstring", "Grid density");
    if busy then TS_G.h.cancel = ui(c, "checkbox", [1062 21 170 30], "Stop Benchmark", "fg", "fail"); else ui_button(c, [1062 21 170 30], "Run Live Benchmark", "ui_bench()", "bg", "solid", "fg", "white"); end
    b = TS_G.bench;
    if typeof(b) <> "st" then
        c = ui_card(pg, [18 90 1244 34]); ui_label(c, [12 8 1200 18], ui_if(TS_G.msg == "", "Run the live benchmark to measure execution time, speedup against seq_cpu and numerical agreement between the two backends.", TS_G.msg), "muted"); y = 132;
    else
        m = b.measurements; a1 = m(1); a2 = m(2); n = [a1.backend a2.backend];
        a = ui_chart(pg, [18 90 440 226], "Backend Execution Time — " + b.case_id, "", "Time [s]", [0.4 2.6], [0 1.15 * max(a1.total_elapsed_s, a2.total_elapsed_s)]);
        ui_bars(a, [a1.inference_compute_s a2.inference_compute_s], -0.32, "line1"); ui_bars(a, [a1.total_elapsed_s a2.total_elapsed_s], 0.02, "lineref"); a.x_ticks = tlist(["ticks" "locations" "labels"], [1; 2], n'); ui_legend(a, ["line1" "Inference compute"; "lineref" "Total incl. energy audit"]);
        a = ui_chart(pg, [466 90 330 226], "Measured Inference Speedup (Higher = Faster)", "", "Speedup (×)", [0.4 2.6], [0 1.15 * max(1, a2.speedup_vs_seq)]); ui_bars(a, [1 a2.speedup_vs_seq], -0.15, "energy"); a.x_ticks = tlist(["ticks" "locations" "labels"], [1; 2], n');
        c = ui_card(pg, [804 90 458 226]); ui_head(c, [12 6 300 20], msprintf("Measured Execution & Parity (%s pts)", ts_commas(b.points))); ui_button(c, [336 5 110 22], "Export JSON", "ui_bench_export()");
        s = [msprintf("%-22s %12s %12s", "", "seq_cpu", "thread_cpu"); msprintf("%-22s %12d %12d", "Threads", 1, b.threads); msprintf("%-22s %12.4f %12.4f", "Inference compute [s]", a1.inference_compute_s, a2.inference_compute_s); msprintf("%-22s %12.4f %12.4f", "Model load [s]", a1.model_load_elapsed_s, a2.model_load_elapsed_s)
             msprintf("%-22s %12.4f %12.4f", "Energy audit [s]", a1.energy_audit_elapsed_s, a2.energy_audit_elapsed_s); msprintf("%-22s %12.4f %12.4f", "Total elapsed [s]", a1.total_elapsed_s, a2.total_elapsed_s); msprintf("%-22s %11.2fx %11.2fx", "Speedup", 1, a2.speedup_vs_seq)
             msprintf("%-22s %12s %12.3e", "Rel L2 vs seq_cpu", "baseline", a2.rel_l2_vs_seq); msprintf("%-22s %12s %12.3e", "Max |dT| vs seq_cpu", "baseline", a2.l_inf_vs_seq)];
        ui(c, "listbox", [12 32 432 184], s); y = 324;
    end
    d = fromJSON(ts_root() + "data/recorded_benchmarks.json", "file"); h = 712 - y - 100; c = ui_card(pg, [18 y 1244 h]);
    ui_head(c, [12 6 700 20], "Recorded Benchmark Evidence (original PyTorch project, not this Scilab version)"); e = d.environment;
    ui_para(c, [12 26 1216 34], msprintf("Controlled offline runs, not re-measured here. Hardware: %s, %d physical / %d logical CPU cores, PyTorch %s, %s. Each row is the median of 5 warm samples; speedup is against the sequential CPU row of the same case.", e.gpu_name, e.physical_cores, e.logical_cores, e.torch, e.dtype), "text2", 10);
    ui(c, "listbox", [12 62 1218 h - 72], ui_recorded(d));
    c = ui_card(pg, [18 720 - 100 1244 96]); ui_head(c, [12 4 400 20], "Completed Workspace Runs Timing Log"); s = [];
    for i = 1:length(TS_G.hist), r = TS_G.hist(i); if r.status == "completed" then s = [s; part(r.simulation_id, 1:18) + part(r.p.case_id, 1:16) + part(ts_mode_label(r.request.mode), 1:22) + part(r.request.backend, 1:14) + msprintf("%9.3f s", r.timing.total)]; end, end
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
    n = ["seq_cpu" "Sequential CPU (baseline)"; "thread_cpu_w8_pcore" "Threads x 8 (P-cores)"; "thread_cpu_w16" "Threads x 16"; "mp_cpu_w4" "Processes x 4"; "mp_cpu_w8" "Processes x 8"; "cuda_gpu" "CUDA GPU"
         "train_seq_cpu" "Sequential CPU (baseline)"; "train_ddp_cpu_w4" "DDP x 4 (Gloo)"; "train_ddp_cpu_w8" "DDP x 8 (Gloo)"; "train_cuda_gpu" "CUDA GPU"]; s = [];
    for cat_ = ["prediction" "training"]
        s = [s; ui_if(cat_ == "training", ["";"TRAINING: data-parallel PINN training"], "INFERENCE: parallel prediction of a trained PINN")
             part("Case", 1:10) + part("Workload", 1:36) + part("Backend", 1:28) + msprintf("%12s %10s %18s %12s %12s", "Compute", "Speedup", "95% CI", "End-to-end", "Rel. L2")];
        for i = 1:size(d.parallel, "*")
            r = d.parallel(i); if r.category <> cat_ then continue, end
            w = ts_commas(r.n_points) + " grid points"; if cat_ == "training" then w = msprintf("%d Adam steps, %s pts/step", r.workload_steps, ts_commas(r.n_points)); end
            k = find(n(:, 1) == r.mode); b = r.mode; if k <> [] then b = n(k, 2); end
            s = [s; part(r.case_id, 1:10) + part(w, 1:36) + part(b, 1:28) + msprintf("%10.4f s %9.2fx %18s %11.2fx %11.3f%%", r.compute_median_s, r.speedup_compute, msprintf("[%.2f - %.2f]", r.speedup_ci95(1), r.speedup_ci95(2)), r.speedup_e2e, 100 * r.relative_l2_delta_t)];
        end
    end
    D = d.domain_decomposition; q = ["rel_l2_delta_t" "Rel. L2 (dT)"; "training_time_s" "Training time [s]"; "inference_time_s" "Inference, 101x101 grid [s]"; "max_energy_imbalance" "Max energy imbalance"];
    s = [s; ""; msprintf("DOMAIN DECOMPOSITION (experimental): %s, mean +/- std over %d seeds", D.case_id, D.xpinn.seeds)
         part("Metric", 1:36) + msprintf("%28s %28s", msprintf("XPINN/cPINN (%d params)", D.xpinn.params), msprintf("Single HeatPINN (%d params)", D.single_domain.params))];
    for i = 1:4, a = D.xpinn(q(i, 1)); b = D.single_domain(q(i, 1)); s = [s; part(q(i, 2), 1:36) + msprintf("%28s %28s", msprintf("%.5g +/- %.2g", a.mean, a.std), msprintf("%.5g +/- %.2g", b.mean, b.std))]; end
endfunction

function ui_bench_pick()
    global TS_G
    TS_G.bench_case = TS_G.h.bcase.value; TS_G.bench_dense = TS_G.h.bgrid.value; TS_G.bench = []; TS_G.msg = ""; ui_show();
endfunction

function ui_bench()
    global TS_G
    ids = ui_bench_cases(); if ~ui_busy(ids(TS_G.bench_case), "benchmark") then return, end
    TS_G.bench = []; ui_show(); b = []; e = execstr("b = ts_benchmark(ids(TS_G.bench_case), TS_G.bench_dense == 2, ui_progress);", "errcatch", "n"); msg = lasterror(); TS_G.job = [];
    if ~is_handle_valid(TS_G.f) then return, end
    if e <> 0 then TS_G.msg = "Benchmark stopped: " + strcat(msg, " "); else TS_G.bench = b; end
    TS_G.hist = ts_history(25); ui_show();
endfunction

function ui_bench_export()
    global TS_G
    path = uiputfile("*.json", pwd() + filesep() + "thermosim_benchmark_" + TS_G.bench.case_id + ".json", "Export benchmark"); if path == "" then return, end
    if fileext(path) == "" then path = path + ".json"; end
    if execstr("mputl(toJSON(TS_G.bench), path)", "errcatch", "n") <> 0 then messagebox(lasterror(), "Export failed", "error", "modal"); end
endfunction
