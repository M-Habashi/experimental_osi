function out = codegen_hs_multirate(hs, fm, n_sub, period, iterations, work_dir)
%CODEGEN_HS_MULTIRATE C code generation of the dual-rate HS functions with MATLAB Coder (desktop, no target).
% 1. Standalone C (static library, code only) of hs_multirate_interface and hs_multirate_solve with hs_mr as a
%    constant, as the MATLAB Function blocks of hs_multirate_blocks use them (generated, not compiled).
% 2. MEX of the same functions: dd of a replay with prescribed fm [N] against replay_hs_multirate in MATLAB [mm].
% 3. Execution time of one call in the MEX (shortest of 3 replays): the interface task, and the solver task by the
%    number of active-set iterations done in the call. Desktop times of compiled code, not target times.
% work_dir: folder for the generated files (not the current folder; the path is extended by it).
dt = 1/2048; repeats = 3;
mr = prepare_hs_multirate(hs, dt, n_sub, period, 8, iterations, Inf);
st0 = hs_multirate_state(mr);
prm = struct('external_K', true, 'adapt_K', false, 'K_min', 0, 'K_max', 1e7, 'guard_mm', Inf, 'osc_mm', Inf, 'osc_share', 0.5);
args_i = {0, 0, st0.pub, coder.Constant(mr), zeros(14, 1), 0, 0, coder.Constant(prm)};
args_s = {0, 0, 0, coder.Constant(mr), st0};
lib = coder.config('lib'); lib.GenCodeOnly = true; lib.GenerateReport = false;
codegen('-config', lib, '-d', fullfile(work_dir, 'lib_interface'), 'hs_multirate_interface', '-args', args_i);
codegen('-config', lib, '-d', fullfile(work_dir, 'lib_solve'), 'hs_multirate_solve', '-args', args_s);
mx = coder.config('mex'); mx.IntegrityChecks = false; mx.ResponsivenessChecks = false;
mx.GenerateReport = false; mx.ConstantInputs = 'Remove';
codegen('-config', mx, '-d', fullfile(work_dir, 'mex_interface'), '-o', fullfile(work_dir, 'hs_mr_interface_mex'), ...
    'hs_multirate_interface', '-args', args_i);
codegen('-config', mx, '-d', fullfile(work_dir, 'mex_solve'), '-o', fullfile(work_dir, 'hs_mr_solve_mex'), ...
    'hs_multirate_solve', '-args', args_s);
addpath(work_dir);
n = numel(fm); dd = zeros(n, 1);
t_solve = inf(ceil(n/period), 1); t_ifc = inf(n, 1); done = zeros(size(t_solve)); started = done;
for r = 1:repeats
    st = st0; ifc = zeros(14, 1); seen = st.pub; last = st.pub;
    for k = 1:n
        solver_sample = mod(k - 1, period) == 0;
        if solver_sample, seen = last; end
        t = tic; [dd(k), fm_sum, count, ifc] = hs_mr_interface_mex(fm(k), 0, seen, ifc, 0, 0); t_ifc(k) = min(t_ifc(k), toc(t));
        if solver_sample
            j = (k - 1)/period + 1; before = st.it*(st.busy ~= 0); started(j) = st.busy == 0;
            t = tic; [last, st] = hs_mr_solve_mex(fm_sum, count, 0, st); t_solve(j) = min(t_solve(j), toc(t));
            done(j) = st.it - before;
        end
    end
end
assert(st.ok == 1)
started(1) = -1;                             % the first call starts nothing: left out of the statistics
q = @(x) [median(x) quantile(x, 0.99) max(x)]*1e6;
out = struct('n_sub', n_sub, 'period', period, 'iterations', iterations, 'dof', size(mr.K, 1), 'hinge_rows', numel(mr.Mp), ...
    'dd_diff_mm', max(abs(dd - replay_hs_multirate(mr, fm, 0))), 'interface_us', q(t_ifc), ...
    'elastic_us', q(t_solve(started == 1 & done == 0)), 'start_and_iteration_us', q(t_solve(started == 1 & done >= 1)), ...
    'calls', [nnz(started == 1 & done == 0), nnz(started == 1 & done >= 1), nnz(started == 0)], ...
    'period_us', period*dt*1e6);
if any(started == 0), out.continued_us = q(t_solve(started == 0)); end
fprintf(['generated code, n_sub %d (%d DOFs, %d hinge rows), period %d samples (%.0f us), %d iteration(s) per period: ' ...
    'dd against the MATLAB replay within %.1e mm\n'], n_sub, out.dof, out.hinge_rows, period, out.period_us, iterations, out.dd_diff_mm);
fprintf('  time per call [us], median / 99 %% / longest: interface task %.1f / %.1f / %.1f\n', out.interface_us);
fprintf('  solver task, elastic step (%d calls) %.0f / %.0f / %.0f; step with an active-set iteration (%d calls) %.0f / %.0f / %.0f\n', ...
    out.calls(1), out.elastic_us, out.calls(2), out.start_and_iteration_us);
end
