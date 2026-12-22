"""Results of the dual-rate tests 14a to 14c for the multi-time-step report (analysis workstation, Python).

    python dual_rate_results.py RECORD.mat [--single RECORD.mat] [--k0 6.79] [--out FOLDER]

Reads the record saved by main_ColumnSetup.m (v7.3), replays the dual-rate frame with the logged f_m, u_m and Robin stiffness,
and checks the replay against the logged command (after the lead filter). Prints and saves (JSON, PDF):
  J_N, J_P  error of u_N and u_m against the reference structure [%] (frame of the test with the SP5 connection model scaled
            to --k0, the stiffness identified in test 1 [kN/mm]); motion part of the record
  tracking  largest |u_N - u_m| [mm], delay between u_N and u_m [ms]
  events    solves, solves longer than one period, largest coarse step, active-set iterations, yielded member ends, guard code
  --single  RMS difference of u_N to a single-rate test with the same coupling [%], after a shift of at most 4 samples (14a: test 6)
Needs MTS_RTHS (environment variable MTS_RTHS, default ~/Documents/MTS_RTHS), numpy, scipy, h5py, matplotlib."""
import argparse
import json
import os
import sys
from pathlib import Path

import h5py
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np
from scipy.signal import lfilter

MTS = Path(os.environ.get('MTS_RTHS', Path.home() / 'Documents/MTS_RTHS'))
sys.path[:0] = [str(MTS / 'numericalSimulation'), str(MTS / 'transferSystem')]
import hinge_frame as HF  # noqa: E402
import transfer_system as TS  # noqa: E402

RS, FS = HF.RS, 2048
K_SP5 = 6.788                                                       # [kN/mm]
LEAD = TS.D['compensator']['b'], TS.D['compensator']['a']           # lead filter pl_sp4_codesign.mat


class DualRate:
    """hs_multirate_interface.m and hs_multirate_solve.m (one element per member gives the same response): one iteration per
    solver period of `period` samples, coarse steps of at most 16 samples. step(u_m [m], f_m [N]) -> u_N [mm]."""

    def __init__(self, strength, period=4, ground=1.):
        self.fr, self.P, self.max = HF.HingeFrame(strength, ground), period, 16 // period
        z = np.zeros(3)
        self.seen = self.last = (z, z, z, 0., 0)
        self.k = self.n = self.counting = 0
        self.kr = self.fsum = self.dd = self.fT = 0.
        self.T, self.busy, self.fault, self.solves = 0, None, 0, []

    def step(self, um, fm):
        fr, hit = self.fr, self.k % self.P == 0
        self.k += 1
        if hit:
            self.seen = self.last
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
                L = round((self.n - self.T) / self.P)
                if L > self.max:
                    self.fault = 6
                elif L >= 1:
                    fr.set_step(L * self.P)
                    xn, pn, it, _ = fr.solve((self.fsum - self.fT) / (self.n - self.T))
                    self.busy = [max(1, it), xn, pn, self.n, self.fsum, L, it]
            if self.busy is not None and not self.fault:
                self.busy[0] -= 1
                if self.busy[0] == 0:
                    _, xn, pn, self.T, self.fT, L, it = self.busy
                    fr.commit(xn, pn)
                    self.busy = None
                    self.last = (fr.x[:3].copy(), fr.v[:3].copy(), fr.a[:3].copy(), float(fr.cp @ fr.p), self.T)
                    self.solves.append((self.k, L * self.P, it))
                elif self.busy[6] - self.busy[0] >= self.max:
                    self.fault = 5
        return self.dd


def read(path):
    """time histories as columns; the settings needed here"""
    with h5py.File(path, 'r') as f:
        r = f['result']
        col = lambda a: np.asarray(a) if a.shape[0] > a.shape[1] else np.asarray(a).T
        d = {k: col(r[k])[:, 0] for k in ('dd', 'dc', 'dm', 'fm', 'dd_pause_enable_log')}
        d['log'] = col(r['robin_log'])
        d['steps'] = col(r['dual_rate_log']) if 'dual_rate_log' in r and r['dual_rate_log'].shape[0] < 9e9 \
            and 'MATLAB_empty' not in r['dual_rate_log'].attrs else None
        num = lambda k, default: float(np.asarray(r['hs'][k]).ravel()[0]) if k in r['hs'] else default
        d.update(strength=num('hinge_strength', 1.), period=int(num('dual_rate_period', 4)), source=int(num('robin_source', 0)),
                 intensity=num('intensity_factor', .25), dual=num('dual_rate', 0.) > 0)
        if 'dual_rate_test' in r['hs']:
            d['test'] = ''.join(chr(c) for c in np.asarray(r['hs']['dual_rate_test']).ravel())
    return d


def replay(d):
    """u_N [mm] of a dual-rate record, from the first solver sample after the release of the pause"""
    n, release = len(d['fm']), int(np.argmax(d['dd_pause_enable_log'] == 0))
    k0 = -(-release // d['period']) * d['period']
    s = DualRate(d['strength'], d['period'], d['intensity'] / .25)
    un = np.zeros(n)
    trip, k_ext = d['log'][:, 9], d['log'][:, 8]
    for k in range(k0, n):
        if trip[k] or s.fault or d['dd_pause_enable_log'][k]:
            un[k:] = un[k - 1]
            break
        un[k] = s.step(1e-3 * d['dm'][k], d['fm'][k])
        if d['source'] > 0 and np.isfinite(k_ext[k]):
            s.kr = min(max(k_ext[k], 0.), 1.5e6 * K_SP5)
    return un, k0, s


def lag(a, b, most=200):
    """delay of b behind a [ms], from the largest correlation, with a parabola through its three values"""
    c = [a[most:-most] @ b[most + j:len(b) - most + j] for j in range(-most, most + 1)]
    i = min(max(int(np.argmax(c)), 1), 2 * most - 1)
    return 1e3 / FS * (i - most + .5 * (c[i - 1] - c[i + 1]) / (c[i - 1] - 2 * c[i] + c[i + 1]))


def analyse(path, k0_id=K_SP5, single=None, out=None):
    d = read(path)
    assert d['dual'], 'not a dual-rate record'
    un, start, s = replay(d)
    active = d['dd_pause_enable_log'] == 0
    e_cmd = float(np.abs(lfilter(*LEAD, un) - d['dd'])[active].max())
    w = slice(start + RS.RECORD.start, min(start + RS.RECORD.stop, len(un)))
    ref = HF.reference(d['strength'], k0_id / K_SP5, ground_scale=d['intensity'] / .25)[0][:, 3]
    ref = ref[RS.RECORD.start:RS.RECORD.start + w.stop - w.start]
    um = d['dm']
    err = lambda x: float(100 * np.linalg.norm(x - ref) / np.linalg.norm(ref))
    L = np.array(s.solves)
    r = dict(record=str(path), test=d.get('test'), replay_minus_logged_command_mm=e_cmd, J_N=err(un[w]), J_P=err(um[w]),
             peak_u_N_mm=float(np.abs(un[w]).max()), max_gap_mm=float(np.abs(un - um)[active].max()), delay_ms=lag(un[w], um[w]),
             solves=len(L), long_solves=int((L[:, 1] > d['period']).sum()), largest_coarse_step_samples=int(L[:, 1].max()),
             most_iterations=int(L[:, 2].max()), ends_yielded=int((s.fr.p != 0).sum()), guard_code=int(d['log'][:, 9].max()))
    if d['steps'] is not None:                                      # coarse steps logged on the target against the replay
        r['largest_coarse_step_logged_samples'] = int(d['steps'][:, 0].max() * d['period'])
    if single:
        q = read(single)
        assert not q['dual']
        u1 = lfilter(LEAD[1], LEAD[0], q['dd'])                     # u_N of the single-rate test: lead filter inverted
        k1 = int(np.argmax(q['dd_pause_enable_log'] == 0))
        # the clocks of the two frames start at a sample of their own task: best of a shift of up to 4 samples
        diff = {}
        for j in range(-4, 5):
            u = u1[k1 + RS.RECORD.start + j:][:w.stop - w.start]
            diff[j] = float(100 * np.linalg.norm(un[w][:len(u)] - u) / np.linalg.norm(u))
        j = min(diff, key=diff.get)
        r.update(difference_to_single_rate_percent=diff[j], shift_to_single_rate_samples=j)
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
    ax[1].step((L[:, 0] + start - w.start) / FS, L[:, 1], 'C0', where='post', lw=.8)
    ax[1].set(xlabel='time [s]', ylabel='coarse step [samples]', xlim=(0, t[-1]), ylim=(0, 17), yticks=(0, 4, 8, 12, 16))
    ax[2].plot(um[w], d['fm'][w] / 1e3, 'C3', lw=.7)
    ax[2].set(xlabel='$u_m$ [mm]', ylabel='$f_m$ [kN]')
    fig.savefig(out / f'{stem}_dual_rate.pdf')
    plt.close(fig)
    return r


if __name__ == '__main__':
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument('record')
    a.add_argument('--single')
    a.add_argument('--k0', type=float, default=K_SP5)
    a.add_argument('--out')
    a = a.parse_args()
    print(json.dumps(analyse(a.record, a.k0, a.single, a.out), indent=1))
