function add_hs_multirate_block(model_file)
%ADD_HS_MULTIRATE_BLOCK One-time edit: add the dual-rate plastic-hinge HS.
% NOT RUN YET. Written without access to R2020b, the Speedgoat libraries or
% the target; keep a copy of the model and read this file before running it.
% Run once in the lab MATLAB (R2020b) so the model is saved in its own
% release. Adds to model_ColumnSetup_00:
%   columnSetup: global Goto hs_k_hat (stiffness of the Online TSE Estimator
%   [N/m]), for the stability guard of the solver.
%   Signal Generation: the blocks of hs_multirate_blocks, fed with fm, the HS
%   pause and hs_k_hat, and 'HS multi-rate switch' on the output of
%   'Hybrid Simulation': the dual-rate dd when hs_mr_enable is 1, the existing
%   dd otherwise.
% Parameters hs_mr and hs_mr_enable come from main_ColumnSetup.m
% (docs/refined_mesh_hinges.md lists the lines to add there).

assert(strcmp(version('-release'), '2020b'), ...
    'Run this installer in MATLAB R2020b to preserve the lab model format.');
if nargin < 1
    model_file = fullfile(fileparts(fileparts(fileparts( ...
        mfilename('fullpath')))), 'model_ColumnSetup_00.slx');
end
[~, model] = fileparts(model_file);
load_system(model_file);
sg = [model '/Signal Generation'];
cs = [model '/columnSetup'];
assert(isempty(find_system(sg, 'SearchDepth', 1, 'Name', 'HS MR interface')), ...
    'The dual-rate HS blocks are already in the model.')

add_block('simulink/Signal Routing/Goto', [cs '/Goto hs_k_hat'], ...
    'GotoTag', 'hs_k_hat', 'TagVisibility', 'global', ...
    'Position', [1860 530 1950 550]);
add_line(cs, 'Online TSE Estimator/3', 'Goto hs_k_hat/1', 'autorouting', 'on');

hs_multirate_blocks(sg, 640, 1580);
add_line(sg, 'fm/1', 'HS MR interface/1', 'autorouting', 'on');
add_line(sg, 'From dd_pause_enable hs/1', 'HS MR interface/2', 'autorouting', 'on');
add_block('simulink/Signal Routing/From', [sg '/From hs_k_hat mr'], ...
    'GotoTag', 'hs_k_hat', 'Position', [760 1760 870 1780]);
add_line(sg, 'From hs_k_hat mr/1', 'HS MR mux/3', 'autorouting', 'on');

% The existing consumers of the HS command (R-D switch, delay compensator,
% OSI tap) receive the selected command.
sw = 'HS multi-rate switch';
add_block('simulink/Signal Routing/Switch', [sg '/' sw], ...
    'Criteria', 'u2 > Threshold', 'Threshold', '0.5', ...
    'Position', [430 1470 460 1550]);
add_block('simulink/Sources/Constant', [sg '/hs_mr_enable'], ...
    'Value', 'hs_mr_enable', 'Position', [300 1500 400 1520]);
hs_ports = get_param([sg '/Hybrid Simulation'], 'PortHandles');
hs_line = get_param(hs_ports.Outport, 'Line');
destinations = get_param(hs_line, 'DstPortHandle');
delete_line(hs_line);
add_line(sg, 'HS MR interface/1', [sw '/1'], 'autorouting', 'on');
add_line(sg, 'hs_mr_enable/1', [sw '/2'], 'autorouting', 'on');
add_line(sg, 'Hybrid Simulation/1', [sw '/3'], 'autorouting', 'on');
sw_ports = get_param([sg '/' sw], 'PortHandles');
for p = destinations(:)'
    add_line(sg, sw_ports.Outport, p, 'autorouting', 'on');
end
save_system(model);
fprintf('Added the dual-rate HS blocks and %s to %s.\n', sw, model_file);
end
