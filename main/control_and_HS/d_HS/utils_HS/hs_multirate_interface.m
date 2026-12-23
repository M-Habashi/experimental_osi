function [dd, fm_sum, n, state] = hs_multirate_interface(fm, pause_enable, pub, mr, state, dm_m, k_ext, prm)
%HS_MULTIRATE_INTERFACE Base-rate part of the dual-rate plastic-hinge HS.
% Every sample: dd [mm] from the condensed interface equation (static
% condensation of the massless DOFs) with the fm of this sample, the floor
% states of the last published solve extrapolated by a second-order Taylor
% predictor (x + v*t + a*t^2/2) and its plastic rotations held. pub is the
% output of hs_multirate_solve behind the rate transition. fm_sum [N] and n
% accumulate the samples for the solver.
% Pause: dd is held at once. The sample count starts and stops only after a
% sample at which the solver runs, so the solver always integrates whole
% periods that end at one of its own samples. The very first sample is
% therefore not counted. When the solver reports a failure (ok < 0), dd is held and the
% count stops.
% With dm_m [m], k_ext [N/m] and prm (step_HS_robin('params', ...)):
%   Robin-Dirichlet coupling, stiffness only, implicit: the interface force is
%   fm + K_R*(u_N - dm_m) with u_N of this sample; K_R is k_ext clamped to
%   [prm.K_min, prm.K_max], held on NaN and active from the next sample, as in
%   step_HS_robin. With prm.adapt_K, k_ext is the output of
%   robin_adaptive_stiffness. K_R stays 0 (conventional coupling) without both.
%   Guard of hybrid_simulation_robin_runtime with the same settings and codes:
%   1 gap, 2 oscillation, 3 no valid external stiffness for 1 s; then the
%   failures of hs_multirate_solve: 4 stiffness above the admitted value, 5 active
%   set not converged, 6 coarse step too long; and 7 measured force or displacement not a
%   finite number (also during a pause). The first condition latches and
%   holds dd for the rest of the run; in the same sample the lowest code wins.
% state = [fm_sum; n; dd; base samples since start; counting; K_R; trip;
%          high-pass filter (4); mean squares (2); samples without k_ext],
% zeros(14, 1) at the start.
%#codegen
nf = numel(mr.cf);                          % from a size, so it is a constant for code generation
if nargin > 5
    state = guard(state, fm, dm_m, pause_enable, pub(3*nf+3), k_ext, prm, mr.dt);
else
    dm_m = 0;
end
solver_sample = mod(state(4), mr.period) == 0;
state(4) = state(4) + 1;
if state(5) ~= 0 && pub(3*nf+3) > 0 && state(7) == 0
    state(2) = state(2) + 1;
    K_R = state(6);
    if pause_enable == 0
        t = (state(2) - pub(3*nf+2))*mr.dt;
        xf = pub(1:nf) + pub(nf+1:2*nf)*t + pub(2*nf+1:3*nf)*(t^2/2);
        cR = mr.force_sign*mr.cF*K_R;
        state(3) = 1000*((-mr.cF*fm + pub(3*nf+1) - mr.cf*xf + cR*dm_m)/(1 + cR));
    end
    state(1) = state(1) + fm + mr.force_sign*K_R*(state(3)/1000 - dm_m);
end
if nargin > 5 && pause_enable == 0 && (prm.external_K || prm.adapt_K) && ~isnan(k_ext)
    state(6) = min(max(k_ext, prm.K_min), prm.K_max);
end
if solver_sample
    state(5) = double(pause_enable == 0);   % takes effect from the next sample
end
fm_sum = state(1);
n = state(2);
dd = state(3);
end

function state = guard(state, fm, dm_m, pause_enable, ok, k_ext, prm, dt)
% Same filter, order of the checks and counters as hybrid_simulation_robin_runtime.
if ~isfinite(fm + dm_m)
    if state(7) == 0, state(7) = 7; end
    return
end
dm = 1000*dm_m;
if state(4) == 0, state(8:9) = dm; end
w = tan(pi*6*dt);
hf = ((dm - 2*state(8) + state(9)) - 2*(w^2 - 1)*state(10) ...
    - (1 - sqrt(2)*w + w^2)*state(11))/(1 + sqrt(2)*w + w^2);
state(8:11) = [dm; state(8); hf; state(10)];
state(12:13) = state(12:13) + (1 - exp(-dt/0.5))*([hf; dm].^2 - state(12:13));
if pause_enable == 0 && state(7) == 0
    state(14) = (state(14) + 1)*double(prm.external_K && isnan(k_ext));
    if abs(state(3) - dm) > prm.guard_mm
        state(7) = 1;
    elseif state(12) > prm.osc_mm^2 && state(12) > prm.osc_share^2*state(13)
        state(7) = 2;
    elseif state(14)*dt > 1
        state(7) = 3;
    elseif ok < 0
        state(7) = -ok;
    end
end
end
