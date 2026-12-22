function [dd, state, tripped] = hybrid_simulation_robin_runtime(fm, dm_m, am, ...
        m_hat, pause_enable, prm, time, ag, time_scale_factor, k_ext)
%HYBRID_SIMULATION_ROBIN_RUNTIME Robin-Dirichlet HS step for Simulink.
% Called by the Hybrid Simulation R-D block in model_ColumnSetup_00.
% prm = step_HS_robin('params'/'design', ...). Earthquake clock and pause
% as in step_HS. um = measured displacement, vm = its backward difference,
% am = measured acceleration (accelerometer channel); no filter.
% k_ext: external Robin stiffness [N/m] for prm.external_K (NaN holds).
% Guard: once |dd - dm| > prm.guard_mm while not paused, dd is held for the
% rest of the run (tripped = 1), as with a pause; guard_mm = Inf disables it.
% state: step_HS_robin state (desktop checks; the block uses dd only).
% Units: fm [N], dm_m [m], am [m/s^2], m_hat [kg], time [s], ag [m/s^2],
% k_ext [N/m], dd [mm].
%#codegen

if nargin < 10, k_ext = NaN; end
persistent rd_state tau dd_hold x_prev trip
if isempty(rd_state)
    rd_state = step_HS_robin('state', prm);
    tau = 0;
    dd_hold = 0;
    x_prev = dm_m;
    trip = 0;
end

vm = (dm_m - x_prev)/prm.dt;    % every sample, also while paused
x_prev = dm_m;
if pause_enable == 0 && abs(dd_hold - 1000*dm_m) > prm.guard_mm, trip = 1; end

state = rd_state;
tripped = trip;
if pause_enable ~= 0 || trip ~= 0
    dd = dd_hold;
    return
end
tau = tau + prm.dt/time_scale_factor;
[dd, rd_state] = step_HS_robin(fm, dm_m, vm, am, ...
    interp1(time, ag, tau, 'linear', 0), m_hat, rd_state, prm, k_ext);
state = rd_state;
dd_hold = dd;
end
