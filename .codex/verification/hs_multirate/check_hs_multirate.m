function out = check_hs_multirate(hs, fm, n_sub)
%CHECK_HS_MULTIRATE Offline check of the two-rate plastic-hinge HS (desktop MATLAB, no target).
% hs: structure of a saved test with hs.hinge_strength set; fm [N]: prescribed interface force.
% 1. One sample per tick, one block, all passes in the tick: the solver states equal step_HS_nonlinear.
% 2. Two-rate settings: dd against the single-rate dd, block lengths, linear solves per solve.
dt = 1/2048;
cfg = prepare_hs_nonlinear(hs, dt, 'num', 0, n_sub);
nd = size(cfg.K, 1); nh = numel(cfg.Mp); nf = cfg.n_floor;
state = zeros(3*nd + nh + 3, 1);
state(3*nd+nh+1) = dt/cfg.time_scale_factor;        % the two-rate solver starts its clock at sample 1
dd1 = zeros(numel(fm), 1); X = zeros(numel(fm), nf); P = zeros(numel(fm), 1);
for k = 2:numel(fm)
    [dd1(k), state] = step_HS_nonlinear(fm(k), 0, cfg, state);
    X(k, :) = state(1:nf)'; P(k) = sum(abs(state(3*nd+(1:nh))));
end
mr = prepare_hs_multirate(hs, dt, n_sub, 1, 1, cfg.max_iter, Inf);
[~, pubs, st] = replay_hs_multirate(mr, fm, 0);
e = max(max(abs(pubs(:, 1:nf) - X)));
fprintf('one sample per tick: floors against step_HS_nonlinear within %.1e m (peak %.1e m), plastic rotations within %.1e rad, ok = %d\n', ...
    e, max(abs(X(:))), abs(sum(abs(st.p)) - P(end)), st.ok);
assert(e < 1e-12 && st.ok == 1)
out = [];
fprintf('%5s %7s %11s | %-34s | %-22s | %s\n', 'tick', 'passes', 'max blocks', 'dd against single rate [mm]: max, rms', 'share of solves by block', 'linear solves: max');
for set = [2 4 8 2 4; 1 1 1 2 2]
    mr = prepare_hs_multirate(hs, dt, n_sub, set(1), 8, set(2), Inf);
    [dd, pubs, st] = replay_hs_multirate(mr, fm, 0);
    done = [true; diff(pubs(:, 3*nf+2)) > 0];        % ticks at which a solve finished
    blocks = pubs(done, 3*nf+4); blocks = blocks(blocks > 0);
    share = accumarray(blocks, 1)'/numel(blocks);
    r = struct('tick', set(1), 'passes', set(2), 'max_diff', max(abs(dd - dd1)), 'rms_diff', rms(dd - dd1), 'rms_dd', rms(dd1), ...
        'share', share, 'max_solves', max(pubs(:, 3*nf+5)), 'ok', st.ok, 'dd', dd);
    out = [out; r]; %#ok<AGROW>
    fprintf('%5d %7d %11d | %9.3f, %7.4f (rms of dd %5.3f) | %-22s | %d (ok = %d)\n', set(1), set(2), 8, r.max_diff, r.rms_diff, r.rms_dd, ...
        sprintf('%.3f ', share), r.max_solves, st.ok);
end
end
