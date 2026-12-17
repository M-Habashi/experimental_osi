function [dd, fm_sum, n, state] = hs_multirate_line(fm, pause_enable, pub, mr, state)
%HS_MULTIRATE_LINE Base-rate part of the multi-rate plastic-hinge HS.
% Every sample: dd [mm] from the static line of the massless DOFs with the fm
% of this sample, the floors carried forward from the last published solve
% (x + v*t + a*t^2/2) and its plastic rotations held. pub is the output of
% hs_multirate_solve behind the rate transition. fm_sum [N] and n count the
% samples for the solver. On pause, or when the solver reports ok = 0, dd is
% held and the count stops. state = [fm_sum; n; dd].
%#codegen
nf = numel(mr.cf);                          % from a size, so it is a constant for code generation
if pause_enable == 0 && pub(3*nf+3) ~= 0
    state(1) = state(1) + fm;
    state(2) = state(2) + 1;
    t = (state(2) - pub(3*nf+2))*mr.dt;
    xf = pub(1:nf) + pub(nf+1:2*nf)*t + pub(2*nf+1:3*nf)*(t^2/2);
    state(3) = 1000*(-mr.cF*fm + pub(3*nf+1) - mr.cf*xf);
end
fm_sum = state(1);
n = state(2);
dd = state(3);
end
