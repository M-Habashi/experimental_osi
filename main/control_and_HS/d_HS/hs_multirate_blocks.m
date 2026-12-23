function hs_multirate_blocks(sys, x, y)
%HS_MULTIRATE_BLOCKS Add the dual-rate plastic-hinge HS blocks to system sys.
%   'HS MR interface'      MATLAB Function, base rate: hs_multirate_interface.
%                     In: fm, pause_enable, pub, dm_m, k_ext, am_g, m_hat. Out: dd, fm_sum, n,
%                     tripped (guard code, 0 to 6), steps ([L iterations] of the
%                     last completed solve, compensator weight), gamma (the weight).
%   'HS MR solve'     MATLAB Function, period hs_mr.period*hs_mr.dt:
%                     hs_multirate_solve. In: [fm_sum; n; k_hat]. Out: pub.
%   'HS MR mux', 'HS MR to solve', 'HS MR to interface': the mux and the two
%                     deterministic rate transitions between them.
% Left open for the caller: 'HS MR interface' inputs 1 (fm [N]), 2 (pause_enable),
% 4 (dm [m]), 5 (k_ext [N/m]), 6 (am [g]) and 7 (m_hat [kg]) and outputs 1 (dd [mm]), 4 (tripped), 5 (steps) and 6 (gamma), 'HS MR
% mux' input 3 (k_hat [N/m]). Parameters: hs_mr = prepare_hs_multirate(...) and
% hs_robin = step_HS_robin('params', ...) and hs_comp (compensator_weight) of main_ColumnSetup.m.
% x, y: upper-left corner of the group in the diagram.
mfb = 'simulink/User-Defined Functions/MATLAB Function';
rt = 'simulink/Signal Attributes/Rate Transition';
idle = '[zeros(3*numel(hs_mr.cf)+2, 1); 1; 0; 0]';
add_block(mfb, [sys '/HS MR interface'], 'Position', [x y x+170 y+110]);
script([sys '/HS MR interface'], '', {
    'function [dd, fm_sum, n, tripped, steps, gamma] = hs_mr_interface(fm, pause_enable, pub, dm_m, k_ext, am_g, m_hat, hs_mr, hs_robin, hs_comp)'
    '%#codegen'
    '% WARNING - SAFETY CRITICAL: this block sends live HS command displacement.'
    'persistent state'
    'if isempty(state), state = zeros(14, 1); end'
    '[K_R, K_hat] = robin_adaptive_stiffness(fm, dm_m, 9.80665*am_g, m_hat, pause_enable, hs_robin);'
    'if hs_robin.adapt_K, k_ext = K_R; end'
    '[dd, fm_sum, n, state] = hs_multirate_interface(fm, pause_enable, pub, hs_mr, state, dm_m, k_ext, hs_robin);'
    'tripped = state(7);'
    'gamma = compensator_weight(K_hat, max(pause_enable, tripped), hs_comp, hs_mr.dt);'
    'steps = [pub(numel(pub)-1), pub(numel(pub)), gamma];'
    'end'});
add_block(mfb, [sys '/HS MR solve'], 'Position', [x+470 y x+640 y+70]);
script([sys '/HS MR solve'], 'hs_mr.period*hs_mr.dt', {
    'function pub = hs_mr_solve(u, hs_mr)'
    '%#codegen'
    '% u = [fm_sum; n; k_hat]. Runs once per period of the solver task.'
    'persistent st'
    'if isempty(st), st = hs_multirate_state(hs_mr); end'
    '[pub, st] = hs_multirate_solve(u(1), u(2), u(3), hs_mr, st);'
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
for p = {'hs_mr', 'hs_robin', 'hs_comp'}
    d = find(chart, '-isa', 'Stateflow.Data', 'Name', p{1});
    if isempty(d), continue, end
    d.Scope = 'Parameter';
    d.Tunable = false;
end
if ~isempty(sample_time)
    chart.ChartUpdate = 'DISCRETE';
    chart.SampleTime = sample_time;
end
end
