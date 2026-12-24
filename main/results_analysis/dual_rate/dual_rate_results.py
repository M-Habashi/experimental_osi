"""Results of the dual-rate tests 14a to 14d, 16a, 16b, 17a and 17c for the multi-time-step report (analysis workstation, Python).

    python dual_rate_results.py RECORD.mat [--single TEST4.mat] [--repeat TEST3.mat TEST10.mat] [--k0 6.79] [--out FOLDER]
    python dual_rate_results.py --selftest

Reads the record saved by main_ColumnSetup.m (v7.3). The coarse steps come from the log of the target (dual_rate_log). The dual-rate
frame is also replayed with the logged f_m, u_m and Robin stiffness, and "replay agrees" is true only if the replayed command is within
1e-6 mm of the logged one and the replayed sequence of coarse steps and iterations equals the logged one at every sample. Quantities that need
the replay (u_N, yielded ends) are valid only then. Prints and saves (JSON, PDF):
  J_N, J_P  error of u_N and u_m against the reference structure [%] (frame of the test with the SP5 connection model scaled
            to --k0, the stiffness identified in test 1 [kN/mm]); motion part of the record
  parts     the RMS error of u_N in regular steps, in extended coarse steps and in the 0.1 s after each of them [% of the RMS reference],
            against the reference structure, and against a replay with a solver period of one sample (integration error alone)
  complete  true if the record covers the whole ground motion without a pause or a guard code. "difference at most 5 %" is true only for a
            complete record whose replay agrees
  tracking  largest |u_N - u_m| [mm], delay between u_N and u_m [ms]
  events    solves, extended solves, largest coarse step, active-set iterations, yielded member ends, guard code
  ranges    applied Robin stiffness, posterior mean and 5 to 95 % quantiles of the tangent stiffness while the specimen moves [k0 of SP5],
            and whether each quantity stayed in the range of the common Lyapunov function (CERTIFIED)
  Robin updates  changes of the applied Robin stiffness, and of the estimate (16a, 16b, 17a, 17c: event-triggered update)
  compensator    16b and 17c: range of its weight during the motion and the number of changes of its target; the replayed weight must equal the log
  --single  RMS difference of u_N to a single-rate test with the same coupling [%] (14a and 16a: test 4, 14d: test 3). Both records start at the start of
            the ground motion. "original time axis" is the value of the 5 % criterion, since 23 December (after test 14a) without the first
            and the last second. "with the edges" is the value used before. "aligned" is the smallest value for shifts of
            at most 4 samples (1.95 ms), information only.
  --repeat  the same two values between two repeated single-rate tests (tests 3 and 10): the scatter that a difference has to exceed
Needs MTS_RTHS (environment variable MTS_RTHS, default ~/Documents/MTS_RTHS), numpy, scipy, h5py, matplotlib."""
import argparse
import json
import os
import sys
import tempfile
from pathlib import Path

import h5py
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np
from scipy.signal import butter, lfilter, sosfiltfilt

MTS = Path(os.environ.get('MTS_RTHS', Path.home() / 'Documents/MTS_RTHS'))
sys.path[:0] = [str(MTS / 'numericalSimulation'), str(MTS / 'transferSystem')]
import hinge_frame as HF  # noqa: E402
import transfer_system as TS  # noqa: E402

RS, FS = HF.RS, 2048
K_SP5 = 6.788                                                       # [kN/mm]
EDGE = FS                                                           # samples left out at both ends of the comparison of two tests
AFTER = round(.1 * FS)                                              # samples after an extended coarse step
CERTIFIED = dict(coarse_steps=(4, 8, 12), K_R=(0., 1.1), k_t=(.28, 1.02))      # MTS_RTHS/trail16, gain 2, elastic frame: not valid for the tests at gain 1
LEAD = TS.D['compensator']['b'], TS.D['compensator']['a']           # lead filter pl_sp4_codesign.mat


class DualRate:
    """hs_multirate_interface.m and hs_multirate_solve.m (one element per member gives the same response): one iteration per
    solver period of `period` samples, coarse steps of at most 16 samples. step(u_m [m], f_m [N]) -> u_N [mm].
    On the target the solver reads the outputs of the interface task of the sample before its own (record of test 14d, 22 Dec 2026:
    command reproduced within 1e-10 mm). The first coarse step then has 3 samples, and the ground motion leads by one sample."""

    def __init__(self, strength, period=4, ground=1.):
        self.fr, self.P, self.max = HF.HingeFrame(strength, ground), period, 16 // period
        z = np.zeros(3)
        self.seen = self.last = (z, z, z, 0., 0)
        self.k = self.n = self.counting = 0
        self.kr = self.fsum = self.dd = self.fT = 0.
        self.T, self.busy, self.fault, self.solves = 0, None, 0, []
        if period == 1:
            self.fr.t = RS.DT                                       # the tests integrate the ground motion one sample ahead
        self.new, self.pub = (0, 0), (0, 0)                         # (coarse step [periods], iterations): last solve, published

    def step(self, um, fm):
        fr, hit = self.fr, self.k % self.P == 0
        self.k += 1
        n, fsum = self.n, self.fsum
        if hit:
            self.seen, self.pub = self.last, self.new
        x, v, a, plastic, T = self.seen
        if self.counting and not self.fault:
            self.n += 1
            t = (self.n - T) * RS.DT
            un = (-fr.cF * (fm - self.kr * um) + plastic - fr.cf @ (x + v * t + a * t * t / 2)) / (1 + fr.cF * self.kr)
            self.dd = 1e3 * un
            self.fsum += fm + self.kr * (un - um)
        if hit:
            self.counting = 1
            if self.busy is None and not self.fault:
                L = int((n - self.T) / self.P + .5)
                if L > self.max:
                    self.fault = 6
                elif L >= 1:
                    fr.set_step(L * self.P)
                    xn, pn, it, _ = fr.solve((fsum - self.fT) / (n - self.T))
                    self.busy = [max(1, it), xn, pn, n, fsum, L, it]
            if self.busy is not None and not self.fault:
                self.busy[0] -= 1
                if self.busy[0] == 0:
                    _, xn, pn, self.T, self.fT, L, it = self.busy
                    fr.commit(xn, pn)
                    self.busy = None
                    self.last = (fr.x[:3].copy(), fr.v[:3].copy(), fr.a[:3].copy(), float(fr.cp @ fr.p), self.T)
                    self.solves.append((self.k, L * self.P, it))
                    self.new = (L, it)
                elif self.busy[6] - self.busy[0] >= self.max:
                    self.fault = 5
        return self.dd


def adaptive_stiffness(fm, um, am, m_hat, pause, p):
    """K_R and the estimate K_hat [N/m] of step_HS_robin.m (adapt_K, force sign 1, eta_K 1) after every sample: regularized affine fit with
    forgetting. K_R takes the estimate when they differ by more than K_event max(K_R, 0.3 K_cal)."""
    n_up, (lo, hi) = int(p['update_n'][0]), p['M_phys']
    K, count, s, out = min(max(p['K_cal'][0], p['K_min'][0]), p['K_max'][0]), 0, np.zeros(5), np.zeros((len(fm), 2))
    KR, band = K, p.get('K_event', [0.])[0]
    b, eps = 1 - np.exp(-n_up / FS / p['T_K'][0]), p['eps_u'][0]
    for k in range(len(fm)):
        if pause[k] == 0:
            count += 1
            if count % n_up == 0:
                f = fm[k] - (m_hat[k] if lo <= m_hat[k] <= hi else p['M0'][0]) * am[k]
                s += b * (np.array([1., um[k], f, um[k] * f, um[k] ** 2]) - s)
                K = (s[3] - s[1] * s[2] / s[0] + eps * s[0] * p['K_cal'][0]) / (s[4] - s[1] ** 2 / s[0] + eps * s[0])
                K = min(max(K, p['K_min'][0]), p['K_max'][0])
                if abs(K - KR) > band * max(KR, .3 * p['K_cal'][0]):
                    KR = K
        out[k] = KR, K
    return out.T


def compensator_weight(K_R, stop, c):
    """compensation gain of the feedforward compensator after every sample and the number of changes of its target (compensator_weight.m)"""
    target = np.clip((1 - 1.75 * (K_R / c['K0'][0] - .9)) / 2, 0, c['weight'][0])
    g, d, out = 0., 1 / (FS * c['ramp'][0]), np.zeros(len(K_R))
    for k, t in enumerate(target):
        if not stop[k]:
            g += min(max(t - g, -d), d)
        out[k] = g
    return out, int(np.count_nonzero(np.diff(target)))


def read(path):
    """time histories as columns; the settings needed here"""
    with h5py.File(path, 'r') as f:
        r = f['result']
        col = lambda a: np.asarray(a) if a.shape[0] > a.shape[1] else np.asarray(a).T
        d = {k: col(r[k])[:, 0] for k in ('dd', 'dc', 'dm', 'fm', 'dd_pause_enable_log')}
        d['log'] = col(r['robin_log'])
        d['steps'] = col(r['dual_rate_log']) if 'dual_rate_log' in r and 'MATLAB_empty' not in r['dual_rate_log'].attrs else None
        num = lambda k, default: float(np.asarray(r['hs'][k]).ravel()[0]) if k in r['hs'] else default
        d.update(strength=num('hinge_strength', 1.), period=int(num('dual_rate_period', 4)), source=int(num('robin_source', 0)),
                 intensity=num('intensity_factor', .25), gain=num('command_gain', 1.), dual=num('dual_rate', 0.) > 0)
        if d['source'] == 0 and d['dual']:
            p = {k: np.asarray(r['hs_robin'][k]).ravel() for k in ('K_cal', 'K_min', 'K_max', 'M0', 'M_phys', 'eps_u', 'T_K', 'update_n')}
            if 'K_event' in r['hs_robin']:
                p['K_event'] = np.asarray(r['hs_robin']['K_event']).ravel()
            d['law'], d['K_hat'] = adaptive_stiffness(d['fm'], 1e-3 * d['dm'], 9.80665 * col(r['am'])[:, 0], col(r['m_hat'])[:, 0], d['dd_pause_enable_log'], p)
        if num('compensator_switched', 0.) and num('command_gain', 1.):
            c = {k: np.asarray(r['hs_comp'][k]).ravel() for k in ('K0', 'weight', 'ramp')}
            stop = (d['dd_pause_enable_log'] != 0) | (d['log'][:, 9] != 0)
            d['gamma'], d['changes'] = compensator_weight(d['law'], stop, c)
            d['ff'] = np.asarray(r['hs_ff']) if r['hs_ff'].shape[0] == 2 else np.asarray(r['hs_ff']).T
        if 'dual_rate_test' in r['hs']:
            d['test'] = ''.join(chr(c) for c in np.asarray(r['hs']['dual_rate_test']).ravel())
    return d


def replay(d, period=None):
    """u_N [mm], the published (coarse step [periods], iterations) and K_R [N/m] of a dual-rate record at every sample, from the first
    solver sample after the release of the pause. ``period`` [samples] replaces the solver period of the test."""
    n, release = len(d['fm']), int(np.argmax(d['dd_pause_enable_log'] == 0))
    k0 = -(-release // d['period']) * d['period']
    s = DualRate(d['strength'], period or d['period'], d['intensity'] / .25)
    un, pub, kr = np.zeros(n), np.zeros((n, 2), int), np.zeros(n)
    trip, k_ext = d['log'][:, 9], d['law'] if 'law' in d else d['log'][:, 8]
    if 'law' in d:
        s.kr = k_ext[max(k0 - 1, 0)]
    for k in range(k0, n):
        if trip[k] or s.fault or d['dd_pause_enable_log'][k]:
            un[k:], pub[k:], kr[k:] = un[k - 1], pub[k - 1], kr[k - 1]
            break
        kr[k] = s.kr
        un[k] = s.step(1e-3 * d['dm'][k], d['fm'][k])
        pub[k] = s.pub
        if 'law' in d:
            s.kr = k_ext[k]
        elif d['source'] > 0 and np.isfinite(k_ext[k]):
            s.kr = min(max(k_ext[k], 0.), 1.5e6 * K_SP5)
    return un, k0, s, pub, kr


def compare_events(logged, pub, period):
    """Samples at which the logged and the replayed (coarse step, iterations) differ, for the best constant offset of the log (the
    logging of a rate transition can add up to one solver period), and that offset [samples]"""
    n = len(pub)
    wrong = {j: int((logged[j:n] != pub[:n - j]).any(axis=1).sum()) for j in range(period + 1)}
    j = min(wrong, key=wrong.get)
    return wrong[j], j


def coarse_steps(solves, start, n, period):
    """Integrated coarse step [samples] at every sample, the first sample of every extended one, and masks of the extended coarse steps
    and of the other samples within AFTER behind them. A solve covers the samples between the state it starts from and its own state,
    which it publishes later: the logged coarse step is not the integration interval."""
    k, m, it = np.array(solves).T
    ends = np.cumsum(m)
    assert (ends == k - 1 - (np.maximum(it, 1) - 1) * period).all()
    step, after = np.zeros(n, int), np.zeros(n, bool)
    step[start:start + ends[-1]] = np.repeat(m, m)
    starts = start + (ends - m)[m > period]
    for a in starts:
        after[a + step[a]:a + step[a] + AFTER] = True
    during = step > period
    return step, starts, during, after & ~during


def single_rate(path):
    """u_N [mm] of a single-rate test from the start of the motion part (lead filter inverted)"""
    q = read(path)
    assert not q['dual'], f'{path} is a dual-rate record'
    k = int(np.argmax(q['dd_pause_enable_log'] == 0)) + RS.RECORD.start
    return lfilter(LEAD[1], LEAD[0], q['dd']), k


def difference(u, k, v, n):
    """RMS difference of ``u`` to ``v[k:k + n]`` [% of v] without EDGE samples at both ends: on the original time axis, smallest for shifts
    of at most 4 samples, that shift; then with the edges, and without them below 20 Hz (response without the measurement noise)"""
    out = {}
    size = lambda x, y: float(100 * np.linalg.norm(x - y) / np.linalg.norm(y))
    full = size(u[:len(v) - k], v[k:k + n])
    low = [sosfiltfilt(butter(4, 20, fs=FS, output='sos'), x)[EDGE:-EDGE] for x in (u[:len(v) - k], v[k:k + n])]
    u, k, n = u[EDGE:-EDGE], k + EDGE, n - 2 * EDGE
    for j in range(-4, 5):
        x = v[k + j:][:n]
        out[j] = size(u[:len(x)], x)
    j = min(out, key=out.get)
    return {'original time axis [%]': out[0], 'aligned [%]': out[j], 'shift [samples]': j,
            'with the edges [%]': full, 'below 20 Hz [%]': size(*low)}


def lag(a, b, most=200):
    """delay of b behind a [ms], from the largest correlation, with a parabola through its three values"""
    c = [a[most:-most] @ b[most + j:len(b) - most + j] for j in range(-most, most + 1)]
    i = min(max(int(np.argmax(c)), 1), 2 * most - 1)
    return 1e3 / FS * (i - most + .5 * (c[i - 1] - c[i + 1]) / (c[i - 1] - 2 * c[i] + c[i + 1]))


def analyse(path, k0_id=K_SP5, single=None, out=None, repeat=None):
    d = read(path)
    assert d['dual'], 'not a dual-rate record'
    un, start, s, pub, kr = replay(d)
    active = d['dd_pause_enable_log'] == 0
    command = un + d['gamma'] * (lfilter(*d['ff'], un) - un) if 'gamma' in d else un
    e_cmd = float(np.abs(lfilter(*LEAD, command) - d['dd'])[active].max())
    w = slice(start + RS.RECORD.start, min(start + RS.RECORD.stop, len(un)))
    complete = bool(len(un) >= start + RS.RECORD.stop and active[start:start + RS.RECORD.stop].all() and not d['log'][:, 9].any())
    ref = HF.reference(d['strength'], k0_id / K_SP5, ground_scale=d['intensity'] / .25)[0][:, 3]
    ref = ref[RS.RECORD.start:RS.RECORD.start + w.stop - w.start]
    um = d['dm']
    err = lambda x: float(100 * np.linalg.norm(x - ref) / np.linalg.norm(ref))
    L = np.array(s.solves)
    r = dict(record=str(path), test=d.get('test'), complete=complete, replay_minus_logged_command_mm=e_cmd, J_N=err(un[w]), J_P=err(um[w]),
             peak_u_N_mm=float(np.abs(un[w]).max()), max_gap_mm=float(np.abs(un - um)[active].max()), delay_ms=lag(un[w], um[w]),
             ends_yielded=int((s.fr.p != 0).sum()), guard_code=int(d['log'][:, 9].max()))
    # events: the log of the target, checked against the replay
    logged = pub if d['steps'] is None else np.rint(d['steps'][:, :2]).astype(int)
    wrong, offset = compare_events(logged, pub, d['period'])
    _, _, during, after = coarse_steps(s.solves, start, len(un), d['period'])
    n_long = int((L[:, 1] > d['period']).sum())
    if wrong:                                                       # the log merges extended solves that follow each other
        n_long = int((np.diff(np.r_[0, logged[:, 0] > 1]) == 1).sum())
    r['events'] = dict(source='replay (no log in the record)' if d['steps'] is None else 'log of the target', extended_solves=n_long,
                       largest_coarse_step_samples=int(logged[:, 0].max() * d['period']), most_iterations=int(logged[:, 1].max()),
                       coarse_steps_samples=[int(x) * d['period'] for x in np.unique(logged[logged[:, 0] > 0, 0])],
                       replay=dict(solves=len(L), extended_solves=int((L[:, 1] > d['period']).sum()), samples_that_differ=wrong,
                                   offset_samples=offset))
    r['replay agrees'] = bool(d['steps'] is not None and wrong == 0 and e_cmd < 1e-6)
    if 'law' in d:
        r['Robin updates'] = dict(applied=int(np.count_nonzero(np.diff(d['law'][active]))), estimates=int(np.count_nonzero(np.diff(d['K_hat'][active]))))
    if 'gamma' in d:
        off = float(np.abs(d['steps'][:, 2] - d['gamma'])[active].max())
        r['compensator'] = dict(changes=d['changes'], weight=[float(d['gamma'][w].min()), float(d['gamma'][w].max())], weight_minus_log=off)
        r['replay agrees'] &= off < 1e-9
    # error of u_N in and after the extended coarse steps
    fine = replay(d, period=1)[0]
    size = np.sqrt(np.mean(ref ** 2))
    parts = dict(regular=~(during | after)[w], extended=during[w], after=after[w])
    r['error of u_N by part'] = {
        k: dict(samples=int(m.sum()), against_reference=float(100 * np.sqrt(np.mean((un[w] - ref)[m] ** 2)) / size),
                integration=float(100 * np.sqrt(np.mean((un[w] - fine[w])[m] ** 2)) / size)) if m.any() else None for k, m in parts.items()}
    # ranges of the stiffnesses against those of the common Lyapunov function
    v = np.abs(np.gradient(sosfiltfilt(butter(2, 5, fs=FS, output='sos'), um)) * FS)
    ok = (v > 1.) & active & (d['log'][:, 7] > 0) & (np.arange(len(um)) >= w.start) & (np.arange(len(um)) < w.stop)
    span = lambda lo, hi: [round(float(np.nanmin(lo)) / K_SP5, 3), round(float(np.nanmax(hi)) / K_SP5, 3)] if np.isfinite(lo).any() else None
    r['ranges [k0 of SP5]'] = g = dict(
        robin=[round(float(f(kr[w])) / 1e6 / K_SP5, 3) for f in (np.min, np.max)], tangent_posterior_mean=span(d['log'][ok, 2], d['log'][ok, 2]),
        tangent_posterior_5_to_95=span(d['log'][ok, 3], d['log'][ok, 4]))
    inside = lambda x, lim: None if x is None else bool(x[0] >= lim[0] and x[1] <= lim[1])
    r['in the range of the common Lyapunov function'] = dict(
        command_gain=d.get('gain') == 2, coarse_steps=set(r['events']['coarse_steps_samples']) <= set(CERTIFIED['coarse_steps']), robin=inside(g['robin'], CERTIFIED['K_R']),
        tangent_posterior_mean=inside(g['tangent_posterior_mean'], CERTIFIED['k_t']),
        tangent_posterior_5_to_95=inside(g['tangent_posterior_5_to_95'], CERTIFIED['k_t']), elastic_frame=r['ends_yielded'] == 0)
    if single:
        v6, k6 = single_rate(single)
        r['difference to the single-rate test'] = q = difference(un[w], k6, v6, w.stop - w.start)
        r['difference at most 5 %'] = complete and r['replay agrees'] and len(v6) >= k6 + w.stop - w.start and q['original time axis [%]'] <= 5.
    if repeat:
        (a, ka), (b, kb) = map(single_rate, repeat)
        r['difference between the repeated tests'] = difference(b[kb:kb + w.stop - w.start], ka, a, w.stop - w.start)
    out = Path(out or Path(path).parent)
    stem = Path(path).stem
    (out / f'{stem}_dual_rate.json').write_text(json.dumps(r, indent=1) + '\n')
    t = np.arange(w.stop - w.start) / FS
    fig, ax = plt.subplots(3, 1, figsize=(6.5, 5.6), layout='constrained')
    ax[0].plot(t, ref, 'k', lw=1.2, label='reference')
    ax[0].plot(t, un[w], 'C0', lw=.9, label='$u_N$')
    ax[0].plot(t, um[w], 'C3--', lw=.9, label='$u_m$')
    ax[0].set(xlabel='time [s]', ylabel='displacement [mm]', xlim=(0, t[-1]))
    ax[0].legend(ncols=3, frameon=False, loc='upper right')
    ax[1].plot(t, logged[w, 0] * d['period'], 'C0', lw=.8)
    ax[1].set(xlabel='time [s]', ylabel='coarse step [samples]', xlim=(0, t[-1]), ylim=(0, 17), yticks=(0, 4, 8, 12, 16))
    ax[2].plot(um[w], d['fm'][w] / 1e3, 'C3', lw=.7)
    ax[2].set(xlabel='$u_m$ [mm]', ylabel='$f_m$ [kN]')
    fig.savefig(out / f'{stem}_dual_rate.pdf')
    plt.close(fig)
    return r


def selftest():
    """Synthetic record: the recorded u_m and f_m of a test, the replayed command and events as log. Then one wrong event in the log."""
    n = 30 * FS
    rng = np.random.default_rng(1)
    um = 1.5 * np.sin(2 * np.pi * 2.4 * np.arange(n) / FS) * np.minimum(np.arange(n) / FS / 8, 1)
    d = dict(dm=um, fm=5.5e3 * um + rng.normal(0, 5, n), dd_pause_enable_log=(np.arange(n) < 1003).astype(float), log=np.zeros((n, 10)),
             strength=.1, period=4, source=0, intensity=.25)
    d['log'][:, 2:6] = np.array([5., 4., 6., 4.5])
    d['log'][:, 7] = 1.
    law = dict(K_cal=8121605.67, K_min=0., K_max=8676929.14, M0=29.3, M_phys=[19.05, 39.56], eps_u=1e-8, T_K=.5, update_n=41., K_event=.1)
    comp, ff = dict(K0=5e6, weight=.5, ramp=.1), np.array([[.3, .2, 0.], [1., -.6, .1]])
    d['law'], d['K_hat'] = adaptive_stiffness(d['fm'], 1e-3 * um, 0 * um, 0 * um, d['dd_pause_enable_log'], {k: np.atleast_1d(v) for k, v in law.items()})
    un, start, s, pub, _ = replay(d)
    assert pub[:, 0].max() > 1, 'no extended solve in the self-test'
    with tempfile.TemporaryDirectory() as tmp:
        def write(name, steps, dual=1., gamma=None):
            with h5py.File(f'{tmp}/{name}.mat', 'w') as f:
                g = f.create_group('result')
                for k, x in dict(dd=lfilter(*LEAD, un if gamma is None else un + gamma * (lfilter(*ff, un) - un)), dc=um, dm=um, am=0 * um, m_hat=0 * um, fm=d['fm'], dd_pause_enable_log=d['dd_pause_enable_log']).items():
                    g[k] = x[None]
                g['robin_log'], g['dual_rate_log'] = d['log'].T, np.c_[steps, np.zeros(n) if gamma is None else gamma].T.astype(float)
                g['hs/compensator_switched'], g['hs_ff'] = np.array([[float(gamma is not None)]]), ff.T
                for k, x in comp.items():
                    g[f'hs_comp/{k}'] = np.atleast_2d(x)
                for k, x in dict(hinge_strength=.1, dual_rate_period=4, robin_source=0, intensity_factor=.25, dual_rate=dual).items():
                    g[f'hs/{k}'] = np.array([[x]], float)
                for k, x in law.items():
                    g[f'hs_robin/{k}'] = np.atleast_2d(x)
            return f'{tmp}/{name}.mat'
        good, single = write('good', pub), write('single', pub, 0.)
        bad = pub.copy()
        bad[20000:20004, 0] = 3
        gamma, changes = compensator_weight(d['law'], d['dd_pause_enable_log'] != 0, {k: [v] for k, v in comp.items()})
        assert changes > 0, 'constant compensation gain in the self-test'
        c = analyse(write('comp', pub, gamma=gamma))
        a, b = analyse(good, single=single, repeat=(single, single)), analyse(write('bad', bad))
    assert a['replay agrees'] and a['events']['extended_solves'] == a['events']['replay']['extended_solves'], a['events']
    assert c['replay agrees'] and c['compensator']['changes'] == changes and c['Robin updates']['applied'] < c['Robin updates']['estimates'], c
    assert not b['replay agrees'] and b['events']['largest_coarse_step_samples'] == 12, b['events']
    assert not a['complete'] and not a['difference at most 5 %'], 'a record of 30 s must not pass'
    assert a['difference between the repeated tests']['original time axis [%]'] < 1e-9
    assert abs(a['ranges [k0 of SP5]']['robin'][0] - 5.5 / K_SP5) < .1 and not a['in the range of the common Lyapunov function']['elastic_frame']
    print(json.dumps(a, indent=1))
    print('SELF-TEST PASSED')


if __name__ == '__main__':
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument('record', nargs='?')
    a.add_argument('--single')
    a.add_argument('--repeat', nargs=2)
    a.add_argument('--k0', type=float, default=K_SP5)
    a.add_argument('--out')
    a.add_argument('--selftest', action='store_true')
    a = a.parse_args()
    if a.selftest:
        selftest()
    else:
        print(json.dumps(analyse(a.record, a.k0, a.single, a.out, a.repeat), indent=1))
