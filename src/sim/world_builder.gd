class_name WorldBuilder
extends RefCounted
## Creates the initial population. Everything random goes through the world's seeded RNG.

const NAMES := ["Aria", "Dara", "Nika", "Kian", "Mina", "Arash", "Sara", "Omid", "Leila", "Bijan", "Yara", "Tara",
	"Soren", "Ines", "Milo", "Zara", "Hugo", "Noor", "Elias", "Rumi", "Pari", "Jonas", "Maya", "Cyrus",
	"Navid", "Setare", "Kamran", "Darya", "Ramin", "Sahar", "Farid", "Nilou", "Bardia", "Shirin", "Touraj", "Elham",
	"Rostam", "Anahita", "Kaveh", "Parisa", "Sohrab", "Zohre", "Arman", "Laleh", "Behnam", "Golnar", "Vahid", "Mitra",
	"Sepanta", "Nazanin", "Hooman", "Raha", "Adele", "Tristan", "Freya", "Emil", "Nora", "Viktor", "Alma", "Otto"]

# Archetypes only seed the trait values; behaviour is driven by the numbers, not the label.
const ARCHETYPES := [
	{"tag": "Socialite", "sociability": 0.85, "laziness": 0.35, "generosity": 0.6, "greed": 0.35, "curiosity": 0.6, "risk": 0.5, "violence": 0.15, "loyalty": 0.7, "honesty": 0.75, "pride": 0.6},
	{"tag": "Hustler", "sociability": 0.5, "laziness": 0.15, "generosity": 0.25, "greed": 0.85, "curiosity": 0.45, "risk": 0.75, "violence": 0.55, "loyalty": 0.4, "honesty": 0.3, "pride": 0.7},
	{"tag": "Kind Soul", "sociability": 0.65, "laziness": 0.4, "generosity": 0.9, "greed": 0.15, "curiosity": 0.45, "risk": 0.35, "violence": 0.1, "loyalty": 0.85, "honesty": 0.9, "pride": 0.3},
	{"tag": "Homebody", "sociability": 0.2, "laziness": 0.65, "generosity": 0.45, "greed": 0.4, "curiosity": 0.2, "risk": 0.2, "violence": 0.1, "loyalty": 0.8, "honesty": 0.8, "pride": 0.4},
	{"tag": "Explorer", "sociability": 0.55, "laziness": 0.3, "generosity": 0.5, "greed": 0.35, "curiosity": 0.9, "risk": 0.8, "violence": 0.3, "loyalty": 0.6, "honesty": 0.7, "pride": 0.5},
	{"tag": "Cautious", "sociability": 0.4, "laziness": 0.4, "generosity": 0.4, "greed": 0.55, "curiosity": 0.25, "risk": 0.1, "violence": 0.2, "loyalty": 0.75, "honesty": 0.8, "pride": 0.4},
	{"tag": "Easygoing", "sociability": 0.5, "laziness": 0.7, "generosity": 0.55, "greed": 0.2, "curiosity": 0.5, "risk": 0.45, "violence": 0.2, "loyalty": 0.7, "honesty": 0.7, "pride": 0.35},
]
const SKIN := ["#f6d5b8", "#e8b98d", "#c98f63", "#9c6a46", "#6e4630"]
const HAIR := ["#1f1612", "#3b2a1e", "#6b4423", "#b5651d", "#d9b26f", "#8a8a8a", "#a8322d"]
const SHIRT := ["#e76f51", "#2a9d8f", "#4361ee", "#f4a261", "#9b5de5", "#00b4d8", "#ef476f", "#06d6a0", "#ffd166", "#8d99ae"]
const PANTS := ["#264653", "#3d405b", "#5c4033", "#2b2d42", "#4a5568"]


static func _shuffle(w: World, arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := w.rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func populate(w: World) -> void:
	var n := int(w.sm("population"))
	var names: Array = NAMES.duplicate()
	_shuffle(w, names)
	var order: Array = []
	for i in n:
		order.append(i)
	for i in n:
		var c := Citizen.new()
		c.id = i
		c.name = str(names[i % names.size()])
		if i >= names.size():
			c.name += " " + str(char(65 + (i - names.size()) / names.size()))
		c.age = w.rng.randi_range(19, 64)
		var arch: Dictionary = ARCHETYPES[i % ARCHETYPES.size()]
		c.tag = str(arch["tag"])
		for k in Citizen.TRAITS:
			c.traits[k] = clampf(float(arch.get(k, 0.5)) + w.rng.randfn(0.0, 0.1), 0.02, 0.98)
		c.look = {
			"skin": SKIN[w.rng.randi_range(0, SKIN.size() - 1)], "hair": HAIR[w.rng.randi_range(0, HAIR.size() - 1)],
			"hair_style": w.rng.randi_range(0, 3), "shirt": SHIRT[w.rng.randi_range(0, SHIRT.size() - 1)],
			"pants": PANTS[w.rng.randi_range(0, PANTS.size() - 1)], "scale": snappedf(w.rng.randf_range(0.92, 1.08), 0.01),
		}
		c.money = snappedf(w.rng.randf_range(w.ec("start_money_min"), w.ec("start_money_max")), 0.1)
		c.inv["food"] = w.rng.randi_range(int(w.ec("start_food_min")), int(w.ec("start_food_max")))
		c.hunger = w.rng.randf_range(60.0, 90.0)
		c.energy = w.rng.randf_range(70.0, 95.0)
		c.social = w.rng.randf_range(40.0, 80.0)
		c.hygiene = w.rng.randf_range(55.0, 90.0)
		c.fun = w.rng.randf_range(40.0, 80.0)
		c.meaning = w.rng.randf_range(40.0, 75.0)
		c.next_decide = w.tick + i % 10
		w.citizens[i] = c
		w.citizen_list.append(c)

	# Homes: round-robin over a shuffled order so households mix archetypes.
	_shuffle(w, order)
	var houses := w.buildings_of_type("house")
	for k in order.size():
		var h: Building = houses[k % houses.size()]
		var c: Citizen = w.citizens[order[k]]
		c.home = h.id
		h.residents.append(c.id)
		c.pos = h.door
		c.prev_pos = h.door

	# Initial jobs: fill ~75% of every workplace, so some citizens start unemployed.
	_shuffle(w, order)
	var cursor := 0
	for b in w.building_list:
		if b.job_cap <= 0:
			continue
		var seats := int(ceil(float(b.job_cap) * 0.75))
		for s in seats:
			if cursor >= order.size():
				break
			var c: Citizen = w.citizens[order[cursor]]
			cursor += 1
			c.job = b.id
			c.occupation = b.job_title
			c.stats["job_since"] = w.tick
			b.employees.append(c.id)
	for c in w.citizen_list:
		Decision.refresh_goal(c, w)
