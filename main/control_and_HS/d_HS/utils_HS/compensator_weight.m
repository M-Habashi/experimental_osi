function gamma = compensator_weight(K_R, pause_enable, c, dt)
%COMPENSATOR_WEIGHT Weight of the feedforward compensator (tests 16b and 17c), one sample.
% gamma follows min(c.weight, G) with G = 1 - 1.75 (K_R/c.K0 - 0.9), at most 1/c.ramp per
% second. K_R [N/m] is the Robin stiffness in use, so the target changes only with an update of K_R.
% For fixed K_R, specimen stiffness and coarse step, every history of gamma in [0, G] meets the
% small-gain condition, except four soft states (0.5 to 0.58 K0) of one model with 4 to 6 ms of
% added delay (MTS_RTHS/trail17/weight_rule.py). A varying specimen is covered by simulation only.
% gamma starts at 0, stays at 0 with c.enable = 0, and is held during a pause.
% c.weight = 0.5 keeps the specimen within the displacement of test 3.
%#codegen
persistent g
if isempty(g), g = 0; end
if c.enable > 0.5 && pause_enable == 0
    target = min(c.weight, max(0, 1 - 1.75*(K_R/c.K0 - 0.9)));
    g = g + min(max(target - g, -dt/c.ramp), dt/c.ramp);
end
gamma = g;
end
