function out = check_hs_refined_mesh(hs, fm, n_list, repeats)
%CHECK_HS_REFINED_MESH Offline check of the refined-mesh hinge frame (desktop MATLAB, no target).
% hs: structure of a saved test, with hs.hinge_strength set so that member ends yield.
% fm [N]: interface force at the hs sample rate. n_list: elements per member, first entry 1.
% repeats: replays per mesh; the time of a step is the shortest of its repeats (removes desktop jitter).
% Per mesh: size, dd against the saved mesh, yielded ends and interior nodes, the condensed interface equation
% against dd, the reference model against its saved mesh, and the desktop time of one step.
dt = 1/2048;
m1 = hs_refined_member_model(hs.fem.num, true, 1);
s1 = sp2_member_model(hs.fem.num, true);
assert(isequal(m1.B, s1.B) && isequal(m1.D, s1.D) && isequal(m1.Mp, s1.Mp) && isequal(m1.labels, s1.labels))
assert(isequal(prepare_hs_nonlinear(hs, dt, 'num', 0, 1), prepare_hs_nonlinear(hs, dt, 'num')))
[~, ref_saved] = replay_hs_nonlinear(prepare_hs_nonlinear(hs, dt, 'ref'), zeros(size(fm)));
out = [];
fprintf('%5s %5s %5s %11s %5s %9s %10s %10s %6s | step time in us: %8s %8s %8s %8s %8s\n', 'n_sub', 'DOFs', 'rows', ...
    'dd diff mm', 'ends', 'interior', 'cond. eq.', 'ref diff', 'fails', 'elastic', 'yield50', 'yield95', 'yield99', 'slowest');
for n = n_list(:)'
    cfg = prepare_hs_nonlinear(hs, dt, 'num', 0, n);
    [cF, cp, cf] = hs_condensed_interface(cfg);
    nd = size(cfg.K, 1);
    nh = numel(cfg.Mp);
    seconds = inf(numel(fm), 1);
    for rep = 1:repeats
        state = [];
        p_old = zeros(nh, 1);
        dd = zeros(numel(fm), 1); dd_cie = dd;
        yield = false(numel(fm), 1);
        fails = 0;
        for k = 1:numel(fm)
            t = tic;
            [dd(k), state, ok] = step_HS_nonlinear(fm(k), 0, cfg, state);
            seconds(k) = min(seconds(k), toc(t));
            p = state(3*nd+(1:nh));
            yield(k) = any(p ~= p_old);
            p_old = p;
            fails = fails + ~ok;
            dd_cie(k) = 1000*(-cF*fm(k) + cp*p - cf*state(1:cfg.n_floor));
        end
    end
    if isempty(out), dd_saved = dd; end
    [~, ref_n] = replay_hs_nonlinear(prepare_hs_nonlinear(hs, dt, 'ref', 0, n), zeros(size(fm)));
    is_end = ~contains(cfg.labels, 'node');
    us = 1e6*seconds;
    r = struct('n_sub', n, 'dofs', nd, 'rows', nh, 'dd_diff_mm', max(abs(dd - dd_saved)), ...
        'ends_yielded', nnz(p(is_end)), 'interior_yielded', nnz(p(~is_end)), ...
        'interface_eq_diff_mm', max(abs(dd_cie - dd)), 'ref_diff_mm', max(abs(ref_n - ref_saved)), 'fails', fails, ...
        'elastic_us', median(us(~yield)), 'yield_us', prctile(us(yield), [50 95 99]), 'slowest_us', max(us), ...
        'seconds', seconds, 'yield', yield);
    out = [out; r]; %#ok<AGROW>
    fprintf('%5d %5d %5d %11.1e %5d %9d %10.1e %10.1e %6d | %25.0f %8.0f %8.0f %8.0f %8.0f\n', n, nd, nh, r.dd_diff_mm, ...
        r.ends_yielded, r.interior_yielded, r.interface_eq_diff_mm, r.ref_diff_mm, fails, r.elastic_us, r.yield_us, r.slowest_us);
end
end
