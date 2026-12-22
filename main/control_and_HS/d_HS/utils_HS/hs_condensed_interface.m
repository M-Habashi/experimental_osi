function [cF, cp, cf] = hs_condensed_interface(cfg)
%HS_CONDENSED_INTERFACE Condensed interface equation (static condensation of the massless DOFs) of a 'num' configuration.
%   dd [mm] = 1000*(-cF*fm + cp*p - cf*x_floors)
% with fm [N], plastic rotations p [rad] and floor displacements x_floors [m].
% It holds after every step of step_HS_nonlinear. Evaluated every sample with
% the fm of that sample, it lets the interface run at the base rate while the
% floors and p come from a slower solve (docs/refined_mesh_hinges.md).
nf = cfg.n_floor;
r = nf+1:size(cfg.K, 1);
Ki = cfg.out_x(r)/cfg.K(r, r);
cF = -cfg.force_sign*(Ki*cfg.f(r));
cp = Ki*cfg.BD(r, :);
cf = Ki*cfg.K(r, 1:nf);
end
