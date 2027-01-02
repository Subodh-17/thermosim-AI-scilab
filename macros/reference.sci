// Closed-form solutions and the Crank-Nicolson reference solver.

function lam = ts_robin_roots(Bi, n)
    // Roots of lam sin(lam) = Bi cos(lam), one per bracket ((m-1)pi, (m-1/2)pi), by bisection.
    a = (0:n - 1)' * %pi; b = a + %pi / 2; sg = (-1).^(0:n - 1)'; // cos changes sign from one bracket to the next
    for i = 1:60
        c = (a + b) / 2; up = sg .* (c .* sin(c) - Bi * cos(c)) < 0;
        a(up) = c(up); b(~up) = c(~up);
    end
    lam = (a + b) / 2;
endfunction

function T = ts_analytical(p, x, y, t)
    a = ts_alpha(p); x = x(:); t = t(:)'; L = p.Lx;
    select p.case_id
    case "Case-0" then
        T = sin(%pi * x) * exp(-%pi^2 * a * t);
    case "Case-1A" then
        r = p.bcs.right;
        lam = ts_robin_roots(r.h * L / p.mat.k, 100);
        c = (p.ic.t0 - r.t_inf) * 4 * sin(lam) ./ (2 * lam + sin(2 * lam));
        T = r.t_inf + cos(x / L * lam') * ((c * ones(t)) .* exp(-a * (lam / L).^2 * t));
        T(:, t == 0) = p.ic.t0;
    case "Case-1B" then
        T = p.ic.t0 + p.ic.amp * cos(%pi * x / L) * exp(-(%pi / L)^2 * a * t);
    case "Case-1C" then
        if or(t > 0 & t < 0.5) then
            error("Case-1C analytical series requires t[1] >= 0.5 s; use ''crank_nicolson'' or smaller nt.");
        end
        TL = p.bcs.left.value; TR = p.bcs.right.value; T0 = p.ic.t0;
        m = (1:250)'; sg = (-1).^m;
        b = 2 ./ (m * %pi) .* ((T0 - TL) * (1 - sg) + (TR - TL) * sg);
        T = (TL + (TR - TL) * x / L) * ones(t) + sin(%pi / L * x * m') * ((b * ones(t)) .* exp(-a * (m * %pi / L).^2 * t));
        T(:, t == 0) = T0;
    case "Case-2A" then
        T = p.ic.t0 + p.ic.amp * (sin(%pi * y(:) / p.Ly) .*. sin(%pi * x / L)) * exp(-a * %pi^2 * (1 / L^2 + 1 / p.Ly^2) * t);
    else
        error("Analytical solver is only available for unmodified Case-0, Case-1A, Case-1B, Case-1C, Case-2A; use ''crank_nicolson'' or ''auto''.");
    end
endfunction

function [L, g] = ts_cn_axis(n, dx, k, b1, b2)
    // 1D second-difference operator with ghost nodes at Neumann/Robin ends, and its constant forcing.
    i = (1:n)'; in = (2:n - 1)';
    ij = [i i; in in - 1; in in + 1; 1 2; n n - 1];
    v = [-2 * ones(n, 1); ones(2 * (n - 2), 1); 2; 2];
    v(1) = -2 * (1 + b1.h * dx / k); v(n) = -2 * (1 + b2.h * dx / k);
    L = sparse(ij, v / dx^2, [n n]);
    g = zeros(n, 1);
    ends = list(b1, b2); at = [1 n];
    for e = 1:2
        b = ends(e);
        if b.kind == "neumann" then g(at(e)) = 2 * b.value / (k * dx); end
        if b.kind == "robin" then g(at(e)) = 2 * b.h * b.t_inf / (k * dx); end
    end
endfunction

function T = ts_crank_nicolson(p, nx, ny, nt)
    // Crank-Nicolson in time, 2nd-order in space, with 4 backward-Euler half steps when data jump at t = 0.
    [x, y, t] = ts_axes(p, nx, ny, nt);
    dt = t(2) - t(1); a = ts_alpha(p);
    [L, g] = ts_cn_axis(nx, x(2) - x(1), p.mat.k, p.bcs.left, p.bcs.right);
    if p.dim == 2 then
        [Ly, gy] = ts_cn_axis(ny, y(2) - y(1), p.mat.k, p.bcs.bottom, p.bcs.top);
        L = speye(ny, ny) .*. L + Ly .*. speye(nx, nx);
        g = ones(ny, 1) .*. g + gy .*. ones(nx, 1);
    else
        ny = 1;
    end
    n = nx * ny; free = ones(n, 1); wall = zeros(n, 1);
    for f = ts_faces(p) // later faces win at corners, as in the original
        b = p.bcs(f);
        if b.kind == "dirichlet" then I = ts_face_nodes(f, nx, ny, 0); free(I) = 0; wall(I) = b.value; end
    end
    L = a * (sparse([(1:n)' (1:n)'], free, [n n]) * L);
    g = a * g .* free;
    [X, Y] = ts_nodes(x, y);
    T = zeros(n, nt); T(:, 1) = ts_ic(p, X, Y); u = T(:, 1); first = 1;
    if p.is_step & nt >= 3 then
        lu = umf_lufact(speye(n, n) - dt / 2 * L);
        for m = 2:3
            for s = 1:2, u = umf_lusolve(lu, (u + dt / 2 * g) .* free + wall); end
            T(:, m) = u;
        end
        umf_ludel(lu); first = 3;
    end
    lu = umf_lufact(speye(n, n) - dt / 2 * L);
    for m = first + 1:nt
        u = umf_lusolve(lu, (u + dt / 2 * (L * u) + dt * g) .* free + wall);
        T(:, m) = u;
        ts_tick(m / nt, "Crank-Nicolson step");
    end
    umf_ludel(lu);
endfunction

function A = ts_spectral_axis(p, b1, b2, len, xq)
    // One direction by Chebyshev collocation, wall values eliminated through the boundary conditions.
    // The nodes evolve as v = V z with z' = lam z + Q f, Q = V^-1; at xq the field is P z + c, and one maps a constant added to v.
    // a narrow hotspot needs more nodes
    N = 72;
    if p.ic.kind == "gaussian_hotspot" then
        N = min(240, max(N, ceil(6 * len / p.ic.sigma)));
    end
    k = (0:N)'; s = (1 - cos(%pi * k / N)) / 2 * len; c = [2; ones(N - 1, 1); 2] .* (-1).^k;
    D = s * ones(1, N + 1); D = D - D'; D = (c * (1 ./ c)') ./ (D + eye(D)); D = D - diag(sum(D, "c"));
    B = zeros(2, N + 1); g = [0; 0]; ends = list(b1, b2); at = [1 N + 1]; n = [-1 1];
    for e = 1:2
        b = ends(e); I = zeros(1, N + 1); I(at(e)) = 1;
        select b.kind
        case "dirichlet" then B(e, :) = I; g(e) = b.value;
        case "neumann" then B(e, :) = n(e) * D(at(e), :); g(e) = b.value / p.mat.k;
        case "robin" then B(e, :) = n(e) * D(at(e), :) + b.h / p.mat.k * I; g(e) = b.h / p.mat.k * b.t_inf;
        end
    end
    in = 2:N; M = -B(:, at) \ B(:, in); c = B(:, at) \ g; D2 = D(in, :) * D;
    E = zeros(N + 1, N - 1); E(in, :) = eye(N - 1, N - 1); E(at, :) = M; c0 = zeros(N + 1, 1); c0(at) = c; // all nodes = E * inner + c0
    [V, L] = spec(D2 * E); V = real(V);
    // barycentric interpolation
    w = (-1).^k;
    w([1 N + 1]) = w([1 N + 1]) / 2;
    X = xq(:) * ones(1, N + 1) - ones(length(xq), 1) * s';
    hit = abs(X) < 1e-12 * len;
    X(hit) = 1;
    W = (ones(length(xq), 1) * w') ./ X; r = find(or(hit, "c")); W(r, :) = 1 * hit(r, :); W = W ./ (sum(W, "c") * ones(1, N + 1));
    A = struct("s", s(in), "lam", real(diag(L)), "Q", inv(V), "f", D2 * c0, "P", W * E * V, "c", W * c0, "one", W * E * ones(N - 1, 1));
endfunction

function T = ts_spectral(p, x, y, t)
    // Reference for every case and custom problem: spectral in space and exact in time, so it has no time-step error.
    a = ts_alpha(p); H = ts_spectral_axis(p, p.bcs.left, p.bcs.right, p.Lx, x);
    V = struct("s", [], "lam", 0, "Q", 1, "f", 0, "P", 1, "c", 0, "one", 1);
    if p.dim == 2 then V = ts_spectral_axis(p, p.bcs.bottom, p.bcs.top, p.Ly, y); end
    n = length(H.lam); m = length(V.lam); [X, Y] = ts_nodes(H.s, V.s); U = H.Q * matrix(ts_ic(p, X, Y), n, m) * V.Q';
    F = a * H.Q * (H.f * ones(1, m) + ones(n, 1) * V.f') * V.Q'; L = a * (H.lam * ones(1, m) + ones(n, 1) * V.lam');
    C = H.one * V.c' + H.c * ones(1, length(V.c)); T = zeros(length(C), length(t));
    for k = 1:length(t)
        z = L * t(k); e = exp(z); g = abs(z) < 1e-6; z(g) = 1; ph = (e - 1) ./ z; ph(g) = 1; // (exp(z) - 1) / z
        T(:, k) = matrix(H.P * (e .* U + t(k) * ph .* F) * V.P' + C, -1, 1);
        ts_tick(k / length(t), "Spectral reference");
    end
    [X, Y] = ts_nodes(x, y); T(:, t == 0) = ts_ic(p, X, Y) * ones(1, sum(t == 0));
endfunction

function s = ts_cn_name(p)
    s = msprintf("%dD Crank-Nicolson (UMFPACK)", p.dim);
    if p.dim == 2 then s = "2D Sparse Crank-Nicolson (UMFPACK)"; end
endfunction

function [T, name] = ts_reference(p, x, y, t, solver)
    // solver: "auto" | "analytical" | "crank_nicolson" | "spectral"
    nx = length(x); ny = length(y); nt = length(t);
    if solver == "spectral" then T = ts_spectral(p, x, y, t); name = "Spectral (Chebyshev, exact in time)"; return, end
    if solver == "analytical" | (solver == "auto" & ts_has_analytical(p.case_id)) then
        if ~(p.case_id == "Case-1C" & nt > 2 & t(2) < 0.5 & solver == "auto") then
            T = ts_analytical(p, x, y, t);
            name = "Closed-form analytical (" + p.case_id + ")";
            return
        end
    end
    if p.case_id == "Case-2B" & nt == 101 then
        T = ts_crank_nicolson(p, nx, ny, 201); T = T(:, 1:2:$);
    else
        T = ts_crank_nicolson(p, nx, ny, nt);
    end
    name = ts_cn_name(p);
endfunction
