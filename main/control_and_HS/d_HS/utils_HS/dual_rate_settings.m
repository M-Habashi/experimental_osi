function hs = dual_rate_settings(hs, test, project_folder)
%DUAL_RATE_SETTINGS Complete settings of the dual-rate tests; nothing else is admitted.
%   timing, timing1: execution time without actuator motion (hydraulics OFF),
%                    with 4 elements or 1 element per member; adaptive law and compensator on
%   14a: adaptive Robin-Dirichlet, frame as designed (no hinge yields)
%   14b: adaptive Robin-Dirichlet, hinge strength 0.1 (hinges yield, longer solves)
%   14c: conventional coupling, hinge strength 0.1
%   14d: conventional coupling, frame as designed
%   16a: 14a with the event-triggered update of the Robin stiffness (K_event = 0.1)
%   16b: 16a with the feedforward compensator, weight from the Robin stiffness (at most 0.5)
%   17a: 14b with the event-triggered update of 16a (events of the frame and of the specimen)
%   17c: 17a with the compensator of 16b (all three kinds of events, fixed periods of the estimator)
% Tests 14a, 14b, 16a, 16b, 17a and 17c use the adaptive law of test 4 (robin_source 0, robin_override of
% main_ColumnSetup.m: regularized affine fit of the nonlinear R-D paper). The network
% in the estimator file is skipped: it takes 94 % of the 256 Hz period.
% Every field that affects the loop is overwritten, so only the simulated
% combinations can run. All tests need the files of today written by
% dual_rate_go and dual_rate_timing_check, and use the mesh that passed.
names = {'timing', 'timing1', '14a', '14b', '14c', '14d', '16a', '16b', '17a', '17c'};
k = find(strcmp(test, names));
assert(numel(k) == 1, 'Unknown dual-rate test ''%s''. Use one of: %s.', test, strjoin(names, ', '))
source = [0 0 0 0 -1 -1 0 0 0 0];               % the timing check runs the adaptive law too
strength = [0.05 0.05 1 0.1 0.1 1 1 1 0.1 0.1];
switched = any(k == [1 2 8 10]);                % the timing check runs the compensator too
fixed = struct('earthquake_type', 'el_centro', 'intensity_factor', 0.25, ...
    'motion_end_s', Inf, 'time_scale_factor', 1, 'command_gain', 1, 'force_sign', 1, ...
    'structural_model', 'bilinear_hinges', 'robin_enable', 1, 'robin_pretest_file', '', ...
    'robin_source', source(k), 'robin_estimator_file', 'sp5_g2.mat', 'guard_mm', 2.5, ...
    'osc_mm', 0.12, 'delay_cmd_ms', 0, 'delay_ref_ms', 0, 'feedforward', switched, ...
    'compensator_switched', switched, ...
    'dual_rate', 1, 'dual_rate_test', test, 'dual_rate_period', 4, ...
    'dual_rate_elements', 4, 'hinge_strength', strength(k));
fixed.fem_file = fullfile(project_folder, 'saved_results', 'fem', 'fem_sp5_g1_roller.mat');
fixed.phase_lead_file = fullfile(project_folder, 'saved_results', 'phase_lead', 'pl_sp4_codesign.mat');
if k <= 2
    % The gap grows because the actuator does not move: guard off, command gain 0.
    fixed.command_gain = 0;
    [fixed.guard_mm, fixed.osc_mm] = deal(Inf);
    if k == 2, fixed.dual_rate_elements = 1; end
else
    folder = fullfile(project_folder, 'saved_results', 'dual_rate');
    go = readToday(fullfile(folder, 'go.mat'), 'dual_rate_go');
    assert(any(strcmp(test, go.tests)), 'Test %s: NO-GO for k0 = %.2f kN/mm and m = %.1f kg.', ...
        test, go.k0/1e6, go.mass)
    timing = readToday(fullfile(folder, 'timing.mat'), 'the timing check');
    assert(timing.pass, 'The last timing check did not pass.')
    assert(isfield(timing, 'adaptive_law') && timing.adaptive_law, 'The timing check did not run the adaptive law: install the dual-rate model again and repeat it.')
    fixed.dual_rate_elements = timing.elements;
    if source(k) == 0
        law = hs.robin_override;
        assert(abs(law.K_cal - 8121605.67) < 1 && abs(law.K_max - 8676929.14) < 1 && law.K_min == 0 ...
            && law.adapt_K && ~law.adapt_M && law.eta_M == 0 && law.eta_C == 0 && law.eta_K == 1, ...
            'robin_override is not the adaptive law of test 4, which was simulated.')
        fixed.robin_override = setfield(law, 'K_event', 0.1*(k >= 7)); %#ok<SFLD>
    end
end
for f = fieldnames(fixed)', hs.(f{1}) = fixed.(f{1}); end
fprintf('Dual-rate test %s: robin_source %d, hinge strength %.2f, %d element(s) per member, period %d samples\n', ...
    test, hs.robin_source, hs.hinge_strength, hs.dual_rate_elements, hs.dual_rate_period)
end

function r = readToday(file, name)
assert(isfile(file), 'Run %s first (%s is missing).', name, file)
S = load(file, 'r');
r = S.r;
age = now - r.datenum;
assert(age >= 0 && age < 0.75, 'The result of %s is older than 18 hours or has a future date: run it again.', name)
end
