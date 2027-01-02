// Request checks, cancelling, time limit, storage, export, and that missing or bad evidence never validates.
exec(get_absolute_file_path("test_backend.sce") + "setup.sci", -1);
function has(r, txt)
    e = ts_validate(r); ok = %f; if e <> [] then ok = grep(e, txt) <> []; end, check(ok, "rejected: " + txt);
endfunction
for id = ts_case_ids(), check(ts_validate(ts_request(id)) == [], id + " default request is valid"); end
r = ts_request("Case-1A");
r.nx = 100;
has(r, "nx must be an odd integer in [3, 401].");
r.nx = %nan;
has(r, "nx must be");
r.nx = 403;
has(r, "nx must be");
r.nx = 5.5;
has(r, "nx must be");
r = ts_request("Case-2B");
r.nt = 401;
has(r, "Total points (1,043,001) exceeds limit (250,000).");
r.nx = 101;
r.ny = 101;
r.nt = 101;
check(ts_validate(r) == [], "101x101x101 canonical is allowed");
r.mode = "pinn_train";
has(r, "exceeds limit");
r = ts_request("Case-1C");
r.mode = "pinn_pretrained";
has(r, "No canonical PINN checkpoint exists");
r = ts_request("Case-2B");
r.mode = "reference";
r.solver = "analytical";
has(r, "No analytical solution");
r = ts_request("Case-1A");
r.mode = "bogus";
has(r, "Unknown execution mode");
r = ts_request("Case-1A");
r.mode = "pinn_train";
r.train.adam_steps = 5000;
has(r, "Adam steps");
r.train.adam_steps = 10;
r.train.seed = -1;
has(r, "PRNG seed");
r.train.seed = 1;
r.train.n_interior = 4096;
has(r, "Collocation points (4480)");
b = struct("left", ts_bc("dirichlet", 0), "right", ts_bc("robin", -1, 300));
r = ts_request("Case-1A");
r.mode = "pinn_pretrained";
r.custom = ts_custom(1, " ", 0, 1, 1, 0.1, [], 10, ts_ic_spec("sine", 300, -400, 0, 0, 1), b);
for s = ["Material name is required." "k, rho, and cp must be > 0" "must stay > 0 K" "''left'' Dirichlet temperature must be > 0 K." ..
    "''right'' Robin coefficient h must be >= 0." "Canonical pretrained weights cannot be applied"],
    has(r, s);
end
check(execstr("ts_run(r)", "errcatch", "n") <> 0, "an invalid request never runs");

// cancel and time limit act inside a running job
global TS_CANCEL TS_JOB
function stop_now(f, m), global TS_CANCEL; TS_CANCEL = %t; endfunction
function late(f, m), global TS_JOB; TS_JOB.deadline = 0; endfunction
r = ts_request("Case-1A"); r.mode = "pinn_train"; r.train.adam_steps = 2000; run = ts_run(r, stop_now);
check(run.status == "cancelled" & run.validation_label == "Not Validated (Execution Cancelled)" & run.T == [], ..
    "cancelled: " + run.validation_label + " after " + msprintf("%.1f s", run.timing.total));
run = ts_run(r, late);
check(run.status == "failed" & run.error == "Simulation exceeded job_timeout_s=120s.", ..
    "time limit: " + run.error + " " + run.validation_label);
check(execstr("ts_compare(run, ""auto"")", "errcatch", "n") <> 0, "an unfinished run cannot be compared");

// storage
r = ts_request("Case-2A");
r.nx = 21;
r.ny = 31;
r.nt = 11;
run = ts_run(r);
q = ts_load_run(run.simulation_id);
check(and(q.T == run.T) & and(size(q.T) == [651 11]), "a stored field reloads bit for bit");
check(and(q.energy.dU == run.energy.dU), "stored energy history reloads");
[q, c] = ts_compare(q, "auto");
q = ts_load_run(run.simulation_id);
check(q.assess.reference_comparison_quality.label == c.assess.reference_comparison_quality.label, ..
    "a comparison updates the stored verdict");
H = ts_history(25); v = []; for i = 1:length(H), v = [v; H(i).submitted]; end
check(length(H) == 3 & H(1).simulation_id == run.simulation_id & and(v == gsort(v, "r", "d")), "history lists newest first");
for s = ["../../x" "0123456789abcdeg" "" "..\..\..\..\abcdef"],
    check(execstr("ts_delete_run(s)", "errcatch", "n") <> 0, "bad run id refused: " + s);
end
f = TMPDIR + "/a.csv";
ts_export_csv(run, 4, f);
L = mgetl(f);
k = find(L == "x_m,y_m,T_K");
check(size(L, "*") == k + 651, "CSV has one line per node");
v = strtod(strsplit(L(k + 5), ","));
check(v(3) == run.T(5, 4), "CSV keeps full precision");
f = TMPDIR + "/a.json";
ts_export_json(run, c, f);
J = fromJSON(f, "file");
check(and(J.temperature_field == run.T) & J.comparison.metrics.l_inf == c.metrics.l_inf, "JSON export holds field and comparison");
ts_delete_run(run.simulation_id);
check(length(ts_history(25)) == 2 & ~isfile(ts_runs_dir() + run.simulation_id + ".bin"), "delete removes the run");

// evidence: a pass needs complete, matching and passing evidence
p = ts_case("Case-1B");
[net, sha] = ts_net_load("Case-1B");
[M, e] = ts_evidence("Case-1B", sha);
[m2, e2] = ts_evidence("Case-1B", "00");
check(e == "" & e2 == "checkpoint_hash_mismatch", "evidence of another checkpoint is refused");
function s = verdict(M, err, cmp)
    a = ts_assess_input(p, %t, "pinn_pretrained", "completed", 101, 0, 201);
    a.metrics = M;
    a.evidence_error = err;
    a.ic = 0.05;
    a.eps = 1e-5;
    a.cmp = cmp;
    if cmp <> [] then
        a.cmp_kind = "analytical_exact";
    end
    [q, ok] = ts_assess(a); s = q.overall_status; if ok <> or(s == ["pass" "pass_with_limitations"]) then s = "inconsistent"; end
endfunction
check(verdict(M, "", []) == "pass", "good evidence passes");
check(verdict([], "metrics_missing", []) == "insufficient_evidence", "missing metrics do not pass");
check(verdict(M, "checkpoint_hash_mismatch", []) == "insufficient_evidence", "foreign evidence does not pass");
q = M;
q.relative_l2_delta_t = 0.5;
check(verdict(q, "", []) == "fail", "a failed accuracy gate fails");
q = M;
q.relative_l2_delta_t = [];
check(verdict(q, "", []) == "insufficient_evidence", "a missing accuracy value does not pass");
q = M;
q.energy_convergence.converged = %f;
check(verdict(q, "", []) == "fail", "unconverged energy evidence fails");
q = M;
q.energy_convergence = [];
check(verdict(q, "", []) <> "pass", "missing energy evidence does not pass");
check(verdict(M, "", 0.5) == "fail", "a failed live comparison fails");
r = ts_request("Case-1B");
run = ts_run(r);
run.validation_status = "fail";
run.validation_label = "x";
run = ts_compare(run, "auto");
check(run.validation_status == "fail", "a comparison never lifts a failed verdict");
r = ts_request("Case-1A");
r.mode = "pinn_train";
r.train.adam_steps = 20;
run = ts_run(r);
check(~run.sci_ok & run.validation_status == "unvalidated", "fresh training is never validated: " + run.validation_label);
if getos() == "Windows" then
    b = ts_benchmark("Case-0", %f);
    m = b.measurements;
    check(m(2).rel_l2_vs_seq < 1e-12, msprintf("1 and %d threads agree (speedup %.2f)", b.threads, m(2).speedup_vs_seq));
else // the thread count is set through a Windows library
    check(execstr("ts_benchmark(""Case-0"", %f)", "errcatch", "n") <> 0 & grep(lasterror(), "Cannot control the maths library") <> [], ..
        "the thread benchmark is refused on this system");
end
finish();
