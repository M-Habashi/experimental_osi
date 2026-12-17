function [dd, fm_sum, n, state] = hs_multirate_interface(fm, pause_enable, pub, mr, state)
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
% therefore not counted. When the solver reports ok = 0, dd is held and the
% count stops. state = [fm_sum; n; dd; base samples since start; counting].
%#codegen
nf = numel(mr.cf);                          % from a size, so it is a constant for code generation
solver_sample = mod(state(4), mr.period) == 0;
state(4) = state(4) + 1;
if state(5) ~= 0 && pub(3*nf+3) ~= 0
    state(1) = state(1) + fm;
    state(2) = state(2) + 1;
    if pause_enable == 0
        t = (state(2) - pub(3*nf+2))*mr.dt;
        xf = pub(1:nf) + pub(nf+1:2*nf)*t + pub(2*nf+1:3*nf)*(t^2/2);
        state(3) = 1000*(-mr.cF*fm + pub(3*nf+1) - mr.cf*xf);
    end
end
if solver_sample
    state(5) = double(pause_enable == 0);   % takes effect from the next sample
end
fm_sum = state(1);
n = state(2);
dd = state(3);
end
