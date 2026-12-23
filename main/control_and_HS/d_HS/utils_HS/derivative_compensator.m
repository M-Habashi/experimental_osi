function [num, den] = derivative_compensator(dt)
%DERIVATIVE_COMPENSATOR Compensator F = 1 + T s L(s) of tests 16b and 17c (command gain 1), sampled at dt.
% T: low-frequency tracking delay of the actuator model identified from the pre-test, a1 - b1 in
% MTS_RTHS/trail17/weight_rule.py. L: low-pass with a pole pair at 9 Hz and a pole at 110 Hz, so F
% tends to 1 near the 66 to 75 Hz mode of a softened specimen. Static gain 1.
T = 0.0672614057852409;
w = 2*pi*[9 110];
d = conv([1/w(1)^2, 0.9/w(1), 1], [1/w(2), 1]);
[num, den] = deal(zeros(1, 4));
n = d + [0 0 T 0];
for k = 0:3                                     % s = 2/dt (z - 1)/(z + 1)
    p = 1;
    for j = 1:3, p = conv(p, [1, 1 - 2*(j <= k)]); end
    num = num + n(4-k)*(2/dt)^k*p;
    den = den + d(4-k)*(2/dt)^k*p;
end
[num, den] = deal(num/den(1), den/den(1));
end
