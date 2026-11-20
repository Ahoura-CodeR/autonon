class_name Director
extends RefCounted
## Phase G: story director. Pure functions over the event log (no sim state, so determinism and saves are untouched).
## score() rates one event, arcs() finds multi-step relationship stories, day_md() writes the narration timeline.

const SCORES := {
	"died": 9, "building_fire": 8, "married": 8, "sentenced": 7, "elected_mayor": 7, "fell_in_love": 6, "conflict_escalated": 6,
	"car_crash": 6, "child_born": 6, "broke_up": 5, "theft_caught": 5, "strike": 5, "rivalry": 4, "evicted": 4, "acquitted": 4,
	"hunger_crisis": 4, "divorced": 5, "lost_job": 3, "took_loan": 2, "important_purchase": 2, "event_started": 3,
	"arrested": 6, "trial_verdict": 5, "investigation_started": 9, "funeral": 5, "bribe_attempt": 6, "crime_reported": 3,
	"wages_unpaid": 3, "released": 3,
}
const ARC_STEPS := ["fell_in_love", "married", "conflict_escalated", "rivalry", "broke_up", "divorced"]


static func score(e: Dictionary) -> int:
	var a := str(e.get("action", ""))
	var s: int = int(SCORES.get(a, 0))
	if a.begins_with("act_") or str(e.get("type", "")) == "activity_event":
		s = maxi(s, int((e.get("details", {}) as Dictionary).get("drama", 0)))
	if str(e.get("reason", "")) == "tight_race" or str(e.get("reason", "")) == "corruption_succeeded":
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


## English form, kept for tools and internal arcs (story_arcs texts stay English; only viewer text is Persian).
static func arc_text_raw(arc: Dictionary) -> String:
	return "%s: %s" % [str(arc.get("label", arc["pair"])), " > ".join(arc["steps"])]


## Persian form for the viewer: "آریا و سارا: عاشق شدن، سپس مشاجره".
static func arc_text(arc: Dictionary) -> String:
	var names: Array = []
	for n in str(arc.get("label", arc["pair"])).split(" & "):
		names.append(Fa.person(str(n)))
	var steps: Array = []
	for st in arc["steps"]:
		steps.append(Fa.arc_step(str(st)))
	return "%s: %s" % [" و ".join(names), "، سپس ".join(steps)]


## ---- Story arcs (multi-event stories) ----
const POSITIVE := ["hired", "wage_raised", "changed_job", "elected_mayor", "important_purchase"]
const NEGATIVE := ["lost_job", "evicted", "arrested", "sentenced", "wages_unpaid", "rent_arrears"]
const MONEY_STEPS := ["took_loan", "rent_arrears", "wages_unpaid", "lost_job", "evicted", "hunger_crisis", "low_funds"]
const LOVE_STEPS := ["fell_in_love", "married"]
const FEUD_STEPS := ["conflict_escalated", "rivalry", "friendship_ended"]
const LAW_STEPS := ["crime_reported", "arrested", "trial_verdict", "sentenced", "released", "bribe_attempt"]
const KIND_WEIGHT := {
	"love_triangle": 10, "betrayal": 12, "feud": 8, "crime_and_punishment": 11, "murder_case": 14,
	"corrupt_mayor": 13, "downfall": 9, "rise_and_fall": 9, "relationship": 5,
}


static func _other_id(e: Dictionary) -> String:
	var d: Dictionary = e.get("details", {})
	return str(d.get("with_id", d.get("partner_id", "")))


static func _name_map(entries: Array) -> Dictionary:
	var m: Dictionary = {}
	for e in entries:
		var actor: String = str(e.get("actor", ""))
		var nm: String = str(e.get("actor_name", ""))
		if actor != "" and nm != "":
			m[actor] = nm
		var d: Dictionary = e.get("details", {})
		var oid: String = _other_id(e)
		var on: String = str(d.get("with", d.get("partner", "")))
		if oid != "" and on != "":
			m[oid] = on
	return m


static func _arc(kind: String, text: String, steps: int, day: int, actors: Array, reason: String) -> Dictionary:
	return {"kind": kind, "text": text, "steps": steps, "last_day": day, "actors": actors, "reason": reason,
		"score": int(KIND_WEIGHT.get(kind, 4)) * clampi(steps, 1, 5)}


static func _nm(names: Dictionary, id: String) -> String:
	return str(names.get(id, id))


## Finds named stories: love triangle, betrayal, feud, crime and punishment, murder case, corrupt mayor,
## money downfall, rise and fall. Pure function over the event log; every arc keeps the reason of its key event.
static func story_arcs(entries: Array) -> Array:
	var names: Dictionary = _name_map(entries)
	var out: Array = []
	var by_actor: Dictionary = {}
	var loves: Dictionary = {}
	var marriages: Dictionary = {}
	var divorces: Dictionary = {}
	var feuds: Dictionary = {}
	for i in entries.size():
		var e: Dictionary = entries[i]
		var me: String = str(e.get("actor", ""))
		var action: String = str(e.get("action", ""))
		var day: int = int(e.get("day", 0))
		if me != "" and me != "world" and me != "-1":
			if not by_actor.has(me):
				by_actor[me] = []
			(by_actor[me] as Array).append({"i": i, "a": action, "day": day, "reason": str(e.get("reason", "")), "e": e})
		var other: String = _other_id(e)
		if me == "" or other == "":
			continue
		if action in LOVE_STEPS:
			for ends in [[me, other], [other, me]]:
				var who: String = ends[0]
				var whom: String = ends[1]
				if not loves.has(who):
					loves[who] = []
				(loves[who] as Array).append({"i": i, "other": whom, "day": day, "reason": str(e.get("reason", ""))})
				if action == "married":
					if not marriages.has(who):
						marriages[who] = []
					(marriages[who] as Array).append({"i": i, "other": whom})
		elif action == "divorced":
			for ends in [[me, other], [other, me]]:
				var who2: String = ends[0]
				if not divorces.has(who2):
					divorces[who2] = []
				(divorces[who2] as Array).append({"i": i, "other": ends[1]})
		elif action in FEUD_STEPS:
			var ids: Array = [me, other]
			ids.sort()
			var key: String = "|".join(ids)
			if not feuds.has(key):
				feuds[key] = {"ids": ids, "acts": [], "days": {}, "dirs": {}}
			var f: Dictionary = feuds[key]
			if not (f["acts"] as Array).has(action):
				(f["acts"] as Array).append(action)
			f["days"][day] = true
			f["dirs"][me] = true
			f["n"] = int(f.get("n", 0)) + 1
			f["last"] = day
			f["reason"] = str(e.get("reason", ""))

	# betrayal: someone fell in love with a third person while still married
	var betrayers: Dictionary = {}
	for person in marriages:
		var found := false
		for m in marriages[person]:
			for l in loves.get(person, []):
				if int(l["i"]) <= int(m["i"]) or str(l["other"]) == str(m["other"]):
					continue
				var divorced := false
				for dv in divorces.get(person, []):
					if str(dv["other"]) == str(m["other"]) and int(dv["i"]) > int(m["i"]) and int(dv["i"]) < int(l["i"]):
						divorced = true
				if divorced:
					continue
				out.append(_arc("betrayal", "%s betrayed %s with %s" % [_nm(names, str(person)), _nm(names, str(m["other"])), _nm(names, str(l["other"]))], 3, int(l["day"]), [str(person), str(m["other"]), str(l["other"])], str(l["reason"])))
				betrayers[person] = true
				found = true
				break
			if found:
				break

	# love triangle: one person linked to two different partners (without a marriage betrayal)
	for person in loves:
		if betrayers.has(person) or marriages.has(person):
			continue
		var partners: Array = []
		var last_day := 0
		for l in loves[person]:
			if not partners.has(str(l["other"])):
				partners.append(str(l["other"]))
			last_day = maxi(last_day, int(l["day"]))
		if partners.size() >= 2:
			out.append(_arc("love_triangle", "%s between %s and %s" % [_nm(names, str(person)), _nm(names, str(partners[0])), _nm(names, str(partners[1]))], 2 + partners.size(), last_day, [str(person)] + partners, "drawn_together"))

	# feud: repeated conflict between the same two people
	for key in feuds:
		var f2: Dictionary = feuds[key]
		var ids2: Array = f2["ids"]
		if int(f2.get("n", 0)) >= 2 and ((f2["days"] as Dictionary).size() >= 2 or (f2["dirs"] as Dictionary).size() >= 2):
			out.append(_arc("feud", "%s vs %s: %s (%d clashes)" % [_nm(names, str(ids2[0])), _nm(names, str(ids2[1])), " > ".join(f2["acts"]), int(f2["n"])], int(f2["n"]), int(f2.get("last", 0)), ids2, str(f2.get("reason", ""))))

	for actor in by_actor:
		var evs: Array = by_actor[actor]
		var acts: Array = []
		for x in evs:
			acts.append(str(x["a"]))
		var who_name: String = _nm(names, str(actor))
		var last: int = int((evs[-1] as Dictionary)["day"])

		# murder case
		if "investigation_started" in acts:
			var victim := ""
			var reason := "murder_witnessed"
			for x in evs:
				if str(x["a"]) == "investigation_started":
					victim = str(((x["e"] as Dictionary).get("details", {}) as Dictionary).get("victim", ""))
					last = int(x["day"])
			var steps := 1 + (1 if "arrested" in acts else 0) + (1 if "sentenced" in acts else 0)
			out.append(_arc("murder_case", "%s under investigation for the death of %s%s" % [who_name, victim, " (arrested)" if "arrested" in acts else ""], steps + 1, last, [str(actor)], reason))

		# crime and punishment
		if "arrested" in acts:
			var distinct: Array = []
			var cr := ""
			for x in evs:
				var xa: String = str(x["a"])
				if xa in LAW_STEPS:
					if not distinct.has(xa):
						distinct.append(xa)
					if xa == "arrested":
						cr = str(x["reason"])
			if distinct.size() >= 3:
				out.append(_arc("crime_and_punishment", "%s: %s" % [who_name, " > ".join(distinct)], distinct.size(), last, [str(actor)], cr))

		# corrupt mayor
		var ei := acts.find("elected_mayor")
		if ei >= 0:
			var bad: Array = []
			for k in range(ei + 1, acts.size()):
				if str(acts[k]) in ["bribe_attempt", "crime_reported", "arrested", "sentenced"] and not bad.has(str(acts[k])):
					bad.append(str(acts[k]))
			if not bad.is_empty():
				out.append(_arc("corrupt_mayor", "Mayor %s: elected > %s" % [who_name, " > ".join(bad)], 2 + bad.size(), last, [str(actor)], "abuse_of_office"))

		# money downfall
		var money: Array = []
		for a2 in acts:
			if str(a2) in MONEY_STEPS and not money.has(str(a2)):
				money.append(str(a2))
		if money.size() >= 3 and ("lost_job" in money or "evicted" in money):
			out.append(_arc("downfall", "%s fell apart: %s" % [who_name, " > ".join(money)], money.size(), last, [str(actor)], "money_trouble"))

		# rise and fall
		var pos := 0
		var rose_at := -1
		for k in acts.size():
			if str(acts[k]) in POSITIVE:
				pos += 1
				if pos == 2 and rose_at < 0:
					rose_at = k
		if rose_at >= 0:
			for k in range(rose_at + 1, acts.size()):
				if str(acts[k]) in NEGATIVE:
					out.append(_arc("rise_and_fall", "%s: rose (%d wins) then %s" % [who_name, pos, str(acts[k])], 3, last, [str(actor)], "fortune_turned"))
					break

	# long relationship stories already found by arcs()
	for a3 in arcs(entries):
		if (a3["steps"] as Array).size() >= 3:
			out.append(_arc("relationship", arc_text_raw(a3), (a3["steps"] as Array).size(), int(a3["last_day"]), [str(a3["label"])], ""))

	out.sort_custom(func(x, y): return int(y["score"]) < int(x["score"]) if x["score"] != y["score"] else str(x["text"]) < str(y["text"]))
	return out


static func kinds_of(arc_list: Array) -> Array:
	var k: Array = []
	for a in arc_list:
		if not k.has(str(a["kind"])):
			k.append(str(a["kind"]))
	return k


## Seed score: variety of stories first, depth second, raw event volume last. Collapsed cities are penalised.
static func seed_score(entries: Array, arc_list: Array, population: int) -> int:
	var total := 0
	for e in entries:
		total += score(e)
	var arc_sum := 0
	for a in arc_list:
		arc_sum += int(a["score"])
	var s := kinds_of(arc_list).size() * 40 + mini(arc_sum, 300) + mini(total, 300) / 3
	if population < 12:
		s -= 80
	return s


## Narration timeline for one day (or all days when day < 0): scored events, best first inside each day.
## Persian for the viewer; the sentence comes from Fa.describe, so the reason is only added where the
## sentence does not already carry it.
static func day_md(entries: Array, day: int = -1) -> String:
	var rows: Array = []
	for e in entries:
		if (day < 0 or int(e.get("day", 0)) == day) and score(e) >= 3:
			rows.append(e)
	rows.sort_custom(func(x, y): return int(x["day"]) < int(y["day"]) if x["day"] != y["day"] else score(x) > score(y))
	var t: String = "# خط زمانی داستان%s\n\n" % ("" if day < 0 else " - روز %d" % day)
	var cur: int = -1
	for e in rows:
		if int(e["day"]) != cur:
			cur = int(e["day"])
			t += "\n## روز %d\n" % cur
		var why: String = str(e.get("reason", ""))
		var act: String = str(e.get("action", ""))
		var tail: String = ""
		if why != "" and not act in ["died", "bribe_attempt"]:
			tail = " - دلیل: %s" % Fa.reason(why)
		t += "- %s [%d] %s%s\n" % [str(e.get("time", "")), score(e), Fa.describe(e), tail]
	var ar: Array = arcs(entries)
	if not ar.is_empty():
		t += "\n## قوس‌های داستانی\n"
		for a in ar:
			t += "- %s\n" % arc_text(a)
	return Fa.digits(t)


static func day_jsonl(entries: Array, day: int = -1) -> String:
	var t := ""
	for e in entries:
		if (day < 0 or int(e.get("day", 0)) == day) and score(e) >= 3:
			var r: Dictionary = e.duplicate()
			r["drama"] = score(e)
			t += JSON.stringify(r) + "\n"
	return t
