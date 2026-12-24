%% CHECK THE DUAL-RATE TOOLS (tests 14a to 14d, 16a, 16b, 17a, 17c)
% Run once after updating the branch (R2020b or later), after
% check_robin_tools.m. No target and no Simulink model are needed.
% 1) hs_multirate_interface and hs_multirate_solve against the implementation
%    of the simulations (stored u_N, conventional and Robin-Dirichlet coupling).
% 2) check_hs_multirate: against the single-rate solver step_HS_nonlinear and the
%    single-rate R-D block, pause, and every stop condition (codes 1 to 6).
%    Adaptive law of tests 14a and 14b: the same K_R as the single-rate R-D block at
%    every sample, and a dual-rate u_N close to the single-rate one.
%    Tests 16a, 16b, 17a and 17c: K_R and the compensator weight of the simulation at every
%    sample, and the blended filter against filter().
% 3) The settings refuse unknown tests and tests without go or timing files; the
%    go decision and the timing verdict give the expected results.
clear
script_dir = fileparts(mfilename('fullpath'));
project_root = fileparts(fileparts(script_dir));
addpath(project_root);
addpaths();
addpath(fullfile(fileparts(project_root), '.codex', 'verification', 'hs_multirate'));

%% 1) Stored response of the simulation code
ref = load(fullfile(project_root, 'saved_results', 'dual_rate_reference', 'sp5_conv_20261130_1701.mat'));
fem = loadFemDefinition(project_root, false, fullfile(project_root, 'saved_results', 'fem', 'fem_sp5_g1_roller.mat'));
hs = build_hs_model(fem, 'el_centro', 0.25, 1, 1, project_root);
hs.hinge_strength = 0.1;
prm = struct('external_K', true, 'adapt_K', false, 'K_min', 0, 'K_max', 1e7, 'guard_mm', Inf, 'osc_mm', Inf, 'osc_share', 0.5);
for elements = [1 4]
    mr = prepare_hs_multirate(hs, 1/2048, elements, 4, 4, 1, Inf);
    [u1, pubs, s1, ~, ~, frames] = replay_hs_multirate(mr, ref.fm, 0, [], ref.dm, 0*ref.k_ext, prm);
    p = frames(:, size(mr.K, 1)+1:end);           % plastic rotations of the hinge plot
    assert(any(p(:)) && max(abs(p*mr.cp' - pubs(:, 3*mr.n_floor + 1))) < 1e-12)
    [u2, ~, s2] = replay_hs_multirate(mr, ref.fm, 0, [], ref.dm, ref.k_ext, prm);
    e = [max(abs(u1 - ref.un_conv)), max(abs(u2 - ref.un_rd))];
    fprintf('%d element(s) per member against the simulation code: %.1e mm conventional, %.1e mm Robin-Dirichlet\n', elements, e)
    assert(all(e < 1e-6) && s1.ok == 1 && s2.ok == 1)
end

%% 2) Single-rate solver, single-rate R-D block, pause and stop conditions
check_hs_multirate(hs, ref.fm, 1);

%% Adaptive law (robin_source 0) against the single-rate R-D block, elastic frame
hs.robin_override = struct('eta_M', 0, 'eta_C', 0, 'eta_K', 1, 'adapt_M', false, 'adapt_K', true, ...
    'K_cal', 8121605.67076872, 'K_min', 0, 'K_max', 8676929.13543667, 'M0', 29.30144918, 'M_phys', [19.04594197 39.55695640]);
he = hs; he.hinge_strength = 1; he.ag = 0*he.ag;       % ground motion off: the start of the records differs by one period
law = step_HS_robin('params', he, 1/2048, struct('mass', 29.3, 'damping', 2046, 'stiffness', 8.12e6), hs.robin_override);
n = numel(ref.dm); am = gradient(gradient(ref.dm))*2048^2/1000; k_ext = zeros(n, 1); K_1 = k_ext; u_1 = k_ext;
clear robin_adaptive_stiffness hybrid_simulation_robin_runtime
for k = 1:n
    k_ext(k) = robin_adaptive_stiffness(ref.fm(k), ref.dm(k)/1000, am(k), 30, 0, law);
    [u_1(k), st] = hybrid_simulation_robin_runtime(ref.fm(k), ref.dm(k)/1000, am(k), 30, 0, law, he.time, he.ag, 1);
    K_1(k) = st.K_R;
end
clear robin_adaptive_stiffness hybrid_simulation_robin_runtime
[u_4, ~, ~, ~, K_4] = replay_hs_multirate(prepare_hs_multirate(he, 1/2048, 1, 4, 4, 1, Inf), ref.fm, 0, [], ref.dm, k_ext, law);
fprintf('adaptive law: K_R %.2f to %.2f kN/mm, difference to the single-rate block %.1e N/m; u_N differs by %.2f %% RMS\n', ...
    min(K_1)/1e6, max(K_1)/1e6, max(abs(K_4 - K_1)), 100*norm(u_4 - u_1)/norm(u_1))
assert(max(abs(K_4 - K_1)) < 1e-3 && min(K_1) < 0.9*max(K_1) && norm(u_4 - u_1) < 0.03*norm(u_1))

%% Tests 16a and 16b against the simulation (MTS_RTHS/trail17/weight_rule.py reference)
ev = load(fullfile(project_root, 'saved_results', 'dual_rate_reference', 'events_16b.mat'));
law.K_event = 0.1;
comp = struct('enable', 1, 'K0', 6788110.2354237965, 'weight', 0.5, 'ramp', 0.1);
[num, den] = derivative_compensator(1/2048);
assert(max(abs([num - ev.num, den - ev.den])) < 1e-9 && abs(sum(num)/sum(den) - 1) < 1e-9 && all(abs(roots(den)) < 1))
n = numel(ev.fm); K_1 = zeros(n, 1); g_1 = K_1; y_1 = K_1; y_0 = K_1;
clear robin_adaptive_stiffness compensator_weight feedforward_blend
for k = 1:n
    K_1(k) = robin_adaptive_stiffness(ev.fm(k), ev.um(k)/1000, ev.am(k), NaN, 0, law);
    g_1(k) = compensator_weight(K_1(k), 0, comp, 1/2048);
    y_1(k) = feedforward_blend(ev.un(k), g_1(k), num, den);
end
clear compensator_weight feedforward_blend
off = comp; off.enable = 0;
for k = 1:n, y_0(k) = feedforward_blend(ev.un(k), compensator_weight(0, 0, off, 1/2048), num, den); end
clear robin_adaptive_stiffness compensator_weight feedforward_blend
y = ev.un + g_1.*(filter(num, den, ev.un) - ev.un);
updates = nnz(diff(K_1));
fprintf('tests 16a, 16b: %d updates of K_R, difference to the simulation %.1e N/m, gamma %.1e, filter %.1e mm\n', ...
    updates, max(abs(K_1 - ev.K_R)), max(abs(g_1 - ev.gamma)), max(abs(y_1 - y)))
assert(max(abs(K_1 - ev.K_R)) < 1e-3 && max(abs(g_1 - ev.gamma)) < 1e-9 && max(abs(y_1 - y)) < 1e-6)
assert(updates > 2 && max(g_1) == 0.5 && any(diff(g_1) < 0) && isequal(y_0, ev.un), 'The reference must contain updates and a reduction of gamma, and a gamma of 0 must pass the command.')

%% 3) Settings, go decision and timing verdict
folder = tempname;
mkdir(folder);
cleanup = onCleanup(@() rmdir(folder, 's'));
s = dual_rate_settings(hs, 'timing', folder);
assert(s.command_gain == 0 && isinf(s.guard_mm) && s.dual_rate_elements == 4 && s.robin_source == 0 && s.compensator_switched)
refused = @(test) isRefused(@() dual_rate_settings(hs, test, folder));
assert(refused('14e') && refused('14a'), 'An unknown test, or a test without a go decision, must be refused.')
r = dual_rate_go(7.5, 28, folder);
assert(isequal(r.tests, {'14a', '14b', '14c', '14d', '16a', '16b', '17a', '17c'}) && refused('14a'), 'A test without a timing check must be refused.')
period = [1 4 8]/2048;
run = struct('stopped', '', 'trip', 0, 'coarse_step', [0; 1; 2; 1], 'seconds', 130, 'duration', 130);
name = {'base rate', 'solver', 'estimator'};
r = timingVerdict(0.6*period, period, [0.7 0.7 0.85], name, run);
assert(r.pass)
[r.elements, r.datenum] = deal(1, now);
save(fullfile(folder, 'saved_results', 'dual_rate', 'timing.mat'), 'r')
assert(refused('14a') && refused('14d'), 'A timing check without the adaptive law must be refused.')
bad = {false, now; true, now + 1; true, now - 1};  % without the law, from the future, too old
for k = 1:3
    [r.adaptive_law, r.datenum] = bad{k, :};
    save(fullfile(folder, 'saved_results', 'dual_rate', 'timing.mat'), 'r')
    assert(refused('14a'))
end
[r.adaptive_law, r.datenum] = deal(true, now);
save(fullfile(folder, 'saved_results', 'dual_rate', 'timing.mat'), 'r')
s = dual_rate_settings(hs, '14b', folder);
assert(s.dual_rate_elements == 1 && s.robin_source == 0 && s.command_gain == 1 && s.guard_mm == 2.5)
s = dual_rate_settings(hs, '14d', folder);
assert(s.robin_source == -1 && s.command_gain == 1 && s.hinge_strength == 1)
s = dual_rate_settings(hs, '14a', folder);
assert(s.robin_override.K_event == 0 && ~s.compensator_switched)
s = dual_rate_settings(hs, '16a', folder);
assert(s.robin_override.K_event == 0.1 && ~s.feedforward && s.robin_source == 0 && s.intensity_factor == 0.25)
s = dual_rate_settings(hs, '17a', folder);
assert(s.robin_override.K_event == 0.1 && ~s.feedforward && ~s.compensator_switched && s.robin_source == 0 ...
    && s.hinge_strength == 0.1 && s.intensity_factor == 0.25 && s.command_gain == 1)
s = dual_rate_settings(hs, '17c', folder);
assert(s.robin_override.K_event == 0.1 && s.feedforward && s.compensator_switched && s.robin_source == 0 ...
    && s.hinge_strength == 0.1 && s.intensity_factor == 0.25 && s.command_gain == 1)
s = dual_rate_settings(hs, '16b', folder);
assert(s.robin_override.K_event == 0.1 && s.feedforward && s.compensator_switched && s.intensity_factor == 0.25)
% Runs that must fail (output suppressed, so that no FAIL is printed here)
bad = {struct('stopped', 'Overload'), struct('trip', 5), struct('coarse_step', [0; 1; 1]), struct('seconds', 60)};
for k = 1:numel(bad)
    q = run; f = fieldnames(bad{k}); q.(f{1}) = bad{k}.(f{1});
    [~, r] = evalc('timingVerdict(0.6*period, period, [0.7 0.7 0.85], name, q)');
    assert(~r.pass)
end
[~, r] = evalc('timingVerdict([0.6 0.75 0.6].*period, period, [0.7 0.7 0.85], name, run)'); assert(~r.pass)
[~, r] = evalc('timingVerdict([0.6 0 0.6].*period, period, [0.7 0.7 0.85], name, run)'); assert(~r.pass)
other = hs; other.robin_override.K_cal = 6.97e6;
assert(isRefused(@() dual_rate_settings(other, '14a', folder)), 'Another adaptive law must be refused.')
for v = {[6.79 45.5], [9 28], [6.5 28]}       % too heavy, too stiff, too soft
    [~, r] = evalc('dual_rate_go(v{1}(1), v{1}(2), folder)');
    assert(isempty(r.tests) && refused('14d'))
end
disp('All dual-rate checks passed.')

function tf = isRefused(f)
tf = false;
try, f(); catch, tf = true; end
end
