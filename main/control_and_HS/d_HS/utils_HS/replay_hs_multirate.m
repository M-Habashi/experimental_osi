function [dd, pubs, st] = replay_hs_multirate(mr, fm, k_hat, pause)
%REPLAY_HS_MULTIRATE Offline replay of the dual-rate HS with prescribed fm [N].
% Emulates the Simulink schedule: hs_multirate_interface every sample,
% hs_multirate_solve at samples 1, 1+period, ...; the solver reads the interface task's
% outputs of the same sample, and the interface task sees the solver output of the
% previous period (deterministic rate transitions). pubs: one row per period.
% k_hat [N/m]: scalar, or one value per sample. pause [same size as fm,
% optional]: pause_enable at every sample.
n = numel(fm);
if nargin < 4, pause = zeros(n, 1); end
if isscalar(k_hat), k_hat = k_hat*ones(n, 1); end
nf = mr.n_floor;
st = hs_multirate_state(mr);
ifc = zeros(5, 1);
seen = st.pub;                                % rate-transition initial condition
last = st.pub;
dd = zeros(n, 1);
pubs = zeros(ceil(n/mr.period), numel(st.pub));
for k = 1:n
    solver_sample = mod(k - 1, mr.period) == 0;
    if solver_sample, seen = last; end
    [dd(k), fm_sum, count, ifc] = hs_multirate_interface(fm(k), pause(k), seen, mr, ifc);
    if solver_sample
        [last, st] = hs_multirate_solve(fm_sum, count, k_hat(k), mr, st);
        pubs((k - 1)/mr.period + 1, :) = last';
    end
end
assert(numel(st.pub) == 3*nf + 5)
end
