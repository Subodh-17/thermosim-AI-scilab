// The domain decomposition prototype trains two joined networks and is checked against the analytical solution.
exec(get_absolute_file_path("test_xpinn.sce") + "setup.sci", -1);
p = ts_case("Case-0");
cfg = ts_dd_config();
cfg.hidden = [16 16];
cfg.adam_steps = 400;
cfg.lbfgs_max_iter = 300;
[T, dd, s] = ts_dd_train(p, cfg, 41, 21);
check(size(dd.P, 2) == 2 & and(size(T) == [41 21]), "one network per half, one temperature per point");
check(s.metrics.relative_l2_delta_t < 0.05, msprintf("agrees with the analytical solution: relative L2 %.4f", ..
    s.metrics.relative_l2_delta_t));
check(s.interface_temp_jump_max < 0.05 * ts_scaling(p).dT, msprintf("the halves meet: temperature jump at most %.3g K", ..
    s.interface_temp_jump_max));
for id = ["Case-1A" "Case-2A"]
    refused = execstr("ts_dd_train(ts_case(id), cfg, 5, 5)", "errcatch") <> 0;
    check(refused & strindex(strcat(lasterror()), "1D problems with Dirichlet ends") <> [], id + " is refused with the reason");
end
finish();
