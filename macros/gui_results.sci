// Workbench window, continued: the charts and the Results & Visualisation page (see gui.sci for the shared state).

// ---- charts

function a = ui_axes(fr, box_)
    // Empty themed axes inside a frame; box_ = [x y w h] as fractions of the frame.
    a = newaxes(fr);
    a.axes_bounds = box_;
    a.filled = "on";
    a.background = ui_ci("surface");
    a.foreground = ui_ci("strong");
    a.font_color = ui_ci("text2");
    a.font_size = 1;
    a.box = "on";
    a.axes_visible = "on";
    a.auto_clear = "off";
    a.auto_scale = "off";
    a.tight_limits = "on";
    a.clip_state = "clipgrf";
    a.sub_ticks = [0 0];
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
    a.x_label.font_foreground = ui_ci("muted");
    a.y_label.font_foreground = ui_ci("muted");
    a.x_label.font_size = 1;
    a.y_label.font_size = 1;
endfunction

function e = ui_line(a, x, y, col, style)
    sca(a);
    xpoly(x(:), y(:), "lines");
    e = gce();
    e.foreground = ui_ci(col);
    e.thickness = 2;
    e.line_style = style;
    e.clip_state = "clipgrf";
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
    a = ui_axes(fr, [0 0 1 1]);
    a.margins = [m(1) / w m(2) / w m(3) / h m(4) / h];
    a.data_bounds = [x(1) y(1); x($) y($)];
    ui_titles(a, ttl, xl, yl);
    hx = (x(2) - x(1)) / 2;
    hy = (y(2) - y(1)) / 2;
    sca(a);
    Matplot1(ui_image(F, lo, hi, lut), [x(1) - hx, y(1) - hy, x($) + hx, y($) + hy]);
    e = gce();
    e.clip_state = "clipgrf";
    if ~(hi > lo) then hi = lo + 1; end
    b = ui_axes(fr, [0 0 1 1]);
    b.filled = "off";
    b.margins = [1 - (m(2) - 14) / w, (m(2) - 28) / w, m(3) / h, m(4) / h];
    b.data_bounds = [0 lo; 1 hi];
    b.y_location = "right";
    b.axes_visible = ["off" "on" "off"];
    Matplot1((20 + 64 * lut:-1:21 + 64 * (lut - 1))', [0 lo 1 hi]);
    b.title.text = unit;
    b.title.font_foreground = ui_ci("muted");
    b.title.font_size = 1;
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
    ui_label(H, [136 7 330 18], r.source_label, "text");
    ui_label(H, [470 7 330 18], a.overall_label, ui_tone(a.overall_status), "fontweight", "bold", "tooltipstring", a.overall_label);
    ui_label(H, [12 27 780 16], msprintf("Sim ID: %s  •  Device: cpu (%s)  •  Elapsed: %.3f s  •  Grid: %s", r.simulation_id, ..
        r.request.backend, r.timing.total, ts_grid_text(r.nx, r.ny, r.nt)), "muted", "fontsize", 10, "tooltipstring", ..
        a.historical_vs_live_note);
    s = ["field" "Heatmap & Animation"; "charts" "Scientific Charts"; "compare" "PINN vs Reference"; "meta" "Metadata & Export"]; x = 806;
    for i = 1:4,
        w = [128 108 112 0](min(i, 4));
        if i == 4 then
            w = 76;
            s(4, 2) = "Metadata";
        end,
        ui_tab(H, [x 6 w 26], s(i, 2), "ui_sub(""" + s(i, 1) + """)", TS_G.sub == s(i, 1));
        x = x + w + 3;
    end
    // The eight validation axes; hovering shows the full finding.
    n = ["model_validation" "Model Validation"; "initial_condition_compliance" "Initial Condition"; "boundary_condition_compliance" ..
        "Boundary Condition"; "pde_residual_compliance" "PDE Residual"
         "energy_conservation_compliance" "Energy Conservation";
         "reference_comparison_quality" "Ref Comparison";
         "configuration_validity" "Configuration";
         "execution_status" "Execution"];
    for i = 1:8
        v = a(n(i, 1)); b = ui(H, "frame", [12 + 306 * modulo(i - 1, 4), 47 + 28 * floor((i - 1) / 4), 300, 25], "", "bg", "subtle");
        ui_label(b, [6 4 104 16], n(i, 2), "muted", "fontsize", 10, "tooltipstring", v.summary);
        ui_label(b, [110 4 189 16], v.label, ui_tone(v.status), "fontsize", 10, "tooltipstring", v.summary);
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
    ui_button(b, [76 6 34 25], "|<", "ui_seek(1)", "tooltipstring", "First frame");
    ui_button(b, [114 6 34 25], "<", "ui_seek(TS_G.k - 1)", "tooltipstring", "Previous frame");
    ui_button(b, [152 6 34 25], ">", "ui_seek(TS_G.k + 1)", "tooltipstring", "Next frame");
    TS_G.h.slider = ui(b, "slider", [196 9 380 20], "", "min", 1, "max", TS_V.run.nt, "sliderstep", [1 max(1, round(TS_V.run.nt / 10))], ..
        "value", TS_G.k, "callback", "ui_seek(round(gcbo.value))", "tooltipstring", "Time frame");
    TS_G.h.time = ui_label(b, [588 9 250 18], "", "text", "fontname", "Consolas");
    ui_label(b, [842 9 42 18], "Speed", "muted");
    ui(b, "popupmenu", [886 7 60 24], ["0.5x"; "1x"; "2x"; "4x"], "value", TS_G.speed - 1, "callback", ..
        "global TS_G; TS_G.speed = gcbo.value + 1", "tooltipstring", "Playback speed");
    ui(b, "popupmenu", [954 7 134 24], ["Inferno"; "Cividis (CVD-Safe)"; "Viridis"], "value", TS_G.lut, "callback", ..
        "global TS_G; TS_G.lut = gcbo.value; ui_show()", "tooltipstring", "Colour map");
    if TS_G.sub == "field" & TS_V.run.p.dim == 2 then
        ui_button(b, [1096 6 140 25], ui_if(TS_G.view3d, "Switch to 2D Heatmap", "Switch to 3D Surface"), ..
            "global TS_G; TS_G.view3d = ~TS_G.view3d; ui_show()");
    end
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
    ui_stats(pg, 162, ["Frame Min T" ""; "Frame Max T" ""; "Center Probe T" ""; ..
        "Energy Imbalance max ε_E" msprintf("%.3f%%", 100 * r.energy.max_imbalance)]);
    if r.p.dim == 1 then ui_profile(pg, [18 214 617 502]);
        TS_G.h.st = ui_heat(pg, [645 214 617 502], "Spatiotemporal Evolution T(x, t)", "x [" + u.coord + "]", "t [" + u.time + "]", V.x, ..
            V.t, r.T, V.lo, V.hi, TS_G.lut, "T [" + u.temp + "]", %f);
        TS_G.h.now = ui_line(gca(), V.x([1 $]), [0 0], "line1", 8);
    elseif TS_G.view3d then
        TS_G.h.surf = ui_card(pg, [18 214 1244 502]);
    else
        TS_G.h.img = ui_heat(pg, [18 214 1244 502], " ", "x [" + u.coord + "]", "y [" + u.coord + "]", V.x, V.y, ..
            matrix(r.T(:, k), r.nx, -1), V.lo, V.hi, TS_G.lut, "T [" + u.temp + "]", %t);
        TS_G.h.main = gca();
    end
endfunction

function ui_profile(pg, pos)
    global TS_G TS_V
    V = TS_V;
    r = V.run;
    u = ui_units(r.p);
    a = ui_chart(pg, pos, " ", "x [" + u.coord + "]", "Temperature [" + u.temp + "]", V.x([1 $]), ..
        ui_pad(V.lo, V.hi, ui_if(ts_dimless(r.p), 0.05, 2)));
    ui_line(a, V.x, r.T(:, 1), "linemuted", 3); TS_G.h.prof = ui_line(a, V.x, r.T(:, 1), "line1", 1); TS_G.h.main = a;
    ui_legend(a, ["line1" "T(x, t)"; "linemuted" "Initial T(x, 0)"]);
endfunction

function ui_sub_charts(pg)
    global TS_G TS_V
    V = TS_V; r = V.run; u = ui_units(r.p); t = V.t; e = r.energy; W = 617; hh = 272; T = " [" + u.temp + "]"; te = t(e.start:$);
    a = ui_chart(pg, [18 164 W hh], "Temperature Evolution T(t)", "t [" + u.time + "]", "Temperature" + T, t([1 $]), ..
        ui_pad(V.lo, V.hi, 0.01));
    ui_line(a, t, V.maxs, "lineref", 1);
    ui_line(a, t, V.mid, "line1", 1);
    ui_line(a, t, V.mins, "linemuted", 3);
    TS_G.h.now = ui_line(a, [0 0], [V.lo V.hi], "linemuted", 8);
    TS_G.h.now_v = %t;
    ui_legend(a, ["lineref" "Domain Max T"; "line1" "Center Probe T"; "linemuted" "Domain Min T"]);
    if r.p.dim == 1 then ui_profile(pg, [645 164 W hh]);
    else
        a = ui_chart(pg, [645 192 W hh - 28], " ", "Coordinate [" + u.coord + "]", "Temperature" + T, [0 max(r.p.Lx, r.p.Ly)], ..
            ui_pad(V.lo, V.hi, 0.01));
        TS_G.h.main = a;
        TS_G.h.cutx = ui_line(a, V.x, 0 * V.x, "line1", 1);
        TS_G.h.cuty = ui_line(a, V.y, 0 * V.y, "lineref", 1);
        ui_legend(a, ["line1" "T(x, y-slice)"; "lineref" "T(x-slice, y)"]);
        TS_G.h.ysl = ui_label(pg, [647 166 150 20], "", "text2", "fontsize", 10);
        TS_G.h.xsl = ui_label(pg, [959 166 150 20], "", "text2", "fontsize", 10);
        ui(pg, "slider", [797 166 150 20], "", "min", 1, "max", r.ny, "value", TS_G.ys, "sliderstep", [1 5], "callback", ..
            "global TS_G; TS_G.ys = round(gcbo.value); ui_frame()", "tooltipstring", "y position of the cut");
        ui(pg, "slider", [1109 166 150 20], "", "min", 1, "max", r.nx, "value", TS_G.xs, "sliderstep", [1 5], "callback", ..
            "global TS_G; TS_G.xs = round(gcbo.value); ui_frame()", "tooltipstring", "x position of the cut");
    end
    en = " [" + u.energy + "]"; b = [e.dU e.Q];
    a = ui_chart(pg, [18 444 W hh], "First-Law Energy Balance (" + e.window_note + ")", "t [" + u.time + "]", "Energy" + en, t([1 $]), ..
        ui_pad(min(b), max(b), 0));
    ui_line(a, te, e.dU, "line1", 1);
    ui_line(a, te, e.Q, "energy", 8);
    ui_legend(a, ["line1" "Stored Energy ΔU" + en; "energy" "Net Boundary Heat Q_bdry" + en]);
    fl = e.boundary_flux_mismatch; F = []; v = [];
    if typeof(fl) == "st" then
        for f = fieldnames(fl)',
            q = fl(f);
            if typeof(q) == "st" then
                q = ts_get(q, "rmse");
            end,
            q = ts_num(q);
            if q <> [] then
                F = [F f];
                v = [v q];
            end,
        end
    end
    if F <> [] then
        n = length(v);
        a = ui_chart(pg, [645 444 W hh], "Boundary Flux Residual RMSE by Face", "Boundary Face", "Flux RMSE [" + u.flux + "]", ..
            [0.4 n + 0.6], [0 max(v) * 1.15 + (max(v) == 0)]);
        for i = 1:n,
            sca(a);
            xfrect(i - 0.3, v(i), 0.6, v(i));
            q = gce();
            q.background = ui_ci("line1");
            q.foreground = ui_ci("line1");
            xstring(i - 0.1, v(i), msprintf("%.4g", v(i)));
            q = gce();
            q.font_foreground = ui_ci("text2");
            q.font_size = 1;
        end
        a.x_ticks = tlist(["ticks" "locations" "labels"], (1:n)', F');
    else
        s = "Energy Imbalance ε_E(t) [%] (No Neumann/Robin Flux Faces)";
        if r.request.mode == "reference" then
            s = "Energy Imbalance ε_E(t) [%] (Network Flux N/A for Reference)";
        end
        a = ui_chart(pg, [645 444 W hh], s, "t [" + u.time + "]", "Imbalance [%]", t([1 $]), [0 max(1e-9, 105 * max(e.ratio))]);
        ui_line(a, te, 100 * e.ratio, "energy", 1);
    end
endfunction

function ui_frame()
    // Moves everything on the results page to the current time frame.
    global TS_G TS_V
    H = TS_G.h;
    V = TS_V;
    r = V.run;
    k = TS_G.k;
    T = r.T(:, k);
    u = ui_units(r.p);
    f = TS_G.f;
    s = msprintf("t = %.2f ", V.t(k)) + u.time;
    two = r.p.dim == 2;
    f.immediate_drawing = "off";
    H.time.string = msprintf("t = %.2f / %.2f %s (frame %d/%d)", V.t(k), V.t($), ui_if(ts_dimless(r.p), "", u.time), k, r.nt);
    H.slider.value = k;
    select TS_G.sub
    case "field" then
        H.stat1.string = msprintf("%.2f ", V.mins(k)) + u.temp;
        H.stat2.string = msprintf("%.2f ", V.maxs(k)) + u.temp;
        H.stat3.string = msprintf("%.2f ", V.mid(k)) + u.temp;
        if ~two then
            H.prof.data = [V.x(:) T];
            H.main.title.text = "1D Spatial Temperature Profile (" + s + ")";
            H.now.data = [V.x([1 $])' V.t([k k])'];
        elseif TS_G.view3d then ui_surface(H.surf, T, s);
        else H.img.data = ui_image(matrix(T, r.nx, -1), V.lo, V.hi, TS_G.lut); H.main.title.text = "2D Temperature Heatmap (" + s + ")"; end
    case "charts" then
        H.now.data = [V.t([k k])' [V.lo; V.hi]];
        if two then
            T = matrix(T, r.nx, -1);
            H.cutx.data = [V.x' T(:, TS_G.ys)];
            H.cuty.data = [V.y' T(TS_G.xs, :)'];
            H.main.title.text = "2D Line-Cut Profiles (" + s + ")";
            H.ysl.string = msprintf("y-slice (%.3f %s)", V.y(TS_G.ys), u.coord);
            H.xsl.string = msprintf("x-slice (%.3f %s)", V.x(TS_G.xs), u.coord);
        else H.prof.data = [V.x(:) T]; H.main.title.text = "1D Spatial Temperature Profile (" + s + ")"; end
    case "compare" then
        if typeof(V.cmp) == "st" then
            R = V.cmp.T_ref(:, k); E = abs(T - R);
            if two then
                H.i1.data = ui_image(matrix(T, r.nx, -1), V.cmp.lo, V.cmp.hi, TS_G.lut);
                H.i2.data = ui_image(matrix(R, r.nx, -1), V.cmp.lo, V.cmp.hi, TS_G.lut);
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
    [xx, yy, zz] = genfac3d(V.x, V.y, F);
    plot3d(xx, yy, list(zz, ui_index(zz, V.lo, V.hi, TS_G.lut)));
    e = gce();
    e.color_flag = 3;
    e.color_mode = -1;
    a.view = "3d"; a.cube_scaling = "on"; a.rotation_angles = [55 235]; a.data_bounds = [0 0 V.lo; r.p.Lx r.p.Ly max(V.hi, V.lo + 1e-9)];
    ui_titles(a, "3D Temperature Surface T(x, y, " + s + ")", "x [" + u.coord + "]", "y [" + u.coord + "]");
    a.z_label.text = "T [" + u.temp + "]";
    a.z_label.font_foreground = ui_ci("muted");
endfunction

function s = ui_solver_options(r)
    s = ["auto" "Auto"; "crank_nicolson" "Crank–Nicolson FDM"; "spectral" "Spectral (Exact)"];
    if r.canonical & ts_has_analytical(r.p.case_id) then
        s = [s; "analytical" "Analytical Series"];
    end
endfunction

function ui_sub_compare(pg)
    global TS_G TS_V
    V = TS_V; r = V.run; u = ui_units(r.p); c = V.cmp; o = ui_solver_options(r);
    b = ui_card(pg, [18 162 1244 38]);
    ui_label(b, [12 9 640 18], "Compare this simulation with an analytical, spectral or Crank–Nicolson solution on the same grid.", ..
        "text2");
    ui_label(b, [720 9 110 18], "Reference Solver:", "muted");
    TS_G.h.solver = ui(b, "popupmenu", [832 7 170 24], o(:, 2), "value", TS_G.cmp_solver, "callback", ..
        "global TS_G; TS_G.cmp_solver = gcbo.value", "tooltipstring", "Reference solver");
    ui_button(b, [1012 6 222 25], ui_if(typeof(TS_G.job) == "st", "Comparing...", "Run Reference Comparison"), "ui_compare()", "bg", ..
        "solid", "fg", "white");
    if typeof(c) <> "st" then
        ui_label(pg, [30 216 1200 20], ..
            ui_if(TS_G.msg == "", "Run a reference comparison to see pointwise errors (L2, RMSE, MAE, L∞), the energy comparison and side-by-side error maps.", TS_G.msg), "muted");
        return,
    end
    m = c.metrics;
    e = c.energy;
    s = "N/A (Adiabatic ~0)";
    if e.delta_u_rel_diff_at_final <> [] then
        s = msprintf("%.3f%%", 100 * e.delta_u_rel_diff_at_final);
    end
    ui_stats(pg, 206, ["Relative L2 (ΔT)" msprintf("%.4f%%", 100 * m.relative_l2_delta_t); "RMSE" msprintf("%.4f ", m.rmse) + u.temp; ..
        "MAE" msprintf("%.4f ", m.mae) + u.temp; "Max Abs Error L_inf" msprintf("%.3g ", m.l_inf) + u.temp
        ui_if(r.request.mode == "pinn_newton", "Energy Imbalance", ..
            "Energy Imbalance (Prim / Ref)") ui_if(r.request.mode == "pinn_newton", ui_pct(e.primary_max_imbalance, 4), ..
            msprintf("%.3f%% / %.3f%%", 100 * e.primary_max_imbalance, 100 * e.reference_max_imbalance));
        "Final ΔU Rel Diff" s]);
    g = c.reference_config;
    s = ui_if(ts_authoritative(g.reference_kind), "Authoritative", "Non-Authoritative") + " Comparison Reference: " + c.reference_method;
    s = s + msprintf(" (solve_grid=%s, dt=%g%s, interp=%s, rannacher=%s)", ts_grid_text(g.ref_solve_nx, g.ref_solve_ny, g.ref_solve_nt), ..
        g.ref_solve_dt, ui_if(ts_dimless(r.p), "", " s"), g.interpolation_method, ui_if(g.rannacher_startup, "true", "false"));
    s = [s; "Assessment (" + c.assess.reference_comparison_quality.label + "): " + c.assess.reference_comparison_quality.summary];
    if typeof(c.coarse) == "st" then
        s = [s; msprintf("Coarse On-Grid Crank-Nicolson (includes coarse CN discretization error, not the validated benchmark): Rel L2 = %.4f%%, L_inf = %.3f %s, differing by %.4f pp.", 100 * c.coarse.relative_l2_delta_t, c.coarse.l_inf, u.temp, 100 * c.coarse.gap)];
    end
    if typeof(c.baseline) == "st" then
        q = c.baseline;
        s = [s; q.label + msprintf(": grid=%s, Rel L2=%s, L_inf=%s %s, Nt=401 eps_E=%s", q.validated_grid, ..
            ui_pct(q.relative_l2_delta_t, 4), ui_if(q.l_inf == [], "N/A", msprintf("%.3f", q.l_inf)), u.temp, ui_pct(q.eps_e_nt401, 3))];
    end
    if c.limitations <> [] then s = [s; "• " + c.limitations(:)]; end
    b = ui_card(pg, [18 258 1244 128]); ui_para(b, [10 4 1220 120], s, "text2", 10);
    tu = " [" + u.temp + "]";
    x = "x [" + u.coord + "]";
    n1 = ui_if(r.request.mode == "reference", "Primary Reference", "PINN Prediction");
    n2 = ui_if(strindex(c.reference_method, "nalytical") <> [], "Analytical Solution", ..
        ui_if(strindex(c.reference_method, "Spectral") <> [], "Spectral Solution", "Crank–Nicolson FDM"));
    if r.p.dim == 2 then
        y = "y [" + u.coord + "]"; F = zeros(r.nx, r.ny); w = 408;
        TS_G.h.i1 = ui_heat(pg, [18 392 w 326], n1, x, y, V.x, V.y, F, c.lo, c.hi, TS_G.lut, "T" + tu, %t);
        TS_G.h.i2 = ui_heat(pg, [436 392 w 326], n2, x, y, V.x, V.y, F, c.lo, c.hi, TS_G.lut, "T" + tu, %t);
        TS_G.h.i3 = ui_heat(pg, [854 392 w 326], "Absolute Error |ΔT|", x, y, V.x, V.y, F, 0, c.emax, 3, "|ΔT|" + tu, %t);
    else
        a = ui_chart(pg, [18 392 617 326], n1 + " vs " + n2, x, "T" + tu, V.x([1 $]), ui_pad(c.lo, c.hi, 0.01));
        TS_G.h.l1 = ui_line(a, V.x, 0 * V.x, "line1", 1);
        TS_G.h.l2 = ui_line(a, V.x, 0 * V.x, "lineref", 8);
        ui_legend(a, ["line1" n1; "lineref" n2]);
        a = ui_chart(pg, [645 392 617 326], "Pointwise Absolute Error", x, "|Error|" + tu, V.x([1 $]), [0 max(1e-12, 1.05 * c.emax)]);
        TS_G.h.l3 = ui_line(a, V.x, 0 * V.x, "err", 1);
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
    else
        c.lo = min([TS_V.lo min(c.T_ref)]);
        c.hi = max([TS_V.hi max(c.T_ref)]);
        c.emax = max(1e-12, c.metrics.l_inf);
        TS_V.run = run;
        TS_V.cmp = c;
        TS_G.hist = ts_history(25);
    end
    ui_show();
endfunction

function ui_sub_meta(pg)
    global TS_G TS_V
    V = TS_V; r = V.run; p = r.p; u = ui_units(p); b = ui_card(pg, [18 118 1244 40]);
    ui_label(b, [12 10 600 18], "Export results and complete scientific provenance metadata.", "text2");
    ui_button(b, [920 7 160 26], msprintf("Export Frame %d CSV", TS_G.k), "ui_export(""csv"")");
    ui_button(b, [1090 7 144 26], "Export Full JSON", "ui_export(""json"")", "fg", "accent");
    m = ui_if(r.model_type == "", "N/A (Reference Solver)", r.model_type);
    sha = ui_if(r.checkpoint_sha256 == "", "N/A", r.checkpoint_sha256);
    q = r.timing;
    s = ["Simulation ID" r.simulation_id; "Data Source / Method" r.source_label; "Execution Mode" r.request.mode; ..
        "Model Architecture" m; "Checkpoint SHA-256" sha; "Compute Device / Precision" "cpu (" + r.request.backend + ") / float64"
         "Total / Solve / Load / Audit" msprintf("%.3fs / %.3fs / %.3fs / %.3fs", q.total, q.solve, q.load, q.audit)];
    ui_table(pg, [18 164 617 250], "Model & Compute Provenance", s, 210);
    g = msprintf("Lx = %g ", p.Lx) + u.coord; if p.dim == 2 then g = msprintf("Lx = %g, Ly = %g ", p.Lx, p.Ly) + u.coord; end
    s = ["Case / Description" p.case_id + " — " + p.description; ..
        "Material" p.mat.name + msprintf(" (k=%g, ρ=%g, cₚ=%g)", p.mat.k, p.mat.rho, p.mat.cp); "Geometry" g; ..
        "Initial Condition" ts_manifest(p).initial_temperature.description];
    for f = ts_faces(p),
        c = p.bcs(f);
        if c.kind == "robin" then
            v = msprintf("robin, h=%g, T∞=%g", c.h, c.t_inf);
        else
            v = c.kind + msprintf(", %g", c.value);
        end,
        s = [s; "BC " + f v];
    end
    s = [s; "Time / Resolution" msprintf("[0, %g] ", p.t_max) + u.time + ", " + ts_grid_text(r.nx, r.ny, r.nt); ..
        "Source Method" p.source_method];
    ui_table(pg, [645 164 617 250], "Physical Configuration & Dataset Metadata", s, 150);
    d = ts_metric_definitions(); s = []; for f = fieldnames(d)', s = [s; f d(f)]; end
    ui_table(pg, [18 422 760 296], "Evaluation Metric Definitions", s, 170);
    d = ts_gates(p.case_id);
    s = [];
    for f = fieldnames(d)',
        v = d(f);
        if v == [] then
            v = "—";
        elseif type(v) == 4 then
            v = ui_if(v, "true", "false");
        else
            v = msprintf("%g", v);
        end,
        s = [s; f v];
    end
    ui_table(pg, [788 422 474 296], "Canonical Acceptance Thresholds", s, 200);
endfunction

function ui_table(pg, pos, ttl, s, w)
    c = ui_card(pg, pos); ui_head(c, [12 6 pos(3) - 24 20], ttl); n = size(s, 1); h = min(36, (pos(4) - 34) / n);
    for i = 1:n
        ui_label(c, [12 30 + (i - 1) * h w 15], s(i, 1), "muted", "fontsize", 10);
        ui_para(c, [12 + w 30 + (i - 1) * h pos(3) - w - 30 h], s(i, 2), "text", 10);
    end
endfunction

function ui_export(kind)
    global TS_G TS_V
    r = TS_V.run;
    n = "thermosim_" + r.p.case_id;
    if kind == "csv" then
        n = n + msprintf("_frame_%d.csv", TS_G.k);
    else
        n = n + "_" + r.simulation_id + ".json";
    end
    path = uiputfile("*." + kind, pwd() + filesep() + n, "Export"); if path == "" then return, end
    if fileext(path) == "" then path = path + "." + kind; end
    if kind == "csv" then
        e = execstr("ts_export_csv(r, TS_G.k, path)", "errcatch", "n");
    else
        e = execstr("ts_export_json(r, TS_V.cmp, path)", "errcatch", "n");
    end
    if e <> 0 then
        messagebox(lasterror(), "Export failed", "error", "modal");
    else
        messagebox("Saved " + path, "Export", "info", "modal");
    end
endfunction
