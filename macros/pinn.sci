// Dimensionless heat PINN. Scilab has no autograd, so first and second input derivatives are carried
// through the network explicitly (forward jets) and the parameter gradient is the hand-written reverse pass.
//
// net.sizes = [inputs hidden... 1], net.act = "tanh"|"silu", net.p = all weights (W then b per layer), net.lift = struct or []

function net = ts_net_new(dim, hidden, act, seed, lift)
    // Xavier-normal weights, zero biases.
    net = struct("sizes", [dim + 1, hidden, 1], "act", act, "p", [], "lift", lift);
    grand("setsd", seed);
    s = net.sizes; L = length(s) - 1;
    for l = 1:L
        gain = 1; if act == "tanh" & l < L then gain = 5 / 3; end
        net.p = [net.p; grand(s(l + 1) * s(l), 1, "nor", 0, gain * sqrt(2 / (s(l) + s(l + 1)))); zeros(s(l + 1), 1)];
    end
endfunction

function [W, b] = ts_net_layers(net)
    W = list(); b = list(); k = 0; s = net.sizes;
    for l = 1:length(s) - 1
        n = s(l) * s(l + 1);
        W(l) = matrix(net.p(k + (1:n)), s(l + 1), s(l)); k = k + n;
        b(l) = net.p(k + (1:s(l + 1)))'; k = k + s(l + 1);
    end
endfunction

function [h, s1, s2, s3] = ts_act(act, z)
    // Activation and its first three derivatives.
    if act == "tanh" then
        h = tanh(z);
        if argn(1) > 1 then
            q = h .* h; s1 = 1 - q; s2 = -2 * h .* s1; s3 = s1 .* (6 * q - 2);
        end
    else
        g = 1 ./ (1 + exp(-z)); h = z .* g;
        if argn(1) > 1 then
            g1 = g .* (1 - g); g2 = g1 .* (1 - 2 * g); g3 = g2 .* (1 - 2 * g) - 2 * g1.^2;
            s1 = g + z .* g1; s2 = 2 * g1 + z .* g2; s3 = 3 * g2 + z .* g3;
        end
    end
endfunction

function [v, dv] = ts_lift_eval(lift, Z)
    // Exact half-space start-up layers and their spatial gradient. They solve the heat equation, so they add nothing to the PDE residual.
    // lift: one struct (the original's fixed-temperature step) or a list of them, see ts_start_lifts.
    n = size(Z, 1); v = zeros(n, 1); dv = zeros(n, size(Z, 2) - 1);
    if typeof(lift) == "st" then lift = list(lift); end
    for q = lift
        d = q.dist_sign * (Z(:, q.step_axis + 1) - q.step_coord_tilde); A = q.delta_theta_step;
        t = Z(:, $);
        on = 1 * (t > 0);
        t(t <= 0) = 1;
        r = sqrt(q.fo_max * t);
        s = d ./ (2 * r);
        e = exp(-s.^2);
        kind = "dirichlet";
        if isfield(q, "kind") then
            kind = q.kind;
        end
        select kind
        case "dirichlet" then u = erfc(s); du = -e ./ (sqrt(%pi) * r);
        case "neumann" then u = 2 * r / sqrt(%pi) .* e - d .* erfc(s); du = -erfc(s);
        // flux through the wall falls from 1 as the surface follows the ambient
        case "robin" then
            x = e .* erfcx(s + q.bi * r);
            u = (erfc(s) - x) / q.bi;
            du = -x;
        end
        v = v + on .* A .* u; k = q.step_axis + 1; dv(:, k) = dv(:, k) + on .* A .* q.dist_sign .* du;
    end
endfunction

function th = ts_net_eval(net, Z)
    [W, b] = ts_net_layers(net); th = Z; L = length(W);
    for l = 1:L
        th = th * W(l)' + ones(size(th, 1), 1) * b(l);
        if l < L then th = ts_act(net.act, th); end
    end
    if net.lift <> [] then th = th + ts_lift_eval(net.lift, Z); end
endfunction

function [Y, C] = ts_jet(net, Z, d1, d2)
    // Network output (without the lift) with derivatives. Rows of Y: value, then d/dz for inputs d1,
    // then d2/dz2 for the inputs d1(d2). C keeps what the reverse pass needs.
    // Each derivative is a matrix of its own in a list: slicing rows out of one big matrix is ten times slower.
    [W, b] = ts_net_layers(net);
    N = size(Z, 1); n1 = length(d1); n2 = length(d2); L = length(W); e = ones(N, 1);
    H = list(Z); for j = 1:n1, E = zeros(Z); E(:, d1(j)) = 1; H($ + 1) = E; end
    for j = 1:n2, H($ + 1) = zeros(Z); end
    C = struct("H", list(), "S", list(), "A", list(), "N", N, "n1", n1, "d2", d2); CH = list(); CS = list(); CA = list();
    for l = 1:L
        CH(l) = H; V = W(l)'; S = list();
        for j = 1:1 + n1 + n2, S(j) = H(j) * V; end
        S(1) = S(1) + e * b(l);
        if l == L then break, end
        [h, s1, s2, s3] = ts_act(net.act, S(1));
        H = list(h);
        for j = 1:n1, H($ + 1) = s1 .* S(1 + j); end
        for j = 1:n2, H($ + 1) = s2 .* S(1 + d2(j)).^2 + s1 .* S(1 + n1 + j); end
        CS(l) = S; CA(l) = list(s1, s2, s3);
    end
    Y = []; for j = 1:length(S), Y = [Y; S(j)]; end
    C.H = CH; C.S = CS; C.A = CA;
endfunction

function g = ts_jet_grad(net, C, Yb, rows)
    // Parameter gradient of sum(Yb .* Y) for the jet cached in C; with rows, one gradient per point (a Jacobian row) instead of the sum.
    if argn(2) < 4 then rows = %f; end
    [W, b] = ts_net_layers(net); N = C.N; n1 = C.n1; d2 = C.d2; n2 = length(d2); g = [];
    K = 1 + n1 + n2; Yb = matrix(Yb, N, K); Sb = list(); for j = 1:K, Sb(j) = Yb(:, j); end
    CH = C.H; CS = C.S; CA = C.A;
    for l = length(W):-1:1
        H = CH(l);
        if rows then
            na = size(Sb(1), 2); nb = size(H(1), 2); G = zeros(N, na * nb); o = ones(1, na);
            for c = 1:nb // one input column at a time stays in the CPU cache, nine times faster than indexing whole matrices
                q = 0; for j = 1:K, q = q + Sb(j) .* (H(j)(:, c) * o); end
                G(:, (c - 1) * na + (1:na)) = q;
            end
            g = [G Sb(1) g];
        else
            G = Sb(1)' * H(1); for j = 2:K, G = G + Sb(j)' * H(j); end
            g = [G(:); sum(Sb(1), 1)'; g];
        end
        if l == 1 then break, end
        S = CS(l - 1); A = CA(l - 1); s1 = A(1); s2 = A(2); s3 = A(3); w = W(l);
        for j = 1:K, H(j) = Sb(j) * w; end
        v = s1 .* H(1);
        for j = 2:1 + n1, v = v + s2 .* S(j) .* H(j); Sb(j) = s1 .* H(j); end
        for j = 1:n2
            I = 1 + n1 + j; J = 1 + d2(j); Sj = S(J); Hj = H(I); q = s2 .* Hj;
            v = v + s3 .* Sj.^2 .* Hj + S(I) .* q;
            Sb(J) = Sb(J) + 2 * Sj .* q; Sb(I) = s1 .* Hj;
        end
        Sb(1) = v;
    end
endfunction

function U = ts_sobol(d, n, seed)
    // n scrambled Sobol points in (0,1)^d, d <= 3 (random digit scrambling plus digital shift).
    K = max(1, ceil(log2(n))); B = 30; grand("setsd", seed);
    M = ones(3, K);
    for k = 2:K, M(2, k) = bitxor(2 * M(2, k - 1), M(2, k - 1)); end
    if K > 1 then M(3, 2) = 3; end
    for k = 3:K, M(3, k) = bitxor(bitxor(2 * M(3, k - 1), 4 * M(3, k - 2)), M(3, k - 2)); end
    bits = modulo(floor((0:n - 1)' * 2.^(-(0:K - 1))), 2);
    U = zeros(n, d);
    for j = 1:d
        V = zeros(B, K);
        for k = 1:K, V(1:k, k) = modulo(floor(M(j, k) * 2.^(-(k - 1:-1:0)')), 2); end
        S = tril(grand(B, B, "uin", 0, 1), -1) + eye(B, B);
        X = modulo(bits * modulo(S * V, 2)' + ones(n, 1) * grand(1, B, "uin", 0, 1), 2);
        U(:, j) = X * 2.^(-(1:B)');
    end
    U = min(max(U, 1e-6), 1 - 1e-6);
endfunction

function b = ts_collocation(p, ni, n0, nb, seed)
    // Deterministic dimensionless training points: interior, initial line and one set per face.
    sc = ts_scaling(p); d = p.dim; box = [p.Lx p.Ly] / sc.L_ref;
    Zi = ts_sobol(d + 1, ni, seed * 100) .* (ones(ni, 1) * [box 1]);
    Z0 = [ts_sobol(d, n0, seed * 100 + 1) .* (ones(n0, 1) * box), zeros(n0, 1)];
    y0 = []; if d == 2 then y0 = Z0(:, 2) * sc.L_ref; end
    b = struct("Zi", Zi, "Z0", Z0, "th0", (ts_ic(p, Z0(:, 1) * sc.L_ref, y0) - sc.T_ref) / sc.dT, "Fo", sc.Fo_max, ..
        "Zd", [], "thd", [], "Zn", [], "nn", [], "qn", [], "Zr", [], "nr", [], "Bi", [], "thr", []);
    F = ts_faces(p);
    for i = 1:size(F, "*")
        u = ts_sobol(d, nb, seed * 100 + 9 + i); c = p.bcs(F(i));
        ax = 1 + 1 * (i > 2); hi = modulo(i, 2) == 0; // left/right lie on x, bottom/top on y
        Z = zeros(nb, d + 1); Z(:, $) = u(:, $); Z(:, ax) = hi * box(ax);
        if d == 2 then Z(:, 3 - ax) = u(:, 1) * box(3 - ax); end
        nrm = zeros(nb, d); nrm(:, ax) = 2 * hi - 1;
        select c.kind
        case "dirichlet" then
            b.Zd = [b.Zd; Z]; b.thd = [b.thd; (c.value - sc.T_ref) / sc.dT * ones(nb, 1)];
        case "neumann" then
            b.Zn = [b.Zn; Z]; b.nn = [b.nn; nrm]; b.qn = [b.qn; sc.L_ref * c.value / (p.mat.k * sc.dT) * ones(nb, 1)];
        case "robin" then
            b.Zr = [b.Zr; Z]; b.nr = [b.nr; nrm]; b.Bi = [b.Bi; c.h * sc.L_ref / p.mat.k * ones(nb, 1)];
            b.thr = [b.thr; (c.t_inf - sc.T_ref) / sc.dT * ones(nb, 1)];
        end
    end
endfunction

function [v, r] = ts_msq(r)
    // Mean square, and its gradient in r.
    v = 0;
    if r <> [] then v = mean(r.^2); r = 2 * r / size(r, "*"); end
endfunction

function [c, g] = ts_loss(net, b, w)
    // Weighted loss parts (w = [pde ic bc]) and the parameter gradient of c.total.
    d = size(b.Zi, 2) - 1; ni = size(b.Zi, 1);
    [Y, Ci] = ts_jet(net, b.Zi, 1:d + 1, 1:d);
    Y = matrix(Y, ni, -1); // columns: value, d/dx.., d/dt, d2/dx2..
    [pde, rp] = ts_msq(Y(:, d + 2) - b.Fo * sum(Y(:, d + 3:$), 2));

    n0 = size(b.Z0, 1); Zv = [b.Z0; b.Zd];
    [Yv, Cv] = ts_jet(net, Zv, [], []);
    if net.lift <> [] then Yv = Yv + ts_lift_eval(net.lift, Zv); end
    [ic, r0] = ts_msq(Yv(1:n0) - b.th0);
    rd = []; if b.Zd <> [] then rd = Yv(n0 + 1:$) - b.thd; end
    [bd, rd] = ts_msq(rd);

    bn = 0; br = 0; Zg = [b.Zn; b.Zr]; ng = size(Zg, 1);
    if ng > 0 then
        [Yg, Cg] = ts_jet(net, Zg, 1:d, []);
        Yg = matrix(Yg, ng, -1);
        if net.lift <> [] then
            [lv, ld] = ts_lift_eval(net.lift, Zg); Yg = Yg + [lv ld];
        end
        nrm = [b.nn; b.nr]; dn = sum(Yg(:, 2:$) .* nrm, 2); m = size(b.Zn, 1);
        rn = []; rr = [];
        if m > 0 then rn = dn(1:m) - b.qn; end
        if m < ng then s = max(b.Bi, 1); rr = dn(m + 1:$) ./ s + b.Bi ./ s .* (Yg(m + 1:$, 1) - b.thr); end
        [bn, rn] = ts_msq(rn); [br, rr] = ts_msq(rr);
    end
    bc = bd + bn + br;
    c = struct("total", w(1) * pde + w(2) * ic + w(3) * bc, "pde", pde, "ic", ic, "bc", bc, ..
        "bc_dir", bd, "bc_neu", bn, "bc_rob", br, "pde_rms", sqrt(pde));
    if argn(1) < 2 then return, end

    Yb = zeros(ni, 2 * d + 2); Yb(:, d + 2) = w(1) * rp; Yb(:, d + 3:$) = -b.Fo * w(1) * rp * ones(1, d);
    g = ts_jet_grad(net, Ci, Yb(:)) + ts_jet_grad(net, Cv, [w(2) * r0; w(3) * rd]);
    if ng > 0 then
        Yb = zeros(ng, d + 1); r = rn;
        if rr <> [] then Yb(m + 1:$, 1) = w(3) * rr .* b.Bi ./ s; r = [rn; rr ./ s]; end
        Yb(:, 2:$) = w(3) * (r * ones(1, d)) .* nrm;
        g = g + ts_jet_grad(net, Cg, Yb(:));
    end
endfunction

function cfg = ts_pinn_config(p)
    cfg = struct("model_type", "mlp", "hidden", [64 64 64 64], "act", "tanh", "n_interior", 4096, "n_ic", 256, "n_bc", 256, ..
        "w", [1 5 5], "adam_steps", 5000, "lr", 1e-3, "eta_min", 1e-5, "clip", 5, "lbfgs_mode", "auto", ..
        "lbfgs_threshold", 0.015, "lbfgs_max_iter", 500, "seed", 42, "log_interval", 500);
    if p.dim == 2 then
        cfg.hidden = [128 128 128 128]; cfg.n_interior = 16384; cfg.n_ic = 1024; cfg.n_bc = 512; cfg.adam_steps = 8000;
    end
endfunction

function [x, last] = ts_adam(fun, x, steps, lr, eta_min, clip, on_step)
    // Adam with cosine decay and gradient-norm clipping. fun: x -> [c, g] with c.total; on_step(k, c) may raise to stop.
    m = zeros(x); v = zeros(x);
    for k = 1:steps
        [last, g] = fun(x);
        if isnan(last.total) | isinf(last.total) then error(msprintf("Non-finite PINN loss encountered at Adam step %d.", k)); end
        g = g * min(1, clip / (norm(g) + 1e-6));
        m = 0.9 * m + 0.1 * g; v = 0.999 * v + 0.001 * g.^2;
        eta = eta_min + (lr - eta_min) * (1 + cos(%pi * (k - 1) / steps)) / 2;
        x = x - eta * (m / (1 - 0.9^k)) ./ (sqrt(v / (1 - 0.999^k)) + 1e-8);
        on_step(k, last);
    end
endfunction

function [f, g, ind] = ts_optim_cost(x, ind, fun)
    [c, g] = fun(x); f = c.total;
endfunction

function [net, hist, c] = ts_train(p, cfg)
    // Adam, then an L-BFGS polish when configured. hist rows: step, stage, total, pde, ic, bc.
    lift = []; if cfg.model_type == "step_lifted" then lift = ts_step_lift(p); end
    net = ts_net_new(p.dim, cfg.hidden, cfg.act, cfg.seed, lift);
    batch = ts_collocation(p, cfg.n_interior, cfg.n_ic, cfg.n_bc, cfg.seed);
    w = cfg.w; steps = cfg.adam_steps; every = cfg.log_interval;
    global TS_HIST; TS_HIST = [];
    function [c, g] = cost(x)
        q = net; q.p = x; // assigning net.p here would create a new struct holding only p
        [c, g] = ts_loss(q, batch, w);
    endfunction
    function log_step(k, c)
        ts_tick(k / steps, msprintf("Training: Adam step %d/%d, loss %.3e", k, steps, c.total));
        if k == 1 | modulo(k, every) == 0 | k == steps then
            global TS_HIST; TS_HIST = [TS_HIST; k 1 c.total c.pde c.ic c.bc];
        end
    endfunction
    [x, c] = ts_adam(cost, net.p, steps, cfg.lr, cfg.eta_min, cfg.clip, log_step); net.p = x; hist = TS_HIST;
    if cfg.lbfgs_mode == "always" | (cfg.lbfgs_mode == "auto" & max([c.pde_rms sqrt(c.ic) sqrt(c.bc)]) > cfg.lbfgs_threshold) then
        [f, x] = optim(list(ts_optim_cost, cost), net.p, "gc", "ar", 2 * cfg.lbfgs_max_iter, cfg.lbfgs_max_iter, 1e-9); net.p = x;
        c = ts_loss(net, batch, w);
        hist = [hist; steps + 1 2 c.total c.pde c.ic c.bc];
    end
endfunction

function T = ts_predict(p, net, x, y, t)
    // Temperature on the whole grid, a few thousand points at a time to stay inside the CPU cache.
    sc = ts_scaling(p); [X, Y] = ts_nodes(x, y); XY = [X Y] / sc.L_ref; n = size(XY, 1); nt = length(t);
    T = zeros(n, nt); per = max(1, floor(8192 / n));
    for a = 1:per:nt
        k = a:min(a + per - 1, nt);
        Z = [ones(length(k), 1) .*. XY, (t(k)' / p.t_max) .*. ones(n, 1)];
        T(:, k) = matrix(ts_net_eval(net, Z), n, -1);
        ts_tick(k($) / nt, "PINN inference");
    end
    T = sc.T_ref + sc.dT * T;
endfunction

function dn = ts_normals(p, net, x, y, t)
    // Exact outward normal derivatives dT/dn on every face, from the network itself.
    sc = ts_scaling(p); dn = struct(); nx = length(x); ny = max(1, length(y));
    [X, Y] = ts_nodes(x, y); XY = [X Y] / sc.L_ref; F = ts_faces(p);
    for i = 1:size(F, "*")
        ax = 1 + 1 * (i > 2); sg = 2 * (modulo(i, 2) == 0) - 1;
        P = XY(ts_face_nodes(F(i), nx, ny, 0), :); m = size(P, 1);
        Z = [ones(length(t), 1) .*. P, (t(:) / p.t_max) .*. ones(m, 1)];
        Yj = ts_jet(net, Z, ax, []); g = Yj(size(Z, 1) + 1:$);
        if net.lift <> [] then [lv, ld] = ts_lift_eval(net.lift, Z); g = g + ld(:, ax); end
        dn(F(i)) = sg * sc.dT / sc.L_ref * matrix(g, m, -1);
    end
endfunction

function r = ts_audit(p, net, x, y, t, T)
    // Energy audit over the full interval and over the gated window, with exact fluxes when a network is given.
    dn = []; if typeof(net) == "st" then dn = ts_normals(p, net, x, y, t); end
    r = struct("full", ts_energy(p, x, y, t, T, dn), "win", [], "start", 1, "note", "", "flux", []);
    [s, r.note] = ts_energy_window(p, t); r.start = s; r.win = r.full;
    if s > 1 then
        if dn <> [] then for f = ts_faces(p), v = dn(f); dn(f) = v(:, s:$); end, end
        r.win = ts_energy(p, x, y, t(s:$), T(:, s:$), dn);
    end
    if dn <> [] then r.flux = ts_flux_mismatch(p, x, y, T(:, s:$), dn); end
endfunction

function ec = ts_energy_convergence(p, net, levels, nx, ny)
    // Gated imbalance at successive time refinements; the finest level counts only if the last two agree.
    v = [];
    for nt = levels
        [x, y, t] = ts_axes(p, nx, ny, nt);
        a = ts_audit(p, net, x, y, t, ts_predict(p, net, x, y, t)); v = [v a.win.max_imbalance];
    end
    ch = abs(v($) - v($ - 1));
    ec = struct("nt_levels", levels, "max_imbalance", v, "rel_change_last_two", ch / max(v($), 1e-12), "rel_tol", 0.1, "abs_tol", 1e-3, ..
        "converged", ch <= max(0.1 * v($), 1e-3), "gated_value", v($));
endfunction

function [net, sha] = ts_net_load(case_id, accurate)
    // Trained weights exported from the original project; sha is the original checkpoint's identity.
    // With accurate: the network trained here by tools/train_accurate.sce.
    if argn(2) < 2 then accurate = %f; end
    d = ts_root() + "/checkpoints/"; if accurate then d = d + "accurate/"; end, d = d + case_id;
    if ~isfile(d + "/weights.json") then
        error("No canonical PINN checkpoint exists for ''" + case_id + "''; use execution_mode=''reference'' or ''pinn_train''.");
    end
    txt = mgetl(d + "/weights.json");
    if hash(txt, "sha256") <> stripblanks(mgetl(d + "/weights.sha256")) then
        error("Checkpoint file for ''" + case_id + "'' is damaged (hash mismatch); export it again with tools/export_checkpoints.py.");
    end
    w = fromJSON(txt);
    net = struct("sizes", w.sizes(:)', "act", w.activation, "p", w.params(:), "lift", []);
    if accurate then
        net.lift = ts_start_lifts(ts_case(case_id)); if length(net.lift) == 0 then net.lift = []; end
        sha = hash(txt, "sha256"); return
    end
    if typeof(w.lift) == "st" then net.lift = w.lift; end
    sha = w.source_checkpoint_sha256;
endfunction
