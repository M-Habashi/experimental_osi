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
% 4. Stiffness guard of the solver: no estimate, or one below the limit, changes nothing; one above the limit trips after
%    eight coarse steps, one that is lost does not (condition 3 of the interface task).
mr = prepare_hs_multirate(hs, dt, n_sub, 2, 8, 1, 1e7);
n = numel(fm); kh = nan(n, 1); kh(12001:end) = 5e6;
[dda, ~, sta] = replay_hs_multirate(mr, fm, kh); dd0 = replay_hs_multirate(mr, fm, 0);
kh(15001:end) = NaN; [ddc, ~, stc] = replay_hs_multirate(mr, fm, kh);
kh(15001:end) = 2e7; [ddb, ~, stb] = replay_hs_multirate(mr, fm, kh);
held = find(diff(ddb(15001:end)) ~= 0, 1, 'last');                % last change of dd after sample 15000
fprintf('stiffness guard: no or a small estimate: ok = %d and %d; above the limit: ok = %d, dd held after %d samples\n', sta.ok, stc.ok, stb.ok, held);
assert(sta.ok == 1 && stc.ok == 1 && isequal(dda, dd0) && isequal(ddc, dd0) && stb.ok == -4)
% 5. Robin-Dirichlet term (implicit). Exact: the replay with K_R equals a conventional replay with the interface force
%    fm + K_R*(u_N - dm). Against the single-rate block step_HS_robin on the elastic frame: the difference stays that of the
%    dual-rate integration without the Robin term.
prm = struct('external_K', true, 'adapt_K', false, 'K_min', 0, 'K_max', 1e7, 'guard_mm', Inf, 'osc_mm', Inf, 'osc_share', 0.5);
K = 5e6; kx = K*ones(n, 1); dm = 0.9*[zeros(50, 1); dd1(1:end-50)];       % measured displacement: smaller and 24 ms late
mr = prepare_hs_multirate(hs, dt, n_sub, 4, 4, 1, Inf);
[ddr, ~, sr, tr, KR] = replay_hs_multirate(mr, fm, 0, [], dm, kx, prm);
ddx = replay_hs_multirate(mr, fm + KR0(KR).*(ddr - dm)/1000, 0);
fprintf('Robin term: against the equivalent interface force %.1e mm (peak %.2f mm), ok = %d\n', max(abs(ddr - ddx)), max(abs(ddr)), sr.ok);
assert(max(abs(ddr - ddx)) < 1e-8 && sr.ok == 1 && ~any(tr))
he = hs; he.hinge_strength = 1; mre = prepare_hs_multirate(he, dt, n_sub, 4, 4, 1, Inf);
ps = step_HS_robin('params', he, dt, struct('mass', 45, 'damping', 1e3, 'stiffness', K), struct('external_K', true, ...
    'adapt_K', false, 'eta_M', 0, 'eta_C', 0, 'eta_K', 0, 'K_min', 0, 'K_max', 1e7));
e = zeros(1, 2);
for c = 1:2
    kc = kx*(c - 1); sb = step_HS_robin('state', ps); d1 = zeros(n, 1); tau = 0;
    for k = 2:n
        tau = tau + dt/he.time_scale_factor;
        [d1(k), sb] = step_HS_robin(fm(k), dm(k)/1000, 0, 0, interp1(he.time, he.ag, tau, 'linear', 0), NaN, sb, ps, kc(k));
    end
    e(c) = rms(replay_hs_multirate(mre, fm, 0, [], dm, kc, prm) - d1);
end
fprintf('against step_HS_robin, elastic frame: rms difference %.4f mm with the Robin term, %.4f mm without (rms %.3f mm)\n', e(2), e(1), rms(d1));
assert(all(e < 0.02*rms(d1)))
% 6. Guard: same codes at the same samples as hybrid_simulation_robin_runtime for a prescribed motion of dm and dd = 0
%    (no force, no ground motion), and code 4 when the solver fails.
hz = hs; hz.ag = 0*hz.ag; mz = prepare_hs_multirate(hz, dt, n_sub, 4, 4, 1, Inf);
pg = ps; pg.guard_mm = 2.5; pg.osc_mm = 0.12; m = 6144; tt = (1:m)'*dt;
amp = [0.5 0.5 0.5 3]; rate = [2.4 8 2.4 2.4]; kg = [5e6 5e6 NaN 5e6]; codes = zeros(2, 4); at = codes;
for c = 1:4
    d = amp(c)*sin(2*pi*rate(c)*tt); clear hybrid_simulation_robin_runtime
    tb = zeros(m, 1);
    pc = pg; pc.K_max = 0;                                      % no Robin force: dd stays 0 in both
    for k = 1:m, [~, ~, tb(k)] = hybrid_simulation_robin_runtime(0, d(k)/1000, 0, NaN, 0, pc, hz.time, hz.ag, 1, kg(c)); end
    [~, ~, ~, tm] = replay_hs_multirate(mz, zeros(m, 1), 0, [], d, kg(c)*ones(m, 1), pc);
    codes(:, c) = [tb(end); tm(end)]; at(:, c) = [sum(tb == 0); sum(tm == 0)];
end
clear hybrid_simulation_robin_runtime
assert(isequal(codes, [1; 1]*[0 2 3 1]) && isequal(at(1, :), at(2, :)))
fprintf('guard codes %s, at the samples of the single-rate block: %s\n', mat2str(codes(2, :)), mat2str(at(2, :)));
% Failures of the solver, each forced: 4 stiffness, 5 no convergence (one iteration, one period), 6 coarse step too long.
base = prepare_hs_multirate(hs, dt, n_sub, 4, 4, 1, Inf); ok3 = zeros(1, 3); hold3 = ok3;
for c = 1:3
    mg = base; kh = 0;
    if c == 1, mg.k_adm(:) = 5e6; kh = 1e7; end
    if c == 2, mg.Mp = 1e-3*mg.Mp; end
    if c == 3, mg.max_periods = 0; end
    [df, ~, ~, tf] = replay_hs_multirate(mg, fm, kh, [], dm, kx, prm); i4 = find(tf, 1);
    ok3(c) = tf(end); hold3(c) = all(df(i4:end) == df(max(i4 - 1, 1)));
end
fprintf('solver failures: codes %s, dd held: %s\n', mat2str(ok3), mat2str(hold3));
assert(isequal(ok3, [4 5 6]) && all(hold3))
% Measured force or displacement not finite: code 7 in the same sample, dd held and finite, in both models, also during a pause.
for c = 1:4
    f7 = fm(1:200); d7 = dm(1:200); p7 = zeros(200, 1); tb = p7; db = p7;
    if c == 1, f7(100) = NaN; elseif c == 2, d7(100) = NaN; elseif c == 3, f7(100) = Inf; else, f7(100) = NaN; p7(90:110) = 1; end
    [df, ~, ~, tf] = replay_hs_multirate(base, f7, 0, p7, d7, kx(1:200), prm);
    clear hybrid_simulation_robin_runtime
    for k = 1:200, [db(k), ~, tb(k)] = hybrid_simulation_robin_runtime(f7(k), d7(k)/1000, 0, NaN, p7(k), ps, hs.time, hs.ag, 1, K); end
    assert(isequal(find(tf, 1), 100) && tf(end) == 7 && all(df(100:end) == df(99)) && isequal(tf, tb) && all(isfinite(df)) && all(db(100:end) == db(99)) && all(isfinite(db)))
end
clear hybrid_simulation_robin_runtime
fprintf('signal not finite: code 7, dd held in both models\n');
% Precedence in one sample: gap and solver failure together give the lower code.
st = zeros(14, 1); st(3) = 5; pub = [zeros(3*base.n_floor+2, 1); -5; 0; 0]; pg.K_max = 1e7;
[~, ~, ~, st] = hs_multirate_interface(0, 0, pub, base, st, 0, K, pg); assert(st(7) == 1)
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

function k = KR0(KR)
% the Robin stiffness used in a sample: the value set in the sample before
k = [0; KR(1:end-1)];
end
