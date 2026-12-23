function e = test_hs_multirate_model(hs_mr, fm, cache, law)
%TEST_HS_MULTIRATE_MODEL The blocks of hs_multirate_blocks in a scratch model against replay_hs_multirate.
% Builds an unsaved model (prescribed fm, no pause, k_hat = 0), simulates it on the desktop with each rate
% as its own task, and returns max |dd_model - dd_replay| [mm]. cache: folder for the simulation files.
% law: step_HS_robin('params', ...) with adapt_K. The blocks then get dm = fm/(7 kN/mm), and K_R follows
% robin_adaptive_stiffness.
model = 'hs_mr_scratch';
old = Simulink.fileGenControl('getConfig');
Simulink.fileGenControl('set', 'CacheFolder', cache, 'CodeGenFolder', cache, 'createDir', true);
if bdIsLoaded(model), close_system(model, 0); end
new_system(model);
restore = onCleanup(@() cellfun(@(f) f(), {@() close_system(model, 0), ...
    @() Simulink.fileGenControl('setConfig', 'config', old)}));
n = numel(fm);
ws = get_param(model, 'ModelWorkspace');
assignin(ws, 'hs_mr', hs_mr);
assignin(ws, 'hs_robin', law);
assignin(ws, 'hs_comp', struct('enable', 0, 'K_on', 0, 'K_off', 0, 'weight', 0.5, 'dwell', 1, 'ramp', 0.1));
assignin(ws, 'fm_in', timeseries(fm(:), (0:n-1)'*hs_mr.dt));
set_param(model, 'SolverType', 'Fixed-step', 'Solver', 'FixedStepDiscrete', ...
    'FixedStep', num2str(hs_mr.dt, 17), 'StopTime', num2str((n-1)*hs_mr.dt, 17), ...
    'EnableMultiTasking', 'on', 'AutoInsertRateTranBlk', 'off', 'ReturnWorkspaceOutputs', 'on');
hs_multirate_blocks(model, 300, 100);
add_block('simulink/Sources/From Workspace', [model '/fm'], 'VariableName', 'fm_in', ...
    'SampleTime', 'hs_mr.dt', 'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value', ...
    'Position', [60 100 150 130]);
add_block('simulink/Sources/Constant', [model '/pause_enable'], 'Value', '0', ...
    'SampleTime', 'hs_mr.dt', 'Position', [60 160 150 190]);
add_block('simulink/Sources/Constant', [model '/k_hat'], 'Value', '0', ...
    'SampleTime', 'hs_mr.dt', 'Position', [400 250 480 280]);
add_block('simulink/Sinks/To Workspace', [model '/dd'], 'VariableName', 'dd', ...
    'SaveFormat', 'Array', 'Position', [560 30 640 60]);
add_block('simulink/Math Operations/Gain', [model '/dm'], 'Gain', '1/7e6', 'Position', [180 20 220 50]);
add_line(model, 'fm/1', 'HS MR interface/1', 'autorouting', 'on');
add_line(model, 'fm/1', 'dm/1', 'autorouting', 'on');
add_line(model, 'dm/1', 'HS MR interface/4', 'autorouting', 'on');
add_line(model, 'pause_enable/1', 'HS MR interface/2', 'autorouting', 'on');
add_line(model, 'k_hat/1', 'HS MR mux/3', 'autorouting', 'on');
for port = 5:7                                                              % k_ext, am, m_hat = 0
    add_line(model, 'k_hat/1', sprintf('HS MR interface/%d', port), 'autorouting', 'on');
end
add_line(model, 'HS MR interface/1', 'dd/1', 'autorouting', 'on');
out = sim(model);
k_ext = zeros(n, 1);
clear robin_adaptive_stiffness
for k = 1:n, k_ext(k) = robin_adaptive_stiffness(fm(k), fm(k)/7e6, 0, 0, 0, law); end
clear robin_adaptive_stiffness
dd = replay_hs_multirate(hs_mr, fm, 0, [], fm/7e3, k_ext, law);
fprintf('K_R of the replay: %.2f to %.2f kN/mm\n', min(k_ext)/1e6, max(k_ext)/1e6)
e = max(abs(out.dd(:) - dd));
end
