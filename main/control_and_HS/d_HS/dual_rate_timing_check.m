function r = dual_rate_timing_check(tg, model, hs, project_folder, duration)
%DUAL_RATE_TIMING_CHECK Execution time of the dual-rate model on the target, PASS or FAIL.
% Called by main_ColumnSetup.m for the settings 'timing' and 'timing1'. The
% HYDRAULIC SUPPLY MUST BE OFF: the command gain is 0, but the controller runs.
% The frame receives the ground motion with a hinge strength of 0.05, so many
% ends yield and the solver runs its longest call (elastic step and one
% active-set iteration) again and again; the adaptive law and the compensator run,
% the estimator runs without its network.
% Limits on the largest execution time: 70 % of the period (base rate and
% solver), 85 % (estimator, 8 samples). Also required: no overload or early
% stop, all rates reported, solves of more than one period, no guard code.
% TETInfo is read as in docs/MATLAB_MCP_TOOLING.md (R2020b).
if nargin < 5, duration = 130; end
answer = input('Is the HYDRAULIC SUPPLY OFF, and will it stay off until the model is stopped? (yes/no): ', 's');
assert(strcmpi(strtrim(answer), 'yes'), 'Timing check stopped.')
load_system(model);
ports = get_param([model '/Signal Generation/HS MR interface'], 'Ports');
assert(ports(1) == 7 && ports(2) == 6, 'The dual-rate model is older than tests 16a and 16b: delete %s.slx and run add_hs_multirate_block.', model)
chart = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', [model '/Signal Generation/HS MR interface']);
assert(contains(chart.Script, 'compensator_weight(K_R'), 'The dual-rate model is older than the weight rule of tests 16b and 17c: delete %s.slx and run add_hs_multirate_block.', model)
period = [1 hs.dual_rate_period 8]/2048;
limit = [0.70 0.70 0.85];
name = {'base rate', 'solver', 'estimator'};

folder = fullfile(project_folder, 'saved_results', 'dual_rate');
if isfile(fullfile(folder, 'timing.mat')), delete(fullfile(folder, 'timing.mat')), end % an earlier PASS ends here
evalin('base', 'clear logsout')
slbuild(model);
tg = loadModel(tg, model);
before = height(list(tg.FileLog));
assert(getparam(tg, '', 'dd_pause_enable') == 1, 'Timing model must start paused.')
start(tg, 'AutoImportFileLog', true, 'StopTime', duration);
stopOnExit = onCleanup(@() stopIfRunning(tg));
pause(5)
setparam(tg, '', 'dd_pause_enable', 0);         % earthquake clock and frame run
largest = zeros(1, 3);
stopped = '';
clock0 = tic;
while toc(clock0) < duration - 5
    pause(1)
    if ~strcmpi(char(tg.status), 'running'), break, end
    largest = peakTimes(largest, tg.ModelStatus.TETInfo, period);
end
stopIfRunning(tg)
status = tg.ModelStatus;
info = status.TETInfo;
largest = peakTimes(largest, info, period);
if ~isempty(status.Error)
    stopped = char(string(status.Error));
elseif status.ExecTime < duration - 1
    stopped = sprintf('stopped at %.3f s', status.ExecTime);
end
disp(info)

data = readLog(tg, before);
trip = 0; coarse_step = 0; seconds = 0;
if ~isempty(data)
    assert(size(data, 2) >= 34, 'The log has %d columns, expected 34 (dual-rate model).', size(data, 2))
    trip = max(data(:, 31));
    coarse_step = data(:, 32);
    seconds = size(data, 1)/2048;
end
r = timingVerdict(largest, period, limit, name, struct('stopped', stopped, 'trip', trip, ...
    'coarse_step', coarse_step, 'seconds', seconds, 'duration', duration));
r.elements = hs.dual_rate_elements;
r.adaptive_law = hs.robin_source == 0;        % the adaptive law and the compensator were timed
r.datenum = now;
r.TETInfo = info;
if ~isfolder(folder), mkdir(folder); end
save(fullfile(folder, 'timing.mat'), 'r')
save(fullfile(folder, ['timing_' datestr(now, 'yyyymmdd_HHMMSS') '.mat']), 'r')
end

function largest = peakTimes(largest, info, period)
if numel(info) ~= numel(period), return, end
[rates, order] = sort([info.Rate]);
if all(abs(rates - period) < 1e-8)
    largest = max(largest, [info(order).TETMax]);
end
end

function stopIfRunning(tg)
if strcmpi(char(tg.status), 'running'), stop(tg), end
end

function tg = loadModel(tg, model)
% A load counts only when a parameter can be read (docs/MATLAB_MCP_TOOLING.md).
for k = 1:3
    try
        load(tg, model);
        pause(2)
        getparam(tg, '', 'dd_pause_enable');
        return
    catch problem
        fprintf('Load attempt %d failed: %s\n', k, problem.message)
        pause(3)
        tg = slrealtime;
        if ~isConnected(tg), connect(tg), end
    end
end
error('The model could not be loaded on the target.')
end

function data = readLog(tg, before)
% The automatic import and a manual import compete: take the one that arrives.
data = [];
for k = 1:60
    pause(1)
    if evalin('base', 'exist(''logsout'', ''var'')'), break, end
    runs = list(tg.FileLog);
    if k > 20 && height(runs) > before, tg.FileLog.import(runs(end, :)); end
end
if evalin('base', 'exist(''logsout'', ''var'')')
    logsout = evalin('base', 'logsout');
    data = column_log_samples(logsout.FileLogSignals{1}.Values.Data);
end
end
