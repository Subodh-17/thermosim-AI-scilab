// What goes beyond the original: start-up lifts, spectral reference, Gauss-Newton training, live verdict and property fitting.
exec(get_absolute_file_path("test_improved.sce") + "setup.sci", -1); ts_threads(4);

p = ts_case("Case-2B"); p.bcs.top = ts_bc("neumann", 900); L = ts_start_lifts(p); check(length(L) >= 2, "one lift per wall with a jump");
Z = rand(20, 3); h = 1e-4; a = 0; b = 0; [v, dv] = ts_lift_eval(L, Z); lap = 0;
for k = 1:2,
    A = Z;
    A(:, k) = A(:, k) + h;
    B = Z;
    B(:, k) = B(:, k) - h;
    va = ts_lift_eval(L, A);
    vb = ts_lift_eval(L, B);
    a = max(a, max(abs((va - vb) / (2 * h) - dv(:, k))));
    lap = lap + (va - 2 * v + vb) / h^2;
end
A = Z;
A(:, 3) = A(:, 3) + 1e-5;
B = Z;
B(:, 3) = B(:, 3) - 1e-5;
res = (ts_lift_eval(L, A) - ts_lift_eval(L, B)) / 2e-5 - ts_scaling(p).Fo_max * lap;
ok = Z(:, 3) > 0.05;
check(a < 1e-5, msprintf("lift gradient against finite differences %.1e", a));
check(max(abs(res(ok))) < 1e-4, msprintf("lifts solve the heat equation, residual %.1e", max(abs(res(ok)))));
net = ts_net_new(2, [7 6], "tanh", 1, L);
b = ts_collocation(p, 40, 20, 12, 1);
[r, J] = ts_residuals(net, b, [1 5 5]);
[c, g] = ts_loss(net, b, [1 5 5]);
near(r' * r, c.total, 1e-12, 0, "residuals reproduce the loss");
check(max(abs(2 * J' * r - g)) < 1e-12, "Jacobian reproduces the loss gradient");

for id = ["Case-0" "Case-1A" "Case-1B" "Case-1C" "Case-2A"]
    p = ts_case(id);
    [x, y, t] = ts_axes(p, 41, 31, 51);
    e = max(abs(ts_spectral(p, x, y, t) - ts_analytical(p, x, y, t)));
    check(e < 1e-7, msprintf("spectral equals the exact solution, %s: %.1e", id, e));
end
b = struct("left", ts_bc("robin", 80, 350), "right", ts_bc("neumann", 2000), "bottom", ts_bc("neumann", 500), "top", ..
    ts_bc("robin", 40, 300));
p = ts_custom(2, "m", 20, 3000, 700, 0.1, 0.07, 300, ts_ic_spec("gaussian_hotspot", 310, 40, 0.04, 0.03, 0.02), b); v = [];
for n = [21 41 81],
    [x, y, t] = ts_axes(p, n, n, 2 * n - 1);
    d = ts_crank_nicolson(p, n, n, 2 * n - 1) - ts_spectral(p, x, y, t);
    v = [v max(abs(d(:, $)))];
end
check(v(1) / v(2) > 3 & v(2) / v(3) > 3, ..
    msprintf("Crank-Nicolson converges to the spectral solution on a custom problem: %.1e, %.1e, %.1e K at the end", v(1), v(2), v(3)));

for id = ["Case-0" "Case-1A" "Case-1B" "Case-1C"]
    r = ts_request(id);
    r.mode = "pinn_newton";
    r.nt = 101;
    run = ts_run(r);
    check(run.validation_status == "pass", id + " bundled network: " + run.validation_label + " " + run.error);
    if id <> "Case-1C" then
        M = ts_evidence(id, "");
        check(run.live.accuracy < M.relative_l2_delta_t / 50, msprintf("%s is %.0f times more accurate than the original network", id, ..
            M.relative_l2_delta_t / run.live.accuracy));
    end
end
q = ts_compare(run, "crank_nicolson");
check(q.validation_label == run.validation_label, "another comparison leaves the live verdict alone");

b = struct("left", ts_bc("neumann", 3000), "right", ts_bc("robin", 120, 290));
p = ts_custom(1, "plate", 15, 2500, 900, 0.05, [], 500, ts_ic_spec("uniform", 330, 0, 0, 0, 1), b);
r = ts_request("Case-1A");
r.custom = p;
r.mode = "pinn_newton";
run = ts_run(r);
check(run.validation_status == "pass", msprintf("custom problem trained in %.0f s: %s, relative L2 %.1e", run.timing.total, ..
    run.validation_label, run.live.accuracy));
cfg = ts_newton_config(p);
cfg.steps = 4;
net = ts_newton(p, cfg);
[x, y, t] = ts_axes(p, 101, 0, 21);
T = ts_predict(p, net, x, y, t);
m = ts_metrics(T, ts_spectral(p, x, y, t), ts_scaling(p).T_base);
c = ts_loss(net, ts_collocation(p, 512, 64, 64, 9), [1 1 1]);
q = ts_assess_live(p, %f, "x", m, max(abs(T(:, 1) - 330)), ts_first_law(p, net, t).max_imbalance, c.pde, c.bc);
check(q.overall_status == "fail", msprintf("a badly trained network (%.0f%% error) fails: %s", 100 * m.relative_l2_delta_t, ..
    q.overall_label));
finish();
