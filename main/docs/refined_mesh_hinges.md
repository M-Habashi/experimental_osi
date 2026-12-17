# Refined-mesh plastic-hinge frame (draft, offline only)

Purpose: a numerical substructure that gets expensive when its members yield, so that the solve can no longer run every
2048 Hz sample and its rate has to follow the solver. Nothing here was run on the Speedgoat.

## What is in this branch

| File | Change |
|---|---|
| `control_and_HS/d_HS/utils_HS/hs_refined_member_model.m` | New. `sp2_member_model` with every member split into `n_sub` elements. Interior DOFs are appended after the 20 DOFs of the saved FEM, so `fem.assembly` indices stay valid. One candidate hinge per node; hardening stays that of the whole member. |
| `control_and_HS/d_HS/utils_HS/prepare_hs_nonlinear.m` | Optional fifth argument `n_sub` (default 1: unchanged output). Optional field `hs.hinge_strength` multiplies My and Mp of every hinge (absent: unchanged). |
| `control_and_HS/d_HS/utils_HS/hs_interface_line.m` | New. Coefficients of `dd = 1000*(-cF*fm + cp*p - cf*x_floors)`, the static line of the massless DOFs. |
| `.codex/verification/hs_refined_mesh/check_hs_refined_mesh.m` | Offline check and desktop timing. |

`step_HS_nonlinear.m`, `main_ColumnSetup.m` and the Simulink model are not changed. The two-rate files are listed below.

## Chosen configuration (17 December 2026)

Tested ground motion, frame strength x 0.1, 4 elements per member:

```matlab
hs.structural_model = 'bilinear_hinges';
hs.hinge_strength = 0.1;                              % read by prepare_hs_nonlinear, saved with the record
hs_nl = prepare_hs_nonlinear(hs, dt, 'num', 0, 4);    % where main_ColumnSetup builds hs_nl; not changed in this branch
```

`hs.hinge_strength` applies to every caller of `prepare_hs_nonlinear` (numerical and reference models, replays), so a record
stays consistent with its replays. The mesh is only passed where the real-time configuration is built: replays and plots keep
the saved mesh and give the same response.

**Do not run this on the target as the model stands.** The Hybrid Simulation block calls `step_HS_nonlinear` in the 2048 Hz
task. Its state is sized from `hs_nl`, so the model builds with the refined mesh, but a yielding step takes longer than one
sample (below) and would overrun.

## Offline check

Desktop MATLAB R2026a, `hs` of the SP5 conventional test of 30 Nov 2026 with `hs.hinge_strength = 0.1`, 26,624 samples with a
prescribed interface force. `dd diff`: against the saved mesh (`n_sub = 1`); `ref diff`: the reference model against its saved
mesh. Times are one `step_HS_nonlinear` call on the desktop (interpreted MATLAB with its BLAS, shortest of 3 replays), not
target times.

| n_sub | DOFs | hinge rows | dd diff [mm] | ref diff [mm] | ends yielded | interior nodes yielded | line - dd [mm] | elastic step | yielding step: median / 99 % / slowest |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 20 | 42 | 0 | 0 | 12 | 0 | 6e-15 | 20 us | 75 / 131 / 218 us |
| 4 | 146 | 168 | 4e-10 | 6e-11 | 12 | 0 | 2e-13 | 0.11 ms | 0.75 / 1.31 / 1.96 ms |
| 8 | 314 | 336 | 8e-11 | 1e-10 | 12 | 0 | 1e-13 | 0.13 ms | 1.73 / 3.25 / 4.77 ms |

- `n_sub = 1` returns the B, D, Mp, labels of `sp2_member_model` and the same `cfg` as before (asserted with `isequal`).
- The refined meshes give the same `dd` and the same 12 yielding ends. No interior node yields: with loads only at the
  floors and the interface the moment is largest at the member ends. The refinement adds cost, not accuracy, for this loading.
- 1,120 of the 26,624 steps (4 %) yield: 1,101 need one linear solve of the return mapping, 18 need two, 1 needs three.
- **Cost of a step, 4 elements per member, desktop: 0.11 ms + 0.64 ms per linear solve** (0.11, 0.75, 1.31, 1.89 ms for 0 to
  3 solves). One sample is 0.488 ms: an elastic step fits, a yielding step takes 2 to 4 samples.
- No active-set failure in any run. A single pass with 12 and 16 elements gave a median yielding step of 3.4 and 5.9 ms.

## Two-rate arrangement (draft, 17 December 2026)

The interface stays in the 2048 Hz task and the frame is solved in a slower one.

| File | Role |
|---|---|
| `utils_HS/prepare_hs_multirate.m` | `hs_mr`: matrices for blocks of 1..`max_blocks` ticks, the interface line, the guard table. |
| `utils_HS/hs_multirate_line.m` | Every sample: `dd` from the interface line with the `fm` of that sample, the floors carried forward from the last published solve (`x + v*t + a*t^2/2`) and its plastic rotations held; counts samples and sums `fm` for the solver. |
| `utils_HS/hs_multirate_solve.m`, `hs_multirate_state.m` | Every `tick` samples: launch a solve over the ticks since the state time with their mean `fm`, or continue it; at most `passes` linear solves of the return mapping per tick, so a yielding solve spans several ticks and the next block is longer. |
| `utils_HS/replay_hs_multirate.m` | Offline replay with the transfer timing of the model. |
| `d_HS/hs_multirate_blocks.m` | Builds the two MATLAB Function blocks, the mux and the two deterministic rate transitions in a system. |
| `d_HS/add_hs_multirate_block.m` | Installer for `model_ColumnSetup_00` (R2020b), in the pattern of `add_hs_robin_block.m`. **Not run.** |
| `.codex/verification/hs_multirate/` | `check_hs_multirate.m` (offline), `test_hs_multirate_model.m` (scratch Simulink model, not run). |

Timing: the solver reads the line's values of the same sample; the line sees the solver's output one tick later. A solve that
finishes within its tick is therefore used from 1 to 2 ticks after the time it belongs to. Nothing overruns as long as one
elastic trial plus `passes` linear solves fit a tick.

Settings to add to `main_ColumnSetup.m` (not changed in this branch) before running `add_hs_multirate_block`:

```matlab
hs_mr_enable = 0;                                     % 1: two-rate plastic-hinge HS
hs_mr = prepare_hs_multirate(hs, dt, 4, 2, 8, 1, 1.5*specimen_si.stiffness);
%   4 elements per member, tick of 2 samples, blocks of up to 8 ticks, 1 linear solve per tick,
%   guard: specimen stiffness up to 1.5 x the pretest value
hs_nl_enable = double(is_hs_nonlinear(hs) && ~hs_mr_enable);
```

The tick has to be chosen from target timing: an elastic trial plus one linear solve took 0.75 ms on the desktop with 4
elements per member, which is why 2 samples (0.98 ms) appears above. `hs_mr` holds 4.7 MB of matrices at these settings.

### Checked offline (desktop MATLAB, `check_hs_multirate.m`)

Same frame, force history and `hs.hinge_strength = 0.1` as above, 4 elements per member.

- One sample per tick, one block, all passes in the tick: the floors equal `step_HS_nonlinear` within 2e-13 m and the plastic
  rotations within 4e-14 rad. The resumable active set is the one of `step_HS_nonlinear`.
- Prescribed force, `dd` against the single-rate `dd` (RMS 0.528 mm):

| tick [samples] | passes | RMS difference | largest | solves of 1 / 2 ticks |
|---|---|---|---|---|
| 2 | 1 | 0.0011 mm | 0.020 mm | 99.8 % / 0.2 % |
| 4 | 1 | 0.0026 mm | 0.037 mm | 99.8 % / 0.2 % |
| 8 | 1 | 0.0064 mm | 0.111 mm | 99.7 % / 0.3 % |
| 2 | 2 | 0.0010 mm | 0.016 mm | 100 % |

### Checked in Simulink (R2026a desktop, `test_hs_multirate_model.m`)

The blocks of `hs_multirate_blocks` in an unsaved scratch model (each rate its own task, deterministic rate transitions,
prescribed `fm`), 26,624 samples including the yielding solves that span two ticks: `dd` equals the offline replay within
2e-11 mm for ticks of 2 samples (13,292 solves, 20 over two ticks) and 4 samples (6,640 solves, 16 over two ticks). The first
run found that an output size taken from `hs_mr.n_floor` is not a constant for code generation; sizes now come from array
sizes. This checks the block scripts, the sample times and the transfer timing, not R2020b and not the target.

The same logic, ported and matched to this replay within 1e-11 mm, was run in a closed-loop simulation of the SP5 test
outside this repository (interface error against the reference with hinges, conventional coupling): 10.9 %, 11.2 % and
12.0 % for ticks of 2, 6 and 16 samples, against 10.8 % for a solve every sample.

### Stability: critical delay for each block length

Linear closed loop from the SP5 pretest (controller with the command-side correction of that study, actuator model, specimen
of constant stiffness k, elastic frame), solved exactly as a periodic system. The entry is the delay that can still be ADDED
to the actuator command path before the loop goes unstable, in ms, with the measured force alone:

| block [samples] | k = 0.5 k0 | 0.75 | 1 | 1.25 | 1.5 | 2 | 3 |
|---|---|---|---|---|---|---|---|
| 1 to 16 | 86 | 86 to 88 | 18 | 14 to 15 | 12 to 13 | 3 to 4 | unstable to 2 |
| 24 | 85 | 86 | 16 | 13 | 11 | 2 | unstable |
| 32 | 85 | 21 | 13 | 10 | 7 | unstable | unstable |
| 48 | 85 | 8 | unstable | unstable | unstable | unstable | unstable |
| 64 | 1 | unstable | unstable | unstable | unstable | unstable | unstable |

- The margin depends on the specimen stiffness far more than on the block, up to 16 samples (7.8 ms).
- Every repeating schedule of up to 3 blocks out of 2, 4, ... 16 samples is stable for k = 0.5 to 2 k0 (584 schedules per
  stiffness). With blocks up to 48 samples some switching schedules are less stable than any of their blocks alone.
- Guard in `hs_multirate_solve`: a launch whose block L has `k_hat > hs_mr.k_adm(L)` counts as a violation; `guard_count`
  (8) in a row latch `ok = 0`, and the line holds `dd`. A block longer than `max_blocks` ticks or an active-set failure latch
  it at once. `k_hat` is the stiffness of the Online TSE Estimator.
- With blocks of at most 16 samples and `k_adm = 1.5 k0` the table leaves 12 ms or more.
- The specimen is nonlinear, so the table is read at its tangent stiffness. With the Bouc-Wen law identified for SP5 (tangent
  0.28 to 1.02 k0 along the run) the smallest value is 18 ms, and the nonlinear simulation with that law loses stability
  between 15 and 20 ms of added delay (12 ms against 10 to 15 ms for a law 1.5 times as stiff). The stiffest tangent governs:
  for a softening specimen that is the initial stiffness from the pretest. Set `k_adm` against that value; a stiffness fitted
  during the run is a secant and overstates the margin.
- Not covered: yielding of the frame in the linear analysis, a command path without the command-side correction, switching
  sequences longer than those tested. This is evidence from identified models, not a proof for the test.

## Not done

- The installer `add_hs_multirate_block.m` was not run: the lab model needs R2020b and must not be saved from a newer release.
- Code generation for the target (slrealtime) was not tried; the MATLAB Function blocks only compiled for desktop simulation.
- `main_ColumnSetup.m` (lines above).
- Target timing of the elastic trial and of one linear solve, which sets `tick` and `passes`.
- The elastic hinge screens (`elastic_hs_hinges`, `sp2_member_model` users) still report against the design strength.
- As designed the frame does not yield in the SP5 motion (largest end moment 0.20 Mp); `hs.hinge_strength` makes it yield.
