extends RefCounted

const MAX_WEAPON := 8
const MAX_ARTIFACT := 3
const SLOTS := 4
const WEAPON_COUNT := 8
const ITEMS := {
	0: ["Rewolwer Legrasse’a", "Przeładowanie co 6 kul"],
	1: ["Młot Mercera", "Zamach z odrzutem"],
	2: ["Lampa Crookesa", "Prąd razi kolejne cele"],
	3: ["Miotacz ognia", "Podpala wrogów i teren"],
	4: ["Rozpylacz Rice’a", "Trujący ślad za tobą"],
	5: ["Wiola Ericha Zanna", "Fale psychiczne"],
	6: ["Formuła Armitage’a", "Wybuchowe znaki magiczne"],
	7: ["Serum Herberta Westa", "Ożywia poległych wrogów"],
	8: ["Jadeitowy amulet", "Magia +15% podstawy"],
	9: ["Srebrny Klucz", "+0,5 s niewrażliwości"],
	10: ["Proszek Ibn Ghaziego", "−10 p.p. oporu na magię"],
	11: ["Butelka Jacka", "+15% czasu efektów"],
	12: ["Płaskorzeźba Wilcoxa", "+10% obszaru rażenia"],
	13: ["Fotografia Pickmana", "+15% obrażeń przywołań"],
	14: ["Odłamek meteorytu Gardnerów", "Trucizna +10% podstawy"],
	15: ["Posążek z Luizjany", "+15% obrażeń psych."],
	16: ["Akumulator Elihu Whipple’a", "+1 przeskok prądu"],
	17: ["Rękopis Ericha Zanna", "−8% czasu odnowienia"],
	18: ["Głowa z kości słoniowej", "−15% utraty poczyt."],
	19: ["Latarka Armitage’a", "+25% zasięgu zbierania"],
}
const EVOLUTIONS := {
	0: [17, "Geometria niemożliwa"],
	1: [8, "Echo Kadath"],
	2: [16, "Ostatnia transmisja"],
	3: [11, "Wieczny stos"],
	4: [14, "Kolor spoza świata"],
	5: [15, "Requiem dla Carcosy"],
	6: [12, "Rozdarcie"],
	7: [13, "Fałszywe zmartwychwstanie"],
}

var ranks := PackedInt32Array()
var evolved: Array[int] = []

func _init() -> void:
	ranks.resize(ITEMS.size())

func reset(hero: int) -> void:
	ranks.fill(0)
	ranks[hero] = 1
	evolved.clear()

func item_name(id: int) -> String:
	return ITEMS[id][0]

func description(id: int) -> String:
	if id < WEAPON_COUNT and ranks[id] > 0:
		return "+25% bazowych obrażeń"
	return ITEMS[id][1]

func evolution_name(id: int) -> String:
	return EVOLUTIONS[id][1]

func recipe(id: int) -> int:
	return EVOLUTIONS[id][0] if EVOLUTIONS.has(id) else -1

func _can_take(id: int) -> bool:
	if not ITEMS.has(id):
		return false
	var weapon := id < WEAPON_COUNT
	if ranks[id] > 0:
		return ranks[id] < (MAX_WEAPON if weapon else MAX_ARTIFACT)
	var used := 0
	for i in range(0 if weapon else WEAPON_COUNT, WEAPON_COUNT if weapon else ITEMS.size()):
		if ranks[i] > 0:
			used += 1
	return used < SLOTS

func roll_offers() -> Array[int]:
	var pool: Array[int] = []
	for id in ITEMS:
		if _can_take(id):
			pool.append(id)
	pool.shuffle()
	var offers := pool.slice(0, 3)
	# Keep one upgrade available so the player can save a slot for a later find.
	for id in pool:
		if ranks[id] > 0:
			if id not in offers:
				offers[randi_range(0, offers.size() - 1)] = id
			break
	return offers

func take(id: int) -> bool:
	if not _can_take(id):
		return false
	ranks[id] += 1
	return true

func eligible_evolutions() -> Array[int]:
	var choices: Array[int] = []
	if evolved.size() < 2:
		for id in EVOLUTIONS:
			if ranks[id] == MAX_WEAPON and ranks[recipe(id)] > 0 and not evolved.has(id):
				choices.append(id)
	return choices

func evolve(id: int) -> bool:
	if not eligible_evolutions().has(id):
		return false
	evolved.append(id)
	return true
