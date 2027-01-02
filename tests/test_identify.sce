// Fitting unknown values to measured temperatures.
exec(get_absolute_file_path("test_identify.sce") + "setup.sci", -1); grand("setsd", 5);
p = ts_case("Case-1A"); n = 100; hit = [0 0]; M = []; for t = linspace(50, 1000, 20), M = [M; [0.05; 0.15; 0.2] t * ones(3, 1)]; end
M = [M zeros(60, 1)]; T = ts_at_sensors(p, M); q = p; q.mat.k = 20; q.bcs.right.h = 100;
near(T(2), ts_spectral(p, [0.1 0.15], [], [0 50])(4), 1e-10, 0, "sensor rows pick the right node and time");
M(:, 3) = T;
r = ts_identify(q, ["k" "h_right"], M);
near(r.value(1), 50, 1e-6, 0, "k from exact data");
near(r.value(2), 500, 1e-6, 0, "h from exact data");
for i = 1:n,
    M(:, 3) = T + 0.2 * grand(60, 1, "nor", 0, 1);
    r = ts_identify(p, ["k" "h_right"], M);
    hit = hit + 1 * (abs(r.value - [50; 500]) <= r.ci)';
end
check(and(hit >= 88), msprintf("95%% intervals cover the truth in %d and %d of %d experiments", hit(1), hit(2), n));
p = ts_case("Case-2B");
[M, truth] = ts_example_measurements(p, ["k" "h_right" "value_left"]);
r = ts_identify(p, ["k" "h_right" "value_left"], M);
check(max(abs(r.value - truth) ./ r.ci) < 3, "2D: conductivity, convection and wall temperature together");
c = ts_case("Case-1B");
X = [0.1 * ones(9, 1) (1:9)' * 200 zeros(9, 1)];
X(:, 3) = ts_at_sensors(c, X);
q = c;
q.mat.k = 80;
near(ts_identify(q, "k", X).value, 50, 1e-6, 0, "one sensor is enough for k");
function refused(cmd, txt, what)
    e = execstr(cmd, "errcatch", "n"); s = strcat(lasterror(), " "); check(e <> 0 & strindex(s, txt) <> [], what + ": " + s);
endfunction
refused("ts_identify(p, [""k"" ""cp"" ""h_right""], M)", "cannot be told apart", "k, cp and h without a known flux");
c = ts_case("Case-1B");
X = [0.25 * ones(9, 1) (1:9)' * 200 350 * ones(9, 1)];
refused("ts_identify(c, ""k"", X)", "do not depend on", "sensor where nothing changes");
refused("ts_identify(c, ""h_left"", X)", "Unknown quantity", "value this problem does not have");
refused("ts_identify(c, ""k"", X(1:2, :))", "at least", "too few measurements");
f = TMPDIR + "/m.csv";
mputl(["# sensor log"; "x,t,T"; "0.1,10,300.5"; "0.2,20,301"], f);
check(and(ts_read_measurements(c, f) == [0.1 10 300.5; 0.2 20 301]), "CSV file is read");
mputl(["x,t,T"; "0.1,10"], f);
refused("ts_read_measurements(c, f)", "must hold 3 numbers", "short line");
mputl(["x,t,T"; "0.1,abc,3"], f);
refused("ts_read_measurements(c, f)", "must hold 3 numbers", "text for a number");
mputl(["x,t,T"; "0.1,10,1e999"], f);
refused("ts_read_measurements(c, f)", "must hold 3 numbers", "number too large to store");
mputl(["x,t,T"; "9,10,300"], f);
refused("ts_read_measurements(c, f)", "outside the body", "sensor outside");
finish();
