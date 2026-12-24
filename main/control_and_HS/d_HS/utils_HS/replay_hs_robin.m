function out = replay_hs_robin(data, hs, prm)
%REPLAY_HS_ROBIN Offline replay of the Robin-Dirichlet HS block of a test.
%   out = replay_hs_robin(data, hs, prm)
%
%   The Simulink block logs only the command after the lead filter, not the
%   numerical interface displacement u_I^N, the floor displacements, or the
%   Robin stiffness K_R. This replay steps the block function itself,
%   hybrid_simulation_robin_runtime, with the logged fm, dm, am, m_hat, and
%   pause flag, so it reproduces the run sample by sample.
%
%   data  test result: fm [N], dm [mm], am [g], m_hat [kg] (optional),
%         dd_pause_enable_log (or dd_pause_enable), robin_log (tests with
%         an external Robin stiffness: column 9 = k_ext [N/m]).
%   hs    time [s], ag [m/s^2], time_scale_factor of the run.
%   prm   step_HS_robin('params', ...) of the run (result.hs_robin, or
%         robin_params_of_result for older results).
%   A dual-rate test (hs.dual_rate) replays replay_hs_multirate instead, with the
%   frame of hs.fem; its floors are those of the last completed solve.
%   out   d_n_mm (u_I^N), x_n_m and a_n (floors), K_R [N/m], effective_time;
%         dual-rate tests also hinges (hs_hinge_summary, with the plastic rotations).

fm = data.fm(:);
dm = data.dm(:);
am = zeros(size(fm));
if isfield(data, 'am') && ~isempty(data.am), am = data.am(:); end
m_hat = NaN(size(fm));
if isfield(data, 'm_hat') && ~isempty(data.m_hat), m_hat = data.m_hat(:); end
pause_enable = zeros(size(fm));
if isfield(data, 'dd_pause_enable_log') && ~isempty(data.dd_pause_enable_log)
    pause_enable = data.dd_pause_enable_log(:);
elseif isfield(data, 'dd_pause_enable') && ~isempty(data.dd_pause_enable)
    pause_enable = data.dd_pause_enable(:);
end
k_ext = NaN(size(fm));
if isfield(data, 'robin_log') && ~isempty(data.robin_log)
    k_ext = data.robin_log(:, 9);
end
assert(~prm.external_K || any(~isnan(k_ext)), ...
    'This test used an external Robin stiffness, but robin_log is missing.')
n = min([numel(fm), numel(dm), numel(am), numel(m_hat), numel(pause_enable), numel(k_ext)]);
n_floor = prm.n;
n_dof = size(prm.K, 1);

if isfield(hs, 'dual_rate') && hs.dual_rate
    k_limit = prm.K_max;                          % largest admitted stiffness, as in main_ColumnSetup
    if isfield(data, 'hs_comp'), k_limit = 1.5*data.hs_comp.K0; end
    mr = prepare_hs_multirate(hs, prm.dt, hs.dual_rate_elements, hs.dual_rate_period, ...
        floor(16/hs.dual_rate_period), 1, k_limit);
    k_hat = 1e6*data.robin_log(1:n, 1);
    k_hat(data.robin_log(1:n, 8) < 0.5) = NaN;
    if prm.adapt_K
        clear robin_adaptive_stiffness
        for k = 1:n
            k_ext(k) = robin_adaptive_stiffness(fm(k), dm(k)/1000, 9.80665*am(k), m_hat(k), pause_enable(k), prm);
        end
        clear robin_adaptive_stiffness
    end
    [d_n, pubs, ~, ~, K_R, frames] = replay_hs_multirate(mr, fm(1:n), k_hat, ...
        pause_enable(1:n), dm(1:n), k_ext(1:n), prm, true);
    effective_time = prm.dt*cumsum(pause_enable(1:n) == 0);
    cfg = prepare_hs_nonlinear(hs, prm.dt, 'num', 0, hs.dual_rate_elements);
    nd = size(cfg.K, 1);
    hinges = hs_hinge_summary([], cfg, frames(:, 1:nd)', frames(:, nd+1:end)', ...
        effective_time(1:hs.dual_rate_period:n)/hs.time_scale_factor);
    floors = repelem(pubs(:, 1:3*n_floor), hs.dual_rate_period, 1);
    out = struct('d_n_mm', d_n, 'x_n_m', floors(1:n, 1:n_floor), ...
        'a_n', floors(1:n, 2*n_floor + 1:3*n_floor), 'K_R', K_R, ...
        'effective_time', effective_time, 'pause_enable', pause_enable(1:n), 'hinges', hinges);
    return
end

clear hybrid_simulation_robin_runtime          % persistent block state
reset = onCleanup(@() clear('hybrid_simulation_robin_runtime'));
d_n = zeros(n, 1);
x_n = zeros(n, n_floor);
a_n = zeros(n, n_floor);
K_R = zeros(n, 1);
effective_time = zeros(n, 1);
for k = 1:n
    [d_n(k), state] = hybrid_simulation_robin_runtime(fm(k), dm(k)/1000, ...
        9.80665*am(k), m_hat(k), pause_enable(k), prm, hs.time, hs.ag, ...
        hs.time_scale_factor, k_ext(k));
    x_n(k, :) = state.x(1:n_floor)';
    a_n(k, :) = state.x(2*n_dof + (1:n_floor))';
    K_R(k) = state.K_R;
    if k > 1
        effective_time(k) = effective_time(k - 1) + prm.dt*(pause_enable(k) == 0);
    end
end
out = struct('d_n_mm', d_n, 'x_n_m', x_n, 'a_n', a_n, 'K_R', K_R, ...
    'effective_time', effective_time, 'pause_enable', pause_enable(1:n));
end
