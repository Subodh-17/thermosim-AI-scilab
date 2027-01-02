// Trains the bundled high-accuracy network of the case named in the environment variable TS_CASE and stores it in
// checkpoints/accurate/<case>. Run once per case, for example in PowerShell:
//   $env:TS_CASE = "Case-2B"; & "C:\Program Files\scilab-2026.1.0\bin\WScilex-cli.exe" -nb -quit -f tools\train_accurate.sce
mode(-1); lines(0); exec(get_absolute_file_path("train_accurate.sce") + "../loader.sce", -1); ts_threads(3);
id = getenv("TS_CASE");
p = ts_case(id);
cfg = ts_newton_config(p);
cfg.hidden = [20 20 20];
cfg.seconds = 540;
cfg.steps = 400;
cfg.n_interior = 1536;
if p.dim == 2 then cfg.n_interior = 3072; end
[net, h] = ts_newton(p, cfg);
[x, y, t] = ts_axes(p, 101, 101, 101); m = ts_metrics(ts_predict(p, net, x, y, t), ts_spectral(p, x, y, t), ts_scaling(p).T_base);
d = TS_ROOT + "checkpoints/accurate/" + id; if ~isdir(d) then mkdir(d); end
s = strcat(msprintf("%.17g\n", net.p), ", ");
s = msprintf("{""case_id"": ""%s"", ""activation"": ""tanh"", ""sizes"": [%s], ""steps"": %d, ""params"": [", id, ..
    strcat(string(net.sizes), ", "), size(h, 1)) + s + "]}";
mputl(s, d + "/weights.json"); mputl(hash(mgetl(d + "/weights.json"), "sha256"), d + "/weights.sha256");
mprintf("RES %s steps %d loss %.1e relative L2 %.2e, largest error %.2e, first law %.1e\n", id, size(h, 1), h($, 3), ..
    m.relative_l2_delta_t, m.l_inf, ts_first_law(p, net, t).max_imbalance);
