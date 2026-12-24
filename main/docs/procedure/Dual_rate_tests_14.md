# Dual-rate tests 14a to 14d, 16a, 16b, 17a and 17c (revision of 23 December 2026)

**Lab status on 23 December 2026 at 14:00** — 14d is done and valid. The updated R2020b installation passed the 20-DOF `timing1` check and `dual_rate_go(7.5, 28)` returned GO for all eight tests. [Lab notes and captured data](sp5_timing/dual_rate/README.md) include the earlier 146-DOF overload. Next is 14a, subject to the current local checks in section 2 and the limits in section 3. No physical test ran during these checks.
**The test lead released 16b on 23 December and added 17a and 17c. All three need a valid 16a and the MTS limits of section 3.**

Review of the softened specimen, 23 December. The earlier simulations held a part of the specimen force over each 0.49 ms step, which acts as extra damping while the specimen
is soft. With this corrected, 75 runs each of 14a, 14b, 14c and 16a all decayed (five models of actuator and specimen, 0.9, 1.03 and 1.25 x SP5, 0 to 10 ms of added delay). The first design of
16b diverged in 2 of 75 runs. It is replaced by the compensator of section 1, with which all 107 runs decay.
Limits of `dual_rate_go`: 128 more runs with 18 and 36 kg, and 64 runs at 1.0 x SP5 with 28 and 36 kg and light damping. Only one model fails: B with 36 kg and 625 N s/m, if the actuator is
4 ms (14a and 16a at 0.9 x SP5) or 6 ms (14c at 1.0 x SP5) slower. The lower stiffness limit is therefore 1.0 x SP5 instead of 0.9. The 6 ms case also diverges in a simulation of
14d, which was stable on the rig, so the record of 14d excludes it. With 4 ms the same model keeps a bounded oscillation of 0.03 to 0.04 mm near 90 Hz after the motion, in 14c and 14d at 1.0 and 1.03 x SP5 and not at
1.10. The record of 14d shows no such peak, but it is one run with conventional coupling, so watch `dm` for a fast oscillation in every test. Details: `MTS_RTHS/trail17/force_hold.py`.

Place in the series: after test 8 and before tests 10 and 15 of `SP5_tests_20261222.md`. Its rules on people, interlocks, bolts and
the MTS limits apply unchanged. The tests are run only if every step of section 2 passes. A failed step ends the dual-rate
tests of the day, except where section 6 gives another way, and does not affect tests 10 and 15: these use
`model_ColumnSetup_00.slx`, the dual-rate tests use the separate file `model_ColumnSetup_dualrate.slx`.

## 1. Purpose
In the dual-rate model the frame has 146 degrees of freedom and plastic hinges, and is integrated in a second task (every 4
samples, 1.95 ms). The interface displacement is computed every sample (0.49 ms). A solve that needs more iterations takes
more periods, and the next coarse step is longer.

| Test | Coupling | `robin_source` | Hinge strength | Reason |
|---|---|---|---|---|
| 14d | Conventional | -1 | 1 (as designed) | Same frame and coupling as test 3. No hinge yields. The difference to test 3 contains the error of the dual-rate integration, the frame implementation, the timing, the scatter between tests, and a change of the specimen. |
| 14a | Adaptive R-D, law of test 4 | 0 | 1 (as designed) | Same frame, coupling law and law parameters as test 4. The difference to test 4 contains the same parts as that of 14d to test 3. |
| 14b | Adaptive R-D, law of test 4 | 0 | 0.1 | Hinges yield, some solves take 2 periods. Shows that a coarse step can be extended during a test. About 20 of 18 500 solves are extended, so it is no evidence of the accuracy with frequent changes. |
| 14c | Conventional | -1 | 0.1 | Baseline of 14b. |
| 16a | Adaptive R-D, event-triggered update | 0 | 1 (as designed) | 14a, but the Robin stiffness takes the new estimate only when it differs by more than 10 %. The event comes from the specimen. The question is whether about 10 updates give the response of 14a, which has about 2600. |
| 16b | As 16a, with the feedforward compensator | 0 | 1 (as designed) | The compensation gain gamma follows K_R, so an update of K_R changes gamma if K_R is above 0.9 k0 before or after it. |
| 17a | Adaptive R-D, event-triggered update | 0 | 0.1 | 14b with the update rule of 16a. Events of the frame (longer solves) and of the specimen (updates of K_R) occur in the same test. |
| 17c | As 17a, with the compensator of 16b | 0 | 0.1 | Compensation together with events of the solver and of the specimen. In the simulations the compensation gain also changes during the ground motion, at 1.03 x SP5 near 6.7 and 13.5 s. The periods of the estimator are fixed. |

Events of the numerical substructure (14b, a solve that takes longer) and of the specimen (16a) are tested separately and together (17a). Tests 16b and 17c
show the compensator with a gain that changes during the ground motion (check gamma in the log). A constant gain of 0.5 meets the same stability requirement, so they do not show that the change keeps the loop stable. The variable periods of the estimator and of the supervisor (17b, and 17c in the simulations of the report) are not in the real-time model.

All use El Centro x 0.25, command gain 1 and no added delay. Only 16b and 17c use the compensator. The strength 0.1 is a test of the solver and not
a property of the designed frame, which reaches 0.2 of the plastic moment only.

The Robin stiffness in 14a and 14b follows the adaptive law of the nonlinear R-D paper with the settings of test 4 (`robin_override`: K_cal 8.12, limits 0 and 8.68 kN/mm):
a recursive least-squares fit f = K u + b, memory 0.5 s, update every 20 ms. (The law also subtracts mass x measured acceleration, but the accelerometer channel holds only noise on this rig.
The missing inertia force is about 2 N RMS, against several kN.) `robin_adaptive_stiffness.m` calls `step_HS_robin` for it in
the 2048 Hz task. Column 9 of `result.robin_log` (`k_ext`) is not used in these tests. No network is needed, and the dual-rate tests skip it:
on the target it takes 3.68 of the 3.91 ms of the 256 Hz task (`SP5_tests_20261222.md`, section 2), which leaves no room for the solver. Columns 3 to 6 of
`result.robin_log` are therefore NaN in these tests.

**Rule of 16a** (`K_event = 0.1` in `step_HS_robin.m`): K_R takes the estimate K_hat when |K_hat - K_R| > 0.1 max(K_R, 0.3 K_cal). The estimate itself is still made every 20 ms.

**Rule of 16b** (`derivative_compensator.m`, `compensator_weight.m`, `feedforward_blend.m`): the command is u_N + gamma (F{u_N} - u_N).
- F = 1 + T s L(s): T = 67 ms is the low-frequency tracking delay of the actuator model from the pre-test, L a low-pass (pole pair at 9 Hz, pole at 110 Hz). F has static gain 1 and tends to 1 above 60 Hz.
- gamma = min(0.5, G/2), G = 1 - 1.75 (K_R/k0 - 0.9), not below 0. This is 0.5 up to K_R = 0.9 k0 (6.11 kN/mm), 0.24 at the start (K_R = 1.2 k0) and 0.17 at the upper limit of K_R (1.28 k0). gamma starts at 0 and changes by at most 0.5 in 0.05 s.
  It uses the Robin stiffness in use, so the target changes only when an event changes K_R. There are no thresholds and no dwell time. gamma is held during a pause and after a trip.
- **One stability requirement for all tests** (`MTS_RTHS/trail17/stability_requirement.py`): (1) every loop mode of the test is stable with added delays up to 15 ms, and (2) the interval of every gain that the test updates can be doubled
  without loss of stability. Condition 2 applies to K_R in 14a, 14b, 16a and 17a and to K_R and gamma in 16b and 17c. Conventional tests update no gain. It is checked for the five identified models and 18 kg with a specimen stiffness of 0.7 to 1.25 k0. All tests meet it.
  With 36 kg and actuator model B every type of coupling fails condition 1 (from 1 to 3 ms of added delay), and with model A the R-D tests fail it from 6 ms. At 0.5 k0 the model B with 28 kg fails it with and without the compensator. The specimen stays that soft for at most 0.19 s at a time.
- Why G/2: every history of gamma between 0 and G is stable for a fixed specimen stiffness, K_R and coarse step, so half of it leaves the margin of 2. While gamma falls it can exceed the target for some milliseconds. Every history of K_R (0.5 to 1.28 k0) together with gamma (0 to 0.5) is also stable, so this is covered.
  A specimen stiffness that varies at the same time is covered by simulation only: 107 runs, all decay (section 4).
- Why 0.5: a compensation gain of 1 gives smaller errors but moves the specimen to 3.2 mm. With 0.5 it stays at the 2.48 mm of test 3 at 1.03 to 1.25 x SP5. The largest values in the admitted range are 2.51 mm (1.0 x SP5, model B, 36 kg)
  and 2.62 mm with 4 ms of added delay. The latter is only 0.08 mm below the proposed limit of 2.7 mm, so that limit can stop a valid run on a slower actuator.
- The first design of 16b (compensator of `sp5_flow_g1.mat`, compensation gain switched at 0.9 and 1.1 k0) diverged in 2 of 75 runs and is removed from the code.
- The command is amplified near 9 Hz (3.1 times at gamma = 0.5). Look at the noise of `dc` and `dm` near 9 Hz first.

## 2. Preparation on the lab PC (R2020b, in this order)
1. Pull `tao_remote` after the pull request with tests 16a, 16b, 17a and 17c is merged. `model_ColumnSetup_00.slx` is not changed by it. If the
   lab model was changed after the last commit, commit or copy it first.
2. `check_robin_tools`, then `check_dual_rate_tools`. The last line must be "All dual-rate checks passed." (2 to 10 min).
3. **Delete `model_ColumnSetup_dualrate.slx` if it exists** (the interface block has two new inputs, one new output and the gain rule of 16b and 17c), then `add_hs_multirate_block`. It creates `model_ColumnSetup_dualrate.slx`, also when the estimator blocks are not installed
   yet, and stops with a message if the release, a block, or an earlier installation is not as expected. `model_ColumnSetup_00.slx`
   is not changed.
4. Hydraulic supply OFF. Run `main_ColumnSetup`, answer `timing` at the prompt "Dual-rate test". The script builds, loads and
   runs the model for 130 s and prints PASS or FAIL. Answer `timing1` instead for the mesh of test 14d (one element per member, 20 degrees of freedom). Tests 14a to 14c, 16a, 16b, 17a and 17c use the mesh of
   the last check that passed. Only a passed `timing` shows that the frame of 146 degrees of freedom runs in real time. Stop the model before the hydraulic supply is switched on: the controller
   integrates during this check. Time: build + 4 min. The check stops if the model was not installed again, and all dual-rate tests refuse a timing result from before 23 December, because the interface block now also has the event rule and the compensator with its gain rule. The check runs with the adaptive law and the compensator switched on (simulated: about 90 longer solves in 130 s). The check of 22 December, 15:13, does not replace this step: it ran the single-rate model
   `model_ColumnSetup_00`, without the 512 Hz solver.
5. `dual_rate_go(7.5, 28)` (compares k0 and the mass with the simulated range; it does not prove stability and does not know the results of earlier tests): stiffness [kN/mm] and mass [kg] of test 1 by least squares (1.10 x SP5; mass 19 to 35 kg depending on the
   frequency band). It must print GO for all tests. Do not use the values printed by `pretest.py`.

Steps 1 to 4 need no specimen. The setup script refuses the dual-rate tests without the results of steps 4 and 5, not older than 18 hours.

## 3. Running a test
Run `main_ColumnSetup` and answer `14a`, `14b`, `14c`, `16a`, `17a`, `16b` or `17c`. For all but `14a` it asks for a YES that the tests before it were valid and the MTS limits below are set. All settings are set by `dual_rate_settings.m`. Edit nothing. The script sets `signal_selector` to 7. Confirm it in Simulink, and
confirm the gain of 1 on the running model. The rest is as in tests 3 to 8. Time: about 10 min per test with
the check of the bolts, 70 min for the seven tests.
Order: 14d (done), 14a, 14b, 14c, 16a, 17a, 16b, 17c. Then tests 10 and 15. Run 14b, 14c and 16a only if 14a met the 5 % criterion, 17a only if 14b and 16a were valid, 16b only if 16a was valid, and 17c only if 17a and 16b were valid. Go to the next test only after the record of the last one is saved and its guard code is 0. The record is
named `sp5_test14d_dual_rate` and so on.

**MTS limits, set before every dual-rate test, and checked again before 17a, 16b and 17c.** Force: inside 11.1 kN (2.5 kip), with the interlock action that removes the hydraulic pressure. Displacement: just outside the expected peak of section 4 (proposed: 2.7 mm from
the start position). The operator and the laboratory rules decide the values. Expected peak force of 16b: 9.2 to 9.9 kN (2.07 to 2.23 kip) at 1.03 to 1.12 x SP5, 10.7 kN (2.41 kip) at 1.25. Test 3 reached 8.1 kN (1.83 kip).
The limits stop a test that leaves this range. They do not keep it stable, and an oscillation near 40 to 100 Hz can load the bolts while it stays inside them. The oscillation guard (0.12 mm) and the operator's stop at
any fast oscillation therefore apply as before.

## 4. Expected response (simulation at gain 1)
Specimen of 1.03 to 1.12 x SP5, actuator models that agree with test 1, solver inputs one sample late as on the target (section 8):

| Test | J_N [%] | J_P [%] | Largest gap [mm] | Peak u_N [mm] | Solves longer than one period |
|---|---|---|---|---|---|
| 14d | 37 to 40 | 61 to 62 | 2.10 to 2.13 | 3.16 to 3.22 | 0 |
| 14a | 7.8 to 8.2 | 64 to 65 | 1.57 to 1.62 | 2.43 to 2.52 | 0 |
| 14b | 6.9 to 7.1 | 64 | 1.20 to 1.25 | 1.66 to 1.73 | 20 to 25 |
| 14c | 35 to 38 | 59 | 1.57 to 1.59 | 2.09 to 2.15 | 22 to 28 |
| 16a | 8.1 to 8.9 | 64 to 65 | 1.54 to 1.61 | 2.41 to 2.51 | 0 |
| 16b | 5.1 to 5.6 | 34 to 37 | 0.92 to 0.95 | 2.60 to 2.69 | 0 |
| 17a | 7.1 to 7.6 | 64 | 1.18 to 1.24 | 1.63 to 1.71 | as 14b |
| 17c | 5.0 to 5.3 | 35 to 38 | 0.70 to 0.72 | 1.77 to 1.84 | as 14b |

17a: 107 runs with the corrected specimen force and the limit of 16 samples (`MTS_RTHS/trail17/combined_17_lab.py`), 0.9 to 1.25 x SP5, 18 to 36 kg, 0 to 10 ms of added delay. All decay. 5 to 12 updates of K_R without added delay,
peak u_m 1.28 to 1.34 mm and peak force 7.0 to 7.4 kN (1.57 to 1.67 kip) at 1.03 to 1.12 x SP5.
17c: the same 107 cases, all decay. About 7 updates of K_R and 5 to 7 changes of the target of gamma, peak u_m 1.62 to 1.68 mm and peak force 7.7 to 8.3 kN (1.74 to 1.87 kip) at 1.03 to 1.12 x SP5.

16a: 7 to 11 updates of K_R in the simulation. 16b: 9 to 13 updates of K_R. gamma falls below 0.5 only while K_R exceeds 0.9 k0. At 1.03 and 1.12 x SP5 its target changes 7 to 9 times between 0.24 and 0.5, some of them during the ground motion (the specimen moves from about 6 s after the start).
16b: 107 runs with the corrected specimen force (`MTS_RTHS/trail17/weight_rule.py`), 0.9 to 1.25 x SP5, 18 to 36 kg, 0 to 10 ms of added delay. All decay. Peak u_m 2.55 to 2.58 mm at 0.9 x SP5, 2.45 to 2.48 mm at 1.03, 2.16 to 2.30 mm at 1.25.
16a: 24 runs (`MTS_RTHS/trail17/event_tests_gain1.py`), 0.9 to 1.25 x SP5, 21, 28 and 35 kg, and with 2, 4 and 10 ms of added delay. All decayed, but these runs held the force over the step. For stability use the corrected runs at the top of this document. Largest gap 1.91 mm.
Moving mass: the fits to test 1 give 18.8 to 35.1 kg, depending on the frequency band. More runs of tests 14a to 14c and 16a with 18 and 36 kg (1.03 x SP5) all decayed, and
J_N changed by at most 0.3 points. `dual_rate_go` accepts 18 to 36 kg and 1.0 to 1.25 x SP5.

J_N and J_P are the errors of u_N and u_m against the reference structure. Measured with the single-rate model today: test 3 J_N 34.6 %, J_P 61.9 %, gap 2.06 mm;
test 4 J_N 6.5 %, J_P 64.5 %, gap 1.65 mm.
Simulated range: 48 runs of 14a to 14d with 0.9 to 1.25 x SP5, three combinations of actuator and specimen (21, 28 and 35 kg). All decayed after the motion,
none had a solver failure. Largest gap 2.17 mm (limit 2.5 mm), longest coarse step 12 samples (limit 16). The law used the nominal mass in the simulation, not the logged estimate `m_hat`. No added delay and no scatter of the actuator beyond the two models was simulated at gain 1.

Critical time delay (smallest added delay for which the linear loop becomes unstable; gain 1, coarse steps of 4, 8 and 16 samples, stiffness 0.7 to 1.25 x SP5,
21 to 35 kg): at least 68 ms conventional and at least 84 ms with K_R = 0.5 k. Exception: the least favourable actuator and specimen model that agrees with test 1 (28 kg, damping
625 N s/m) has only 2 ms if the stiffness stays at or below 0.5 x SP5, with an oscillation at 77 to 85 Hz, at the limit of validity of the actuator model. The tangent
stiffness falls below that value only for short times (tests 3, 4, 8 and 14d: at most 0.19 s). The corrected nonlinear runs of 14a to 14c and 16a with this model decayed, also with
4, 6 and 10 ms of added delay. Stop the test at any fast oscillation.

## 5. Stop criteria
- Any guard code other than 0 (table in `docs/refined_mesh_hinges.md`: 1 gap, 2 oscillation, 3 no valid estimate or estimate above the training range for 1 s, 4 stiffness, 5
  active set not converged, 6 coarse step too long, 7 force or displacement signal not a finite number). The command is held. Do not repeat the test with the same settings.
- Gap |u_N - u_m| more than 0.3 mm above the value of section 4, or an oscillation of `dm` that builds up (watch for 39 Hz): the operator pauses and stops.
- The criteria of the SP5 procedure for the bolts and the change of the initial slope. The network is off, so the out-of-range flag is always 0 and the valid flag
  only says that the signals are finite. They are no evidence that the estimate is right.
- 16b and 17c: an oscillation above about 6 Hz after the start of the compensator (`gamma`, column 3 of `result.dual_rate_log`).
- 14a differs from test 4 by more than 5 % RMS in u_N, or `replay agrees` is false (`dual_rate_results.py --single`): do not run the remaining
  dual-rate tests. Push the record of 14a and wait for this check before 14b. (14d passed it against test 3 with 2.6 %.) The criterion uses the value on the original time axis, each record from the start of its ground motion. The aligned
  value (shift of at most 4 samples) is printed for information only, because an alignment removes a part of the timing error.

## 6. If a step fails
| Step | Fallback |
|---|---|
| Update or `check_robin_tools` | No dual-rate tests. Send the message before any other R-D test. |
| `check_dual_rate_tools`, part 1 or 2 | No dual-rate tests. The laboratory code differs from the simulated code. Keep the output. |
| Installer | Delete `model_ColumnSetup_dualrate.slx` if it was created, send the message. No dual-rate tests. |
| Build | No dual-rate tests. Do not change the solver or tasking settings of the model. |
| Timing, solver above its limit or overload | Run `main_ColumnSetup` with `timing1` (one element per member, 20 degrees of freedom). Its u_N differs by at most 4e-10 mm and the same 12 member ends yield (`docs/refined_mesh_hinges.md`), and its calls are 4 to 8 times shorter on the desktop. All dual-rate tests then use this mesh. The large model is reported as too slow for the target. |
| Timing, estimator or base rate above its limit | No dual-rate tests. |
| Timing, "not reported" (0 us) | The task list of the target differs from three rates. Read the printed `TETInfo`. No dual-rate tests until the three values are known. |
| `dual_rate_go` | Run only the tests marked GO. |
| A trip in 14a, 14b or 14c | Skip the remaining dual-rate tests. Tests 10 and 15 are run only if bolts and base have not moved. |
| A trip in 16a | Skip 17a, 16b and 17c. Tests 10 and 15 are run. |
| A trip in 17a, 16b or 17c, or an MTS limit reached | Do not repeat the test, and skip 17c. Check bolts and base, then run tests 10 and 15 only if nothing has moved. |

## 7. Results
On the analysis workstation, `results_analysis/dual_rate/dual_rate_results.py RECORD.mat --k0 6.99` (SP5 x 1.03, as for tests 3, 4 and 14d; 14a and 16a: `--single TEST4.mat`, 14d: `--single TEST3.mat --repeat TEST3.mat TEST10.mat`) writes the numbers (JSON) and the figure (PDF) for the multi-time-step report. It takes about 1.5 min per
record. The coarse steps come from the log of the target. For 16a, 16b, 17a and 17c it also gives the updates of K_R, and for 16b and 17c the range of the compensation gain and the changes of its target. If `replay agrees` is false, use neither u_N nor the yielded ends. Its
output states for each test whether it stayed in the range of the common Lyapunov function (this function was found for gain 2, so the output is false for these tests), and the error of u_N
in the regular steps, the extended coarse steps and the 0.1 s after each of them. A difference between 14d and 3 is a finding only if it
exceeds that between tests 3 and 10. The reference is the SP5 connection
model scaled to the identified stiffness.

## 8. Checks and open points
- 23 December, code review after the tests, MATLAB R2026a: both offline checks passed. No control setting changed.
  - `compare_hs_response_to_reference` replayed the dual-rate tests with the linear single-rate frame. It now uses the frame and the periods of the record. For 14b, J1 changes from 52.2 to 49.3 ms and J3 from 79.5 to 70.7 %. The results of `dual_rate_results.py` are not affected.
  - The single-rate R-D block also stops for an acceleration that is not a finite number, and the adaptive law leaves such samples out of the fit.
  - `check_robin_tools` stops with an error if the record of an adaptive test is missing (set `test_file_override`). Before, it skipped the comparison and still reported that all checks passed.
  - The runtime files changed, so build the model again and repeat the timing check before a new test.
  - Open: the hinge plot of `compare_hs_response_to_reference` shows elastic demands on the test side, also for the yielding frame (14b, 14c, 17a, 17c). Do not use it for these tests.
- 23 December, lab R2020b Update 8 after PR #11. Both offline checks passed. The reinstalled model built and ran for 130 s with the adaptive law and compensator. Speedgoat reported all three tasks. Peak times were 77.776, 19.860 and 7.853 microseconds at 2048, 512 and 256 Hz. The log had 34 columns, 67 extended intervals and guard code 0. The updated 146-DOF model remains untested on target.
- 23 December, second gain rule of 16b and 17c, gamma = min(0.5, G/2), MATLAB R2026a: `check_dual_rate_tools` and `check_robin_tools` passed. K_R, gamma and the filtered command equal those of the simulation at every sample (new `events_16b.mat`, 1.12 x SP5).
  A model built before this change runs the old rule: build it again and repeat the timing check.
- 23 December, second review: a force or displacement signal that is not a finite number now stops the command (code 7). Before, the command became NaN without a guard code. The timing check counts only
  solves of more than one period, where the first ordinary solve counted before. A timing result is refused if it did not run the adaptive law or has a future date, and is deleted when the model is installed again or a new check starts.
- 23 December, review: the timing check now runs the adaptive law too (before, it ran conventional coupling, so the fit was not timed). The setup script gave the right settings for
  every answer at the prompt in R2026a. For test 10 they equal those stored in the record of test 3.
- 23 December, 17c, MATLAB R2026a: `check_dual_rate_tools` passed with the settings of 17c. The interface block is not changed.
- 23 December, 17a and the release of 16b, MATLAB R2026a: `check_dual_rate_tools` passed, and `main_ColumnSetup` gave the right settings for 14b, 16a, 16b and 17a and refused 16b and 17a without the YES. The interface block is not changed by this.
- 23 December, new compensator of 16b, MATLAB R2026a: `check_robin_tools` and `check_dual_rate_tools` passed. K_R, gamma and the filtered command equal those of the simulation at every sample. The installer worked on a scratch copy of the lab model
  (all lines connected, new rule in the interface block).
- 23 December, tests 16a and the first design of 16b, MATLAB R2026a: `check_dual_rate_tools` passed. K_R and gamma equal those of the simulation at every sample, the blended filter within 1e-9 mm. The installer worked on a scratch
  copy of the lab model (all lines connected, 34 log columns), the blocks gave the replay within 1e-12 mm, and `main_ColumnSetup` gave the right settings for every test up to the connection to the target.
- **The solver on the target reads the interface outputs one sample late.** With this delay the replay reproduces the command of 14d within 4e-11 mm, without it within
  0.03 mm. The desktop simulation of the model does not have the delay, and its cause in the R2020b build is not known. The effect is small: the ground motion leads by one
  sample (0.49 ms) and J_N rises by about 0.3 points in simulation. `replay_hs_robin.m` and `dual_rate_results.py` include it. The laboratory model is not changed.
- `check_dual_rate_tools` passed on 22 December in MATLAB R2026a, also after the change to gain 1 and to the adaptive law of test 4 (K_R equal to that of the single-rate block): the laboratory code gives the u_N of the simulation code
  within 1e-11 mm for conventional and R-D coupling, and all six guard codes and the refusals work.
- The installer worked on a scratch copy of today's lab model (31 log columns, 33 after the installation) in R2026a (all lines connected, original file unchanged), and the blocks gave the replay
  within 1e-11 mm in a scratch model. In R2020b the model of test 14d was installed, built and run, with 20 degrees of freedom and without the adaptive law.
- R2020b reported three entries in `TETInfo`. The timing check matches them by period and includes the final maxima after stop.
- Expected execution time: solver at most 0.65 ms on the desktop (0.53 ms in today's run, 0.10 ms with one element per member). The largest measured ratio of target to desktop time
  (`OSI_tests/overloadin_test`) is 2.1, which gives 1.4 ms, 70 % of the period. The check with 4 elements can therefore fail.
