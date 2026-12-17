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
dd1 = zeros(numel(fm), 1); X = zeros(numel(fm), nf);
for k = 2:numel(fm)
    [dd1(k), state] = step_HS_nonlinear(fm(k), 0, cfg, state);
    X(k, :) = state(1:nf)';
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
pause = zeros(size(fm)); pause(1:7) = 1; pause(3003:3110) = 1;        % starts paused; pauses again, off a period boundary
[ddp, pubs, st] = replay_hs_multirate(mr, fm, 0, pause);
T = unique(pubs(:, 3*nf+2));                          % published state times [counted samples], from 0
steps = diff([0; T(T > 0)]);
clock = st.tau*cfg.time_scale_factor/dt;
fprintf('pause test: coarse steps are multiples of the period: %d; clock - state sample count = %g; dd constant over the pause: %d\n', ...
    all(mod(steps, 4) == 0), clock - st.T, all(ddp(3003:3110) == ddp(3002)));
assert(all(mod(steps, 4) == 0) && abs(clock - st.T) < 1e-9 && all(ddp(3003:3110) == ddp(3002)) && st.ok == 1)
% 4. Stability guard with a finite admitted stiffness: an estimate that is not available yet (NaN, as the online estimator
%    gives at the start of a test) does not latch; an estimate above the limit, or one lost again, latches and dd is held.
mr = prepare_hs_multirate(hs, dt, n_sub, 2, 8, 1, 1e7);
n = numel(fm); kh = nan(n, 1); kh(12001:end) = 5e6;      % the record is quiet before sample 10200
[dda, ~, sta] = replay_hs_multirate(mr, fm, kh); dd0 = replay_hs_multirate(mr, fm, 0);
kh(15001:end) = 2e7; [ddb, ~, stb] = replay_hs_multirate(mr, fm, kh);
kh(15001:end) = NaN; [ddc, ~, stc] = replay_hs_multirate(mr, fm, kh);
held = @(d) find(diff(d(15001:end)) ~= 0, 1, 'last');           % last change of dd after sample 15000
fprintf('guard test: no estimate, then below the limit: ok = %d, dd unchanged: %d; then above the limit: ok = %d, dd held after %d samples; estimate lost: ok = %d, dd held after %d samples\n', ...
    sta.ok, isequal(dda, dd0), stb.ok, held(ddb), stc.ok, held(ddc));
assert(sta.ok == 1 && isequal(dda, dd0) && stb.ok == 0 && stc.ok == 0 && held(ddb) <= 2*(mr.guard_count + 4) && held(ddc) <= 2*(mr.guard_count + 4))
out = [];
fprintf('%6s %5s %11s | %-37s | %-30s | %s\n', 'period', 'iter.', 'max periods', 'dd against single rate [mm]: max, rms', 'share of solves by coarse step', 'active-set iterations: max');
for set = [2 4 8 2 4; 1 1 1 2 2]
    mr = prepare_hs_multirate(hs, dt, n_sub, set(1), 8, set(2), Inf);
    [dd, pubs, st] = replay_hs_multirate(mr, fm, 0);
    done = [true; diff(pubs(:, 3*nf+2)) > 0];        % solver samples at which a solve finished
    steps = pubs(done, 3*nf+4); steps = steps(steps > 0);
    share = accumarray(steps, 1)'/numel(steps);
    r = struct('period', set(1), 'iterations', set(2), 'max_diff', max(abs(dd - dd1)), 'rms_diff', rms(dd - dd1), 'rms_dd', rms(dd1), ...
        'share', share, 'max_iterations', max(pubs(:, 3*nf+5)), 'ok', st.ok, 'dd', dd);
    out = [out; r]; %#ok<AGROW>
    fprintf('%6d %5d %11d | %9.3f, %7.4f (rms of dd %5.3f)    | %-30s | %d (ok = %d)\n', set(1), set(2), 8, r.max_diff, r.rms_diff, r.rms_dd, ...
        sprintf('%.3f ', share), r.max_iterations, st.ok);
end
end
