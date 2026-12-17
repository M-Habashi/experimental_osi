function [dd, pubs, st] = replay_hs_multirate(mr, fm, k_hat, pause)
%REPLAY_HS_MULTIRATE Offline replay of the dual-rate HS with prescribed fm [N].
% Emulates the Simulink schedule: hs_multirate_line every sample,
% hs_multirate_solve at samples 1, 1+tick, ...; the solver reads the line's
% outputs of the same sample, and the line sees the solver output of the
% previous period (deterministic rate transitions). pubs: one row per period.
% pause [same size as fm, optional]: pause_enable at every sample.
n = numel(fm);
if nargin < 4, pause = zeros(n, 1); end
nf = mr.n_floor;
st = hs_multirate_state(mr);
line = zeros(5, 1);
seen = st.pub;                                % rate-transition initial condition
last = st.pub;
dd = zeros(n, 1);
pubs = zeros(ceil(n/mr.tick), numel(st.pub));
for k = 1:n
    tick = mod(k - 1, mr.tick) == 0;
    if tick, seen = last; end
    [dd(k), fm_sum, count, line] = hs_multirate_line(fm(k), pause(k), seen, mr, line);
    if tick
        [last, st] = hs_multirate_solve(fm_sum, count, k_hat, mr, st);
        pubs((k - 1)/mr.tick + 1, :) = last';
    end
end
assert(numel(st.pub) == 3*nf + 5)
end
