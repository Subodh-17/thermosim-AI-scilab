// Inverse problem: material and boundary values from measured temperatures.

function L = ts_unknowns(p)
    // What can be fitted for this problem: [key, label, unit].
    u = ts_units(p); L = ["k" "Thermal conductivity k" u.k; "cp" "Specific heat cp" u.cp];
    for f = ts_faces(p)
        select p.bcs(f).kind
        case "robin" then L = [L; "h_" + f, "Convection h, " + f, u.h; "t_inf_" + f, "Ambient T, " + f, u.temp];
        case "neumann" then L = [L; "value_" + f, "Inward flux, " + f, u.flux];
        case "dirichlet" then L = [L; "value_" + f, "Wall temperature, " + f, u.temp];
        end
    end
endfunction

function [tag, face] = ts_unknown_split(key)
    k = strindex(key, "_"); tag = key; face = "";
    if k <> [] then tag = part(key, 1:k($) - 1); face = part(key, k($) + 1:length(key)); end
endfunction

function v = ts_unknown_get(p, key)
    [tag, face] = ts_unknown_split(key);
    if face == "" then v = p.mat(tag); else v = p.bcs(face)(tag); end
endfunction

function p = ts_unknown_set(p, key, v)
    [tag, face] = ts_unknown_split(key);
    if face == "" then p.mat(tag) = v; else p.bcs(face)(tag) = v; end
endfunction

function T = ts_at_sensors(p, M)
    // Exact temperatures at the rows [x (y) t ...] of M.
    d = p.dim; [x, i, ix] = ts_unique(M(:, 1)); y = []; iy = 1; if d == 2 then [y, i, iy] = ts_unique(M(:, 2)); end
    [t, i, it] = ts_unique(M(:, d + 1));
    R = ts_spectral(p, x', y', t');
    n = size(R, 1);
    R = R(:);
    T = R(ix + length(x) * (iy - 1) + n * (it - 1));
endfunction

function [u, i, k] = ts_unique(v)
    // Sorted distinct values and the position of every element of v among them.
    [u, i] = unique(v); [n, k] = members(v, u);
endfunction

function M = ts_read_measurements(p, path)
    // CSV with one header line and the columns x, (y,) t, T in the units of the problem; lines starting with # are skipped.
    L = mgetl(path); L = L(part(stripblanks(L), 1) <> "#" & stripblanks(L) <> ""); n = p.dim + 2; M = [];
    if size(L, "*") < 2 then error("The file needs a header line and at least one measurement."); end
    for i = 2:size(L, "*")
        v = strtod(strsplit(L(i), ","))';
        if length(v) <> n | or(isnan(v) | isinf(v)) then
            error(msprintf("Measurement %d must hold %d numbers (%s).", i - 1, n, ["x, t, T" "x, y, t, T"](p.dim)));
        end
        M = [M; v];
    end
    box = [p.Lx p.Ly p.t_max];
    if or(M(:, 1:n - 1) < 0) | or(M(:, 1:n - 1) > ones(size(M, 1), 1) * box * (1 + 1e-9)) then
        error("A measurement lies outside the body or the simulated time.");
    end
endfunction

function r = ts_identify(p, keys, M)
    // Least-squares fit of the chosen values, starting from those in p. r.ci is the half width of the 95 % interval,
    // which covers sensor noise only, not errors in the values that were kept fixed.
    keys = matrix(keys, 1, -1); n = size(keys, "*"); m = size(M, 1); known = ts_unknowns(p);
    if n == 0 then error("Choose at least one unknown."); end
    for k = keys, if ~or(known(:, 1) == k) then error("Unknown quantity ''" + k + "''."); end, end
    if m < n + 2 then error(msprintf("%d unknowns need at least %d measurements.", n, n + 2)); end
    v0 = []; for k = keys, v0 = [v0; ts_unknown_get(p, k)]; end
    pos = matrix(keys == "k" | keys == "cp" | part(keys, 1:2) == "h_", -1, 1); // positive quantities are fitted as logarithms
    if or(v0(pos) <= 0) then error("k, cp and h need a starting value above 0."); end
    sc = ts_scaling(p); s = ones(n, 1) * sc.dT; for i = 1:n
        [tag, face] = ts_unknown_split(keys(i));
        if tag == "value" then
            if p.bcs(face).kind == "neumann" then
                s(i) = p.mat.k * sc.dT / sc.L_ref;
            end,
        end
    end
    function v = value(z), v = v0 + s .* z; v(pos) = v0(pos) .* exp(z(pos)); endfunction
    function e = misfit(z)
        q = p; v = value(z); for i = 1:n, q = ts_unknown_set(q, keys(i), v(i)); end
        e = ts_at_sensors(q, M) - M(:, $);
    endfunction
    z = zeros(n, 1); e = misfit(z); f = e' * e; mu = 1e-3; first = sqrt(f / m);
    for it = 1:60
        J = []; for i = 1:n, d = zeros(n, 1); d(i) = 1e-4; J = [J (misfit(z + d) - misfit(z - d)) / 2e-4]; end
        // 1e-5 of the temperature range for a change of 100 %
        A = J' * J;
        D = diag(A);
        bad = matrix(D <= 1e-10 * max([D; m * (0.01 * sc.dT)^2]), 1, -1);
        if or(bad) then error("The measurements do not depend on: " + strcat(keys(bad), ", ") + "."); end
        ok = %f;
        while ~ok & mu < 1e10
            st = -(A + mu * diag(D)) \ (J' * e);
            st = st * min(1, 1 / max(abs(st)));
            en = misfit(z + st);
            fn = en' * en;
            ok = fn <= f;
            if ~ok then
                mu = mu * 5;
            end
        end
        if ~ok then break, end
        z = z + st; e = en; small = f - fn <= 1e-12 * f; f = fn; mu = mu / 5; if small | max(abs(st)) < 1e-9 then break, end
    end
    N = diag(1 ./ sqrt(D));
    if rcond(N * A * N) < 1e-8 then
        error("These unknowns cannot be told apart from these measurements (only their ratio or product shows). Fix one of them, or add a known heat flux.");
    end
    v = value(z); w = s; w(pos) = v(pos); sg = sqrt(f / (m - n) * diag(inv(A))); ci = cdft("T", m - n, 0.975, 0.025) * sg .* w;
    for i = 1:n, p = ts_unknown_set(p, keys(i), v(i)); end
    r = struct("keys", keys, "start", v0, "value", v, "ci", ci, "rms", sqrt(f / m), "rms_start", first, "steps", it, "p", p, "M", M, ..
        "fit", M(:, $) + e);
endfunction

function [M, truth] = ts_example_measurements(p, keys)
    // Simulated sensors for trying the fit: the chosen values are changed and noise is added, so the answer is known.
    sc = ts_scaling(p); q = p; truth = []; f = [0.2 0.55 0.9];
    for k = matrix(keys, 1, -1)
        [tag, face] = ts_unknown_split(k); v = ts_unknown_get(p, k);
        if or(tag == ["k" "cp" "h"]) then
            v = 1.4 * v;
        elseif tag == "value" & p.bcs(face).kind == "neumann" then
            v = v + 0.3 * p.mat.k * sc.dT / sc.L_ref;
        else
            v = v + 0.1 * sc.dT;
        end
        q = ts_unknown_set(q, k, v); truth = [truth; v];
    end
    X = f' * p.Lx; Y = []; if p.dim == 2 then Y = [0.3; 0.8; 0.45] * p.Ly; end
    M = []; for t = linspace(0, p.t_max, 26)(2:$), M = [M; X Y t * ones(3, 1)]; end
    M = [M zeros(size(M, 1), 1)]; M(:, $) = ts_at_sensors(q, M) + 2e-3 * sc.dT * grand(size(M, 1), 1, "nor", 0, 1);
endfunction
