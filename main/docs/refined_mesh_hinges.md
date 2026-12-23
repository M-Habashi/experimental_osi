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
| `d_HS/add_hs_multirate_block.m` | Installer (R2020b): copies `model_ColumnSetup_00.slx` to `model_ColumnSetup_dualrate.slx` and replaces the R-D block of the copy. **Not run.** |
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

On branch `tao/sp5-dual-rate` the setup script has the fields `hs.dual_rate`, `hs.dual_rate_period` (4 samples) and `hs.hinge_strength` instead. The solver period has to be set from target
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

## Robin-Dirichlet coupling and guard in the dual-rate interface (22 December 2026)

The interface equation takes the Robin term implicitly: `u_N = (free part - cF*(fm - K_R*u_m))/(1 + cF*K_R)`, and the solver
integrates `fm + K_R*(u_N - u_m)`. `K_R` comes from the estimator block (`robin_source`), as in the single-rate R-D block. The
same equations, in a separate Python implementation, were used for the virtual RTHS. Checked on 22 December in R2026a with
`check_dual_rate_tools.m`: `u_N` equal to that implementation within 1e-11 mm (conventional and R-D), equal codes and samples
of conditions 1 to 3 as the single-rate block, codes 4 to 6 forced one by one. The blocks in a scratch model gave the replay
within 3e-12 mm. Generated code (period 4 samples, one thread, longest call): interface task 23 us, solver 0.53 ms with 4
elements and 0.10 ms with 1 element per member.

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
in a row latch a failure code, and the base-rate task holds `dd`. An active-set failure, a solve that cannot complete within
`max_periods` periods, or a coarse step longer than that latch it as well. Unlike `step_HS_nonlinear`, a failure is latched
and not retried. A `k_hat` that is not a number is no violation (condition 3 of the next section covers it). Because the largest tangent stiffness governs stability (below), `k_adm` should be set relative to
the pre-test stiffness.

### Stopping conditions (one specification for the single-rate and the dual-rate model)

All conditions act in `hs_multirate_interface`, which holds `dd` at its last value. The single-rate R-D block has conditions 1 to
3 and 7 with the same settings.

| Code | Condition | Evaluated | Duration before the hold |
|---|---|---|---|
| 1 | `abs(u_N - u_m)` above `hs.guard_mm` (2.5 mm) | every sample, `u_N` of the previous sample | none |
| 2 | RMS of `u_m` above 6 Hz over `hs.osc_mm` (0.12 mm) and over half of the RMS of `u_m` | every sample | running RMS, 0.5 s memory |
| 3 | no valid external Robin stiffness (`robin_source` 1 to 4 only) | every sample | 1 s without interruption |
| 4 | least-squares stiffness above `k_adm` (1.5 x K0 of the estimator file) | start of every coarse step | 8 coarse steps in a row |
| 5 | active set not converged within `max_periods` solver periods | every solver period | none after the last iteration |
| 6 | coarse step longer than `max_periods` solver periods | start of a coarse step | none |
| 7 | measured force or displacement not a finite number | every sample, also during a pause, before the sample is used | none |

- Precedence: the first condition latches its code; if several hold in one sample, the lowest code is logged. The solver
  reports its first failure only.
- Conditions 1 to 6 are evaluated while the test is not paused. A failure of the solver during a pause is logged at the release.
- Time to the hold for condition 4: 8 coarse steps are not a fixed time. From the first violating estimate at the output of the estimator
  block to the hold: 19.5 to 67.9 ms with a solver period of 4 samples (solves of 1 to 4 periods), 11.7 to 66.9 ms with 2 samples
  (1 to 8 periods). The least-squares estimate itself has a memory of 0.5 s.
- Latching: `dd` stays held and the code stays in the log (column 10 of `robin_log`) until the model is stopped. Releasing the
  pause does not reset it. The added delay and the compensator still play out their stored samples.
- Restart: the operator sets the pause, stops the model, reads the code in the saved record, and starts a new run from zero.
  After code 1, 2 or 4 the test is not repeated with the same settings.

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

- Stability guard (offline, `check_hs_multirate.m`, `k_adm` = 1e7 N/m): an estimate above the limit held `dd` 15 samples later (8 coarse
  steps of one period of 2 samples). This was measured before the codes 1 to 6 and the Robin term were added.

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

- `add_hs_multirate_block.m` was run on scratch copies in R2026a only. The lab model must be edited in R2020b.
- A build for the target (slrealtime) was not tried: Simulink Coder and Simulink Real-Time are not installed on the desktop
  used. C code generation was checked with MATLAB Coder only (above).
- Target timing of an elastic trial step and of one active-set iteration, which sets `period` and `iterations`.
- The elastic hinge screening tools (`elastic_hs_hinges`, users of `sp2_member_model`) still report against the design strength.
