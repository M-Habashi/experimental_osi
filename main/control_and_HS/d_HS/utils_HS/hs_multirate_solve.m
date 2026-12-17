function [pub, st] = hs_multirate_solve(fm_sum, n, k_hat, mr, st)
%HS_MULTIRATE_SOLVE Slow-rate part of the dual-rate plastic-hinge HS.
% One call per solver period (mr.period base samples). Idle: start a coarse time
% step over the L periods since the state time, with the mean fm of those
% samples. Busy: continue the return mapping, at most mr.iterations active-set
% iterations per call; when it has converged the state moves to the end of
% its coarse step. Same Newmark step, hinge law and active set as
% step_HS_nonlinear. The first base sample is not integrated (the interface task starts
% counting after it), so the frame and its clock start one sample later.
% pub = [x_floors; v_floors; a_floors; cp*p; state sample count; ok; L;
% iterations], published for hs_multirate_interface behind a rate transition.
% ok = 0 (latched, the interface task holds dd): active-set failure, a solve that
% cannot finish within mr.max_periods periods, a coarse step longer than that,
% or mr.guard_count starts in a row with k_hat above mr.k_adm(L). A k_hat that
% is not a number is ignored until the estimator has delivered a first finite
% value (it has none at the start of a test) and counts as a violation
% afterwards. st.T < 0 marks the first call; build st with
% hs_multirate_state(mr).
% Units: fm_sum [N], k_hat [N/m].
%#codegen
nf = numel(mr.cf);                          % from a size, so it is a constant for code generation
nh = numel(mr.Mp);
if st.T < 0                                  % first call: the state time is the current count
    st.T = n;
    st.fm_sum = fm_sum;
    st.tau = n*mr.dt/mr.time_scale_factor;
end
if isfinite(k_hat), st.k_seen = 1; end
if st.ok ~= 0 && st.busy == 0 && st.T >= 0
    L = round((n - st.T)/mr.period);
    if L > mr.max_periods
        st.ok = 0;
    elseif L >= 1
        st.violations = (st.violations + 1) ...
            *double(isfinite(mr.k_adm(L)) && st.k_seen ~= 0 && ~(k_hat <= mr.k_adm(L)));
        if st.violations >= mr.guard_count, st.ok = 0; end
        c = mr.newmark(L, :);
        st.tau_end = st.tau + L*mr.period*mr.dt/mr.time_scale_factor;
        [ag, st.record_end] = groundAcceleration(mr.time, mr.ag, st.tau_end, st.record_index);
        fm = (fm_sum - st.fm_sum)/(n - st.T);
        rhs = mr.g*ag + mr.f*(mr.force_sign*fm) ...
            + mr.M*(c(1)*st.x + c(3)*st.v + c(4)*st.a) ...
            + mr.C*(c(2)*st.x + c(5)*st.v + c(6)*st.a);
        st.trial = mr.Ai(:, :, L)*(rhs + mr.BD*st.p);
        st.xi = mr.DB*st.trial - mr.DH*st.p;
        st.active = double(abs(st.xi) > mr.Mp + 1e-7);
        st.sg = sign(st.xi);
        st.L = L;
        st.n_end = n;
        st.fm_sum_end = fm_sum;
        st.it = 0;
        st.busy = 1;
    end
end
if st.ok ~= 0 && st.busy ~= 0
    L = st.L;
    dp = zeros(nh, 1);
    done = st.it == 0 && ~any(st.active);
    used = 0;
    while ~done && used < mr.iterations && st.it < min(mr.max_iter, mr.max_periods*mr.iterations)
        used = used + 1;
        st.it = st.it + 1;
        active = st.active;
        dp = (mr.S(:, :, L).*(active*active') + diag(1 - active)) ...
            \(active.*(st.xi - st.sg.*mr.Mp));
        bad = active > 0 & st.sg.*dp < -1e-12;
        if any(bad)
            st.active(bad) = 0;
            continue
        end
        corrected = st.xi - mr.S(:, :, L)*dp;
        add = active == 0 & abs(corrected) > mr.Mp + 1e-5;
        if any(add)
            st.active(add) = 1;
            st.sg = st.sg + add.*(sign(corrected) - st.sg);
            continue
        end
        done = true;
    end
    if done
        c = mr.newmark(L, :);
        h = L*mr.period*mr.dt;
        x_next = st.trial + mr.Q(:, :, L)*dp;
        a_next = c(1)*(x_next - st.x) - c(3)*st.v - c(4)*st.a;
        st.v = st.v + h*(0.5*st.a + 0.5*a_next);
        st.x = x_next;
        st.a = a_next;
        st.p = st.p + dp;
        st.tau = st.tau_end;
        st.record_index = st.record_end;
        st.T = st.n_end;
        st.fm_sum = st.fm_sum_end;
        st.busy = 0;
        st.pub(1:3*nf+2) = [st.x(1:nf); st.v(1:nf); st.a(1:nf); mr.cp*st.p; st.T];
        st.pub(3*nf+4:3*nf+5) = [L; st.it];
    elseif st.it >= min(mr.max_iter, mr.max_periods*mr.iterations)
        st.ok = 0;
    end
end
st.pub(3*nf+3) = st.ok;
pub = st.pub;
end

function [ag, record_index] = groundAcceleration(time, acceleration, ...
        tau, record_index)
% Same interpolation as step_HS and step_HS_nonlinear.
last_index = numel(time);
if tau > time(last_index)
    ag = 0.0;
    record_index = last_index;
    return
end
while record_index < last_index && time(record_index + 1) < tau
    record_index = record_index + 1;
end
if record_index >= last_index
    ag = acceleration(last_index);
else
    t0 = time(record_index);
    t1 = time(record_index + 1);
    if t1 > t0
        fraction = (tau - t0)/(t1 - t0);
    else
        fraction = 0.0;
    end
    ag = acceleration(record_index) ...
        + fraction*(acceleration(record_index + 1) - acceleration(record_index));
end
end
