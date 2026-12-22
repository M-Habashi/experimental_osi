function add_robin_estimator_blocks(model_file, on_copy)
%ADD_ROBIN_ESTIMATOR_BLOCKS One-time edit: 256 Hz estimator of the Robin
% stiffness, guard, added delays, feedforward compensator and their log.
% Run once in the lab MATLAB (R2020b, Speedgoat libraries installed), after
% add_hs_robin_block. on_copy = true allows another release on a scratch copy.
%   Signal Generation: coupling switch -> added delay (hs_delay_ref_n) ->
%     feedforward compensator (hs_ff_num/den) -> HS Delay Compensator.
%     Period mean (dt) -> rate transition -> estimator (8 dt) -> rate
%     transition -> 6th input k_ext of Hybrid Simulation R-D.
%   columnSetup: added delay on the command (hs_delay_cmd_n) between the
%     saturation block and Command to MTS; dc is logged before this delay.
%     Mux_5 input 11 appends [estimator (8), k_ext [N/m], guard] to the log.
% Parameters come from main_ColumnSetup.m.

if nargin < 2, on_copy = false; end
assert(on_copy || strcmp(version('-release'), '2020b'), ...
    'Run this installer in MATLAB R2020b to preserve the lab model format.');
if nargin < 1 || isempty(model_file)
    model_file = fullfile(fileparts(fileparts(fileparts( ...
        mfilename('fullpath')))), 'model_ColumnSetup_00.slx');
end
[~, model] = fileparts(model_file);
load_system(model_file);
sg = [model '/Signal Generation'];
cs = [model '/columnSetup'];
rd = 'Hybrid Simulation R-D';
sw = 'HS coupling switch';
assert(~isempty(find_system(sg, 'SearchDepth', 1, 'Name', rd)), ...
    'Run add_hs_robin_block first.')
assert(isempty(find_system(sg, 'SearchDepth', 1, 'Name', ...
    'Robin stiffness estimator')), 'The estimator is already in the model.')

%% Command path
delay = {'simulink/Discrete/Delay', 'InitialCondition', '0', 'SampleTime', 'dt'};
delete_line(sg, [sw '/1'], 'HS Delay Compensator/1');
add_block(delay{1}, [sg '/Added delay reference'], delay{2:end}, ...
    'DelayLength', 'hs_delay_ref_n', 'Position', [500 1230 540 1260]);
add_block('simulink/Discrete/Discrete Transfer Fcn', ...
    [sg '/Feedforward compensator'], 'Numerator', 'hs_ff_num', ...
    'Denominator', 'hs_ff_den', 'SampleTime', 'dt', ...
    'Position', [570 1225 670 1265]);
connect(sg, {sw, 'Added delay reference', 'Feedforward compensator', ...
    'HS Delay Compensator'});

sat = find_system(cs, 'SearchDepth', 1, 'BlockType', 'Saturate');
assert(numel(sat) == 1, 'Expected one saturation block in columnSetup.')
from = get_param(sat{1}, 'PortHandles');
to = get_param([cs '/Command to MTS'], 'PortHandles');
delete_line(cs, from.Outport, to.Inport);
add_block(delay{1}, [cs '/Added delay command'], delay{2:end}, ...
    'DelayLength', 'hs_delay_cmd_n', 'Position', [1330 0 1370 30]);
mid = get_param([cs '/Added delay command'], 'PortHandles');
add_line(cs, from.Outport, mid.Inport, 'autorouting', 'on');
add_line(cs, mid.Outport, to.Inport, 'autorouting', 'on');
add_block('simulink/Signal Routing/Goto', [cs '/Goto hs_dc'], ...
    'GotoTag', 'hs_dc', 'TagVisibility', 'global', 'Position', [1330 60 1420 80]);
goto_dc = get_param([cs '/Goto hs_dc'], 'PortHandles');
add_line(cs, from.Outport, goto_dc.Inport, 'autorouting', 'on');

%% Estimator
pm = 'Period mean';
est = 'Robin stiffness estimator';
addFunction(sg, pm, [240 1800 395 1930], {
    'function y = period_mean(uN, dm_m, fm, dc, pause_enable)'
    '%#codegen'
    'y = robin_period_mean(uN, dm_m, fm, dc, pause_enable);'
    'end'}, {});
addFunction(sg, est, [560 1830 720 1900], {
    'function [k_ext, est] = estimator(y, hs_robin_source, robin_est)'
    '%#codegen'
    '[k_ext, est] = robin_stiffness_estimator(y, hs_robin_source, robin_est);'
    'end'}, {'hs_robin_source', 'robin_est'});
% Explicit vector sizes, so that no size is inferred across the rate transitions.
sizes = {pm, 'y', '[1 5]'; est, 'y', '[1 5]'; est, 'est', '[1 8]'};
for k = 1:3
    chart = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', [sg '/' sizes{k, 1}]);
    d = find(chart, '-isa', 'Stateflow.Data', 'Name', sizes{k, 2});
    d.Props.Array.Size = sizes{k, 3};
end
rt = {'Integrity', 'on', 'Deterministic', 'on', 'InitialCondition', '0', ...
    'OutPortSampleTimeOpt', 'Specify', 'OutPortSampleTime'};
names = {'To 256 Hz', 'k_ext to 2048 Hz', 'est to 2048 Hz'};
Ts = {'8*dt', 'dt', 'dt'};
pos = {[450 1850 490 1880], [770 1830 810 1860], [770 1875 810 1905]};
for k = 1:3
    add_block('simulink/Signal Attributes/Rate Transition', ...
        [sg '/' names{k}], rt{:}, Ts{k}, 'Position', pos{k});
end
add_block('simulink/Signal Routing/From', [sg '/From hs_dc est'], ...
    'GotoTag', 'hs_dc', 'Position', [60 1875 170 1895]);
src = {[sw '/1'], 'From hs_dm_m rd/1', 'fm/1', 'From hs_dc est/1', ...
    'From dd_pause_enable hs/1'};
for k = 1:5
    add_line(sg, src{k}, sprintf('%s/%d', pm, k), 'autorouting', 'on');
end
connect(sg, {pm, names{1}, est});
add_line(sg, [est '/1'], [names{2} '/1'], 'autorouting', 'on');
add_line(sg, [est '/2'], [names{3} '/1'], 'autorouting', 'on');

%% Robin-Dirichlet block: k_ext input and guard output
chart = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', [sg '/' rd]);
chart.Script = strjoin({
    ['function [dd, tripped] = hybrid_simulation_robin(fm, dm_m, am_g, m_hat, ' ...
    'pause_enable, k_ext, hs_robin_enable, hs_robin, hs_time, hs_ag, hs_time_scale_factor_codegen)']
    '%#codegen'
    '% WARNING - SAFETY CRITICAL: this block sends live HS command displacement.'
    'dd = 0; tripped = 0;'
    'if hs_robin_enable > 0.5'
    '    [dd, ~, tripped] = hybrid_simulation_robin_runtime(fm, dm_m, 9.80665*am_g, m_hat, ...'
    '        pause_enable, hs_robin, hs_time, hs_ag, hs_time_scale_factor_codegen, k_ext);'
    'end'
    'end'}, newline);
add_line(sg, [names{2} '/1'], [rd '/6'], 'autorouting', 'on');

%% Log
add_block('simulink/Signal Routing/Mux', [sg '/Mux robin log'], ...
    'Inputs', '3', 'Position', [880 1830 885 1930]);
add_block('simulink/Signal Routing/Goto', [sg '/Goto hs_robin_log'], ...
    'GotoTag', 'hs_robin_log', 'TagVisibility', 'global', ...
    'Position', [930 1870 1030 1890]);
add_line(sg, [names{3} '/1'], 'Mux robin log/1', 'autorouting', 'on');
add_line(sg, [names{2} '/1'], 'Mux robin log/2', 'autorouting', 'on');
add_line(sg, [rd '/2'], 'Mux robin log/3', 'autorouting', 'on');
add_line(sg, 'Mux robin log/1', 'Goto hs_robin_log/1', 'autorouting', 'on');
assert(strcmp(get_param([cs '/Mux_5'], 'Inputs'), '10'), 'Mux_5 should have 10 inputs.')
set_param([cs '/Mux_5'], 'Inputs', '11');
add_block('simulink/Signal Routing/From', [cs '/From hs_robin_log'], ...
    'GotoTag', 'hs_robin_log', 'Position', [2410 750 2510 770]);
add_line(cs, 'From hs_robin_log/1', 'Mux_5/11', 'autorouting', 'on');

save_system(model);
fprintf('Added the Robin stiffness estimator, delays, compensator and log to %s.\n', model_file);
end

function connect(sys, blocks)
for k = 1:numel(blocks) - 1
    add_line(sys, [blocks{k} '/1'], [blocks{k+1} '/1'], 'autorouting', 'on');
end
end

function addFunction(sys, name, position, script, parameters)
add_block('simulink/User-Defined Functions/MATLAB Function', ...
    [sys '/' name], 'Position', position);
chart = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', [sys '/' name]);
chart.Script = strjoin(script, newline);
for p = parameters
    d = find(chart, '-isa', 'Stateflow.Data', 'Name', p{1});
    d.Scope = 'Parameter';
    d.Tunable = false;
end
end
