# SP5 dual-rate lab checks, 22–23 December 2026

**23 December at 14:00 lab time — 20 DOF passed.** The next candidate is 14a. Test 14d was completed on 22 December. No subsequent physical test is included here. Speedgoat was stopped after the timing run. See the [procedure](../../Dual_rate_tests_14.md) for the sequence, prerequisites and limits.

These are historical records for analysis. Keep them separate from `main/saved_results/dual_rate`. The lab setup requires its own successful timing and GO records less than 18 hours old. Reinstallation invalidates the timing result. The parameter check alone cannot establish stability or confirm physical readiness.

## What ran after PR #11

- On local `Tao` at `899fcd8`, MATLAB R2020b Update 8, [Robin checks](20261223_135909/robin.txt) and [dual-rate checks](20261223_135909/dual.txt) passed. The Robin check used the lab copy of Test 4. The 60% timing values printed by the offline dual-rate check are synthetic inputs to the verdict function.
- Backed up the previous dual-rate model and reinstalled with `add_hs_multirate_block` from the lab's existing single-rate model. The updated interface had seven inputs and six outputs. The installer warned about disabled and parameterized library links. The build warned about missing `codedescriptor.dmr` files and completed successfully in 50.2 s.
- For `timing1` the operator confirmed the hydraulics were off. The application started paused and ran for 130 s with command gain 0, selector 7, El Centro × 0.25, one element per member, hinge strength 0.05 and zero added delays. The adaptive stiffness law and switched compensator were enabled. The estimator network was off. The gap and oscillation thresholds were infinite for timing.
- The R2020b timing code in this commit normalizes the File Log dimensions, checks the initial pause, reads task maxima by period including after stop, reports target errors and early stops, and stops a running target on exit. The lab wrapper accepted the operator's confirmation through the shared session and recorded progress and raw data.
- At 14:00:03, [dual_rate_go(7.5, 28)](20261223_135909/go.txt) returned GO for 14a, 14b, 14c, 14d, 16a, 16b, 17a and 17c. Test 1 supplied 7.50 kN/mm (1.105 × 6.788) and 28 kg. The simulated range used by this revision is 1.0–1.25 × SP5 and 18–36 kg.

## Measured task times

| Lab run saved | DOF | Base peak µs | Solver peak µs | Estimator peak µs | Extended intervals | Result |
|---|---:|---:|---:|---:|---:|---|
| [22 Dec 18:20:22](20261222_182022) | 146 | 69.816 | 9762.584 | 5.160 | 0 | FAIL |
| [22 Dec 18:23:59](20261222_182359) | 20 | 74.994 | 18.702 | 6.105 | 96 | PASS |
| [23 Dec 13:59:09](20261223_135909) | 20 | 77.776 | 19.860 | 7.853 | 67 | PASS |

The earlier 146-DOF solver took almost five periods at its peak. Speedgoat reported five overloads on the 512 Hz task and stopped at about 5.195 s. The updated 146-DOF model has no target result. Both 22 December runs used the older conventional configuration. Changes between the two 20-DOF runs cannot be attributed to one feature.

| Updated 20-DOF task | Mean µs | Peak / period | Allowed peak µs | Margin to limit µs |
|---|---:|---:|---:|---:|
| Base, 2048 Hz | 49.239 | 15.929% | 341.797 (70%) | 264.021 |
| Solver, 512 Hz | 5.060 | 1.017% | 1367.188 (70%) | 1347.328 |
| Estimator, 256 Hz | 2.403 | 0.201% | 3320.313 (85%) | 3312.460 |

The updated run had no overload or early stop. All 266,241 samples had zero command displacement and guard code 0. The pause cleared at 5.183 s. The solver reached three periods and three active-set iterations. The compensation gain reached 0.24121. The 67 intervals count transitions into a coarse step longer than one period. Consecutive extended steps can share one interval. This is a timing workload with no actuator motion requested.

## Analyze on another computer

From this folder, run `python summarize.py` with NumPy, SciPy and h5py to reproduce [summary.csv](summary.csv). The script reads only local files. Each run folder contains the following.

- `verdict.mat` holds the original timestamped timing struct `r`, including `TETInfo`, limits and the target error when present. `progress.csv` holds cumulative peaks sampled about once per second. The overload occurred before the first poll, so that CSV has only a header.
- `capture.mat` is the MATLAB v7.3 diagnostic capture with `data`, `hs`, `status`, `largest`, `period` and `limit`. Read only `data` for portable signal analysis. In MATLAB use `s = load('20261223_135909/capture.mat','data'); d = s.data;`. In h5py transpose the dataset as in [summarize.py](summarize.py). Sample time is row index starting at zero divided by 2048.
- The two successful runs include their corresponding `go.mat` files. The 23 December folder also contains `parameters.mat` with the matching solver, Robin, compensator, filter, PID, delay and selector settings exported from the same session.

| MATLAB columns | Contents |
|---|---|
| 1–5 | Desired, command and measured displacement (mm), measured force (N), acceleration (g) |
| 6–10 | Mass, damping and stiffness estimates, fallback flag, pause |
| 11–21 | Controller diagnostics, see [main_ColumnSetup.m](../../../../main_ColumnSetup.m) |
| 22–29 | LS, KF, flow mean, q05, q95, calibrated q10, out-of-range and valid flags |
| 30–31 | External stiffness (N/m) and guard code |
| 32–33 | Coarse step in solver periods and active-set iterations |
| 34 | Compensation gain, added on 23 December |

For source 0 the estimator emits NaN on the unused external stiffness channel after initialization. The interface computes the adaptive stiffness internally. Do not drop entire rows based on column 30 or interpret it as the adaptive stiffness history.

[Lab script snapshots](lab_scripts) preserve the session-specific wrappers as text for audit. They depend on local paths and a particular shared session. Use the repository procedure for future runs. The [physical Test 14d recording](../../../../saved_results/tests/20261222/20261222_1825_sp5_test14d_dual_rate.mat) remains separate from these diagnostic captures.
