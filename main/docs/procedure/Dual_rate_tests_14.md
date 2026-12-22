# Dual-rate tests 14a to 14c (22 December 2026)

Place in the series: after test 13 and before test 15 of `SP5_tests_20261222.md`. Its rules on people, interlocks, bolts and
the MTS limits apply unchanged. The tests are run only if every step of section 2 passes. A failed step ends the dual-rate
tests of the day, except where section 6 gives another way, and does not affect tests 1 to 13 and 15: these use
`model_ColumnSetup_00.slx`, the dual-rate tests use the separate file `model_ColumnSetup_dualrate.slx`.

## 1. Purpose
In the dual-rate model the frame has 146 degrees of freedom and plastic hinges, and is integrated in a second task (every 4
samples, 1.95 ms). The interface displacement is computed every sample (0.49 ms). A solve that needs more iterations takes
more periods, and the next coarse step is longer.

| Test | Coupling | `robin_source` | Hinge strength | Reason |
|---|---|---|---|---|
| 14a | R-D, interval-scaled 10 % quantile | 3 | 1 (as designed) | Same frame and coupling as test 6. No hinge yields. The difference to test 6 contains the error of the dual-rate integration (0.8 % RMS of u_N in simulation), the frame implementation, the timing, the scatter between tests, and a change of the specimen. |
| 14b | R-D, interval-scaled 10 % quantile | 3 | 0.1 | Hinges yield, solves take up to 3 periods. Shows that a coarse step can be extended during a test. Only 13 of 18 521 solves are extended, so it is no evidence of the accuracy with frequent changes. |
| 14c | Conventional | -1 | 0.1 | Baseline of 14b. |

All use El Centro x 0.25, command gain 2, no added delay and no compensator. The strength 0.1 is a test of the solver and not
a property of the designed frame, which reaches 0.2 of the plastic moment only.

The Robin stiffness follows the estimator at 256 Hz, as in test 6. The event-triggered update of the Robin stiffness (10 % band)
in the multi-time-step report is not in the laboratory code, so these tests cannot show it.

## 2. Preparation on the lab PC (R2020b, in this order)
1. Check out the branch `tao/sp5-dual-rate` in its own folder (`git worktree add`), so that the folder of tests 1 to 13 stays as it
   is. If the lab model was changed after the last commit, copy its `model_ColumnSetup_00.slx` into `main` of the new folder. Copy the
   files that are not in git (`saved_results/exp_tf/tf_sp5_g1_20261130_164320.mat`) as well.
2. `check_robin_tools`, then `check_dual_rate_tools`. The last line must be "All dual-rate checks passed." (2 to 10 min).
3. `add_hs_multirate_block`. It creates `model_ColumnSetup_dualrate.slx`, also when the estimator blocks are not installed
   yet, and stops with a message if the release, a block, or an earlier installation is not as expected. `model_ColumnSetup_00.slx`
   is not changed.
4. Hydraulic supply OFF. Run `main_ColumnSetup`, answer `timing` at the prompt "Dual-rate test". The script builds, loads and
   runs the model for 130 s and prints PASS or FAIL. Stop the model before the hydraulic supply is switched on: the controller
   integrates during this check. Time: build + 4 min.
5. After test 1: `dual_rate_go(k0, m)` with the stiffness [kN/mm] and mass [kg] printed by `pretest.py`. It prints GO or NO-GO
   for each test.

Steps 1 to 4 need no specimen and can be done before test 1. The setup script refuses 14a to 14c without the results of steps
4 and 5 of the same day.

## 3. Running a test
Run `main_ColumnSetup` and answer `14a`, `14b` or `14c`. All settings are set by `dual_rate_settings.m`. Edit nothing. The rest is
as in tests 3 to 11. Time: about 10 min per test with the check of the bolts, 30 min in total.
Order: 14a, 14b, 14c. Go to the next test only after the record of the last one is saved and its guard code is 0.

## 4. Expected response (simulation, nominal actuator, 1.0 x SP5)
| Test | J_N [%] | J_P [%] | Largest gap [mm] | Peak u_N [mm] | Member ends yielded | Solves longer than one period |
|---|---|---|---|---|---|---|
| 14a | 3.6 | 39.4 | 1.14 | 2.88 | 0 | 0 |
| 14b | 3.0 | 39.0 | 0.85 | 1.95 | 12 | 13 of 18 521 |
| 14c | 16.3 | 33.5 | 0.94 | 2.01 | 12 | 22 of 18 512 |

J_N and J_P are the errors of u_N and u_m against the reference structure. The simulated difference of u_N between the dual-rate
and the single-rate frame is 0.8 % RMS with the coupling of 14a.
Simulated range: 87 further runs with 0.7, 1.0 and 1.3 x SP5, eight random actuators each, a specimen mass of 50.3 kg, and an
added command delay of 10 ms (at 1.0 and 1.3 x SP5). No run diverged, met the oscillation condition, or had a solver failure.
Largest gap 1.34 mm without and 1.40 mm with the added delay (limit 2.5 mm). Longest coarse step 12 samples (limit 16). Largest
identified stiffness 1.33 x SP5 (limit 1.5).
Critical time delay of the linear loop at 1.0 x SP5: 53 ms for K_R = 0.5 k, 21 ms conventional (16 ms at 1.3 x SP5, by interpolation). 14c has
the smallest margin and is therefore limited to 1.1 x SP5.

## 5. Stop criteria
- Any guard code other than 0 (table in `docs/refined_mesh_hinges.md`: 1 gap, 2 oscillation, 3 no valid estimate or estimate above the training range for 1 s, 4 stiffness, 5
  active set not converged, 6 coarse step too long). The command is held. Do not repeat the test with the same settings.
- Gap |u_N - u_m| above 1.5 mm, or a visible oscillation of `dm` after the strong motion: the operator pauses and stops.
- The criteria of the SP5 procedure (bolts, valid flag, out-of-range flag, change of the initial slope).
- 14a differs from test 6 by more than 5 % RMS in u_N, or `replay agrees` is false (`dual_rate_results.py --single`): do not run 14b
  and 14c. The criterion uses the value on the original time axis, each record from the start of its ground motion. The aligned
  value (shift of at most 4 samples) is printed for information only, because an alignment removes a part of the timing error.

## 6. If a step fails
| Step | Fallback |
|---|---|
| Update or `check_robin_tools` | No dual-rate tests. Tests 1 to 13 use the other branch. |
| `check_dual_rate_tools`, part 1 or 2 | No dual-rate tests. The laboratory code differs from the simulated code. Keep the output. |
| Installer | Delete `model_ColumnSetup_dualrate.slx` if it was created, send the message. No dual-rate tests. |
| Build | No dual-rate tests. Do not change the solver or tasking settings of the model. |
| Timing, solver above its limit or overload | Run `main_ColumnSetup` with `timing1` (one element per member, 20 degrees of freedom). Its u_N differs by at most 4e-10 mm and the same 12 member ends yield (`docs/refined_mesh_hinges.md`), and its calls are 4 to 8 times shorter on the desktop. Tests 14a to 14c then use this mesh. The large model is reported as too slow for the target. |
| Timing, estimator or base rate above its limit | No dual-rate tests. Test 6 has the same problem: check its execution time. |
| Timing, "not reported" (0 us) | The task list of the target differs from three rates. Read the printed `TETInfo`. No dual-rate tests until the three values are known. |
| `dual_rate_go` | Run only the tests marked GO. |
| A trip in 14a | Skip 14b and 14c. |

## 7. Results
On the analysis workstation, `results_analysis/dual_rate/dual_rate_results.py RECORD.mat --k0 K0` (14a: `--single TEST6.mat --repeat TEST3.mat TEST10.mat`) writes the numbers (JSON) and the figure (PDF) for the multi-time-step report. It takes about 1.5 min per
record. The coarse steps come from the log of the target. If `replay agrees` is false, use neither u_N nor the yielded ends. Its
output states for each test whether it stayed in the range of the common Lyapunov function (coarse steps 4, 8, 12, K_R up to 1.1 k0, tangent stiffness 0.28 to 1.02 k0, no yielding), and the error of u_N
in the regular steps, the extended coarse steps and the 0.1 s after each of them. A difference between 14a and 6 is a finding only if it
exceeds that between tests 3 and 10. The reference is the SP5 connection
model scaled to the identified stiffness.

## 8. Not verified before this day
- `check_dual_rate_tools` passed on 22 December in MATLAB R2026a (2 min): the laboratory code gives the u_N of the simulation code
  within 1e-11 mm for conventional and R-D coupling, and all six guard codes and the refusals work. It has not run in R2020b.
- The installer worked on a scratch copy in R2026a (all lines connected, original file unchanged), and the blocks gave the replay
  within 1e-11 mm in a scratch model. The installer in R2020b, the build, and every execution time on the target are open.
- The form of `TETInfo` with three tasks. The timing check fails if it is not as expected.
- Expected execution time: solver at most 0.65 ms on the desktop (0.53 ms in today's run, 0.10 ms with one element per member). The largest measured ratio of target to desktop time
  (`OSI_tests/overloadin_test`) is 2.1, which gives 1.4 ms, 70 % of the period. The check with 4 elements can therefore fail.
