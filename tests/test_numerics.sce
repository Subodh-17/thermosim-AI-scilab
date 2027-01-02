// Gradients, sampling, quadrature, reference solvers and training.
exec(get_absolute_file_path("test_numerics.sce") + "setup.sci", -1);
U = ts_sobol(3, 1024, 7); k = 1 + (U(:, 1) > .5) + 2 * (U(:, 2) > .5) + 4 * (U(:, 3) > .5); n = []; for i = 1:8, n = [n sum(k == i)]; end
check(and(n == 128), "Sobol points fill all octants evenly");
for id = ["Case-0" "Case-1A" "Case-2B"], for act = ["tanh" "silu"]
    p = ts_case(id); lift = []; if id == "Case-2B" then lift = ts_step_lift(p); end
    net = ts_net_new(p.dim, [9 7], act, 3, lift); b = ts_collocation(p, 50, 20, 15, 1); w = [1 5 5]; [c, g] = ts_loss(net, b, w); e = 0;
    for j = round(linspace(1, length(g), 12))
        q = net;
        q.p(j) = q.p(j) + 1e-5;
        c1 = ts_loss(q, b, w);
        q.p(j) = q.p(j) - 2e-5;
        c2 = ts_loss(q, b, w);
        e = max(e, abs((c1.total - c2.total) / 2e-5 - g(j)) / (1e-3 + abs(g(j))));
    end
    check(e < 1e-6, msprintf("loss gradient against finite differences, %s %s: %.1e", id, act, e));
end, end
cfg = ts_dd_config();
cfg.hidden = [6 5];
b = struct("Z", list(), "th0", rand(8, 2), "dx", .5, "co", 1.3, "thL", .4, "thR", -.2, "Ii", 1:20, "I0", 21:28, "IL", 29:34, "IR", ..
    35:40, "Jl", 41:47, "Jr", 48:54);
for m = 1:2, b.Z(m) = [rand(28, 2); zeros(6, 1) rand(6, 1); ones(6, 1) rand(6, 1); zeros(7, 1) (1:7)' / 8; ones(7, 1) (1:7)' / 8]; end
nets = ts_net_new(1, cfg.hidden, "tanh", 1, []);
q = ts_net_new(1, cfg.hidden, "tanh", 2, []);
P = [nets.p q.p];
[c, g] = ts_dd_loss(P, nets, b, cfg);
e = 0;
for j = round(linspace(1, length(P), 12)),
    Q = P;
    Q(j) = Q(j) + 1e-5;
    c1 = ts_dd_loss(Q, nets, b, cfg);
    Q(j) = Q(j) - 2e-5;
    c2 = ts_dd_loss(Q, nets, b, cfg);
    e = max(e, abs((c1.total - c2.total) / 2e-5 - g(j)) / (1e-3 + abs(g(j))));
end
check(e < 1e-6, msprintf("XPINN loss gradient against finite differences: %.1e", e));
x = linspace(0, 1, 11); near(ts_simpson(x) * (x.^3)', 0.25, 1e-13, 0, "Simpson is exact for cubics");
near(max(abs(full(ts_interp_weights(linspace(0, 1, 7), x) * (2 + 3 * x)') - (2 + 3 * linspace(0, 1, 7))')), 0, 0, 1e-13, ..
    "interpolation is exact for lines");
for id = ["Case-0" "Case-1A" "Case-1B" "Case-1C" "Case-2A"]
    p = ts_case(id); v = [];
    for n = [21 41]
        ny = 0;
        if p.dim == 2 then
            ny = n;
        end,
        [x, y, t] = ts_axes(p, n, ny, 2 * n - 1);
        m = ts_metrics(ts_crank_nicolson(p, n, ny, 2 * n - 1), ts_analytical(p, x, y, t), ts_scaling(p).T_base);
        v = [v m.relative_l2_delta_t];
    end
    r = 3; if p.is_step then r = 1.5; end // a wall step at t = 0 lowers the order of the error at the first instants
    check(v(2) < 0.01 & v(1) / v(2) > r, msprintf("Crank-Nicolson converges to the analytical solution, %s: %.2e -> %.2e", id, v(1), v(2)));
end
p = ts_case("Case-1B");
cfg = ts_pinn_config(p);
cfg.hidden = [32 32];
cfg.adam_steps = 300;
cfg.n_interior = 512;
cfg.n_ic = 128;
cfg.n_bc = 128;
cfg.lbfgs_mode = "always";
cfg.lbfgs_max_iter = 200;
[net, h] = ts_train(p, cfg);
[x, y, t] = ts_axes(p, 101, 0, 51);
m = ts_metrics(ts_predict(p, net, x, y, t), ts_analytical(p, x, y, t), ts_scaling(p).T_base);
check(h($, 3) < 0.05 * h($ - 1, 3) & m.relative_l2_delta_t < 0.01, ..
    msprintf("Adam + L-BFGS: loss %.1e -> %.1e, relative L2 %.4f", h($ - 1, 3), h($, 3), m.relative_l2_delta_t));
[net2, h2] = ts_train(p, cfg); check(and(net.p == net2.p), "the same seed trains the same network");
finish();
