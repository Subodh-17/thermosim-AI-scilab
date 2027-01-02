// Problem definitions, scaling and axes. Fields are stored as T(node, time); 2D nodes run along x first.

function b = ts_bc(kind, v1, v2)
    // dirichlet: v1 = T, neumann: v1 = inward flux, robin: v1 = h, v2 = T_inf
    b = struct("kind", kind, "value", [], "h", 0, "t_inf", []);
    if kind == "robin" then
        b.h = v1; b.t_inf = v2;
    else
        b.value = v1;
    end
endfunction

function m = ts_material(name)
    select name
    case "Carbon Steel" then
        m = struct("name", name, "k", 50, "rho", 7850, "cp", 460, "source_citation", ..
            "Nominal carbon steel engineering properties (Rev 2 Math Spec Sec. 4.2)");
    case "Copper" then
        m = struct("name", name, "k", 401, "rho", 8960, "cp", 385, "source_citation", ..
            "Nominal pure copper engineering properties (Rev 2 Math Spec Sec. 4.2)");
    else
        m = struct("name", "Dimensionless Parity Medium (alpha=0.4)", "k", 0.4, "rho", 1, "cp", 1, "source_citation", ..
            "DeepXDE Heat Equation Demo (https://deepxde.readthedocs.io/en/stable/demos/pinn_forward/heat.html)");
    end
endfunction

function ic = ts_ic_spec(kind, t0, amp, cx, cy, sigma)
    ic = struct("kind", kind, "t0", t0, "amp", amp, "cx", cx, "cy", cy, "sigma", sigma);
endfunction

function ids = ts_case_ids()
    ids = ["Case-0" "Case-1A" "Case-1B" "Case-1C" "Case-2A" "Case-2B"];
endfunction

function tf = ts_has_analytical(id)
    tf = or(id == ["Case-0" "Case-1A" "Case-1B" "Case-1C" "Case-2A"]);
endfunction

function p = ts_case(id)
    p = struct("case_id", id, "description", "", "dim", 1, "Lx", 1, "Ly", [], "t_max", 1, ..
        "mat", ts_material("Carbon Steel"), "ic", ts_ic_spec("uniform", 300, 0, 0, 0, 0.05), "bcs", struct(), ..
        "is_step", %f, "units", "SI (m, s, K, W, kg, J)", "ic_description", "", "source_method", "");
    select id
    case "Case-0" then
        p.description = "DeepXDE 1D dimensionless transient heat equation parity benchmark (alpha=0.4)";
        p.mat = ts_material("Dimensionless");
        p.ic = ts_ic_spec("sine", 0, 1, 0, 0, 0.05);
        p.bcs = struct("left", ts_bc("dirichlet", 0), "right", ts_bc("dirichlet", 0));
        p.units = "Dimensionless (DeepXDE parity)";
        p.source_method = "DeepXDE heat.html exact analytical setup";
    case "Case-1A" then
        p.description = "1D Carbon Steel slab with insulated left boundary and Bi=2.0 Robin convective cooling on right boundary";
        p.Lx = 0.2; p.t_max = 1000;
        p.ic = ts_ic_spec("uniform", 400, 0, 0, 0, 0.05);
        p.bcs = struct("left", ts_bc("neumann", 0), "right", ts_bc("robin", 500, 300));
        p.is_step = %t;
        p.source_method = "Analytical Robin eigenvalue series + 1D Crank-Nicolson";
    case "Case-1B" then
        p.description = "1D Carbon Steel insulated rod cosine temperature redistribution (strict Delta U = 0)";
        p.Lx = 0.5; p.t_max = 2000;
        p.ic = ts_ic_spec("cosine", 350, 50, 0, 0, 0.05);
        p.bcs = struct("left", ts_bc("neumann", 0), "right", ts_bc("neumann", 0));
        p.source_method = "Exact single-mode analytical solution + 1D Crank-Nicolson";
    case "Case-1C" then
        p.description = "1D Copper rod with step Dirichlet heating (T_L=400 K, T_R=300 K, T_0=300 K)";
        p.mat = ts_material("Copper"); p.Lx = 0.5; p.t_max = 600;
        p.bcs = struct("left", ts_bc("dirichlet", 400), "right", ts_bc("dirichlet", 300));
        p.is_step = %t;
        p.source_method = "Fourier sine series (t >= 0.5s) + Rannacher Crank-Nicolson";
    case "Case-2A" then
        p.description = "2D Carbon Steel non-square plate sinusoidal decay with uniform Dirichlet edges";
        p.dim = 2; p.Lx = 0.4; p.Ly = 0.3; p.t_max = 1000;
        p.ic = ts_ic_spec("sine", 300, 100, 0, 0, 0.05);
        w = ts_bc("dirichlet", 300);
        p.bcs = struct("left", w, "right", w, "bottom", w, "top", w);
        p.source_method = "Exact 2D analytical solution + 2D Sparse Crank-Nicolson";
    case "Case-2B" then
        p.description = "2D Carbon Steel plate with Gaussian hotspot IC, left Dirichlet 350 K, insulated top/bottom, right Robin Bi=2.0";
        p.dim = 2; p.Lx = 0.4; p.Ly = 0.3; p.t_max = 1000;
        p.ic = ts_ic_spec("gaussian_hotspot", 300, 100, 0.2, 0.15, 0.05);
        p.bcs = struct("left", ts_bc("dirichlet", 350), "right", ts_bc("robin", 250, 300), "bottom", ts_bc("neumann", 0), "top", ..
            ts_bc("neumann", 0));
        p.is_step = %t;
        p.source_method = "2D Sparse Crank-Nicolson with Rannacher start-up";
    else
        error("Unknown canonical case ''" + id + "''.");
    end
endfunction

function a = ts_alpha(p)
    a = p.mat.k / (p.mat.rho * p.mat.cp);
endfunction

function tf = ts_dimless(p)
    tf = part(p.units, 1:13) == "Dimensionless";
endfunction

function f = ts_faces(p)
    f = ["left" "right" "bottom" "top"];
    f = f(1:2 * p.dim);
endfunction

function T0 = ts_ic(p, x, y)
    // Initial temperature at matching arrays of x (and y).
    c = p.ic;
    select c.kind
    case "uniform" then
        T0 = c.t0 * ones(x);
    case "cosine" then
        T0 = c.t0 + c.amp * cos(%pi * x / p.Lx);
    case "sine" then
        T0 = c.t0 + c.amp * sin(%pi * x / p.Lx);
        if p.dim == 2 then T0 = c.t0 + (T0 - c.t0) .* sin(%pi * y / p.Ly); end
    case "gaussian_hotspot" then
        r2 = (x - c.cx).^2;
        if p.dim == 2 then r2 = r2 + (y - c.cy).^2; end
        T0 = c.t0 + c.amp * exp(-r2 / (2 * c.sigma^2));
    end
endfunction

function [X, Y] = ts_nodes(x, y)
    // Node coordinates as columns, x fastest.
    X = x(:); Y = [];
    if y <> [] then
        X = ones(length(y), 1) .*. x(:);
        Y = y(:) .*. ones(length(x), 1);
    end
endfunction

function [X, Y] = ts_face_points(p, face, n)
    X = zeros(n, 1); Y = zeros(n, 1);
    if p.dim == 1 then
        X = 0; Y = [];
        if face == "right" then X = p.Lx; end
        return
    end
    select face
    case "left" then Y = linspace(0, p.Ly, n)';
    case "right" then X = p.Lx * ones(n, 1); Y = linspace(0, p.Ly, n)';
    case "bottom" then X = linspace(0, p.Lx, n)';
    case "top" then X = linspace(0, p.Lx, n)'; Y = p.Ly * ones(n, 1);
    end
endfunction

function sc = ts_scaling(p)
    L = max([p.Lx p.Ly]);
    Fo = ts_alpha(p) * p.t_max / L^2;
    if ts_dimless(p) then
        sc = struct("L_ref", L, "T_ref", 0, "dT", 1, "T_base", 0, "Fo_max", Fo);
        return
    end
    if p.dim == 1 then
        T0 = ts_ic(p, linspace(0, p.Lx, 101), []);
    else
        [X, Y] = ts_nodes(linspace(0, p.Lx, 41), linspace(0, p.Ly, 41));
        T0 = ts_ic(p, X, Y);
    end
    lo = min(T0); hi = max(T0); q = 0;
    for f = ts_faces(p)
        b = p.bcs(f);
        select b.kind
        case "neumann" then q = max(q, abs(b.value));
        case "dirichlet" then lo = min(lo, b.value); hi = max(hi, b.value);
        case "robin" then lo = min(lo, b.t_inf); hi = max(hi, b.t_inf);
        end
    end
    sc = struct("L_ref", L, "T_ref", lo, "dT", max([hi - lo, q * L / p.mat.k, 1]), "T_base", lo, "Fo_max", Fo);
endfunction

function sp = ts_step_lift(p)
    // Parameters of the exact erfc start-up layer for a single jumping Dirichlet face.
    if ~p.is_step then
        error("Case ''" + p.case_id + "'' has no step at t = 0; cannot build StepLiftedHeatPINN.");
    end
    hot = [];
    for f = ts_faces(p)
        b = p.bcs(f);
        if b.kind == "dirichlet" then hot = [hot f]; end
    end
    if size(hot, "*") <> 1 then
        error("StepLiftedHeatPINN requires exactly one constant-temperature Dirichlet step face; case ''" + p.case_id + "'' has [" + ..
            strcat(["" hot], " ") + " ].");
    end
    sc = ts_scaling(p);
    [X, Y] = ts_face_points(p, hot, 65);
    b = p.bcs(hot);
    sp = struct("fo_max", sc.Fo_max, "delta_theta_step", (b.value - median(ts_ic(p, X, Y))) / sc.dT, ..
        "step_axis", 1 * or(hot == ["bottom" "top"]), "step_coord_tilde", 0, "dist_sign", 1, "face_name", hot);
    if hot == "right" then sp.step_coord_tilde = p.Lx / sc.L_ref; end
    if hot == "top" then sp.step_coord_tilde = p.Ly / sc.L_ref; end
    if or(hot == ["right" "top"]) then sp.dist_sign = -1; end
endfunction

function [s, note] = ts_energy_window(p, t)
    // First time index of the gated energy window (post-step for step-Dirichlet cases, odd length).
    s = 1;
    note = msprintf("Full interval t in [0, %g]s", p.t_max);
    dirichlet = %f;
    for f = ts_faces(p)
        b = p.bcs(f);
        dirichlet = dirichlet | b.kind == "dirichlet";
    end
    if ~(p.is_step & dirichlet) then return, end
    nt = length(t);
    t_cut = 1; if p.dim == 2 then t_cut = 20; end
    s0 = min(sum(t < t_cut), nt - 3); // zero-based
    if modulo(nt - s0, 2) == 0 then
        if s0 + 1 > nt - 3 then s0 = max(0, s0 - 1); else s0 = s0 + 1; end
    end
    s = s0 + 1;
    note = msprintf("Post-step window t >= %.2fs (odd Nt=%d)", t(s), nt - s0);
endfunction

function [x, y, t] = ts_axes(p, nx, ny, nt)
    x = linspace(0, p.Lx, nx); t = linspace(0, p.t_max, nt); y = [];
    if p.dim == 2 then y = linspace(0, p.Ly, ny); end
endfunction

function u = ts_units(p)
    u = struct("coord", "m", "time", "s", "temp", "K", "flux", "W/m^2", "h", "W/(m^2*K)", "k", "W/(m*K)", "rho", "kg/m^3", "cp", ..
        "J/(kg*K)", "alpha", "m^2/s", "energy", "J");
    if ts_dimless(p) then
        for f = fieldnames(u)', u(f) = "dimensionless"; end
    end
endfunction

function m = ts_manifest(p)
    // Physical provenance record attached to every run.
    u = ts_units(p); sc = ts_scaling(p);
    if p.dim == 1 then
        T0 = ts_ic(p, linspace(0, p.Lx, 201), []);
    else
        [X, Y] = ts_nodes(linspace(0, p.Lx, 51), linspace(0, p.Ly, 51));
        T0 = ts_ic(p, X, Y);
    end
    lo = min(T0); hi = max(T0); d = p.ic_description;
    if d == "" then
        if hi - lo <= 1e-12 then d = msprintf("Uniform %.4g %s", lo, u.temp);
        else d = msprintf("Spatially varying T_0 in [%.4g, %.4g] %s (%s)", lo, hi, u.temp, p.description); end
    end
    mat = p.mat; mat.units = struct("k", u.k, "rho", u.rho, "cp", u.cp, "alpha", u.alpha);
    m = struct("case_id", p.case_id, "description", p.description, "governing_equation", ..
        "rho * cp * dT/dt = div(k * grad(T)) + q''''''", "dimension", p.dim, "geometry", ..
        struct("Lx", p.Lx, "Ly", p.Ly, "units", u.coord), "t_max", p.t_max, "time_units", u.time, "temperature_units", u.temp, ..
        "material", mat, "alpha", ts_alpha(p), "initial_temperature", ..
        struct("description", d, "units", u.temp, "min", lo, "max", hi, "mean", mean(T0)), "boundary_conditions", p.bcs, "units", ..
        p.units, "scaling", sc, "is_step_discontinuous", p.is_step, "source_method", p.source_method);
endfunction
