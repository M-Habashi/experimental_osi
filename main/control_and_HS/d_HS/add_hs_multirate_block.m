function add_hs_multirate_block(model_file, on_copy)
%ADD_HS_MULTIRATE_BLOCK One-time edit: the dual-rate plastic-hinge HS in a separate model.
% Copies model_ColumnSetup_00.slx to model_ColumnSetup_dualrate.slx and changes
% the copy only, so the model of the single-rate tests cannot be affected. Run
% once in the lab MATLAB (R2020b). If the estimator blocks are not in the model
% yet, add_robin_estimator_blocks is run on the copy first.
% on_copy = true allows another release on a scratch copy.
%   Signal Generation: 'Hybrid Simulation R-D' is replaced by the blocks of
%   hs_multirate_blocks, with the same inputs (fm, dm, am, m_hat, pause, k_ext), the same
%   path of dd ('HS coupling switch', added delay, compensator) and the guard
%   code in the same column of the log (codes: docs/refined_mesh_hinges.md). The
%   stiffness of the solver guard is the least-squares secant of the estimator
%   block, for every coupling, and not a number while the estimator is not valid.
%   The log gets three more columns: coarse step [periods], active-set iterations and
%   compensator weight. 'Feedforward compensator' becomes feedforward_blend with this
%   weight (tests 16b and 17c; the weight is 0 in all other tests and the command passes unchanged).
% Parameters hs_mr, hs_robin, hs_comp, hs_ff_num and hs_ff_den come from main_ColumnSetup.m (prompt 'Dual-rate test').

if nargin < 2, on_copy = false; end
assert(on_copy || strcmp(version('-release'), '2020b'), ...
    'Run this installer in MATLAB R2020b to preserve the lab model format.');
if nargin < 1 || isempty(model_file)
    model_file = fullfile(fileparts(fileparts(fileparts( ...
        mfilename('fullpath')))), 'model_ColumnSetup_00.slx');
end
assert(isfile(model_file), 'Model not found: %s', model_file)
new_file = fullfile(fileparts(model_file), 'model_ColumnSetup_dualrate.slx');
assert(~isfile(new_file), '%s exists already: delete it to install again.', new_file)
timing = fullfile(fileparts(model_file), 'saved_results', 'dual_rate', 'timing.mat');
if isfile(timing), delete(timing), end           % a new model needs a new timing check
copyfile(model_file, new_file);
fileattrib(new_file, '+w');
[~, model] = fileparts(new_file);
sg = [model '/Signal Generation'];
rd = 'Hybrid Simulation R-D';
try
    load_system(new_file);
    if isempty(find_system(sg, 'SearchDepth', 1, 'Name', 'Robin stiffness estimator'))
        add_robin_estimator_blocks(new_file, on_copy);
    end
    for name = {rd, 'HS coupling switch', 'k_ext to 2048 Hz', 'est to 2048 Hz', ...
            'Mux robin log', 'Feedforward compensator', 'Added delay reference', 'HS Delay Compensator', ...
            'From hs_dm_m rd', 'From hs_am_g rd', 'From hs_m_hat rd', 'From dd_pause_enable hs'}
        assert(~isempty(find_system(sg, 'SearchDepth', 1, 'Name', name{1})), ...
            'Block ''%s'' is missing in %s.', name{1}, model_file)
    end
catch problem
    if bdIsLoaded(model), close_system(model, 0); end
    delete(new_file);
    rethrow(problem)
end

ports = get_param([sg '/' rd], 'PortHandles');
for p = [ports.Inport, ports.Outport]
    line = get_param(p, 'Line');
    if any(ports.Inport == p)
        delete_line(sg, get_param(line, 'SrcPortHandle'), p);
    else
        delete_line(line);
    end
end
delete_block([sg '/' rd]);

hs_multirate_blocks(sg, 240, 1580);
add_block('simulink/User-Defined Functions/MATLAB Function', ...
    [sg '/HS MR k_hat'], 'Position', [330 1720 430 1760]);
chart = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', [sg '/HS MR k_hat']);
chart.Script = strjoin({'function k_hat = hs_mr_k_hat(est)'; '%#codegen'
    '% est: output of robin_stiffness_estimator, 1 = least squares [kN/mm], 8 = valid.'
    'k_hat = NaN;'
    'if est(8) > 0.5, k_hat = 1e6*est(1); end'
    'end'}, newline);
ff = 'Feedforward compensator';
delete_line(sg, 'Added delay reference/1', [ff '/1']);
delete_line(sg, [ff '/1'], 'HS Delay Compensator/1');
position = get_param([sg '/' ff], 'Position');
delete_block([sg '/' ff]);
add_block('simulink/User-Defined Functions/MATLAB Function', [sg '/' ff], 'Position', position);
chart = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', [sg '/' ff]);
chart.Script = strjoin({'function y = hs_ff_blend(u, gamma, hs_ff_num, hs_ff_den)'; '%#codegen'
    'y = feedforward_blend(u, gamma, hs_ff_num, hs_ff_den);'
    'end'}, newline);
for p = {'hs_ff_num', 'hs_ff_den'}
    d = find(chart, '-isa', 'Stateflow.Data', 'Name', p{1});
    d.Scope = 'Parameter';
    d.Tunable = false;
end
set_param([sg '/Mux robin log'], 'Inputs', '4');
wires = {'fm/1', 'HS MR interface/1'; 'From dd_pause_enable hs/1', 'HS MR interface/2'
    'From hs_dm_m rd/1', 'HS MR interface/4'; 'k_ext to 2048 Hz/1', 'HS MR interface/5'
    'From hs_am_g rd/1', 'HS MR interface/6'; 'From hs_m_hat rd/1', 'HS MR interface/7'
    'est to 2048 Hz/1', 'HS MR k_hat/1'; 'HS MR k_hat/1', 'HS MR mux/3'; 'HS MR interface/1', 'HS coupling switch/1'
    'HS MR interface/4', 'Mux robin log/3'; 'HS MR interface/5', 'Mux robin log/4'
    'Added delay reference/1', [ff '/1']; 'HS MR interface/6', [ff '/2']; [ff '/1'], 'HS Delay Compensator/1'};
for k = 1:size(wires, 1)
    add_line(sg, wires{k, :}, 'autorouting', 'on');
end
save_system(model);
fprintf('Saved the dual-rate model %s.\n', new_file);
end
