# Plastic-hinge frame with mesh refinement and dual-rate integration (draft, offline only)

Purpose: a numerical substructure whose solve cost grows when its members yield, so that it can no longer be integrated at
every 2048 Hz sample, and an implementation that integrates it at a lower, state-dependent rate. Nothing here was run on the
Speedgoat; `main_ColumnSetup.m` and the Simulink model are not changed.

Terms used below: *fine time step* = the 2048 Hz sample; *solver period* = the period of the slow task that advances the
frame (`period` samples in the code); *coarse time step* = the interval one solve integrates, a whole number of solver periods
(`L`); *active-set iteration* = one linear solve of the return mapping of the hinges (`iterations` per period); *condensed
interface equation* = the static condensation of the massless degrees of freedom, which gives the command `dd`.

## Files of this branch

| File | Role |
|---|---|
| `control_and_HS/d_HS/utils_HS/hs_refined_member_model.m` | `sp2_member_model` with every member divided into `n_sub` elements. Interior DOFs are appended after the 20 DOFs of the saved FEM, so `fem.assembly` indices stay valid. One candidate hinge per node; the hardening modulus stays that of the whole member. |
| `control_and_HS/d_HS/utils_HS/prepare_hs_nonlinear.m` | Optional fifth argument `n_sub` (default 1: unchanged output). Optional field `hs.hinge_strength`: strength reduction factor on My and Mp of every hinge (absent: unchanged). |
| `control_and_HS/d_HS/utils_HS/hs_condensed_interface.m` | Coefficients of the condensed interface equation `dd = 1000*(-cF*fm + cp*p - cf*x_floors)`. |
| `utils_HS/prepare_hs_multirate.m` | `hs_mr`: operators for coarse time steps of 1..`max_periods` solver periods, the coefficients above, the stability guard. |
| `utils_HS/hs_multirate_interface.m` | Base-rate task. `dd` from the condensed interface equation with the `fm` of the sample, the floor states of the last published solve extrapolated by a second-order Taylor predictor, and its plastic rotations held. Accumulates `fm` and the sample count for the solver. |
| `utils_HS/hs_multirate_solve.m`, `hs_multirate_state.m` | Slow-rate task. Starts a coarse time step over the periods since the state time with their mean `fm`, or continues it: at most `iterations` active-set iterations per period, so a yielding solve extends over several periods and the next coarse step is longer. |
| `utils_HS/replay_hs_multirate.m` | Offline replay with the data-transfer timing of the model. |
| `d_HS/hs_multirate_blocks.m` | Builds the two MATLAB Function blocks, the mux and the two deterministic rate transitions in a system. |
| `d_HS/add_hs_multirate_block.m` | Installer for `model_ColumnSetup_00` (R2020b), in the pattern of `add_hs_robin_block.m`. **Not run.** |
| `.codex/verification/hs_refined_mesh/`, `.codex/verification/hs_multirate/` | Offline checks (`check_hs_refined_mesh.m`, `check_hs_multirate.m`), the scratch Simulink model test (`test_hs_multirate_model.m`) and the C code-generation check (`codegen_hs_multirate.m`). |

## Chosen configuration (17 December 2026)

Tested ground motion, strength reduction factor 0.1, 4 elements per member.

```matlab
hs.structural_model = 'bilinear_hinges';
hs.hinge_strength = 0.1;                              % read by prepare_hs_nonlinear, saved with the record
hs_mr_enable = 0;                                     % 1: dual-rate plastic-hinge HS
hs_mr = prepare_hs_multirate(hs, dt, 4, 2, 8, 1, 1.5*specimen_si.stiffness);
%   4 elements per member, solver period of 2 samples, coarse steps of up to 8 periods, 1 active-set iteration per period,
%   stability guard at 1.5 x the pre-test stiffness
hs_nl_enable = double(is_hs_nonlinear(hs) && ~hs_mr_enable);
```

These lines belong in `main_ColumnSetup.m` and are not added there in this branch. The solver period has to be set from target
timing: one elastic trial step plus one active-set iteration took 0.75 ms on the desktop with 4 elements per member, hence 2
samples (0.98 ms) above. `hs_mr` holds 4.7 MB of operators at these settings.

`hs.hinge_strength` applies to every caller of `prepare_hs_nonlinear` (numerical and reference models, replays), so a record
stays consistent with its replays. As designed the frame does not yield in the SP5 motion (largest end moment 0.20 Mp).

**Do not select `bilinear_hinges` with a refined mesh in the present single-rate block.** It calls `step_HS_nonlinear` in the
2048 Hz task; a yielding step takes longer than one sample (below) and would overrun.

## Mesh refinement: offline verification (`check_hs_refined_mesh.m`)

Desktop MATLAB R2026a, `hs` of the SP5 conventional test of 30 Nov 2026 with `hs.hinge_strength = 0.1`, 26,624 samples with a
prescribed interface force. Differences are against the saved mesh (`n_sub = 1`). Times are one `step_HS_nonlinear` call on the
desktop (interpreted MATLAB, shortest of 3 replays), not target times.

| n_sub | DOFs | member-end rows | `dd` difference [mm] | reference model difference [mm] | member ends yielded | interior nodes yielded | elastic step | yielding step: median / 99th percentile / longest |
|---|---|---|---|---|---|---|---|---|
| 1 | 20 | 42 | 0 | 0 | 12 | 0 | 20 us | 75 / 131 / 218 us |
| 4 | 146 | 168 | 4e-10 | 6e-11 | 12 | 0 | 0.11 ms | 0.75 / 1.31 / 1.96 ms |
| 8 | 314 | 336 | 8e-11 | 1e-10 | 12 | 0 | 0.13 ms | 1.73 / 3.25 / 4.77 ms |

- `n_sub = 1` returns the B, D, Mp and labels of `sp2_member_model` and the same `cfg` as before (asserted with `isequal`).
- The refined meshes give the same response and the same 12 yielding member ends; no interior node yields, because with loads
  at the floors and the interface only the moment is largest at the member ends. The refinement adds cost, not accuracy, here.
- 1,120 of the 26,624 steps yield: 1,101 need one active-set iteration, 18 need two, 1 needs three.
- **Cost of a step with 4 elements per member on the desktop: 0.11 ms + 0.64 ms per active-set iteration.** One sample is
  0.488 ms: an elastic step fits, a yielding step takes 2 to 4 samples.
- The condensed interface equation reproduces `dd` within 2e-13 mm at every step.

## Dual-rate integration

Timing. The solver reads the base-rate values of the same sample; the base-rate task sees the solver output one solver period
later (deterministic rate transitions). A solve completed within its period is therefore used 1 to 2 periods after the time
it belongs to. No period is overrun as long as one elastic trial step plus `iterations` active-set iterations fit a solver period.

Counting of samples. The base-rate task starts and stops counting only after a sample at which the solver runs, so every
coarse step integrates whole solver periods, also after a pause. The very first sample is not integrated (the frame and its
earthquake clock start one sample later than in `step_HS_nonlinear`). On pause `dd` is held at once. Two consequences: a
pause shorter than a solver period that lies between two solver samples holds `dd` but does not stop the count; and after a
release `dd` stays held until the sample after the next solver sample (up to `period` samples).

Stability guard. A coarse step of `L` periods started with `k_hat > hs_mr.k_adm(L)` counts as a violation; `guard_count` (8)
in a row latch `ok = 0`, and the base-rate task holds `dd`. An active-set failure, a solve that cannot complete within
`max_periods` periods, or a coarse step longer than that latch it as well. Unlike `step_HS_nonlinear`, a failure is latched
and not retried. `k_hat` is the stiffness of the Online TSE Estimator, which returns NaN until its first accepted fit: a
`k_hat` that is not a number is ignored until a first finite value has arrived, and counts as a violation afterwards (the
estimate was lost). Until that first value the guard is therefore inactive, and the admitted coarse steps must be safe for
the pre-test stiffness. Because the largest tangent stiffness governs stability (below), `k_adm` should be set relative to
the pre-test stiffness. The 'HS MR interface' block has a fourth output `ok` (0 once a failure is latched); it is not
connected by the installer and should be logged.

### Offline verification (`check_hs_multirate.m`)

Same frame, force history and strength reduction factor as above, 4 elements per member.

- Solver period of one sample, all iterations within the period: floor displacements equal `step_HS_nonlinear` started one
  sample later within 7e-14 m, and every plastic rotation at the end within 3e-15 rad (asserted).
- Pause released off a period boundary (and a start in pause): every coarse step is a whole number of periods, the earthquake
  clock equals the counted samples, and `dd` is constant during the pause (asserted).
- Prescribed force, `dd` against the single-rate `dd` (RMS 0.528 mm):

| solver period [samples] | iterations per period | RMS difference | largest difference | coarse steps of 1 / 2 periods |
|---|---|---|---|---|
| 2 | 1 | 0.0011 mm | 0.021 mm | 99.9 % / 0.1 % |
| 4 | 1 | 0.0028 mm | 0.052 mm | 99.8 % / 0.2 % |
| 8 | 1 | 0.0067 mm | 0.109 mm | 99.6 % / 0.4 % |
| 2 | 2 | 0.0010 mm | 0.016 mm | 100 % |
| 4 | 2 | 0.0025 mm | 0.037 mm | 100 % |

### Simulink verification (R2026a desktop, `test_hs_multirate_model.m`)

The blocks of `hs_multirate_blocks` in an unsaved scratch model (each rate its own task, deterministic rate transitions,
prescribed `fm`), 26,624 samples including the yielding solves that extend over two periods: `dd` equals the offline replay
within 2e-11 mm for solver periods of 2 and 4 samples. This verifies the block scripts, the sample times and the data-transfer
timing in R2026a, not R2020b and not the target. A first run found that an output size taken from `hs_mr.n_floor` is not a
constant for code generation; sizes now come from array sizes. The blocks were run with solver periods of 2 and 4 samples;
a period of one sample (both rates equal) was checked offline only.

- Stability guard (offline, `check_hs_multirate.m`, `k_adm` = 1e7 N/m): no estimate followed by one below the limit leaves
  `dd` unchanged and `ok` = 1; an estimate above the limit, or one that is lost, latches `ok` = 0 and `dd` is held 15
  samples later (8 coarse steps of one period of 2 samples).

### C code generation (R2026a desktop, MATLAB Coder, `codegen_hs_multirate.m`)

Both task functions with `hs_mr` as a constant, as the blocks use them: standalone C (static library, generated only, not
compiled) and a MEX build of the same code. The MEX reproduces the MATLAB replay within 1.3e-11 mm (prescribed `fm`, no
pause, `k_hat` = 0, `k_adm` = Inf, so the pause and guard branches are compiled but not exercised). Time per call of the MEX
on the desktop, shortest of 3 replays, including the call overhead (median / 99th percentile / longest):

| n_sub | DOFs | interface task | solver task, elastic step | solver task, step with one active-set iteration |
|---|---|---|---|---|
| 1 | 20 | 10 / 11 / 36 us | 34 / 34 / 40 us | 56 / 63 / 86 us |
| 4 | 146 | 12 / 21 / 24 us | 0.17 / 0.18 / 0.19 ms | 0.51 / 0.54 / 0.65 ms |
| 8 | 314 | 12 / 23 / 24 us | 0.33 / 0.34 / 0.39 ms | 1.26 / 1.34 / 1.53 ms |

With 4 elements per member one trial step plus one iteration took at most 0.65 ms, which fits the solver period of 2 samples
(0.98 ms). The compiled elastic step is not faster than the interpreted one (0.11 ms above): both are dense matrix products,
so desktop times say little about the target.

### Closed loop and stability (simulation outside this repository)

The same logic, ported to Python and matched to the offline replay within 5e-11 mm, was run in a virtual RTHS of the SP5 test
(actuator control loop identified from the pre-test, with a feedforward compensator; Bouc-Wen model of the specimen).

Delay margin: the linearised loop with a fixed time-step ratio is periodic, so its stability follows exactly from the Floquet
multipliers of its monodromy matrix. The delay margin is the smallest delay added to the actuator command path that makes the
loop unstable. Conventional coupling, specimen of constant stiffness k, in ms:

| coarse step [samples] | k = 0.5 k0 | 0.75 | 1 | 1.25 | 1.5 | 2 | 3 |
|---|---|---|---|---|---|---|---|
| 1 to 16 | 86 to 87 | 86 to 88 | 18 | 14 to 15 | 12 to 13 | 3 to 4 | at most 2 |
| 24 | 85 | 86 | 16 | 13 | 11 | 2 | unstable |
| 32 | 85 | 21 | 13 | 10 | 7 | unstable | unstable |
| 48 | 85 | 8 | unstable | unstable | unstable | unstable | unstable |
| 64 | 1 | unstable | unstable | unstable | unstable | unstable | unstable |

- Up to 16 samples the margin depends on the specimen stiffness and hardly on the coarse step.
- Every periodic sequence of up to 3 coarse steps of at most 16 samples is stable for k = 0.5 to 2 k0 (584 sequences per
  stiffness). With coarse steps up to 48 samples some switching sequences are less stable than any of their steps alone.
  Coarse steps should therefore stay within 16 samples (`max_periods*period <= 16`).
- Nonlinear specimen: the margin is evaluated at the tangent stiffness. With the Bouc-Wen model identified for SP5 the largest
  tangent stiffness is 1.02 k0, which gives 18 ms; the nonlinear simulation with that model becomes unstable between 15 and
  20 ms of added delay (12 ms against 10 to 15 ms for a model 1.5 times as stiff).
- Not covered: yielding of the frame in the linear analysis, a loop without the feedforward compensator, arbitrary switching.
  This is evidence from identified models, not a proof for the test.

## Not done

- `add_hs_multirate_block.m` was not run: the lab model needs R2020b and must not be saved from a newer release.
- A build for the target (slrealtime) was not tried: Simulink Coder and Simulink Real-Time are not installed on the desktop
  used. C code generation was checked with MATLAB Coder only (above).
- `main_ColumnSetup.m` (lines above).
- Target timing of an elastic trial step and of one active-set iteration, which sets `period` and `iterations`.
- The elastic hinge screening tools (`elastic_hs_hinges`, users of `sp2_member_model`) still report against the design strength.
