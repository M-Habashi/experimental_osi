function [dd, pubs, st, trip, K_R] = replay_hs_multirate(mr, fm, k_hat, pause, dm, k_ext, prm, late)
%REPLAY_HS_MULTIRATE Offline replay of the dual-rate HS with prescribed fm [N].
% Emulates the Simulink schedule: hs_multirate_interface every sample,
% hs_multirate_solve at samples 1, 1+period, ...; the solver reads the interface task's
% outputs of the same sample, and the interface task sees the solver output of the
% previous period (deterministic rate transitions). pubs: one row per period.
% k_hat [N/m]: scalar, or one value per sample. pause [same size as fm,
% optional]: pause_enable at every sample. dm [mm], k_ext [N/m] (one value per
% sample) and prm [optional]: guard and Robin term of hs_multirate_interface.
% trip: guard code, K_R [N/m]: Robin stiffness, after every sample.
% late [optional]: true = the solver reads the interface outputs of the previous
% sample, as on the target (record of test 14d, 22 Dec 2026).
n = numel(fm);
if nargin < 4 || isempty(pause), pause = zeros(n, 1); end
trip = zeros(n, 1);
K_R = zeros(n, 1);
if isscalar(k_hat), k_hat = k_hat*ones(n, 1); end
nf = mr.n_floor;
st = hs_multirate_state(mr);
ifc = zeros(14, 1);
seen = st.pub;                                % rate-transition initial condition
last = st.pub;
dd = zeros(n, 1);
pubs = zeros(ceil(n/mr.period), numel(st.pub));
for k = 1:n
    solver_sample = mod(k - 1, mr.period) == 0;
    if solver_sample, seen = last; end
    before = ifc(1:2);                        % fm_sum and count of the previous sample
    if nargin < 5
        [dd(k), fm_sum, count, ifc] = hs_multirate_interface(fm(k), pause(k), seen, mr, ifc);
    else
        [dd(k), fm_sum, count, ifc] = hs_multirate_interface(fm(k), pause(k), seen, mr, ifc, ...
            dm(k)/1000, k_ext(k), prm);
    end
    K_R(k) = ifc(6);
    trip(k) = ifc(7);
    if solver_sample
        if nargin > 7 && late, fm_sum = before(1); count = before(2); end
        [last, st] = hs_multirate_solve(fm_sum, count, k_hat(k), mr, st);
        pubs((k - 1)/mr.period + 1, :) = last';
    end
end
assert(numel(st.pub) == 3*nf + 5)
end
