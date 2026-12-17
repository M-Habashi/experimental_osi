function out = check_hs_multirate(hs, fm, n_sub)
%CHECK_HS_MULTIRATE Offline check of the dual-rate plastic-hinge HS (desktop MATLAB, no target).
% hs: structure of a saved test with hs.hinge_strength set; fm [N]: prescribed interface force.
% 1. One sample per solver period, one period per coarse step, all iterations in the period: the solver states equal step_HS_nonlinear.
% 2. Dual-rate settings: dd against the single-rate dd, coarse-step lengths, active-set iterations per solve.
dt = 1/2048;
cfg = prepare_hs_nonlinear(hs, dt, 'num', 0, n_sub);
nd = size(cfg.K, 1); nh = numel(cfg.Mp); nf = cfg.n_floor;
state = zeros(3*nd + nh + 3, 1);
% the dual-rate solver does not integrate the first sample: the reference starts at sample 2, from rest, clock at zero
dd1 = zeros(numel(fm), 1); X = zeros(numel(fm), nf); P = zeros(numel(fm), 1);
for k = 2:numel(fm)
    [dd1(k), state] = step_HS_nonlinear(fm(k), 0, cfg, state);
    X(k, :) = state(1:nf)'; P(k) = sum(abs(state(3*nd+(1:nh))));
end
mr = prepare_hs_multirate(hs, dt, n_sub, 1, 1, cfg.max_iter, Inf);
[~, pubs, st] = replay_hs_multirate(mr, fm, 0);
e = max(max(abs(pubs(:, 1:nf) - X)));
ep = max(abs(st.p - state(3*nd+(1:nh))));
fprintf('one sample per period: floors against step_HS_nonlinear (started one sample later) within %.1e m (peak %.1e m), every plastic rotation at the end within %.1e rad, ok = %d\n', ...
    e, max(abs(X(:))), ep, st.ok);
assert(e < 1e-12 && ep < 1e-12 && st.ok == 1)
% 3. Pause released off a period boundary: every coarse step still integrates whole periods (state time and
%    earthquake clock stay aligned with the counted samples), and dd is held while paused.
mr = prepare_hs_multirate(hs, dt, n_sub, 4, 8, 1, Inf);
pause = zeros(size(fm)); pause(1:7) = 1; pause(3001:3110) = 1;        % starts paused; pauses again for 110 samples
[ddp, pubs, st] = replay_hs_multirate(mr, fm, 0, pause);
T = unique(pubs(:, 3*nf+2));                          % published state times [counted samples], from 0
steps = diff([0; T(T > 0)]);
clock = st.tau*cfg.time_scale_factor/dt;
fprintf('pause test: coarse steps are multiples of the period: %d; clock - state sample count = %g; dd constant over the pause: %d\n', ...
    all(mod(steps, 4) == 0), clock - st.T, all(ddp(3002:3110) == ddp(3001)));
assert(all(mod(steps, 4) == 0) && abs(clock - st.T) < 1e-9 && all(ddp(3002:3110) == ddp(3001)) && st.ok == 1)
out = [];
fprintf('%5s %7s %11s | %-34s | %-22s | %s\n', 'period', 'iter.', 'max periods', 'dd against single rate [mm]: max, rms', 'share of solves by coarse step', 'active-set iterations: max');
for set = [2 4 8 2 4; 1 1 1 2 2]
    mr = prepare_hs_multirate(hs, dt, n_sub, set(1), 8, set(2), Inf);
    [dd, pubs, st] = replay_hs_multirate(mr, fm, 0);
    done = [true; diff(pubs(:, 3*nf+2)) > 0];        % solver samples at which a solve finished
    blocks = pubs(done, 3*nf+4); blocks = blocks(blocks > 0);
    share = accumarray(blocks, 1)'/numel(blocks);
    r = struct('period', set(1), 'iterations', set(2), 'max_diff', max(abs(dd - dd1)), 'rms_diff', rms(dd - dd1), 'rms_dd', rms(dd1), ...
        'share', share, 'max_solves', max(pubs(:, 3*nf+5)), 'ok', st.ok, 'dd', dd);
    out = [out; r]; %#ok<AGROW>
    fprintf('%5d %7d %11d | %9.3f, %7.4f (rms of dd %5.3f) | %-22s | %d (ok = %d)\n', set(1), set(2), 8, r.max_diff, r.rms_diff, r.rms_dd, ...
        sprintf('%.3f ', share), r.max_solves, st.ok);
end
end
