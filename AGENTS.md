# Agent Instructions

## Package Management

- For JavaScript/Node package installs, use `pnpm` instead of `npm`.

## Working Scope

- Work inside `C:\Users\BOWN1111PC1\Documents\Mohamed\experimental_osi\main` unless the task explicitly requires the repository root.
- Ask the user before running commands outside `main`. Git operations and reading/updating repository-level instruction files are allowed from the repository root without asking.
- Treat `master` as the main branch for this repository.
- When running repository-level Git checks such as `git diff --check`, run them from the `experimental_osi` repository root.
- When a PowerShell command runs from the repository root, address project files as `main\...`.

## Always-On Project Rules

- Every time an HTML file is created or edited, load and follow the `uncodixify` skill, then run its validator on the changed HTML until it exits successfully.
- When the user asks to commit and push, do not run unit tests or other validation checks. Review the diff only to choose a proper commit message, then commit the full requested worktree and push it.
- For plots, use this color guidance: desired displacement uses black with a thick dashed line, command displacement uses Copperwood `#AC6420`, measured displacement uses blue `#007CA8`, and force uses purple `#74058A`. Other available palette colors are green `#39BF5E` and red `#901500`.
- Always try to keep each signal's plot color and line style consistent across the repository. Before plotting a signal, search for existing plots of that signal and reuse their established styling; for example, reuse the existing `fm` force color and solid/dashed style when adding another `fm` plot.
- Do not run physical Speedgoat/actuator workflows for discussion-only prompts unless the user explicitly requests it.
- Minimize code changes and prefer compact, direct code.
- Do not add unnecessary verification, error handling, or edge-case studies. Assume the user is an engineer who can handle default MATLAB errors.
- Use built-in functions when available unless a custom implementation is clearly faster, cleaner, or easier to understand.
- Simpler solutions are better solutions.
- Saved test MAT files should store one top-level `result` struct. To convert old top-level-variable test result files, run `convert_saved_result_to_struct` from `main`; it scans `saved_results/tests/**/*.mat` and rewrites old files in the new struct format.
- MATLAB utilities under `main\helpers\utils` need three `fileparts` calls from `mfilename('fullpath')` to resolve the `main` project folder.

## Old / Yellow Project Results

- "Old project" and "yellow project" refer to `C:\Users\BOWN1111PC1\Documents\Mohamed\ColumnSetup_gaurav` (yellow/orange folder logo), not `ColumnSetup_gaurav - Copy`.
- Original recordings are under its `main\saved_results\tests`; specimen/FEM metadata are in `main\saved_results\specimens` and `main\saved_results\fem`. Use these historical results for analysis without modifying the originals.
- The published viewer is https://rths-viewer.vercel.app/. Its `data/test-manifest.json` and `data/report-metadata.json` map exported data and display names. Local website source files were not found in the searched sibling projects; the original MAT recordings were found.
- Viewer SP2 mapping to old-project raw files: `sp2_test1` = `20260731\sp2_RTHS_linear_10x.mat`; `sp2_test2` = `20260801\SP2_HS.mat`; `sp2_test3`, `sp2_test4`, `sp2_test5` = `20260826\20260826_1601_testing_OSI.mat`, `20260826\20260826_1652_testing_OSI.mat`, `20260826\20260826_1732_testing_OSI.mat`, respectively. Paths are relative to the old project's `main\saved_results\tests`. Viewer folder names (`sp2_or`, `sp2_retrofitted`) differ from these raw-file folders.

## Fixed Experimental Baseline

- Whenever the user asks for "baseline settings" or equivalent, provide the complete configuration table from `main/docs/experiment_baseline.md`, including the recording date and filename. Do not substitute current script defaults.
- The fixed baseline is the SP2 physical experiment `20260826_1732_testing_OSI.mat` (26 August 2026 at 17:32, viewer SP2 test 5). Keep it for future comparisons until the user explicitly changes it.

## RTHS Plot Notation

- `dm`: measured actuator displacement response from the experiment at the interface/control point, approximately the zero-moment point around mid-column.
- `dc`: controller command displacement saved from `logsout`.
- `fm`: measured force.
- `num FEM`: numerical substructure FEM without the experimental column; measured feedback force `fm` is used to step this model forward.
- `full FEM` or `reference FEM`: complete FEM model driven by the same ground excitation `a_g`.
- `x1_r`: full/reference FEM floor 1 response.
- `x1_n`: numerical-substructure FEM floor 1 response.
- `x2_r`: full/reference FEM floor 2 response.
- `x2_n`: numerical-substructure FEM floor 2 response.
- `x3_r`: full/reference FEM floor 3 response.
- `x3_n`: numerical-substructure FEM floor 3 response.
- `d_r`: full/reference FEM response at the interface/control point.
- `d_n` or `dd`: numerical-substructure interface/control-point displacement command.

## Robin-Dirichlet Tests (branch `tao_remote` only)

- Before any work on the SP5 tests of 22 December 2026 (branch `tao/sp4-like-tests`), read `main/docs/procedure/SP5_tests_20261222.md`: what was changed and checked, what is still to do, the settings of each test, and the limits.
- Only `tao_remote` and branches made from it use Robin-Dirichlet (R-D) coupling. Keep the R-D files (`step_HS_robin`, `hybrid_simulation_robin_runtime`, `robin_*`, `design_robin_*`, `replay_hs_robin`, `vrths_robin`, `build_hs_model`, `prepare_robin_test`, `check_robin_tools`) on this branch; do not merge or copy them into other branches.
- After a new identification (pretest) of a specimen, follow `main/docs/procedure/New_specimen_workflow.md` step by step: what to run, what to check, and which `main_ColumnSetup.m` fields to update.
- Design rules come from the pretest only: no low-pass filter on the Robin term, the adaptive interval is not narrowed for stability, and structural damping is 5% Rayleigh in modes 1-2 unless the user says otherwise.
- Call `tau_cr` the critical time delay and `|L| = 1` crossings delay crossings.
- After changing any R-D code, run `main/control_and_HS/d_HS/check_robin_tools.m`; it must end with "All checks passed".
- In a MATLAB session shared with the user, run scripts inside a function (so `clearvars` does not clear the user's workspace) and restore the path afterwards.

## Deferred Detailed Instructions

- Load `docs/MATLAB_MCP_TOOLING.md` only immediately before doing work that involves MATLAB, Simulink, Speedgoat/SLRT, SAP/FEM workflows, MCP tool execution, browser/uncodixify recovery, GitHub CLI work, or recovery from a recurring command/tool failure.
- Do not load `docs/MATLAB_MCP_TOOLING.md` for planning-only, discussion-only, or general code-reading prompts.
- If a MATLAB/Simulink task reaches implementation or verification, read `docs/MATLAB_MCP_TOOLING.md` before running MATLAB, Simulink, Speedgoat, SLRT, or related MCP tools.
- If a tool/command fails in a way that might match a known workspace issue, read `docs/MATLAB_MCP_TOOLING.md` before retrying.
