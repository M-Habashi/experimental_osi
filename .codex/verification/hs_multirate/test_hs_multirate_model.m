function e = test_hs_multirate_model(hs_mr, fm, cache)
%TEST_HS_MULTIRATE_MODEL The blocks of hs_multirate_blocks in a scratch model against replay_hs_multirate.
% Builds an unsaved model (prescribed fm, no pause, k_hat = 0), simulates it on the desktop with each rate
% as its own task, and returns max |dd_model - dd_replay| [mm]. cache: folder for the simulation files.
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
assignin(ws, 'hs_robin', struct('external_K', false, 'K_min', 0, 'K_max', 0, ...
    'guard_mm', Inf, 'osc_mm', Inf, 'osc_share', 0.5));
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
add_line(model, 'fm/1', 'HS MR interface/1', 'autorouting', 'on');
add_line(model, 'pause_enable/1', 'HS MR interface/2', 'autorouting', 'on');
add_line(model, 'k_hat/1', 'HS MR mux/3', 'autorouting', 'on');
add_line(model, 'k_hat/1', 'HS MR interface/4', 'autorouting', 'on');      % dm = 0
add_line(model, 'k_hat/1', 'HS MR interface/5', 'autorouting', 'on');      % k_ext = 0
add_line(model, 'HS MR interface/1', 'dd/1', 'autorouting', 'on');
out = sim(model);
dd = replay_hs_multirate(hs_mr, fm, 0);
e = max(abs(out.dd(:) - dd));
end
