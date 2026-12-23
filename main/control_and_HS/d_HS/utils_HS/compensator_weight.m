function gamma = compensator_weight(K_R, pause_enable, c, dt)
%COMPENSATOR_WEIGHT Compensation gain gamma of the feedforward compensator (tests 16b and 17c), one sample.
% gamma follows min(c.weight, G/2) with G = 1 - 1.75 (K_R/c.K0 - 0.9), at most 1/c.ramp per
% second. K_R [N/m] is the Robin stiffness in use, so the target changes only with an update of K_R.
% The factor 2 is the margin asked of every gain a test updates: for fixed K_R, coarse step and
% specimen stiffness of 0.7 to 1.25 K0, every history of gamma in [0, 2 gamma] meets the small-gain
% condition with added delays up to 15 ms (MTS_RTHS/trail17/stability_requirement.py). A constant
% gamma of 0.5 meets it too. A varying specimen is covered by simulation only.
% gamma starts at 0, stays at 0 with c.enable = 0, and is held during a pause.
% c.weight = 0.5 keeps the specimen within the displacement of test 3.
%#codegen
persistent g
if isempty(g), g = 0; end
if c.enable > 0.5 && pause_enable == 0
    target = min(c.weight, max(0, 1 - 1.75*(K_R/c.K0 - 0.9))/2);
    g = g + min(max(target - g, -dt/c.ramp), dt/c.ramp);
end
gamma = g;
end
