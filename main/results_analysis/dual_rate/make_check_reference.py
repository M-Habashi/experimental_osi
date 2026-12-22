"""Reference for check_dual_rate_tools.m: u_N of the Python implementation used for the simulations (DualRate) with the recorded
f_m and u_m of 20261130_1701_sp5_conv. Adds un_conv, un_rd and k_ext to saved_results/dual_rate_reference/*.mat."""
from pathlib import Path

import numpy as np
import scipy.io as sio

from dual_rate_results import DualRate

path = Path(__file__).resolve().parents[2] / 'saved_results/dual_rate_reference/sp5_conv_20261130_1701.mat'
d = sio.loadmat(path)
fm, dm = d['fm'][:, 0], d['dm'][:, 0]
n = len(fm)
k_ext = 5e6 + 2e6 * np.sin(2 * np.pi * np.arange(n) // 8 * 8 / 2048)           # changes every 8 samples [N/m]
out = {}
for name, on in (('un_conv', 0), ('un_rd', 1)):
    s = DualRate(.1)
    out[name] = np.zeros((n, 1))
    for k in range(n):
        out[name][k] = s.step(1e-3 * dm[k], fm[k])
        s.kr = on * k_ext[k]
    L = np.array(s.solves)
    print(name, 'fault', s.fault, 'solves', len(L), 'longer than one period', (L[:, 1] > 4).sum(), 'peak %.2f mm' % np.abs(out[name]).max())
    assert not s.fault and (L[:, 1] > 4).any()
sio.savemat(path, {'fm': d['fm'], 'dm': d['dm'], 'k_ext': k_ext[:, None], **out}, do_compression=True)
