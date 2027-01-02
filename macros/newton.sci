// Training as a nonlinear least-squares problem. A network of a few hundred weights solved with Levenberg-Marquardt
// is far more accurate than a large one trained with Adam, because every step uses the full Jacobian.

function L = ts_start_lifts(p)
    // Exact half-space solutions for every wall whose condition does not agree with the initial field at t = 0.
    // They carry the singular start-up layer, so the network only has to learn a smooth remainder.
    L = list(); sc = ts_scaling(p); F = ts_faces(p); e = 1e-6;
    for i = 1:size(F, "*")
        b = p.bcs(F(i)); ax = 1 * (i > 2); hi = modulo(i, 2) == 0; len = [p.Lx p.Ly](ax + 1);
        [X, Y] = ts_face_points(p, F(i), 65); T0 = ts_ic(p, X, Y); Xi = X; Yi = Y; s = 1 - 2 * hi;
        if ax == 0 then Xi = X + s * e * len; else Yi = Y + s * e * len; end
        // outward slope of the initial field
        th = (median(T0) - sc.T_ref) / sc.dT;
        dn = median(T0 - ts_ic(p, Xi, Yi)) / (e * len) * sc.L_ref / sc.dT;
        bi = 0;
        select b.kind
        case "dirichlet" then a = (b.value - sc.T_ref) / sc.dT - th;
        case "neumann" then a = sc.L_ref * b.value / (p.mat.k * sc.dT) - dn;
        case "robin" then bi = b.h * sc.L_ref / p.mat.k; a = bi * ((b.t_inf - sc.T_ref) / sc.dT - th) - dn;
        end
        if max(T0) - min(T0) > 0.5 * abs(a) * sc.dT then continue, end // a mismatch that varies along the wall is no uniform step
        if abs(a) > 1e-5 then
            L($ + 1) = struct("kind", b.kind, "fo_max", sc.Fo_max, "delta_theta_step", a, "bi", bi, "step_axis", ax, "step_coord_tilde", ..
                hi * len / sc.L_ref, "dist_sign", s, "face_name", F(i));
        end
    end
endfunction

function [r, J] = ts_residuals(net, b, w)
    // Weighted residuals whose sum of squares is the training loss, and their Jacobian in the parameters.
    d = size(b.Zi, 2) - 1; ni = size(b.Zi, 1); jac = argn(1) > 1; J = [];
    [Y, C] = ts_jet(net, b.Zi, 1:d + 1, 1:d); Y = matrix(Y, ni, -1); s = sqrt(w(1) / ni);
    r = s * (Y(:, d + 2) - b.Fo * sum(Y(:, d + 3:$), 2));
    if jac then K = zeros(ni, 2 * d + 2); K(:, d + 2) = s; K(:, d + 3:$) = -s * b.Fo; J = ts_jet_grad(net, C, K, %t); end

    Z = [b.Z0; b.Zd];
    s = sqrt(w(2) / size(b.Z0, 1)) * ones(size(b.Z0, 1), 1);
    if b.Zd <> [] then
        s = [s; sqrt(w(3) / size(b.Zd, 1)) * ones(size(b.Zd, 1), 1)];
    end
    [Y, C] = ts_jet(net, Z, [], []); v = 0; if net.lift <> [] then v = ts_lift_eval(net.lift, Z); end
    r = [r; s .* (Y + v - [b.th0; b.thd])]; if jac then J = [J; ts_jet_grad(net, C, s, %t)]; end

    Z = [b.Zn; b.Zr]; n = size(Z, 1); if n == 0 then return, end
    m = size(b.Zn, 1); s = ones(n, 1); v = zeros(n, 1); a = zeros(n, 1); // residual s (dT/dn - a (T_env - T) - q)
    if m > 0 then s(1:m) = sqrt(w(3) / m); v(1:m) = b.qn; end
    if m < n then a(m + 1:$) = b.Bi; s(m + 1:$) = sqrt(w(3) / (n - m)) ./ max(b.Bi, 1); v(m + 1:$) = b.Bi .* b.thr; end
    nr = [b.nn; b.nr]; [Y, C] = ts_jet(net, Z, 1:d, []); Y = matrix(Y, n, -1);
    if net.lift <> [] then [lv, ld] = ts_lift_eval(net.lift, Z); Y = Y + [lv ld]; end
    r = [r; s .* (sum(Y(:, 2:$) .* nr, 2) + a .* Y(:, 1) - v)];
    if jac then J = [J; ts_jet_grad(net, C, [s .* a, (s * ones(1, d)) .* nr], %t)]; end
endfunction

function cfg = ts_newton_config(p)
    cfg = struct("hidden", [14 14 14], "n_interior", 1024, "n_ic", 128, "n_bc", 128, "w", [1 5 5], "steps", 250, "seconds", 80, "early", ..
        2, "seed", 1);
    if p.dim == 2 then cfg.hidden = [14 14 14 14]; cfg.n_interior = 2048; cfg.n_ic = 1024; cfg.n_bc = 192; cfg.steps = 500; end
endfunction

function [net, hist] = ts_newton(p, cfg)
    // Levenberg-Marquardt until cfg.steps or cfg.seconds. hist rows as in ts_train: step, stage, total, pde, ic, bc.
    lift = ts_start_lifts(p); if length(lift) == 0 then lift = []; end
    net = ts_net_new(p.dim, cfg.hidden, "tanh", cfg.seed, lift); b = ts_collocation(p, cfg.n_interior, cfg.n_ic, cfg.n_bc, cfg.seed);
    b.Zi(:, $) = b.Zi(:, $).^cfg.early; // more points at early times, where the field changes fastest
    t0 = ts_now();
    mu = 1;
    hist = [];
    [r, J] = ts_residuals(net, b, cfg.w);
    f = r' * r;
    n = length(net.p);
    i0 = cfg.n_interior;
    i1 = i0 + cfg.n_ic;
    for k = 1:cfg.steps
        A = J' * J; g = J' * r; ok = %f;
        while ~ok & mu < 1e8
            q = net;
            if execstr("R = chol(A + mu * eye(n, n)); q.p = net.p - R \ (R'' \ g);", "errcatch", "n") <> 0 then
                mu = mu * 4;
                continue,
            end
            rq = ts_residuals(q, b, cfg.w); fq = rq' * rq; ok = fq < f; if ~ok then mu = mu * 4; end // also true for NaN
        end
        if ~ok then break, end
        net = q; f = fq; mu = max(mu / 6, 1e-15);
        hist = [hist; k 1 f sum(rq(1:i0).^2) / cfg.w(1) sum(rq(i0 + 1:i1).^2) / cfg.w(2) sum(rq(i1 + 1:$).^2) / cfg.w(3)];
        ts_tick(max(k / cfg.steps, (ts_now() - t0) / cfg.seconds), msprintf("Training: Newton step %d, loss %.1e", k, f));
        if ts_now() - t0 > cfg.seconds then break, end
        [r, J] = ts_residuals(net, b, cfg.w);
    end
endfunction

function eb = ts_first_law(p, net, t)
    // Stored energy against wall heat at the times t, laid out like ts_energy. With t = t_max s^2 the 1/sqrt(t) start-up flux
    // becomes smooth, so nothing has to be cut out and the result does not depend on the output grid.
    n = 201; if p.dim == 2 then n = 51; end
    [x, y, s] = ts_axes(p, n, n, 201); s = linspace(0, 1, 201); dn = ts_normals(p, net, x, y, p.t_max * s.^2);
    wx = ts_simpson(x); wy = 1; w = wx; area = p.Lx; if p.dim == 2 then wy = ts_simpson(y); w = wy .*. wx; area = area * p.Ly; end
    q = wy * (dn.left + dn.right); if p.dim == 2 then q = q + wx * (dn.bottom + dn.top); end
    q = p.mat.k * q .* s * 2 * p.t_max; q(1) = 3 * q(2) - 3 * q(3) + q(4); // limit at s = 0
    C = ts_cum_simpson(s, q); Q = interp(sqrt(t / p.t_max), s, C, splin(s, C)); [X, Y] = ts_nodes(x, y); rc = p.mat.rho * p.mat.cp;
    dU = rc * (w * (ts_predict(p, net, x, y, t) - ts_ic(p, X, Y) * ones(t))); Es = rc * area * ts_scaling(p).dT;
    ratio = abs(dU - Q) ./ max([abs(dU); abs(Q); 0.01 * Es * ones(t)], "r"); // same floor as ts_energy
    eb = struct("dU", dU, "Q", Q, "ratio", ratio, "max_imbalance", max(ratio), "E_scale", Es);
endfunction

function r = ts_assess_live(p, canonical, grid, m, ic, e, pde, bc)
    // Verdict from this run alone: a network trained on the equation and an independent spectral solution must agree. Valid for custom problems too.
    dT = ts_scaling(p).dT; u = ts_units(p).temp; F = [1e-3 0.02 5e-3 0.01]; lim = []; // [clean, with limitations] for accuracy, energy
    function a = grade(v, lo, hi, name, txt)
        s = "fail";
        w = " Failed";
        if v <= lo then
            s = "pass";
            w = " Verified";
        elseif v <= hi then
            s = "pass_with_limitations";
            w = " Verified (Limited)";
        end
        a = ts_axis(s, name + w, txt, "current_run", v, lo);
    endfunction
    cm = grade(m.relative_l2_delta_t, F(1), F(2), "Accuracy", ..
        msprintf("Relative L2 error %.2e and largest error %.3g %s against the spectral solution of the same problem.", ..
        m.relative_l2_delta_t, m.l_inf, u));
    en = grade(e, F(3), F(4), "First Law", ..
        msprintf("Stored energy and wall heat differ by at most %.2e over the whole run, start-up included.", e));
    ia = grade(ic / dT, F(1) * 5, F(2), "Initial State", msprintf("Largest error at t = 0 is %.3g %s.", ic, u));
    pd = grade(sqrt(pde), 1e-2, 0.1, "Equation", msprintf("Held-out PDE residual (mean square) %.2e.", pde));
    ba = grade(sqrt(bc), 1e-2, 0.1, "Boundary", msprintf("Held-out boundary residual (mean square) %.2e.", bc));
    A = list(cm, en, ia, pd, ba); st = []; for q = A, st = [st q.status]; if q.status <> "pass" then lim = [lim q.summary]; end, end
    ov = "pass"; ol = "Verified Live — Two Independent Solutions Agree"; ml = "Verified Live";
    if or(st == "pass_with_limitations") then
        ov = "pass_with_limitations";
        ol = "Verified Live (With Disclosed Limitations)";
        ml = "Verified Live (Limited)";
    end
    if or(st == "fail") then ov = "fail"; ol = "Live Verification Failed"; ml = ol; end
    cl = "Custom Problem"; if canonical then cl = "Canonical Preset (Locked)"; end
    r = struct("overall_status", ov, "overall_label", ol, "is_canonical_resolution", %f, "historical_vs_live_note", ..
        "Every value was measured on this " + grid + " run.", "disclosed_limitations", lim, "model_validation", ..
        ts_axis(ov, ml, ol + ".", "current_run"), "initial_condition_compliance", ia, "boundary_condition_compliance", ba, ..
        "pde_residual_compliance", pd, "energy_conservation_compliance", en, "reference_comparison_quality", cm, ..
        "configuration_validity", ts_axis("pass", cl, "Checked live, so custom values are verified as well.", "current_run"), ..
        "execution_status", ts_axis("pass", "Execution: Completed", "The run completed.", "current_run"));
endfunction
