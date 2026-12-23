function y = feedforward_blend(u, gamma, num, den)
%FEEDFORWARD_BLEND y = u + gamma*(F{u} - u), F = num/den (den(1) = 1), one sample.
% The filter F runs at every sample, also with gamma = 0, so a switch does not start
% it from rest. gamma = 0 returns u unchanged.
%#codegen
persistent z
n = numel(den);
if isempty(z), z = zeros(n, 1); end
f = num(1)*u + z(1);
for i = 2:n
    z(i-1) = num(i)*u - den(i)*f + z(i);
end
y = u + gamma*(f - u);
end
