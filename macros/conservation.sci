// First-law energy audit, boundary-flux check and error metrics.

function w = ts_simpson(x)
    n = length(x);
    if n < 3 | modulo(n, 2) == 0 then error("Simpson quadrature needs an odd number of nodes >= 3."); end
    w = ones(1, n); w(2:2:$ - 1) = 4; w(3:2:$ - 2) = 2;
    w = w * (x(2) - x(1)) / 3;
endfunction

function c = ts_cum_simpson(t, r)
    // Cumulative integral of r(t), 4th-order at every node.
    dt = t(2) - t(1); c = zeros(r);
    c(3:2:$) = cumsum(dt / 3 * (r(1:2:$ - 2) + 4 * r(2:2:$ - 1) + r(3:2:$)));
    c(2) = dt / 12 * (5 * r(1) + 8 * r(2) - r(3));
    i = 4:2:length(r);
    c(i) = c(i - 1) + dt / 12 * (-r(i - 2) + 8 * r(i - 1) + 5 * r(i));
endfunction

function I = ts_face_nodes(face, nx, ny, off)
    // Node indices on a face, or off layers inside it.
    select face
    case "left" then I = 1 + off:nx:nx * ny;
    case "right" then I = nx - off:nx:nx * ny;
    case "bottom" then I = off * nx + (1:nx);
    case "top" then I = (ny - 1 - off) * nx + (1:nx);
    end
endfunction

function dn = ts_fd_normals(p, x, y, T)
    // Outward normal derivatives by 2nd-order one-sided differences.
    nx = length(x); ny = max(1, length(y)); dn = struct();
    for f = ts_faces(p)
        if or(f == ["left" "right"]) then h = x(2) - x(1); else h = y(2) - y(1); end
        dn(f) = (3 * T(ts_face_nodes(f, nx, ny, 0), :) - 4 * T(ts_face_nodes(f, nx, ny, 1), :) + ..
            T(ts_face_nodes(f, nx, ny, 2), :)) / (2 * h);
    end
endfunction

function eb = ts_energy(p, x, y, t, T, dn)
    // dn: exact normal derivatives (struct per face), or [] for finite differences.
    if typeof(dn) <> "st" then dn = ts_fd_normals(p, x, y, T); end
    sc = ts_scaling(p); rc = p.mat.rho * p.mat.cp;
    wx = ts_simpson(x); wy = 1; w = wx; area = p.Lx;
    if p.dim == 2 then wy = ts_simpson(y); w = wy .*. wx; area = p.Lx * p.Ly; end
    U = rc * (w * (T - sc.T_base));
    rate = wy * (dn.left + dn.right);
    if p.dim == 2 then rate = rate + wx * (dn.bottom + dn.top); end
    Q = ts_cum_simpson(t, p.mat.k * rate);
    dU = U - U(1); Es = rc * area * sc.dT;
    denom = Es * ones(Q); on = abs(Q) > 0.01 * Es;
    denom(on) = max(abs(dU(on)), abs(Q(on)));
    ratio = abs(dU - Q) ./ denom;
    eb = struct("dU", dU, "Q", Q, "ratio", ratio, "max_imbalance", max(ratio), "E_scale", Es);
endfunction

function m = ts_flux_mismatch(p, x, y, T, dn)
    // RMSE of k dT/dn against the prescribed Neumann/Robin flux on each such face.
    m = struct(); nx = length(x); ny = max(1, length(y));
    for f = ts_faces(p)
        b = p.bcs(f);
        if b.kind == "dirichlet" then continue, end
        if b.kind == "neumann" then q = b.value;
        else q = -b.h * (T(ts_face_nodes(f, nx, ny, 0), :) - b.t_inf); end
        m(f) = sqrt(mean((p.mat.k * dn(f) - q).^2));
    end
endfunction

function m = ts_metrics(T, Tref, Tbase)
    d = T - Tref; n2 = sqrt(sum(d.^2));
    m = struct("mae", mean(abs(d)), "rmse", sqrt(mean(d.^2)), "relative_l2_abs", n2 / (sqrt(sum(Tref.^2)) + 1e-12), ..
        "relative_l2_delta_t", n2 / (sqrt(sum((Tref - Tbase).^2)) + 1e-12), "l_inf", max(abs(d)), ..
        "rmse_vs_time", sqrt(mean(d.^2, 1)), "l_inf_vs_time", max(abs(d), "r"));
endfunction
