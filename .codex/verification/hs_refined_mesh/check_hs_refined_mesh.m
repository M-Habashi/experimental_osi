function out = check_hs_refined_mesh(hs, fm, strength, n_list)
%CHECK_HS_REFINED_MESH Offline check of the refined-mesh hinge frame (desktop MATLAB, no target).
% hs: structure of a saved test. fm [N]: interface force at the hs sample rate.
% strength: factor on Mp so that member ends yield. n_list: elements per member, first entry 1.
% Per mesh: size, dd against the saved mesh, yielded ends and interior nodes, the interface
% line against dd, and the desktop time of one step_HS_nonlinear call.
dt = 1/2048;
m1 = hs_refined_member_model(hs.fem.num, true, 1);
s1 = sp2_member_model(hs.fem.num, true);
assert(isequal(m1.B, s1.B) && isequal(m1.D, s1.D) && isequal(m1.Mp, s1.Mp) && isequal(m1.labels, s1.labels))
assert(isequal(prepare_hs_nonlinear(hs, dt, 'num', 0, 1), prepare_hs_nonlinear(hs, dt, 'num')))
out = [];
fprintf('%5s %5s %5s %12s %7s %9s %12s %6s %11s %11s %10s %7s\n', 'n_sub', 'DOFs', 'rows', 'dd diff mm', 'ends', 'interior', 'line diff', 'fails', 'elastic us', 'yield us', 'max us', 'yields');
for n = n_list(:)'
    cfg = prepare_hs_nonlinear(hs, dt, 'num', 0, n);
    candidate = cfg.Mp < 1e29;
    cfg.Mp(candidate) = strength*cfg.Mp(candidate);
    [cF, cp, cf] = hs_interface_line(cfg);
    nd = size(cfg.K, 1);
    nh = numel(cfg.Mp);
    state = [];
    p_old = zeros(nh, 1);
    dd = zeros(numel(fm), 1); seconds = dd; line = dd;
    yield = false(numel(fm), 1);
    fails = 0;
    for k = 1:numel(fm)
        t = tic;
        [dd(k), state, ok] = step_HS_nonlinear(fm(k), 0, cfg, state);
        seconds(k) = toc(t);
        p = state(3*nd+(1:nh));
        yield(k) = any(p ~= p_old);
        p_old = p;
        fails = fails + ~ok;
        line(k) = 1000*(-cF*fm(k) + cp*p - cf*state(1:cfg.n_floor));
    end
    if isempty(out), dd_saved = dd; end
    is_end = ~contains(cfg.labels, 'node');
    r = struct('n_sub', n, 'dofs', nd, 'rows', nh, 'dd_diff_mm', max(abs(dd - dd_saved)), ...
        'ends_yielded', nnz(p(is_end)), 'interior_yielded', nnz(p(~is_end)), ...
        'line_diff_mm', max(abs(line - dd)), 'fails', fails, ...
        'elastic_us', 1e6*median(seconds(~yield)), 'yield_us', 1e6*median(seconds(yield)), ...
        'max_us', 1e6*max(seconds(100:end)), 'yield_steps', nnz(yield));
    out = [out; r]; %#ok<AGROW>
    fprintf('%5d %5d %5d %12.1e %7d %9d %12.1e %6d %11.0f %11.0f %10.0f %7d\n', n, nd, nh, r.dd_diff_mm, ...
        r.ends_yielded, r.interior_yielded, r.line_diff_mm, fails, r.elastic_us, r.yield_us, r.max_us, r.yield_steps);
end
end
