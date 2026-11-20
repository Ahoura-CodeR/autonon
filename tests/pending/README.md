# Pending tests — phases whose code was never merged

`run_all.gd` only picks up `tests/test_*.gd` (non-recursive), so the files in this folder are
deliberately out of the suite. They document work that the phase docs claim but that does not
exist in `src/`:

| Test | Blocked on |
|---|---|
| `test_activity_targeting.gd` | `Activities.select_target` — no such function in `src/sim/activities.gd` |
| `test_paired_interactions.gd` | `Actions.PAIRED_ACTIVITIES`, `Actions._try_start_pair`, `Actions._attach_counter_service` — none exist in `src/sim/actions.gd` |

Both belong to `docs/PHASE-5-ACTIVITY-AUDIT.md` / `docs/PHASE-6-MULTIAGENT-INTERACTIONS.md`,
which are marked "not merged" for the same reason. The catalog assertion in
`test_activity_targeting.gd` also said 76 activities; `data/activities.json` holds 69 and none
of them are marked `later`, so the number was corrected to 69 when the file moved here.

Move a test back to `tests/` (and wire it into `run_all.gd` by name) only after the function it
calls is implemented. Until then, a passing suite here would prove nothing.
