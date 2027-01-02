// Bundled 2D networks of the high-accuracy mode against the original ones, both measured with the spectral reference.
exec(get_absolute_file_path("test_accurate_2D.sce") + "setup.sci", -1); ts_threads(4);
for id = ["Case-2A" "Case-2B"]
    r = ts_request(id);
    r.mode = "pinn_newton";
    run = ts_run(r);
    check(run.validation_status == "pass", id + ": " + run.validation_label + " " + run.error);
    p = ts_case(id);
    [x, y, t] = ts_axes(p, 51, 51, 21);
    o = ts_metrics(ts_predict(p, ts_net_load(id), x, y, t), ts_spectral(p, x, y, t), ts_scaling(p).T_base).relative_l2_delta_t;
    check(run.live.accuracy < o / 5, msprintf("%s relative L2 %.1e, original network %.1e: %.0f times better", id, run.live.accuracy, o, ..
        o / run.live.accuracy));
end
finish();
