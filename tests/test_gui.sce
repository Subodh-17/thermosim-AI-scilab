// Opens the real window (off screen) and goes through every page, both themes, all cases and modes.
exec(get_absolute_file_path("test_gui.sce") + "setup.sci", -1);
global TS_G TS_V
function go(cmd, what)
    global TS_G TS_V
    e = execstr(cmd, "errcatch", "n");
    s = what;
    if e <> 0 then
        [m, n, l, f] = lasterror();
        s = what + ": " + strcat(m, " ") + msprintf(" (%s line %d)", f, l);
    end,
    check(e == 0, s);
endfunction
thermosim(); f = TS_G.f; f.figure_position = [-4000 0];
go("ui_theme(); ui_theme()", "theme switch");
go("ui_show(""benchmarks"")", "benchmarks page");
go("ui_show(""results"")", "results page");
check(TS_G.page == "benchmarks", "results stay closed until a run exists");
for id = ts_case_ids()
    go("ui_pick(id)", id + " workspace");
    go("ui_run()", id + " run");
    check(TS_G.page == "results" & TS_V.run.p.case_id == id, id + " opens its results");
    go("ui_sub(""charts""); ui_seek(5)", id + " charts");
    go("ui_sub(""compare""); ui_compare(); ui_seek(0)", id + " comparison");
    check(typeof(TS_V.cmp) == "st" & TS_G.k == TS_V.run.nt, id + " comparison done, frames wrap around");
    go("ui_sub(""meta"")", id + " metadata");
end
go("ui_sub(""field""); TS_G.view3d = %t; ui_show(); ui_seek(3)", "3D surface");
ui_pick("Case-2B");
ui_custom();
check(TS_G.form.mode_ == "pinn_newton", "custom mode keeps the high-accuracy network");
ui_pick("Case-2B");
TS_G.form.mode_ = "pinn_pretrained";
ui_show();
ui_custom();
check(TS_G.form.mode_ == "reference", "custom mode leaves the pretrained network");
go("TS_G.h.e_nx.string = ""50""; ui_changed()", "typing a value");
check(TS_G.h.run.enable == "off" & TS_G.form.nx == "50", "a bad grid disables Run");
TS_G.h.e_nx.string = "31x";
ui_changed();
check(TS_G.h.run.enable == "off", "31x is not a number");
TS_G.h.e_nx.string = "31";
TS_G.h.e_ny.string = "21";
TS_G.h.e_k.string = "80";
ui_changed();
check(TS_G.h.run.enable == "on", "a good grid enables Run");
for m = ["neumann" "robin" "dirichlet"], TS_G.form.bk_left = m; TS_G.form.bv_left = "340"; go("ui_show()", "left boundary " + m); end
go("ui_run()", "custom run");
check(TS_V.run.p.mat.k == 80 & TS_V.run.nx == 31 & TS_V.run.validation_status == "unvalidated", ..
    "custom values reach the solver, result unvalidated");
go("ui_sub(""compare""); ui_compare()", "custom comparison");
ui_pick("Case-1A");
TS_G.form.mode_ = "pinn_train";
TS_G.form.steps = "30";
go("ui_show()", "training options");
go("ui_run()", "training run");
check(TS_V.run.request.mode == "pinn_train", "training result shown");
k = TS_G.k;
go("ui_play()", "Play");
check(TS_G.playing & TS_G.k == k + 1, "Play moves one frame and returns");
go("ui_play()", "Pause");
ui_step(TS_G.token);
check(~TS_G.playing & TS_G.k == k + 1, "Pause stops the frames");
global TS_CANCEL
ui_busy("Case-1A", "pinn_train");
ui_show("workspace");
TS_CANCEL = %f;
ui_progress(0.5, "x");
check(~TS_CANCEL, "a running job goes on");
TS_G.h.cancel.value = 1;
ui_progress(0.5, "x");
check(TS_CANCEL, "ticking Cancel stops the job");
TS_G.job = [];
TS_CANCEL = %f;
go("ui_show(""overview"")", "overview with history");
n = length(TS_G.hist);
check(n == 8, msprintf("history has all %d runs", n));
TS_G.h.hist.value = n;
go("ui_inspect()", "open a run from history");
check(TS_V.run.p.case_id == "Case-0", "the chosen run opens");
ui_pick("Case-1A");
go("ui_show(""identify"")", "find properties page");
TS_G.h.unknown(1).value = 1;
TS_G.h.unknown(4).value = 1;
go("ui_ident_keys()", "tick unknowns");
check(and(TS_G.ident.keys == ["k" "h_right"]), "ticked values are taken");
go("ui_ident_example(); ui_ident_run()", "fit example data");
check(typeof(TS_G.ident.r) == "st" & TS_G.msg == "", "fit result shown " + TS_G.msg);
go("ui_ident_apply()", "use found values");
check(TS_G.page == "workspace" & abs(F_num(TS_G.form.k) - 70) < 2 & TS_G.form.custom == "1", "found conductivity goes to the workspace");
ui_pick("Case-2B");
ui_show("identify");
go("for i = [1 2], TS_G.h.unknown(i).value = 1; end, for h = TS_G.h.unknown, h.value = 1; end, ui_ident_keys(); ui_ident_example(); ui_ident_run()", "fit that cannot work");
check(TS_G.msg <> "", "reason shown: " + strcat(TS_G.msg, " "));
go("ui_show(""benchmarks""); ui_bench()", "live benchmark");
if getos() == "Windows" then
    check(typeof(TS_G.bench) == "st", "benchmark result shown");
else
    check(TS_G.bench == [] & grep(TS_G.msg, "Cannot control the maths library") <> [], "reason shown: " + TS_G.msg);
end
go("ui_close()", "closing the window"); check(~is_handle_valid(f), "window closed");
finish();
