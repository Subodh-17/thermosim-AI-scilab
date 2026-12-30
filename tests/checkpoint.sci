function checkpoint_parity(id)
    p = ts_case(id); [net, sha] = ts_net_load(id); [M, err] = ts_evidence(id, sha); check(err == "", id + " evidence belongs to this checkpoint"); ts_threads(ts_cores());
    if p.dim == 1 then [x, y, t] = ts_axes(p, 201, 0, 101); R = ts_analytical(p, x, y, t);
    else [x, y, t] = ts_axes(p, 101, 101, 101); if id == "Case-2B" then R = ts_reference_2b(p, x, y, t); else R = ts_analytical(p, x, y, t); end, end
    T = ts_predict(p, net, x, y, t); m = ts_metrics(T, R, ts_scaling(p).T_base); a = ts_audit(p, net, x, y, t, T);
    near(m.relative_l2_delta_t, M.relative_l2_delta_t, 1e-4, 0, id + " relative L2"); near(m.l_inf, M.l_inf, 1e-4, 1e-6, id + " L_inf");
    e = M.max_energy_imbalance; if id == "Case-2B" then e = M.post_step_max_energy_imbalance; end
    near(a.win.max_imbalance, e, 1e-2, 0, id + " energy imbalance");
    if p.dim == 1 then
        ec = ts_energy_convergence(p, net, [201 401], 101, 0); check(ec.converged & ec.gated_value <= ts_gates(id).eps_e_max, msprintf("%s energy audit converges in time: %.3e", id, ec.gated_value));
        near(ec.gated_value, M.energy_convergence.gated_value, 1e-2, 0, id + " converged energy imbalance");
    end
endfunction
