%% Script Header (Read First)

%% Units
% Inputs and stored raw outputs use: t/dt [s], fs [Hz], dd/dc/dm [mm],
% fm [N], and am [g]. Online estimates are m_hat [kg], c_hat [N*s/m],
% and k_hat [N/m]. Convert raw data to SI only for physical calculations;
% raw displacement and acceleration visualizations remain in mm and g.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%              ***  Simulation Tool for ColumnSetup ***                   %
%                     MATLAB/SIMULINK Version R2020b                      %
%            ===============================================              %
%                                                                         %
%              IISL, Purdue University, West Lafayette, IN                %
%                                                                         %
%              Coded by:           Mohamed Gomaa                          %
%                                  Edwin Patino                           %
%                                  Tao Zhang                              %
%                                                                         %
%              Supervised by:      Shirley J. Dyke                        %
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% Note Board
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% 1. Purpose: This script supports the first step of the ColumnSetup
% testing
% Goals:
% 1. Calibrate the Speedgoat command and measurement signals.
% 2. Collect the data needed to identify the system dynamics.
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%% If this is a new setup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% If this is a new setup, make sure to adjust the following:
% 1. All calibration factors (v2d, v2f, v2a, correction factor)
% 2. The channels (Here in the script only, Simulink will adjust
% automatically)
% 3. Saturation limits
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Preparing the Workspace
clear; close all
addpaths();
projectFolder = fileparts(mfilename('fullpath'));

disp('===============================================================')
disp('                         Column Setup                          ')
disp('                        Simulation Tool                        ')
disp('===============================================================')

%% Test Inputs
test_type = 'sp5_test10_conv_repeat';
testname = test_type;

%% Hybrid Simulation Parameters
% SP5 test 10 (repeat of test 3): conventional RTHS, El Centro x 0.25, gain 1.
% Tests 14a to 14d, 15, 16a, 16b, 17a and 17c: answer their name at the prompt below; nothing is edited here.
% Settings of the other tests: docs/procedure/SP5_tests_20261222.md, section 4.
hs = struct( ...
    'fem_file', fullfile(projectFolder, 'saved_results', ...
    'fem', 'fem_sp5_g1_roller.mat'), ...
    'exp_tf_file', fullfile(projectFolder, 'saved_results', ...
    'exp_tf', 'tf_sp4_20261116_130910.mat'), ...
    'phase_lead_file', fullfile(projectFolder, 'saved_results', ...
    'phase_lead', 'pl_sp4_codesign.mat'), ... % Includes the 28 Hz band-stop.
    'earthquake_type', 'el_centro', ... % Field name in input_signals/earthquakes.mat.
    'intensity_factor', 0.25, ...  % Earthquake acceleration multiplier.
    'motion_end_s', Inf, ...       % ground motion is zero after this record time [s] (test 13: 15).
    'time_scale_factor', 1.0, ...  % >1 stretches earthquake time; dt is unchanged.
    'command_gain', 1.0, ...      % Gain 2 is not shown to be stable for this specimen.
    'force_sign', 1.0, ...         % Use -1 only if force calibration requires it.
    'structural_model', 'linear', ... % 'linear' or 'bilinear_hinges'.
    'robin_enable', 1, ...         % 1 = Robin-Dirichlet HS block (step_HS_robin).
    'robin_specimen_file', 'sp4.mat', ...
    ... % Adaptive law designed from test 1 of 22 Dec (design_robin_adaptive, gain 1); it overrides the specimen file.
    'robin_override', struct('eta_M', 0, 'eta_C', 0, 'eta_K', 1, ...
    'adapt_M', false, 'adapt_K', true, 'K_cal', 8121605.67076872, ...
    'K_min', 0, 'K_max', 8676929.13543667, 'M0', 29.30144918, ...
    'C0', 2045.86269540, 'M_bounds', [29.30144918 29.30144918], ...
    'M_phys', [19.04594197 39.55695640]), ...
    ... % Robin operator designed from a pretest (design_robin_fixed/adaptive).
    ... % The pretest is a white-noise test on dd with the specimen attached;
    ... % exp_tf_file must then be the sys_id model fitted to that pretest.
    'robin_pretest_file', '', ...  % '' keeps robin_override.
    'robin_pretest_window', [], ... % [t0 t1] s of its stationary part; [] = all.
    'robin_pretest_gain', 1.0, ... % Command gain during the pretest.
    'robin_design', 'adaptive', ... % 'fixed' or 'adaptive' designed operator.
    'robin_ratio', [], ...         % Sweep case (design_robin_sweep): K_R/k0 of 'fixed'
    ...                            % (0 = conventional) or K_cal*eta_K/k0 of 'adaptive';
    ...                            % [] = the designed operator.
    ... % Robin stiffness: -1 = zero (conventional coupling, with the guard),
    ... % 0 = law of robin_override, 1 = least squares, 2 = Kalman filter,
    ... % 3 = interval-scaled 10 % quantile, 4 = flow mean. Needs robin_enable = 1.
    'robin_source', -1, ...
    'robin_estimator_file', 'sp5_g2.mat', ... % in saved_results/robin_estimator
    'guard_mm', 2.5, ...           % hold dd once |u_N - u_m| exceeds this [mm] (R-D block).
    'osc_mm', 0.12, ...            % hold dd if the RMS of u_m above 6 Hz exceeds this [mm] and half of the RMS of u_m.
    'delay_cmd_ms', 0, ...         % added delay on the actuator command
    'delay_ref_ms', 0, ...         % added delay on the reference; one of the two only
    'delay_max_ms', [4 20], ...    % largest admitted [command, reference] delay (SP5, gain 2)
    'feedforward', false, ...      % feedforward compensator (tests 16b and 17c, set by dual_rate_settings)
    'osi_gain_initial', 1.0, ...
    'osi_gain_min', 0.1, ...
    'target_outer_ncf', 0.4, ... % SOL_OSI regulated NCF target.
    ... % Canonical simplified V6 settings are defined once in sol_osi.m.
    'osi_branch_split_hz', [], ... % Used only if branch bands are empty.
    'osi_st_branch_hz', [2 10], ...
    'osi_residual_branch_hz', [30 80]);

hs.sol_osi_override = struct( ...
    'osi', struct('rho_detect', 1.35), ...
    'auth', struct());


% Dual-rate tests (docs/procedure/Dual_rate_tests_14.md). A name replaces the
% settings above by the simulated ones of that test. Enter keeps them (test 10). 15 keeps
% them too and names the record: white noise, signal_selector 3.
hs.dual_rate = 0;
dual_rate_test = strtrim(input( ...
    'Test (Enter = settings above, 15, timing, timing1, 14a, 14b, 14c, 14d, 16a, 16b, 17a, 17c): ', 's'));
if strcmp(dual_rate_test, '15')
    test_type = 'sp5_test15_id_g1';
    testname = test_type;
elseif ~isempty(dual_rate_test)
    hs = dual_rate_settings(hs, dual_rate_test, projectFolder);
    before = struct('t14b', '14a (within 5 % of test 4)', 't14c', '14a (within 5 % of test 4)', 't16a', '14a (within 5 % of test 4)', ...
        't17a', '14b and 16a', 't16b', '16a', 't17c', '17a and 16b');
    if isfield(before, ['t' dual_rate_test])
        assert(strcmp(strtrim(input(sprintf(['Were the results of %s checked and valid, and are the MTS limits of ' ...
            'Dual_rate_tests_14.md, section 3, set? Type YES: '], before.(['t' dual_rate_test])), 's')), 'YES'), 'Not confirmed: test %s is not set up.', dual_rate_test)
    end
    test_type = ['sp5_test' dual_rate_test '_dual_rate'];
    testname = test_type;
end


%% Simulation Parameters
   
% Sampling Variables
fs = 2048;                      % Sampling frequency [Hz]
dt = 1/fs;                      % Sampling period [s]
zero_alpha = dt/0.5;              % Adaptive measurement zeroing update gain
t_ending = 5;                   % Smooth-stop transition time [s]

% phase_lead used on the Hybrid Simulation numerical dd command.
[phase_lead_data, phase_lead_file, phase_lead_name] = ...
    load_saved_result_file(projectFolder, 'phase_lead', false, ...
    hs.phase_lead_file);
phase_lead_tf = phase_lead_data.phase_lead_tf;
if isfield(phase_lead_data, 'common_phase_lead_tf')
    phase_lead_tf = phase_lead_data.common_phase_lead_tf;
end
phase_lead_tf_discrete = c2d(phase_lead_tf, dt, 'tustin');
[phase_lead_num, phase_lead_den] = tfdata(phase_lead_tf_discrete, 'v');
phase_lead_num = phase_lead_num(:).';
phase_lead_den = phase_lead_den(:).';
pid_values = phase_lead_data.pid_values;
pid_override = input(sprintf([ ...
    'PID gains [P, I, D] = [%.6g, %.6g, %.6g]. ' ...
    'Press Enter to accept or enter [P I D]: '], ...
    pid_values.P, pid_values.I, pid_values.D));
pid_gain_source = 'phase_lead file';
if ~isempty(pid_override)
    validateattributes(pid_override, {'numeric'}, ...
        {'vector', 'numel', 3, 'real', 'finite'})
    pid_values.P = pid_override(1);
    pid_values.I = pid_override(2);
    pid_values.D = pid_override(3);
    pid_gain_source = 'user override';
end
pid_values.dt = dt;
pid_P = pid_values.P;
pid_I = pid_values.I;
pid_D = pid_values.D;
pid_N = pid_values.derivative_filter_N;
fprintf('phase_lead loaded: %s\n', phase_lead_file)
fprintf('PID gains used (%s): P = %.6g, I = %.6g, D = %.6g, N = %.6g\n', ...
    pid_gain_source, pid_P, pid_I, pid_D, pid_N)

% Conversion Factors
% Voltage to Engineering Units
v2d_gain        = 7.62;     % mm/volts  MTS/SG
v2d_const       = 0;                % mm
v2f_gain        = 4.448*1000;  % N/volts (1125.4109330128)
v2f_const       = 0;                % N
        v2a_gain        = -1000/510;         % g/volt, 510 mV/g
        v2a_const       = 0;                 % g
correction_gain = 1.013;     % This to address the minor change in input and output displacement calibration gain (should be close to 1)

% Hardware Channel Configuration
ch.am = 2;         % Acceleration measurement analog input
ch.dm = 3;         % Displacement measurement analog input
ch.fm = 4;         % Force measurement analog input
ch.dd = 5;         % Actuator command analog output
command_channel_selector = double((1:7)' == ch.dd);

% Saturation Limit
sat_limit = 70; % mm
                   
% Test File Name % IMPORTANT!
runStartTime = datetime('now');
timestampValue = runStartTime;
timestampValue.Format = 'yyyyMMdd_HHmm';
timestamp = char(timestampValue);
dateValue = runStartTime;
dateValue.Format = 'yyyyMMdd';
saveFolder = fullfile(projectFolder, 'saved_results', 'tests', char(dateValue));
file_name = fullfile(saveFolder, [timestamp '_' testname '.mat']);

% Make sure there is a folder named 'yyyymmdd'
% inside the 'saved_results/tests' folder
if ~exist(saveFolder, 'dir')
       mkdir(saveFolder)
       disp('A New Test Folder was created')
end

disp('Test File Name Created:')
disp(file_name)

%% Test Signal Parameters

% signal_selector is set below, before the model is opened. Other values: change it in Simulink.
tend = inf;

[hs.fem, hs.fem_file, hs.fem_name] = loadFemDefinition( ...
    projectFolder, false, hs.fem_file);
fem_num = hs.fem.num;
fem_ref = hs.fem.ref;
floor_dofs = fem_num.floor_dofs(:)';
interface_dof = fem_num.interface_dof;
K_num = fem_num.K;
K_ff = K_num(floor_dofs, floor_dofs);
K_fi = K_num(floor_dofs, interface_dof);
K_if = K_num(interface_dof, floor_dofs);
K_ii = K_num(interface_dof, interface_dof);

hs.n_floor = numel(floor_dofs);
hs.M = fem_num.M(floor_dofs, floor_dofs);
hs.K = K_ff - K_fi*(K_ii\K_if);
hs.K_if = K_if;
hs.K_ii = K_ii;
hs.force_to_floor = K_fi/K_ii;
hs.interface_from_floor = -K_ii\K_if;
hs.interface_from_force = -1/K_ii;
hs.ground_force_gain = -(hs.M*fem_num.influence(floor_dofs(:)));
[hs.C, hs.damping] = femDampingMatrix(fem_ref, hs.fem);
hs.damping_ratio = hs.damping.target_ratio;
earthquakes = load(fullfile(projectFolder, 'input_signals', ...
    'earthquakes.mat'), hs.earthquake_type);
earthquake = earthquakes.(hs.earthquake_type);
hs.time = earthquake(:, 1) - earthquake(1, 1);
hs.ag = hs.intensity_factor*earthquake(:, 2).*(hs.time < hs.motion_end_s);

hs_M = hs.M;
hs_C = hs.C;
hs_K = hs.K;
hs_K_if = hs.K_if;
hs_K_ii = hs.K_ii;
hs_force_to_floor = hs.force_to_floor;
hs_interface_from_floor = hs.interface_from_floor;
hs_interface_from_force = hs.interface_from_force;
hs_ground_force_gain = hs.ground_force_gain;
hs_time = hs.time;
hs_ag = hs.ag;
hs_time_scale_factor_codegen = hs.time_scale_factor;
hs_force_sign_codegen = hs.force_sign;
% Nonlinear numerical sub (numeric-only, compile-time constant); the
% Hybrid Simulation block runs it when hs_nl_enable is 1.
hs_nl = rmfield(prepare_hs_nonlinear(hs, dt, 'num'), {'kind', 'labels'});
hs_nl_enable = double(is_hs_nonlinear(hs) && ~hs.dual_rate);
hs_model = 'model_ColumnSetup_00';
if hs.dual_rate
    hs_model = 'model_ColumnSetup_dualrate';
    assert(isfile(fullfile(projectFolder, [hs_model '.slx'])), 'Run add_hs_multirate_block first.')
end

% Stiffness-only Robin operator. Without a pretest file, robin_override
% (eta_K times the specimen-file stiffness, adaptive in [0.3, 1.25] K_cal)
% is used as recorded. With hs.robin_pretest_file, the operator is designed
% from the pretest below (nonlinear R-D paper, design procedure).
% Use the physical SP4 calibration with the recording's SP3 roller FEM.
specimen_si = specimen_params_si(load(fullfile(projectFolder, ...
    'saved_results', 'specimens', hs.robin_specimen_file)));
hs_robin = step_HS_robin('params', hs, dt, specimen_si, hs.robin_override);
hs_robin_enable = hs.robin_enable;

% Estimator of the Robin stiffness, added delays and feedforward compensator.
robin_est = load(fullfile(projectFolder, 'saved_results', ...
    'robin_estimator', hs.robin_estimator_file));
hs_ff_num = [1 0];
hs_ff_den = [1 0];
% Tests 16b and 17c: weight of the compensator from the Robin stiffness, see compensator_weight.m.
hs_comp = struct('enable', double(hs.dual_rate && hs.compensator_switched), ...
    'K0', 1e6*robin_est.K0, 'weight', 0.5, 'ramp', 0.1);
if hs.feedforward
    assert(hs_comp.enable && hs.command_gain <= 1 && hs.delay_cmd_ms == 0 && hs.delay_ref_ms == 0, ...
        ['The compensator runs in dual-rate tests 16b and 17c and the timing check only. ' ...
        'Tests 11 and 12 used an earlier compensator and are withdrawn.'])
    [hs_ff_num, hs_ff_den] = derivative_compensator(dt);
end
robin_est = rmfield(robin_est, {'ff_num', 'ff_den'});
robin_est.network = double(~hs.dual_rate || hs.robin_source >= 3); % 3.7 of 3.9 ms on the target
assert(any(hs.robin_source == -1:4), 'hs.robin_source must be -1 to 4.')
assert(hs.robin_enable == 1, 'The guard acts in the R-D block only: set robin_enable = 1.')
assert(all([hs.delay_cmd_ms, hs.delay_ref_ms] >= 0) ...
    && all([hs.delay_cmd_ms, hs.delay_ref_ms] <= hs.delay_max_ms), ...
    'An added delay exceeds hs.delay_max_ms.')
assert(hs.delay_cmd_ms == 0 || hs.delay_ref_ms == 0, ...
    'Add a delay at one location only.')
if hs.dual_rate
    % Coarse steps of at most 16 samples, one active-set
    % iteration per solver period.
    k_limit = 1.5e6*robin_est.K0;                  % largest admitted stiffness [N/m]
    if hs.command_gain == 0, k_limit = Inf; end    % timing check: the actuator rests
    hs_mr = prepare_hs_multirate(hs, dt, hs.dual_rate_elements, hs.dual_rate_period, ...
        floor(16/hs.dual_rate_period), 1, k_limit);
end
hs_robin_source = hs.robin_source;
hs_delay_cmd_n = floor(1e-3*hs.delay_cmd_ms/dt); % never above the requested delay
hs_delay_ref_n = floor(1e-3*hs.delay_ref_ms/dt);

% SP5 rig: use its actuator model when the file is on this PC (it is not in git).
sp5_tf = fullfile(projectFolder, 'saved_results', 'exp_tf', 'tf_sp5_g1_20261130_164320.mat');
if ~contains(hs.exp_tf_file, 'sp5') && isfile(sp5_tf), hs.exp_tf_file = sp5_tf; end
sol_osi_setup = prepare_sol_osi_runtime(projectFolder, dt, hs, pid_values);
exp_tf_file = sol_osi_setup.exp_tf_file;
exp_tf_name = sol_osi_setup.exp_tf_name;
fprintf('exp_tf loaded: %s\n', exp_tf_file)

% Robin operator from the pretest: measured nominal state, force path of the
% exp_tf model, and the test's FEM, lead filter, and command gain.
if ~isempty(hs.robin_pretest_file)
    pretest = load_saved_result_file(projectFolder, 'tests', false, ...
        hs.robin_pretest_file);
    keep_pretest = true(size(pretest.t(:)));
    if ~isempty(hs.robin_pretest_window)
        keep_pretest = pretest.t(:) >= hs.robin_pretest_window(1) & ...
            pretest.t(:) <= hs.robin_pretest_window(2);
    end
    pretest_record = struct('dd', pretest.dd(keep_pretest), ...
        'dm', pretest.dm(keep_pretest), 'fm', pretest.fm(keep_pretest), ...
        't', pretest.t(keep_pretest), 'g_id', hs.robin_pretest_gain);
    exp_tf_model = load(exp_tf_file, 'parametric_identification');
    robin_ns = robin_nominal_state(pretest_record, ...
        exp_tf_model.parametric_identification.identified_params, hs_robin, ...
        struct('num', phase_lead_num, 'den', phase_lead_den), hs.command_gain);
    sweep_opts = struct('estimates', []);
    if ~isempty(hs.robin_ratio)
        [sweep_opts.ratios, sweep_opts.adaptive_ratios] = deal(hs.robin_ratio);
    end
    [robin_cases, robin_sweep] = design_robin_sweep(robin_ns, sweep_opts);
    robin_case = design_robin_sweep('pick', robin_cases, hs.robin_design, hs.robin_ratio);
    fprintf('Robin case of this test: %s\n', robin_case.name)
    hs.robin_override = robin_case.override;
    hs_robin = step_HS_robin('params', hs, dt, specimen_si, hs.robin_override);
end
if hs.robin_source ~= 0
    hs_robin.external_K = hs.robin_source > 0;
    hs_robin.adapt_K = false;
    K_R_range = [0 1.5];
    hs_robin.K_min = K_R_range(1)*1e6*robin_est.K0;
    hs_robin.K_max = K_R_range(2)*1e6*robin_est.K0;
    [hs_robin.eta_M, hs_robin.eta_C] = deal(0);
    hs_robin.eta_K = hs_robin.K_min/hs_robin.K_cal; % K_R = K_min until the first estimate
end
hs_robin.guard_mm = hs.guard_mm;
hs_robin.osc_mm = hs.osc_mm;
fprintf(['SOL_OSI setup: step %.3g s, target %.3g, initial %.3g, ' ...
    'minimum %.3g, publish delay %d ticks\n'], sol_osi_setup.cfg.step_s, ...
    sol_osi_setup.target_outer_ncf, sol_osi_setup.gain_initial, ...
    sol_osi_setup.gain_min, sol_osi_setup.publish_ticks)

%%% 1- Time history parameters
        run(fullfile(projectFolder, 'input_signals', 'sample_time_history.m'))
        tend_time_history = time_history(end, 1);

%%% 3- BLWN parameters
% amp_2_percentile is the filtered BLWN amplitude exceeded by
% exceed_percentile percent of the samples.
        amp_2_percentile = 0.3;
        exceed_percentile = 0.5;
        f1 = 5;  % cutoff frequency (MUST be changed in the Simulink filter designer)

%%% 4- Chirp parameters
        f_init = 0.001;
        f_final = 20;
        tend_chirp = 30;
            


%% Running the Simulation

disp('===============================================================')
disp('                         Test Started                          ')
disp('===============================================================')

% Type Simulink model name
model = hs_model;
% Clearing output variable
clear logsout

disp('Hybrid Simulation Setup:')
fprintf('  Earthquake type: %s\n', hs.earthquake_type)
fprintf('  Intensity factor: %.6g\n', hs.intensity_factor)
fprintf('  Earthquake duration: %.6g s\n', hs.time(end))
fprintf('  Time scale factor: %.6g\n', hs.time_scale_factor)
fprintf('  Command gain: %.6g\n', hs.command_gain)
[~, fem_name, fem_ext] = fileparts(hs.fem_file);
[~, phase_lead_name, phase_lead_ext] = fileparts(phase_lead_file);
[~, exp_tf_name, exp_tf_ext] = fileparts(exp_tf_file);
fprintf('  FEM file: %s\n', [fem_name fem_ext])
fprintf('  phase_lead file: %s\n', [phase_lead_name phase_lead_ext])
fprintf('  exp_tf file: %s\n', [exp_tf_name exp_tf_ext])
fprintf('  OSI target: %.6g, gain initial: %.6g, minimum factor: %.6g\n', ...
    sol_osi_setup.target_outer_ncf, sol_osi_setup.gain_initial, ...
    sol_osi_setup.gain_min)
fprintf('  PID controller: P = %.6g, I = %.6g, D = %.6g, N = %.6g\n', ...
    pid_P, pid_I, pid_D, pid_N)
fprintf(['  Robin-Dirichlet block: enable %d, L* = (%.4f M0, %.4f C0, ' ...
    '%.4f K0), adapt M/K = %d/%d\n'], hs_robin_enable, hs_robin.eta_M, ...
    hs_robin.eta_C, hs_robin.eta_K, hs_robin.adapt_M, hs_robin.adapt_K)
fprintf(['  Robin stiffness: K_cal = %.4g kN/mm, initial K_R = %.4g kN/mm, ' ...
    'adaptive range [%.4g, %.4g] kN/mm\n'], hs_robin.K_cal/1e6, ...
    hs_robin.eta_K*hs_robin.K_cal/1e6, hs_robin.K_min/1e6, hs_robin.K_max/1e6)
fprintf(['  Robin source %d, guard %.3g mm, added delay %d (command) / %d ' ...
    '(reference) steps, compensator %d\n'], hs_robin_source, ...
    hs_robin.guard_mm, hs_delay_cmd_n, hs_delay_ref_n, hs.feedforward)
if ~contains(exp_tf_name, 'sp5')
    warning('exp_tf_file is %s, not a model of the SP5 rig. Keep the OSI gain off.', exp_tf_name)
end
continue_prompt = sprintf(['Continue and open Simulink? ' ...
    '(OSI minimum factor %.6g) (y/n): '], sol_osi_setup.gain_min);
continue_response = lower(strtrim(input(continue_prompt, 's')));
if ~strcmp(continue_response, 'y')
    disp('Script stopped before opening Simulink.')
    return
end

tg = connect_speedgoat_target;
fileLogRunCountBefore = height(list(tg.FileLog));
load_system(model);
set_param([model '/columnSetup/Constant'], 'Value', num2str(hs.command_gain));
signal_selector = 7 - 4*strcmp(dual_rate_test, '15');   % 7: hybrid simulation, 3: white noise of the identification
set_param([model '/Signal Generation/signal_selector'], 'Value', num2str(signal_selector));
fprintf('  signal_selector set to %d: confirm it in Simulink\n', signal_selector)
osi_gain_enable_parameter = Simulink.Parameter(0);
osi_gain_enable_parameter.CoderInfo.StorageClass = 'ExportedGlobal';
assignin(get_param(model, 'ModelWorkspace'), ...
    'osi_gain_enable_initial', osi_gain_enable_parameter);
if startsWith(dual_rate_test, 'timing')
    dual_rate_timing_check(tg, model, hs, projectFolder);
    return
end
open_system(model);
disp('*** Run the Simulink model ***')
disp('*** Click on "Run on Target" button under the "REAL-TIME" tab ***') 
disp('*** Once simulation is complete hit the space-bar to continue ***')
pause

% If running Simulink through MATLAB, uncomment and run the following script:
% Speedgoat_RunSimulink

%% Saving Data

projectFolder = fileparts(mfilename('fullpath'));
model = hs_model;

if ~exist('logsout', 'var')
    fileLogRuns = list(tg.FileLog);
    assert(height(fileLogRuns) > fileLogRunCountBefore, ...
        ['No new Speedgoat file-log run was found. Refusing to import ' ...
         'and relabel an older experiment.']);
    tg.FileLog.import(fileLogRuns(end, :));
    logsout = evalin('base', 'logsout');
end

sig = logsout.FileLogSignals{1}.Values;
Results{1} = column_log_samples(sig.Data);
t          = sig.Time;

dd = Results{1}(:,1);
dc = Results{1}(:,2);
dm = Results{1}(:,3);
fm = Results{1}(:,4);
am = Results{1}(:,5);
m_hat = [];
c_hat = [];
k_hat = [];
tse_fallback = [];
dd_pause_enable_log = [];
auth = [];
b_osi = [];
b_st = [];
b_res = [];
b_fast = [];
trip_reason = [];
valid = [];
decision = [];
g_armed = [];
u_osi = [];
if size(Results{1}, 2) >= 9
    m_hat = Results{1}(:,6);
    c_hat = Results{1}(:,7);
    k_hat = Results{1}(:,8);
    tse_fallback = Results{1}(:,9);
end
if size(Results{1}, 2) >= 10
    dd_pause_enable_log = Results{1}(:,10);
end
if size(Results{1}, 2) >= 18
    auth = Results{1}(:,11);
    b_osi = Results{1}(:,12);
    b_st = Results{1}(:,13);
    b_res = Results{1}(:,14);
    b_fast = Results{1}(:,15);
    trip_reason = Results{1}(:,16);
    valid = Results{1}(:,17);
    decision = Results{1}(:,18);
end
if size(Results{1}, 2) >= 21
    g_armed = Results{1}(:,19);
    u_osi = Results{1}(:,20);
end
robin_log = [];
if size(Results{1}, 2) >= 31
    % LS, KF, flow mean, q05, q95, calibrated q10 [kN/mm], out of range,
    % valid, k_ext [N/m], guard.
    robin_log = Results{1}(:,22:31);
end
dual_rate_log = [];
if size(Results{1}, 2) >= 33
    % coarse step [solver periods] and active-set iterations of the last solve,
    % compensator weight (models installed since 23 December)
    dual_rate_log = Results{1}(:,32:min(end, 34));
end

units = struct('t', 's', 'dt', 's', 'fs', 'Hz', ...
    'dd', 'mm', 'dc', 'mm', 'dm', 'mm', ...
    'fm', 'N', 'am', 'g', 'm_hat', 'kg', 'c_hat', 'N*s/m', ...
    'k_hat', 'N/m', 'tse_fallback', 'dimensionless', ...
    'dd_pause_enable_log', 'dimensionless', ...
    'auth', 'dimensionless', 'b_osi', 'dimensionless', ...
    'b_st', 'dimensionless', 'b_res', 'dimensionless', ...
    'b_fast', 'dimensionless', 'trip_reason', 'code', ...
    'valid', 'logical', 'decision', 'code', ...
    'g_armed', 'logical', 'u_osi', 'mm', ...
    'robin_log', 'kN/mm (1:6), flag (7:8), N/m (9), flag (10)', ...
    'dual_rate_log', 'solver periods (1), iterations (2), dimensionless (3)');

result = struct('t', t, 'dd', dd, 'dc', dc, 'dm', dm, ...
    'fm', fm, 'am', am, 'fs', fs, 'dt', dt, ...
    'm_hat', m_hat, 'c_hat', c_hat, 'k_hat', k_hat, ...
    'tse_fallback', tse_fallback, ...
    'dd_pause_enable_log', dd_pause_enable_log, ...
    'auth', auth, 'b_osi', b_osi, 'b_st', b_st, ...
    'b_res', b_res, 'b_fast', b_fast, ...
    'trip_reason', trip_reason, 'valid', valid, ...
    'decision', decision, 'g_armed', g_armed, ...
    'u_osi', u_osi, 'robin_log', robin_log, 'dual_rate_log', dual_rate_log, ...
    'units', units, ...
    'Results', Results, 'logsout', logsout, 'testname', testname, ...
    'test_type', test_type, 'model', model, 'runStartTime', runStartTime, ...
    'pid_values', pid_values, 'pid_gain_source', pid_gain_source, ...
    'file', [timestamp '_' testname '.mat']);
if exist('hs', 'var')
    result.hs = hs;
end
if exist('hs_robin', 'var')
    % Robin operator of the run: replay_hs_robin reconstructs u_I^N and K_R.
    result.hs_robin = hs_robin;
    result.hs_robin_enable = hs_robin_enable;
    result.hs_comp = hs_comp;
    result.hs_ff = [hs_ff_num; hs_ff_den];
end
if exist('robin_ns', 'var')
    % Pretest nominal state and design of the Robin operator.
    result.robin_nominal = struct('k0', robin_ns.k0, 'm', robin_ns.m, ...
        'c', robin_ns.c, 'pretest_file', hs.robin_pretest_file);
    result.robin_design = struct('fixed', robin_sweep.fixed.design, ...
        'adaptive', robin_sweep.adaptive, 'override', hs.robin_override, ...
        'case', rmfield(robin_case, 'override'));
end
if exist('phase_lead_file', 'var')
    result.phase_lead_file = phase_lead_file;
end
if exist('phase_lead_name', 'var')
    result.phase_lead_name = phase_lead_name;
end
if exist('exp_tf_file', 'var')
    result.exp_tf_file = exp_tf_file;
end
if exist('exp_tf_name', 'var')
    result.exp_tf_name = exp_tf_name;
end
result.git_provenance = get_git_provenance(projectFolder);
[result, missing_dependencies] = embed_saved_result_dependencies( ...
    result, projectFolder);
assert(isempty(missing_dependencies), ...
    'Saved result dependencies could not be embedded: %s', ...
    strjoin(missing_dependencies, '; '))

save(file_name, 'result', '-v7.3')

disp('*** Data file saved! ***')
disp(file_name)

%% Finalizing the Simulation

disp('===============================================================')
disp('                        Test Completed!                        ')
disp('===============================================================')

%% Plotting Simulation Data

plot_test_result(result, file_name, exp_tf_file)
%%

%slrtExplorer

  
    
    
