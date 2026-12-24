function [K_R, K_hat] = robin_adaptive_stiffness(fm, dm_m, am, m_hat, pause_enable, prm)
%ROBIN_ADAPTIVE_STIFFNESS Adaptive Robin stiffness of step_HS_robin for the dual-rate HS.
% Runs step_HS_robin itself (nonlinear R-D paper, Eqs. stiffness_moments and
% stiffness_update: regularized affine fit with exponential forgetting) with the
% measured signals of every sample and returns its K_R [N/m]. The displacement
% that step_HS_robin computes is not used: the law depends on the measured
% signals only. The caller applies K_R from the next sample, as step_HS_robin does.
% K_hat [N/m]: latest estimate; it differs from K_R only with prm.K_event > 0.
% Units: fm [N], dm_m [m], am [m/s^2], m_hat [kg].
%#codegen
persistent s
if isempty(s), s = step_HS_robin('state', prm); end
if pause_enable == 0 && isfinite(fm + dm_m + am)   % a nonfinite signal must not enter the fit
    [~, s] = step_HS_robin(fm, dm_m, 0, am, 0, m_hat, s, prm);
end
K_R = s.K_R;
K_hat = s.K_hat;
end
