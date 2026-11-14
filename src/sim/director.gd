class_name Director
extends RefCounted
## Phase G: story director. Pure functions over the event log (no sim state, so determinism and saves are untouched).
## score() rates one event, arcs() finds multi-step relationship stories, day_md() writes the narration timeline.

const SCORES := {
	"died": 9, "building_fire": 8, "married": 8, "sentenced": 7, "elected_mayor": 7, "fell_in_love": 6, "conflict_escalated": 6,
	"car_crash": 6, "child_born": 6, "broke_up": 5, "theft_caught": 5, "strike": 5, "rivalry": 4, "evicted": 4, "acquitted": 4,
	"hunger_crisis": 4, "divorced": 5, "lost_job": 3, "took_loan": 2, "important_purchase": 2, "event_started": 3,
}
const ARC_STEPS := ["fell_in_love", "married", "conflict_escalated", "rivalry", "broke_up", "divorced"]


static func score(e: Dictionary) -> int:
	var a := str(e.get("action", ""))
	var s: int = int(SCORES.get(a, 0))
	if a.begins_with("act_") or str(e.get("type", "")) == "activity_event":
		s = maxi(s, int((e.get("details", {}) as Dictionary).get("drama", 0)))
	if str(e.get("reason", "")) == "tight_race":
		s += 3
	return s


static func _other(e: Dictionary) -> String:
	var d: Dictionary = e.get("details", {})
	return str(d.get("with", d.get("partner", "")))


## Pair key from citizen ids when the event carries them: two citizens can share a name,
## and a name-keyed arc would merge two unrelated couples.
static func _pair_key(e: Dictionary) -> String:
	var d: Dictionary = e.get("details", {})
	var other := str(d.get("with_id", d.get("partner_id", "")))
	var me := str(e.get("actor", ""))
	if other != "" and me != "" and me != "world":
		var ids := [me, other]
		ids.sort()
		return "|".join(ids)
	return ""


## Relationship arcs: pairs with at least two steps, e.g. "Ali & Sara: fell_in_love > conflict_escalated > broke_up".
static func arcs(entries: Array) -> Array:
	var by_pair: Dictionary = {}
	for e in entries:
		var a := str(e.get("action", ""))
		if not a in ARC_STEPS or str(e.get("actor_name", "")) == "" or _other(e) == "":
			continue
		var names := [str(e["actor_name"]), _other(e)]
		names.sort()
		var key := _pair_key(e)
		if key == "":
			key = " & ".join(names)
		if not by_pair.has(key):
			by_pair[key] = {"pair": key, "label": " & ".join(names), "steps": [], "last_day": 0}
		var arc: Dictionary = by_pair[key]
		if arc["steps"].is_empty() or arc["steps"][-1] != a:
			arc["steps"].append(a)
		arc["last_day"] = int(e.get("day", 0))
	var out: Array = []
	for k in by_pair:
		if by_pair[k]["steps"].size() >= 2:
			out.append(by_pair[k])
	out.sort_custom(func(x, y): return int(y["last_day"]) < int(x["last_day"]) if x["last_day"] != y["last_day"] else str(x["pair"]) < str(y["pair"]))
	return out


static func arc_text(arc: Dictionary) -> String:
	return "%s: %s" % [str(arc.get("label", arc["pair"])), " > ".join(arc["steps"])]


## Narration timeline for one day (or all days when day < 0): scored events, best first inside each day.
static func day_md(entries: Array, day: int = -1) -> String:
	var rows: Array = []
	for e in entries:
		if (day < 0 or int(e.get("day", 0)) == day) and score(e) >= 3:
			rows.append(e)
	rows.sort_custom(func(x, y): return int(x["day"]) < int(y["day"]) if x["day"] != y["day"] else score(x) > score(y))
	var t := "# Story timeline%s\n\n" % ("" if day < 0 else " - day %d" % day)
	var cur := -1
	for e in rows:
		if int(e["day"]) != cur:
			cur = int(e["day"])
			t += "\n## Day %d\n" % cur
		var d: Dictionary = e.get("details", {})
		t += "- %s [%d] **%s** %s - why: %s%s\n" % [e.get("time", ""), score(e), e.get("actor_name", e.get("actor", "city")), e.get("action", ""), e.get("reason", ""), (" (with " + _other(e) + ")") if _other(e) != "" else ""]
	var ar := arcs(entries)
	if not ar.is_empty():
		t += "\n## Story arcs\n"
		for a in ar:
			t += "- %s\n" % arc_text(a)
	return t


static func day_jsonl(entries: Array, day: int = -1) -> String:
	var t := ""
	for e in entries:
		if (day < 0 or int(e.get("day", 0)) == day) and score(e) >= 3:
			var r: Dictionary = e.duplicate()
			r["drama"] = score(e)
			t += JSON.stringify(r) + "\n"
	return t
