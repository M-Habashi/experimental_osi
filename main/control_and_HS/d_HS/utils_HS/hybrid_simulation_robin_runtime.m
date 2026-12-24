function [dd, state, tripped] = hybrid_simulation_robin_runtime(fm, dm_m, am, ...
        m_hat, pause_enable, prm, time, ag, time_scale_factor, k_ext)
%HYBRID_SIMULATION_ROBIN_RUNTIME Robin-Dirichlet HS step for Simulink.
% Called by the Hybrid Simulation R-D block in model_ColumnSetup_00.
% prm = step_HS_robin('params'/'design', ...). Earthquake clock and pause
% as in step_HS. um = measured displacement, vm = its backward difference,
% am = measured acceleration (accelerometer channel); no filter.
% k_ext: external Robin stiffness [N/m] for prm.external_K (NaN holds).
% Guard: a trip holds dd for the rest of the run, as with a pause. It acts
% only while not paused. The compensator and the added delays downstream still
% play out their stored samples after a trip. tripped =
%   1: |dd - dm| > prm.guard_mm, with dd of the previous step (0.5 ms old)
%   2: oscillation: the running RMS of dm above 6 Hz (0.5 s memory) exceeds
%      prm.osc_mm and the fraction prm.osc_share of the running RMS of dm
%   3: no valid external Robin stiffness for 1 s
%   7: measured force or displacement not a finite number (also during a pause)
% Inf disables 1 and 2.
% state: step_HS_robin state (desktop checks; the block uses dd only).
% Units: fm [N], dm_m [m], am [m/s^2], m_hat [kg], time [s], ag [m/s^2],
% k_ext [N/m], dd [mm].
%#codegen

if nargin < 10, k_ext = NaN; end
persistent rd_state tau dd_hold x_prev trip hp ms stale
if isempty(rd_state)
    rd_state = step_HS_robin('state', prm);
    tau = 0;
    dd_hold = 0;
    x_prev = dm_m;
    trip = 0;
    hp = [1000*dm_m; 1000*dm_m; 0; 0];  % dm[k-1], dm[k-2], filtered [k-1], [k-2]
    ms = zeros(2, 1);
    stale = 0;
end

if ~isfinite(fm + dm_m + am)
    if trip == 0, trip = 7; end
    state = rd_state;
    tripped = trip;
    dd = dd_hold;
    return
end

vm = (dm_m - x_prev)/prm.dt;    % every sample, also while paused
x_prev = dm_m;

% Second-order Butterworth high-pass filter at 6 Hz and running mean squares
dm = 1000*dm_m;
w = tan(pi*6*prm.dt);
hf = ((dm - 2*hp(1) + hp(2)) - 2*(w^2 - 1)*hp(3) ...
    - (1 - sqrt(2)*w + w^2)*hp(4))/(1 + sqrt(2)*w + w^2);
hp = [dm; hp(1); hf; hp(3)];
ms = ms + (1 - exp(-prm.dt/0.5))*([hf; dm].^2 - ms);

if pause_enable == 0 && trip == 0
    stale = (stale + 1)*double(prm.external_K && isnan(k_ext));
    if abs(dd_hold - dm) > prm.guard_mm
        trip = 1;
    elseif ms(1) > prm.osc_mm^2 && ms(1) > prm.osc_share^2*ms(2)
        trip = 2;
    elseif stale*prm.dt > 1
        trip = 3;
    end
end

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
