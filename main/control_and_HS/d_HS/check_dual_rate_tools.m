%% CHECK THE DUAL-RATE TOOLS (tests 14a to 14d)
% Run once after updating the branch (R2020b or later), after
% check_robin_tools.m. No target and no Simulink model are needed.
% 1) hs_multirate_interface and hs_multirate_solve against the implementation
%    of the simulations (stored u_N, conventional and Robin-Dirichlet coupling).
% 2) check_hs_multirate: against the single-rate solver step_HS_nonlinear and the
%    single-rate R-D block, pause, and every stop condition (codes 1 to 6).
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
prm = struct('external_K', true, 'K_min', 0, 'K_max', 1e7, 'guard_mm', Inf, 'osc_mm', Inf, 'osc_share', 0.5);
for elements = [1 4]
    mr = prepare_hs_multirate(hs, 1/2048, elements, 4, 4, 1, Inf);
    [u1, ~, s1] = replay_hs_multirate(mr, ref.fm, 0, [], ref.dm, 0*ref.k_ext, prm);
    [u2, ~, s2] = replay_hs_multirate(mr, ref.fm, 0, [], ref.dm, ref.k_ext, prm);
    e = [max(abs(u1 - ref.un_conv)), max(abs(u2 - ref.un_rd))];
    fprintf('%d element(s) per member against the simulation code: %.1e mm conventional, %.1e mm Robin-Dirichlet\n', elements, e)
    assert(all(e < 1e-6) && s1.ok == 1 && s2.ok == 1)
end

%% 2) Single-rate solver, single-rate R-D block, pause and stop conditions
check_hs_multirate(hs, ref.fm, 1);

%% 3) Settings, go decision and timing verdict
folder = tempname;
mkdir(folder);
cleanup = onCleanup(@() rmdir(folder, 's'));
s = dual_rate_settings(hs, 'timing', folder);
assert(s.command_gain == 0 && isinf(s.guard_mm) && s.dual_rate_elements == 4)
refused = @(test) isRefused(@() dual_rate_settings(hs, test, folder));
assert(refused('14e') && refused('14a'), 'An unknown test, or a test without a go decision, must be refused.')
r = dual_rate_go(7.5, 28, folder);
assert(isequal(r.tests, {'14a', '14b', '14c', '14d'}) && refused('14a'), 'A test without a timing check must be refused.')
period = [1 4 8]/2048;
run = struct('stopped', '', 'trip', 0, 'long_solves', 9, 'seconds', 130, 'duration', 130);
name = {'base rate', 'solver', 'estimator'};
r = timingVerdict(0.6*period, period, [0.7 0.7 0.85], name, run);
assert(r.pass)
[r.elements, r.datenum] = deal(1, now);
save(fullfile(folder, 'saved_results', 'dual_rate', 'timing.mat'), 'r')
s = dual_rate_settings(hs, '14b', folder);
assert(s.dual_rate_elements == 1 && s.robin_source == 1 && s.command_gain == 1 && s.guard_mm == 2.5)
s = dual_rate_settings(hs, '14d', folder);
assert(s.robin_source == -1 && s.command_gain == 1 && s.hinge_strength == 1)
% Runs that must fail (output suppressed, so that no FAIL is printed here)
bad = {struct('stopped', 'Overload'), struct('trip', 5), struct('long_solves', 0), struct('seconds', 60)};
for k = 1:numel(bad)
    q = run; f = fieldnames(bad{k}); q.(f{1}) = bad{k}.(f{1});
    [~, r] = evalc('timingVerdict(0.6*period, period, [0.7 0.7 0.85], name, q)');
    assert(~r.pass)
end
[~, r] = evalc('timingVerdict([0.6 0.75 0.6].*period, period, [0.7 0.7 0.85], name, run)'); assert(~r.pass)
[~, r] = evalc('timingVerdict([0.6 0 0.6].*period, period, [0.7 0.7 0.85], name, run)'); assert(~r.pass)
for v = {[6.79 45.5], [9 28]}                  % too heavy, too stiff
    [~, r] = evalc('dual_rate_go(v{1}(1), v{1}(2), folder)');
    assert(isempty(r.tests) && refused('14d'))
end
disp('All dual-rate checks passed.')

function tf = isRefused(f)
tf = false;
try, f(); catch, tf = true; end
end
