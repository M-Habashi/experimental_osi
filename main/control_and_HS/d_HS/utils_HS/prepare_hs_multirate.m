function mr = prepare_hs_multirate(hs, dt, n_sub, period, max_periods, iterations, k_adm)
%PREPARE_HS_MULTIRATE Constant data for hs_multirate_solve and hs_multirate_interface.
% The plastic-hinge frame (prepare_hs_nonlinear, n_sub elements per member) is
% advanced in a task of period `period`*dt (the solver period). One solve
% integrates a coarse time step of 1..max_periods solver periods and does at
% most `iterations` active-set iterations of the return mapping per period, so a
% yielding solve extends over several periods and the next coarse step is
% longer. The condensed interface equation runs every sample.
% k_adm [N/m], one per coarse-step length in periods: largest specimen
% stiffness admitted by the stability guard for that length (a scalar applies
% to every length; Inf: no limit). Units: N, m, s, rad.
assert(all(k_adm(:) > 0), 'k_adm must be positive (Inf: no limit)')
cfg = prepare_hs_nonlinear(hs, period*dt, 'num', 0, n_sub);
[cF, cp, cf] = hs_condensed_interface(cfg);
nd = size(cfg.K, 1);
nh = numel(cfg.Mp);
mr = struct('dt', dt, 'period', period, 'max_periods', max_periods, 'iterations', iterations, ...
    'k_adm', k_adm(:).*ones(max_periods, 1), 'guard_count', 8, 'n_floor', cfg.n_floor, ...
    'M', cfg.M, 'C', cfg.C, 'K', cfg.K, 'g', cfg.g, 'f', cfg.f, 'BD', cfg.BD, ...
    'DB', cfg.DB, 'DH', cfg.DH, 'Mp', cfg.Mp, 'cF', cF, 'cp', cp, 'cf', cf, ...
    'Ai', zeros(nd, nd, max_periods), 'Q', zeros(nd, nh, max_periods), ...
    'S', zeros(nh, nh, max_periods), 'newmark', zeros(max_periods, 6), ...
    'time', cfg.time, 'ag', cfg.ag, 'time_scale_factor', cfg.time_scale_factor, ...
    'force_sign', cfg.force_sign, 'max_iter', cfg.max_iter);
for L = 1:max_periods
    if L > 1, cfg = prepare_hs_nonlinear(hs, L*period*dt, 'num', 0, n_sub); end
    mr.Ai(:, :, L) = cfg.Ai;
    mr.Q(:, :, L) = cfg.Q;
    mr.S(:, :, L) = cfg.S;
    mr.newmark(L, :) = cfg.newmark;
end
end
