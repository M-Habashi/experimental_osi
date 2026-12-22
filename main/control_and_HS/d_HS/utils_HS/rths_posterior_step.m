function [k_mean, q05, q95, K_hat, out_of_range, valid] = rths_posterior_step(uN, um, fm, dc, g, P, do_reset)
%RTHS_POSTERIOR_STEP Tangent-stiffness posterior of Paper 1, one 256 Hz correction step.
%   Inputs are the period means of interface displacement uN [mm], measured
%   displacement um [mm], measured force fm [kN], controller output dc [mm],
%   and compensator blend factor g in [0, 1]. P is the non-tunable parameter
%   struct loaded from params/rt_posterior.mat. A rising edge of do_reset
%   reinitializes the persistent filter state (pulse once at loop closure).
%
%   From call P.n_first onward, the stiffness flow is evaluated every P.stride
%   calls on 10 deterministic source points (7 Gauss-Hermite nodes + 5%, 10%,
%   and 95% standard-normal quantiles) with P.n_steps explicit midpoint steps;
%   outputs are held in between and equal P.k0 before P.n_first.
%
%   Outputs:
%     k_mean       Posterior mean tangent stiffness [kN/mm]
%     q05, q95     Uncalibrated 5% and 95% quantiles [kN/mm]
%     K_hat        Calibrated 10% quantile clipped to [P.K_MIN, P.K_GUARD] [kN/mm]
%     out_of_range True when k_mean > 0.95 * P.k_hi
%     valid        False when any input is non-finite (state and outputs held)
%
%   MATLAB Coder compatible (%#codegen) port of rt_posterior.py.
%#codegen

persistent n prev lagb dcb tanE tsE gE held last_reset
if isempty(n)
    last_reset = false;
end
if isempty(n) || (do_reset && ~last_reset)
    n = 0;
    prev = zeros(1, 4);
    lagb = zeros(8, 4);
    dcb = zeros(1, 9);
    tanE = zeros(4, 8);
    tsE = zeros(3, 20);
    gE = 0;
    held = [P.k0, P.k0, P.k0, P.k0, 0];
end
last_reset = logical(do_reset);

valid = all(isfinite([uN, um, fm, dc, g]));
if ~valid
    k_mean = held(1);
    q05 = held(2);
    q95 = held(3);
    K_hat = held(4);
    out_of_range = held(5) > 0;
    return
end

a_tan = 2.^(-1 ./ [4, 16, 64, 256]);
a_ts = 2.^(-1 ./ [256, 1024, 4096]);
a_g = 2^(-1 / 64);

% First-difference increments (zero on the initial call)
x = [uN, um, fm, dc];
if n == 0
    d = zeros(1, 4);
else
    d = x - prev;
end
dN = d(1);
dm = d(2);
df = d(3);
dcc = d(4);
prev = x;

% Shift lag buffers (newest sample at index 1)
lagb = [dm, df, dcc, dN; lagb(1:7, :)];
dcb = [dc, dcb(1:8)];

% Exponentially weighted moments for tangent-stiffness statistics
q = [dm * dm, dm * df, df * df, dm, um, fm, um * um, um * fm];
for i = 1:4
    tanE(i, :) = a_tan(i) * tanE(i, :) + (1 - a_tan(i)) * q;
end

% Exponentially weighted moments for transfer-system statistics and blend factor
q2 = [dcc * dcc, dN * dN, df * df, dm * dm, ...
      dm * lagb(1:5, 3)', dm * lagb(1:5, 4)', ...
      dm * df, dcc * df, um * dcb([1, 5, 9]), dc * dc];
for i = 1:3
    tsE(i, :) = a_ts(i) * tsE(i, :) + (1 - a_ts(i)) * q2;
end
gE = a_g * gE + (1 - a_g) * g;

if n >= P.n_first && mod(n, P.stride) == 0
    % Assemble 116 features in the exact order of mts_sff.features
    f = zeros(1, 116);
    f(1:4) = x;
    j = 4;
    for l = 1:8
        f(j + 1:j + 4) = lagb(l, :);
        j = j + 4;
    end
    for i = 1:4
        e = tanE(i, :);
        suu = e(1); suf = e(2); sff = e(3); sd = e(4);
        mu = e(5);  mf = e(6);  uu = e(7);  uf = e(8);
        vu = uu - mu^2;
        cuf = uf - mu * mf;
        suu_r = suu + 1e-6;
        vu_r = vu + 1e-4;
        f(j + 1:j + 6) = [ ...
            min(max(suf / suu_r, -40), 40), ...
            log(suu_r), ...
            suf / sqrt(suu_r * (sff + 1e-6)), ...
            min(max(cuf / vu_r, -40), 40), ...
            log(vu_r), ...
            sd / sqrt(suu_r)];
        j = j + 6;
    end
    for i = 1:3
        e = tsE(i, :);
        Scc = e(1) + 1e-8;
        SNN = e(2) + 1e-8;
        Sff = e(3) + 1e-8;
        Smm = e(4) + 1e-8;
        f(j + 1:j + 5) = e(5:9) / Scc;         j = j + 5;
        f(j + 1:j + 5) = e(10:14) / SNN;       j = j + 5;
        f(j + 1:j + 2) = [e(15) / Sff, e(16) / Sff]; j = j + 2;
        f(j + 1:j + 3) = e(17:19) / (e(20) + 1e-6);  j = j + 3;
        f(j + 1:j + 3) = [log(Scc), log(Smm), log(Sff)]; j = j + 3;
    end
    f(j + 1:j + 2) = [g, gE];

    % Match single-precision feature quantization used during training
    f = double(single(f));
    c = min(max((f - P.c_mu) ./ P.c_sd, -8), 8);

    % Midpoint ODE integration of the 10 deterministic source points
    z = P.z_points(:);
    nz = numel(z);
    h = 1 / P.n_steps;
    bc = c * P.W0(34:end, :) + P.b0;  % constant feature projection across ODE steps
    fr = 2 * pi * exp(linspace(log(1), log(200), 16));
    for k = 0:P.n_steps - 1
        tau = k * h;
        v1 = flow_velocity(z, tau, bc, fr, P, nz);
        v2 = flow_velocity(z + 0.5 * h * v1, tau + 0.5 * h, bc, fr, P, nz);
        z = z + h * v2;
    end

    kk = z * P.k_sd + P.k_mu;
    km = P.gh_weights(:)' * kk(1:7);
    Kh = min(max(km + P.kappa * (kk(9) - km), P.K_MIN), P.K_GUARD);
    held = [km, kk(8), kk(10), Kh, km > 0.95 * P.k_hi];
end

n = n + 1;
k_mean = held(1);
q05 = held(2);
q95 = held(3);
K_hat = held(4);
out_of_range = held(5) > 0;
end


function v = flow_velocity(z, tau, bc, fr, P, nz)
%FLOW_VELOCITY Evaluate the velocity MLP for source vector z and pseudo-time tau.
%   Input ordering of flow_matching.ConditionalFlow is [z, embedding(tau), c],
%   corresponding to W0 rows 1, 2:33, and 34:149.
ang = tau * fr;
te = [sin(ang), cos(ang)];
H = z * P.W0(1, :) + repmat(te * P.W0(2:33, :) + bc, nz, 1);
H = silu(H);
H = silu(dense(H, P.W1, P.b1));
H = silu(dense(H, P.W2, P.b2));
v = dense(H, P.W3, P.b3);
end


function Y = silu(X)
%SILU Clipped SiLU activation matching flow_matching.MLP._silu.
Y = X ./ (1 + exp(-min(max(X, -30), 30)));
end


function Y = dense(X, W, b)
%DENSE Compute X * W + b via outer products for vectorizable C code generation.
Y = repmat(b, size(X, 1), 1);
for k = 1:size(W, 1)
    Y = Y + X(:, k) * W(k, :);
end
end
