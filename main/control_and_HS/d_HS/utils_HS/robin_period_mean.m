function y = robin_period_mean(uN_mm, dm_m, fm_N, dc_mm, pause_enable)
%ROBIN_PERIOD_MEAN Means over 8 time steps for robin_stiffness_estimator.
% y = [u_N mm, u_m mm, f_m kN, dc mm, loop closed (0/1)], updated at the last
% step of each period and held. The loop counts as closed when no step of the
% period is paused.
%#codegen
persistent s n closed hold
if isempty(n), s = zeros(1, 4); n = 0; closed = 1; hold = zeros(1, 5); end
s = s + [uN_mm, 1e3*dm_m, 1e-3*fm_N, dc_mm];
closed = closed*double(pause_enable == 0);
n = n + 1;
if n == 8
    hold = [s/8, closed];
    s(:) = 0; n = 0; closed = 1;
end
y = hold;
end
