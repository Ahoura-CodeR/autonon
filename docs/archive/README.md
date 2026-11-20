# Archive — evidence and superseded handoffs

Kept for the numbers they contain, not as instructions. Nothing here is read by the build or the tests.

| File | What it is |
|---|---|
| `t1_tests.txt` | `run_all.gd` output from 2026-11-20 (27 suites). Its "suite printed nothing" entries were a filter artifact: those suites print `PASS:` / `failures:`, which `run_all.gd` only echoed for lines containing `== ` or `FAIL`. Fixed: `run_all.gd` now warns about a suite with no summary line. |
| `t2_fa.txt` | `test_fa.gd` output (19 checks, 1 failure: 278 Latin lines in `Director.day_md`). Fixed: 15 missing `Fa.REASONS` keys + the stray `(-)`. |
| `t3_probe.txt` | `tools/probe_economy.gd`, 30 days, seeds 1/7/42/1337, profiles balanced+hardcore, on the step-2 code. This is the "after" column of the economy comparison. |
| `t4_exp.txt` | `tests/run_experiment.gd` seed 7 output — the 31-day run where employed citizens fall 39 → 25 and mean money 106 → 70. |
| `HANDOFF_PROMPT_v4.md`, `HANDOFF_PROMPT_v5.md` | Superseded handoff prompts. `step4c.patch`, `step5.patch`, `step6.patch` are the unapplied-then-applied patch series they refer to. |
| `step5.patch`, `step6.patch` | Already applied to the working tree before this archive; kept because they document what a phase changed. Both reverse-apply cleanly against `4fd11ce`. |

One-off probes are not archived: `tests/_probe_justice_20d.gd` was deleted because
`tests/test_justice.gd` covers the same arrest → trial → prison chain inside the suite.
