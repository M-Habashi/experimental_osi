function mr = prepare_hs_multirate(hs, dt, n_sub, tick, max_blocks, passes, k_adm)
%PREPARE_HS_MULTIRATE Constant data for hs_multirate_solve and hs_multirate_line.
% The plastic-hinge frame (prepare_hs_nonlinear, n_sub elements per member) is
% solved in a task of period tick*dt. A solve integrates the 1..max_blocks ticks
% since the previous launch and does at most `passes` linear solves of the return
% mapping per tick, so a yielding solve spans several ticks and the next one
% integrates a longer block. The interface line runs every sample.
% k_adm [N/m], one per block length in ticks: largest specimen stiffness for
% which that block is inside the stable set of the loop (a scalar applies to
% every block; Inf: no limit).
% Units: N, m, s, rad.
cfg = prepare_hs_nonlinear(hs, tick*dt, 'num', 0, n_sub);
[cF, cp, cf] = hs_interface_line(cfg);
nd = size(cfg.K, 1);
nh = numel(cfg.Mp);
mr = struct('dt', dt, 'tick', tick, 'max_blocks', max_blocks, 'passes', passes, ...
    'k_adm', k_adm(:).*ones(max_blocks, 1), 'guard_count', 8, 'n_floor', cfg.n_floor, ...
    'M', cfg.M, 'C', cfg.C, 'K', cfg.K, 'g', cfg.g, 'f', cfg.f, 'BD', cfg.BD, ...
    'DB', cfg.DB, 'DH', cfg.DH, 'Mp', cfg.Mp, 'cF', cF, 'cp', cp, 'cf', cf, ...
    'Ai', zeros(nd, nd, max_blocks), 'Q', zeros(nd, nh, max_blocks), ...
    'S', zeros(nh, nh, max_blocks), 'newmark', zeros(max_blocks, 6), ...
    'time', cfg.time, 'ag', cfg.ag, 'time_scale_factor', cfg.time_scale_factor, ...
    'force_sign', cfg.force_sign, 'max_iter', cfg.max_iter);
for L = 1:max_blocks
    if L > 1, cfg = prepare_hs_nonlinear(hs, L*tick*dt, 'num', 0, n_sub); end
    mr.Ai(:, :, L) = cfg.Ai;
    mr.Q(:, :, L) = cfg.Q;
    mr.S(:, :, L) = cfg.S;
    mr.newmark(L, :) = cfg.newmark;
end
end
