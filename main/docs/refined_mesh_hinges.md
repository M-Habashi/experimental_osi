# Refined-mesh plastic-hinge frame (draft, offline only)

Purpose: a numerical substructure that gets expensive when its members yield, so that the solve can no longer run every
2048 Hz sample and its rate has to follow the solver. Nothing here was run on the Speedgoat.

## What is in this branch

| File | Change |
|---|---|
| `control_and_HS/d_HS/utils_HS/hs_refined_member_model.m` | New. `sp2_member_model` with every member split into `n_sub` elements. Interior DOFs are appended after the 20 DOFs of the saved FEM, so `fem.assembly` indices stay valid. One candidate hinge per node; hardening stays that of the whole member. |
| `control_and_HS/d_HS/utils_HS/prepare_hs_nonlinear.m` | Optional fifth argument `n_sub` (default 1: unchanged output). |
| `control_and_HS/d_HS/utils_HS/hs_interface_line.m` | New. Coefficients of `dd = 1000*(-cF*fm + cp*p - cf*x_floors)`, the static line of the massless DOFs. |
| `.codex/verification/hs_refined_mesh/check_hs_refined_mesh.m` | Offline check and desktop timing. |

`step_HS_nonlinear.m`, `main_ColumnSetup.m` and the Simulink model are not changed.

Use: `cfg = prepare_hs_nonlinear(hs, dt, 'num', 0, n_sub);` then `step_HS_nonlinear` as before.

## Offline check

Desktop MATLAB R2026a, `hs` of the SP5 conventional test of 30 Nov 2026, every candidate Mp x 0.1 so that member ends yield,
26,624 samples with a prescribed interface force. `dd diff`: against the saved mesh (`n_sub = 1`). Times are one
`step_HS_nonlinear` call on the desktop (interpreted MATLAB with its BLAS), not target times.

| n_sub | DOFs | hinge rows | dd diff [mm] | ends yielded | interior nodes yielded | line - dd [mm] | elastic step | yielding step (median) | slowest step |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 20 | 42 | 0 | 12 | 0 | 6e-15 | 21 us | 80 us | - |
| 2 | 62 | 84 | 3e-10 | 12 | 0 | 2e-14 | 27 us | 0.17 ms | 0.5 ms |
| 4 | 146 | 168 | 4e-10 | 12 | 0 | 2e-13 | 0.11 ms | 0.78 ms | 8.8 ms |
| 8 | 314 | 336 | 8e-11 | 12 | 0 | 1e-13 | 0.13 ms | 1.8 ms | 9.7 ms |
| 12 | 482 | 504 | 1e-10 | 12 | 0 | 3e-13 | 0.24 ms | 3.4 ms | 11.9 ms |
| 16 | 650 | 672 | 3e-9 | 12 | 0 | 5e-13 | 0.39 ms | 5.9 ms | 19.7 ms |

- `n_sub = 1` returns the B, D, Mp, labels of `sp2_member_model` and the same `cfg` as before (asserted with `isequal`).
- The refined meshes give the same `dd` and the same 12 yielding ends. No interior node yields: with loads only at the
  floors and the interface the moment is largest at the member ends. The refinement adds cost, not accuracy, for this loading.
- 1,120 of the 26,624 steps (4 %) yield. One sample is 488 us: from `n_sub = 8` a yielding step no longer fits it on the
  desktop, while an elastic step still does up to `n_sub = 16`.
- No active-set failure in any run.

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
- `kind = 'ref'` with `n_sub > 1` assembles but was not checked.
- As designed the frame does not yield in the SP5 motion (largest end moment 0.20 Mp); the check scales Mp to make it yield.
