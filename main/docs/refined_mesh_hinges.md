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

`step_HS_nonlinear.m`, `main_ColumnSetup.m` and the Simulink model are not changed.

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

## Running the solve slower than the sample rate

Checked in simulation only (virtual RTHS, outside this repository):

- Keep the interface line in the 2048 Hz task: `dd` from `hs_interface_line` with the `fm` of that sample, the floors carried
  forward from the last finished solve (`x + v*t + a*t^2/2`) and its `p` held.
- Run `step_HS_nonlinear` in its own slower task on a `cfg` prepared with `m*dt`, fed with the mean `fm` of the `m` samples
  since the previous launch; launch the next solve when the previous one has finished. One `cfg` per block length `m`.

## Not done

- Simulink: `hs_nl` changes size with `n_sub`, and a solve longer than one sample cannot stay in the base-rate task.
- A setting in `main_ColumnSetup.m`.
- Target timing. The desktop numbers only show the trend with `n_sub`.
- The elastic hinge screens (`elastic_hs_hinges`, `sp2_member_model` users) still report against the design strength.
- As designed the frame does not yield in the SP5 motion (largest end moment 0.20 Mp); `hs.hinge_strength` makes it yield.
