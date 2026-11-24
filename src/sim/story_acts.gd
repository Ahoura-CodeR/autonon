class_name StoryActs
extends RefCounted
## The five acts the video is cut from, as conditions on the event log (handoff v7 phase 6).
## The acts are data (data/story_acts.json) and nothing is injected into the simulation: a seed
## either shows them in order or it is discarded. See tests/test_story_acts.gd for the rules.

const PATH := "res://data/story_acts.json"


static func load_config() -> Dictionary:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_error("story_acts.json is missing")
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## Judge one run. Returns {ok, acts, failed, peaks, gap, gap_ok} where each act carries
## {id, title, ok, day, why}. `ok` also requires the peaks to be far enough apart.
static func judge(entries: Array, cfg: Dictionary = {}) -> Dictionary:
	if cfg.is_empty():
		cfg = load_config()
	var result: Array = []
	var failed: Array = []
	var peaks: Array = []
	var after := 0                       # a later act cannot be satisfied before an earlier one
	for spec in cfg.get("acts", []):
		var r := _judge_act(entries, spec, after)
		result.append(r)
		if bool(r["ok"]):
			if bool(spec.get("peak", false)):
				peaks.append(int(r["day"]))
			if not (spec.get("steps", []) as Array).is_empty():
				after = maxi(after, int(r["day"]))
		else:
			failed.append(int(spec["id"]))
	var gap := int(cfg.get("min_peak_gap_days", 1))
	var gap_ok := true
	for i in range(1, peaks.size()):
		if int(peaks[i]) - int(peaks[i - 1]) < gap:
			gap_ok = false
	return {
		"ok": failed.is_empty() and gap_ok, "acts": result, "failed": failed,
		"peaks": peaks, "gap": gap, "gap_ok": gap_ok,
	}


## One short line naming what went wrong, for out/seeds.md.
static func report(v: Dictionary) -> String:
	if bool(v["ok"]):
		return "pass"
	var parts: Array = []
	for r in v["acts"]:
		if not bool(r["ok"]):
			parts.append(str(r["why"]))
	if not bool(v["gap_ok"]):
		parts.append("دو اوج فقط %s روز فاصله دارند (کمینه %d)" % [str(v["peaks"]), int(v["gap"])])
	return "؛ ".join(parts)


static func _judge_act(entries: Array, spec: Dictionary, after: int) -> Dictionary:
	var id := int(spec["id"])
	var title := str(spec.get("title", ""))
	var lo := int(spec.get("from", 1))
	var hi := int(spec.get("to", 9999))
	for e in entries:
		var d := int(e.get("day", 0))
		if d < lo or d > hi:
			continue
		if (spec.get("forbid", []) as Array).has(str(e.get("action", ""))):
			return _res(id, title, false, 0, "پردهٔ %d (روز %d-%d): «%s» در روز %d نباید می‌بود" % [id, lo, hi, str(e["action"]), d])
	var steps: Array = spec.get("steps", [])
	if steps.is_empty():
		return _res(id, title, true, hi, "")
	var from_day := maxi(lo, after + 1)
	# Search every candidate for the first step instead of taking the first one: the earliest
	# low_funds in a run is rarely the citizen who later steals, and the greedy walk used to fail an
	# act whose chain exists a few entries later.
	var chain := _search(entries, steps, 0, from_day, hi, [])
	if not chain.is_empty():
		return _res(id, title, true, int(chain[-1]["day"]), "")
	# Nothing chains: report the greedy walk's first dead step so the message still names a day.
	var hits: Array = []
	var walk_from := from_day
	for i in steps.size():
		var step: Dictionary = steps[i]
		if i > 0:
			walk_from = int(hits[i - 1]["day"]) + int(step.get("min_days_after", 0))
		var opts: Array = step.get("any", [])
		var hit := _find(entries, opts, walk_from, hi, step, hits)
		if hit.is_empty():
			return _res(id, title, false, 0, "پردهٔ %d (روز %d-%d): «%s» پیدا نشد" % [id, walk_from, hi, ", ".join(opts)])
		hits.append(hit)
	return _res(id, title, false, 0, "پردهٔ %d: زنجیرهٔ رویدادها کامل نشد" % id)


## Depth-first over the steps: take a candidate, continue the chain, and come back for the next one
## when the rest cannot be satisfied. Returns the first complete chain, or [] when none exists.
static func _search(entries: Array, steps: Array, i: int, from_day: int, hi: int, hits: Array) -> Array:
	if i >= steps.size():
		return hits
	var step: Dictionary = steps[i]
	var opts: Array = step.get("any", [])
	var like := str(step.get("reason_like", ""))
	var link := int(step.get("same_actor_as", -1))
	for e in entries:
		var d := int(e.get("day", 0))
		if d < from_day or d > hi:
			continue
		if not opts.has(str(e.get("action", ""))):
			continue
		if like != "" and not str(e.get("reason", "")).contains(like):
			continue
		if link >= 0 and link < hits.size() and str(e.get("actor", "")) != str(hits[link]["actor"]):
			continue
		var hit := {"day": d, "actor": str(e.get("actor", "")), "action": str(e.get("action", ""))}
		var next_from := d
		if i + 1 < steps.size():
			next_from = d + int((steps[i + 1] as Dictionary).get("min_days_after", 0))
		var chain := _search(entries, steps, i + 1, next_from, hi, hits + [hit])
		if not chain.is_empty():
			return chain
	return []


static func _find(entries: Array, opts: Array, from_day: int, hi: int, step: Dictionary, hits: Array) -> Dictionary:
	var like := str(step.get("reason_like", ""))
	var link := int(step.get("same_actor_as", -1))
	var actor := str(hits[link].get("actor", "")) if link >= 0 and link < hits.size() else ""
	for e in entries:
		var d := int(e.get("day", 0))
		if d < from_day or d > hi:
			continue
		if not opts.has(str(e.get("action", ""))):
			continue
		if like != "" and not str(e.get("reason", "")).contains(like):
			continue
		if link >= 0 and str(e.get("actor", "")) != actor:
			continue
		return {"day": d, "actor": str(e.get("actor", "")), "action": str(e.get("action", ""))}
	return {}


static func _res(id: int, title: String, ok: bool, day: int, why: String) -> Dictionary:
	return {"id": id, "title": title, "ok": ok, "day": day, "why": why}
