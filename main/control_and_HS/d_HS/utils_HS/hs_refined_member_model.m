function model = hs_refined_member_model(fem, isnum, n_sub)
%HS_REFINED_MEMBER_MODEL sp2_member_model with every member split into n_sub elements.
% Each interior node gets a transverse displacement and a rotation, appended
% after the DOFs of the saved FEM, so every DOF index in fem.assembly stays
% valid. One candidate hinge per node: the first end of every element and the
% last end of the member. The other element ends get My = Mp = 1e30 (never
% active; finite so the masked solve of step_HS_nonlinear stays finite).
% D_member [N*m/rad]: 4EI/L of the whole member on every row, for a hardening
% that does not change with n_sub. K = B'*D*B + base springs [N/m, N*m/rad].
% n_sub = 1 returns B, D, My, Mp and labels of sp2_member_model.
base = sp2_member_model(fem, isnum);
nd0 = size(base.B, 2);
nm = size(base.B, 1)/2;
nh = 2*n_sub*nm;
is_translation = false(1, nd0);
is_translation(1:fem.frame.n_story) = true;
if isnum, is_translation(fem.assembly.interface_dof) = true; end

B = zeros(nh, nd0 + 2*(n_sub - 1)*nm);
D = zeros(nh);
D_member = zeros(nh, 1);
My = 1e30*ones(nh, 1);
Mp = My;
labels = cell(nh, 1);
for k = 1:nm
    r = 2*k - 1;
    b = base.B(r:r+1, :);
    stiff = base.D(r, r)/4;                         % EI/L of the member
    lower = find(b(1, :) < 0 & is_translation);
    upper = find(b(1, :) > 0 & is_translation);
    inv_l = n_sub/fem.frame.bay_width;              % beams: no end translation
    if ~isempty(upper), inv_l = n_sub*b(1, upper); end
    new = nd0 + 2*(n_sub - 1)*(k - 1) + (1:2:2*(n_sub - 1));
    t = [max([lower 0]), new, max([upper 0])];      % transverse DOF per node, 0 = fixed
    rot = [max([find(b(1, :) & ~is_translation) 0]), new + 1, ...
        find(b(2, :) & ~is_translation)];
    member = regexprep(base.labels{r}, '-(bottom|left)$', '');
    for e = 1:n_sub
        row = 2*n_sub*(k - 1) + 2*e - 1;
        if rot(e) > 0, B(row, rot(e)) = 1; end
        B(row + 1, rot(e + 1)) = 1;
        if t(e + 1) > 0, B(row:row+1, t(e + 1)) = inv_l; end
        if t(e) > 0, B(row:row+1, t(e)) = -inv_l; end
        D(row:row+1, row:row+1) = stiff*n_sub*[4 2; 2 4];
        D_member(row:row+1) = 4*stiff;
        My(row) = base.My(r);
        Mp(row) = base.Mp(r);
        labels{row} = sprintf('%s-node%d', member, e - 1);
        labels{row + 1} = sprintf('%s-node%d-end', member, e);
    end
    first = 2*n_sub*(k - 1) + 1;
    last = 2*n_sub*k;
    labels([first last]) = base.labels(r:r+1);
    My(last) = base.My(r + 1);
    Mp(last) = base.Mp(r + 1);
end
K = B'*D*B;
K(1:nd0, 1:nd0) = K(1:nd0, 1:nd0) + base.Kspring;
model = struct('B', B, 'D', D, 'labels', {labels}, 'My', My, 'Mp', Mp, ...
    'D_member', D_member, 'K', K);
end
