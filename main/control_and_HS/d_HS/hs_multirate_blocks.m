function hs_multirate_blocks(sys, x, y)
%HS_MULTIRATE_BLOCKS Add the dual-rate plastic-hinge HS blocks to system sys.
%   'HS MR interface'      MATLAB Function, base rate: hs_multirate_interface.
%                     In: fm, pause_enable, pub. Out: dd, fm_sum, n, ok.
%   'HS MR solve'     MATLAB Function, period hs_mr.period*hs_mr.dt:
%                     hs_multirate_solve. In: [fm_sum; n; k_hat]. Out: pub.
%   'HS MR mux', 'HS MR to solve', 'HS MR to interface': the mux and the two
%                     deterministic rate transitions between them.
% Left open for the caller: 'HS MR interface' inputs 1 (fm [N]) and 2
% (pause_enable), 'HS MR mux' input 3 (k_hat [N/m]) and 'HS MR interface' output 1
% (dd [mm]) and 4 (ok: 0 once the solver has latched a failure; log it). Parameters: hs_mr = prepare_hs_multirate(...) and hs_mr_enable.
% x, y: upper-left corner of the group in the diagram.
mfb = 'simulink/User-Defined Functions/MATLAB Function';
rt = 'simulink/Signal Attributes/Rate Transition';
idle = '[zeros(3*numel(hs_mr.cf)+2, 1); 1; 0; 0]';
add_block(mfb, [sys '/HS MR interface'], 'Position', [x y x+170 y+110]);
script([sys '/HS MR interface'], '', {
    'function [dd, fm_sum, n, ok] = hs_mr_interface(fm, pause_enable, pub, hs_mr_enable, hs_mr)'
    '%#codegen'
    '% WARNING - SAFETY CRITICAL: this block sends live HS command displacement.'
    'persistent state'
    'if isempty(state), state = zeros(5, 1); end'
    'dd = 0; fm_sum = 0; n = 0; ok = pub(numel(pub) - 2);'
    'if hs_mr_enable ~= 0'
    '    [dd, fm_sum, n, state] = hs_multirate_interface(fm, pause_enable, pub, hs_mr, state);'
    'end'
    'end'});
add_block(mfb, [sys '/HS MR solve'], 'Position', [x+470 y x+640 y+70]);
script([sys '/HS MR solve'], 'hs_mr.period*hs_mr.dt', {
    'function pub = hs_mr_solve(u, hs_mr_enable, hs_mr)'
    '%#codegen'
    '% u = [fm_sum; n; k_hat]. Runs once per period of the solver task.'
    'persistent st'
    'if isempty(st), st = hs_multirate_state(hs_mr); end'
    ['pub = ' idle ';']
    'if hs_mr_enable ~= 0'
    '    [pub, st] = hs_multirate_solve(u(1), u(2), u(3), hs_mr, st);'
    'end'
    'end'});
add_block('simulink/Signal Routing/Mux', [sys '/HS MR mux'], 'Inputs', '3', ...
    'Position', [x+230 y+30 x+235 y+110]);
add_block(rt, [sys '/HS MR to solve'], 'Integrity', 'on', 'Deterministic', 'on', ...
    'OutPortSampleTime', 'hs_mr.period*hs_mr.dt', 'Position', [x+300 y+50 x+340 y+90]);
add_block(rt, [sys '/HS MR to interface'], 'Integrity', 'on', 'Deterministic', 'on', ...
    'InitialCondition', idle, 'OutPortSampleTime', 'hs_mr.dt', ...
    'Position', [x+300 y+150 x+340 y+190], 'Orientation', 'left');
add_line(sys, 'HS MR interface/2', 'HS MR mux/1', 'autorouting', 'on');
add_line(sys, 'HS MR interface/3', 'HS MR mux/2', 'autorouting', 'on');
add_line(sys, 'HS MR mux/1', 'HS MR to solve/1', 'autorouting', 'on');
add_line(sys, 'HS MR to solve/1', 'HS MR solve/1', 'autorouting', 'on');
add_line(sys, 'HS MR solve/1', 'HS MR to interface/1', 'autorouting', 'on');
add_line(sys, 'HS MR to interface/1', 'HS MR interface/3', 'autorouting', 'on');
end

function script(block, sample_time, lines)
chart = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', block);
chart.Script = strjoin(lines, newline);
for p = {'hs_mr_enable', 'hs_mr'}
    d = find(chart, '-isa', 'Stateflow.Data', 'Name', p{1});
    d.Scope = 'Parameter';
    d.Tunable = false;
end
if ~isempty(sample_time)
    chart.ChartUpdate = 'DISCRETE';
    chart.SampleTime = sample_time;
end
end
