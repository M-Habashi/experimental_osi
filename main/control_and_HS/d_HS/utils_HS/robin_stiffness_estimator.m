function [k_ext, out] = robin_stiffness_estimator(y, source, E)
%ROBIN_STIFFNESS_ESTIMATOR External Robin stiffness, one 256 Hz step.
% y: output of robin_period_mean. E: numeric struct of
% saved_results/robin_estimator/*.mat (E.P: rths_posterior_step parameters,
% E.K0 [kN/mm], E.KF_*: Kalman filter settings).
% source: 0 = none (NaN, step_HS_robin keeps its own law), 1 = least-squares
% secant, 2 = Kalman filter, 3 = interval-scaled 10 % quantile of the stiffness
% flow, 4 = posterior mean of the flow. All estimators run in every test, unless
% E.network = 0 (dual-rate tests): then the flow is skipped, its outputs are NaN.
% k_ext [N/m]; out = [LS, KF, flow mean, q05, q95, calibrated q10] [kN/mm],
% then out-of-range and valid flags. The states restart when the loop closes.
%#codegen
persistent closed num den s C v u_prev first last
if isempty(closed)
    closed = 0; num = 0; den = 0; s = zeros(4, 1); C = zeros(4);
    v = 0; u_prev = 0; first = 1; last = E.K0*[1 1];
end
start = y(5) > 0.5 && closed < 0.5;
closed = double(y(5) > 0.5);
if start
    num = 0; den = 0; v = 0; first = 1; last = E.K0*[1 1];
    s = E.KF_s0(:); C = diag(E.KF_P0(:));
end
% The compensator input (fifth) is zero on purpose, also with compensation: the
% network was trained with this input at zero.
if isfield(E, 'network') && E.network < 0.5
    [km, q05, q95, q10] = deal(NaN);
    oor = false;
    valid = all(isfinite(y(1:4)));
else
    [km, q05, q95, q10, oor, valid] = rths_posterior_step(y(1), y(2), y(3), y(4), 0, E.P, start);
end

if valid && closed > 0.5
    um = y(2); fm = y(3);
    % Exponentially weighted least-squares secant stiffness, 0.5 s memory
    w = exp(-1/128);
    num = w*num + fm*um;
    den = w*den + um^2;
    k_ls = E.K0;
    if den > 0.256, k_ls = min(max(num/den, 0.3*E.K0), 3*E.K0); end
    % Kalman filter: s = [hysteretic force offset kN, k_t kN/mm, m kg, c N s/m]
    if first < 0.5
        du = um - u_prev;
        vel = du*0.256;
        acc = (vel - v)*256;
        v = vel;
        F = eye(4); F(1, 2) = du;
        s(1) = s(1) + (s(2) - E.K0)*du;
        C = F*C*F.' + diag(E.KF_Q(:));
        h = [1; 0; 1e-3*acc; 1e-3*vel];
        g = C*h/(h.'*C*h + E.KF_R);
        s = s + g*(fm - E.K0*um - h.'*s);
        J = eye(4) - g*h.';
        C = J*C*J.' + E.KF_R*(g*g.');
    end
    first = 0; u_prev = um;
    last = [k_ls, max(s(2), 0)];
end

out = [last, km, q05, q95, q10, double(oor), double(valid)];
k = [last, q10, max(km, 0)];
% A flow estimate beyond the training range counts as invalid: the guard stops
% the test if it lasts 1 s.
if source >= 1 && source <= 4 && valid && ~(oor && source >= 3)
    k_ext = 1e6*k(round(source));
else
    k_ext = NaN;
end
end
