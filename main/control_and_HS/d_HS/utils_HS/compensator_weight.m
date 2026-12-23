function gamma = compensator_weight(K_hat, pause_enable, c, dt)
%COMPENSATOR_WEIGHT Switched weight of the feedforward compensator (test 16b), one sample.
% The weight goes to 0 when the stiffness estimate K_hat [N/m] exceeds c.K_off, and
% to c.weight when K_hat is below c.K_on and at least c.dwell [s] have passed since the last
% switch. Switching off is never delayed. gamma changes at 1/c.ramp per second.
% It starts at 0, stays at 0 with c.enable = 0, and is held during a pause.
% c.K_off is an experimental threshold. No uniform delay margin is established.
% At half weight the 28 kg B model can have only 2 to 2.5 ms of critical delay.
% The 29 kg B model has a growing R-D mode at 0.3 K0 without added delay.
% See MTS_RTHS/trail17/softened_modes.py and the hold in Dual_rate_tests_14.md.
% c.weight = 0.5: with weight 1, one actuator model that agrees with test 1 oscillates
% near 100 Hz if the actuator is 2 ms slower than identified.
%#codegen
persistent g target since
if isempty(g), g = 0; target = 0; since = inf; end
if c.enable > 0.5 && pause_enable == 0
    since = since + dt;
    if K_hat > c.K_off
        want = 0;
    elseif K_hat < c.K_on
        want = c.weight;
    else
        want = target;
    end
    if want ~= target && (want == 0 || since >= c.dwell)
        target = want;
        since = 0;
    end
    g = g + min(max(target - g, -dt/c.ramp), dt/c.ramp);
end
gamma = g;
end
