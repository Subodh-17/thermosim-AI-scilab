// Experimental 1D XPINN/cPINN: one small network per subdomain, joined by temperature, flux and residual continuity.

function cfg = ts_dd_config()
    cfg = struct("n_sub", 2, "hidden", [32 32 32], "act", "tanh", "n_interior", 512, "n_ic", 64, "n_bc", 128, "n_iface", 128, "w_pde", ..
        1, "w_ic", 10, "w_bc", 10, "w_u", 20, "w_q", 5, "w_r", 1, "adam_steps", 2500, "lr", 2e-3, "lbfgs_max_iter", 200, "seed", 42);
endfunction

function [c, g] = ts_dd_loss(P, nets, b, w)
    // P: one parameter column per subdomain. Local coordinates are (xi, t), both in [0, 1].
    M = size(P, 2); np = size(P, 1); Y = list(); C = list(); B = list(); tot = 0;
    for m = 1:M
        nets.p = P(:, m); [y, c0] = ts_jet(nets, b.Z(m), [1 2], 1); // value, d/dxi, d/dt, d2/dxi2
        Y(m) = matrix(y, -1, 4); C(m) = c0; B(m) = zeros(Y(m));
    end
    k = b.co; // Fo / dx^2
    for m = 1:M
        y = Y(m); B0 = B(m); I = b.Ii;
        [v, r] = ts_msq(y(I, 3) - k * y(I, 4)); tot = tot + w.w_pde * v / M; r = r * w.w_pde / M;
        B0(I, 3) = r; B0(I, 4) = -k * r;
        [v, r] = ts_msq(y(b.I0, 1) - b.th0(:, m)); tot = tot + w.w_ic * v / M; B0(b.I0, 1) = w.w_ic / M * r;
        if m == 1 then [v, r] = ts_msq(y(b.IL, 1) - b.thL); tot = tot + w.w_bc * v / 2; B0(b.IL, 1) = B0(b.IL, 1) + w.w_bc / 2 * r; end
        if m == M then [v, r] = ts_msq(y(b.IR, 1) - b.thR); tot = tot + w.w_bc * v / 2; B0(b.IR, 1) = B0(b.IR, 1) + w.w_bc / 2 * r; end
        B(m) = B0;
    end
    f = 1 / max(1, M - 1);
    for m = 1:M - 1 // right end of m meets left end of m+1
        yl = Y(m)(b.Jr, :); yr = Y(m + 1)(b.Jl, :); Bl = B(m); Br = B(m + 1);
        [v, r] = ts_msq(yl(:, 1) - yr(:, 1)); tot = tot + f * w.w_u * v; r = f * w.w_u * r;
        Bl(b.Jr, 1) = Bl(b.Jr, 1) + r; Br(b.Jl, 1) = Br(b.Jl, 1) - r;
        [v, r] = ts_msq((yl(:, 2) - yr(:, 2)) / b.dx); tot = tot + f * w.w_q * v; r = f * w.w_q * r / b.dx;
        Bl(b.Jr, 2) = Bl(b.Jr, 2) + r; Br(b.Jl, 2) = Br(b.Jl, 2) - r;
        [v, r] = ts_msq(yl(:, 3) - k * yl(:, 4) - yr(:, 3) + k * yr(:, 4)); tot = tot + f * w.w_r * v; r = f * w.w_r * r;
        Bl(b.Jr, 3) = Bl(b.Jr, 3) + r; Bl(b.Jr, 4) = Bl(b.Jr, 4) - k * r; Br(b.Jl, 3) = Br(b.Jl, 3) - r; Br(b.Jl, 4) = Br(b.Jl, 4) + k * r;
        B(m) = Bl; B(m + 1) = Br;
    end
    c = struct("total", tot); g = zeros(np, M);
    for m = 1:M, nets.p = P(:, m); g(:, m) = ts_jet_grad(nets, C(m), B(m)(:)); end
endfunction

function [T, dd, s] = ts_dd_train(p, cfg, nx, nt)
    // Trains, predicts on nx x nt and reports the same measurements as the original prototype.
    if p.dim <> 1 | p.bcs.left.kind <> "dirichlet" | p.bcs.right.kind <> "dirichlet" then
        error("The XPINN prototype supports 1D problems with Dirichlet ends only.");
    end
    sc = ts_scaling(p); M = cfg.n_sub; dx = 1 / M; P = []; ni = cfg.n_interior; n0 = cfg.n_ic; nb = cfg.n_bc; nf = cfg.n_iface;
    tb = ts_sobol(1, nb, cfg.seed + 300); tf = ts_sobol(1, nf, cfg.seed + 400); o = ones(nf, 1);
    b = struct("Z", list(), "th0", [], "dx", dx, "co", sc.Fo_max / dx^2, "thL", (p.bcs.left.value - sc.T_ref) / sc.dT, "thR", ..
        (p.bcs.right.value - sc.T_ref) / sc.dT, "Ii", 1:ni, "I0", ni + (1:n0));
    b.IL = b.I0($) + (1:nb); b.IR = b.IL($) + (1:nb); b.Jl = b.IR($) + (1:nf); b.Jr = b.Jl($) + (1:nf);
    for m = 1:M
        nets = ts_net_new(1, cfg.hidden, cfg.act, cfg.seed + m, []); P = [P nets.p];
        xi = ts_sobol(1, n0, cfg.seed + 200 + (m - 1) * 31);
        b.th0 = [b.th0 (ts_ic(p, (m - 1 + xi) * dx * p.Lx, []) - sc.T_ref) / sc.dT];
        b.Z(m) = [ts_sobol(2, ni, cfg.seed + 100 + (m - 1) * 31); xi 0 * xi; 0 * tb tb; 0 * tb + 1 tb; 0 * o tf; o tf];
    end
    np = size(P, 1); steps = cfg.adam_steps;
    function [c, g] = cost(v)
        [c, g] = ts_dd_loss(matrix(v, np, M), nets, b, cfg); g = g(:);
    endfunction
    function on_step(k, c), ts_tick(k / steps, "XPINN training"); endfunction
    t0 = ts_now();
    [v, c] = ts_adam(cost, P(:), steps, cfg.lr, 1e-4, 5, on_step);
    if cfg.lbfgs_max_iter > 0 then
        [f, v] = optim(list(ts_optim_cost, cost), v, "gc", "ar", 2 * cfg.lbfgs_max_iter, cfg.lbfgs_max_iter, 1e-9);
        c.total = f;
    end
    dd = struct("net", nets, "P", matrix(v, np, M));
    s = struct("method", "xpinn_cpinn_1d", "n_subdomains", M, "total_params", np * M, "training_time_s", ts_now() - t0, "final_loss", ..
        c.total);
    [x, y, t] = ts_axes(p, nx, 0, nt); T = zeros(nx, nt); t0 = ts_now();
    for m = 1:M
        i = find(x / p.Lx >= (m - 1) * dx & (x / p.Lx < m * dx | m == M)); nets.p = dd.P(:, m);
        T(i, :) = matrix(ts_net_eval(nets, [ones(nt, 1) .*. (x(i)' / p.Lx / dx - (m - 1)), (t' / p.t_max) .*. ones(length(i), 1)]), ..
            length(i), nt);
    end
    T = sc.T_ref + sc.dT * T; s.inference_time_s = ts_now() - t0;
    ju = []; jq = []; tt = t' / p.t_max; e = ones(nt, 1);
    for m = 1:M - 1
        nets.p = dd.P(:, m);
        a = matrix(ts_jet(nets, [e tt], 1, []), nt, 2);
        nets.p = dd.P(:, m + 1);
        q = matrix(ts_jet(nets, [0 * e tt], 1, []), nt, 2);
        ju = [ju; a(:, 1) - q(:, 1)]; jq = [jq; p.mat.k * sc.dT / (dx * p.Lx) * (q(:, 2) - a(:, 2))];
    end
    s.interface_temp_jump_rmse = sqrt(mean(ju.^2));
    s.interface_temp_jump_max = max(abs(ju));
    s.interface_flux_jump_rmse = sqrt(mean(jq.^2));
    s.interface_flux_jump_max = max(abs(jq));
    eb = ts_energy(p, x, [], t, T, []); s.max_energy_imbalance = eb.max_imbalance; s.final_energy_imbalance = eb.ratio($);
    s.metrics = ts_metrics(T, ts_analytical(p, x, [], t), sc.T_base);
endfunction
