extends "res://game/progression.gd"

signal item_collected(event: Dictionary)
signal chest_opened(event: Dictionary)
signal weapon_evolved(event: Dictionary)
signal run_started(event: Dictionary)
signal run_survived(event: Dictionary)
signal boss_slain(event: Dictionary)
signal enemy_defeated(event: Dictionary)
signal run_finished(event: Dictionary)


enum { SELECT, RUN, UPGRADE, PAUSE, LOST, WON, ARCHIVE, CHEST }
const CENTER := Vector2(320, 180)
const FIELD := Vector2(630, 420)
const HEROES := ["John R. Legrasse", "Silas Mercer"]
const DURATION := 1200.0
const ELITE_MINUTES := [3, 6, 9, 13, 16, 18]
enum { CULTIST, DOG, GHOUL, GUNNER, MUTANT, ASTRAL, ELITE, WILBUR, HORROR }
const ENEMY_IDS := ["cultist", "feral_dog", "ghoul", "gunner", "mutant", "astral_being",
	"scarecrow", "wilbur_whateley", "dunwich_horror"]
const HIT_POINTS := [12, 9, 22, 16, 35, 18, 175, 820, 2600]
const SPEEDS := [27, 44, 32, 24, 21, 49, 42, 34, 52]
const CONTACT_RADII := [12, 11, 12, 12, 16, 13, 18, 20, 27]
const DAMAGE := [9, 7, 11, 9, 16, 12, 16, 20, 24]
const DROPS := [2, 2, 3, 3, 5, 4, 20, 50]
const WAVES := [
	[CULTIST, DOG],
	[CULTIST, DOG, GHOUL, GUNNER],
	[CULTIST, DOG, GHOUL, GUNNER, MUTANT],
	[CULTIST, DOG, GHOUL, GUNNER, MUTANT, ASTRAL]
]

var gear := preload("res://game/arsenal.gd").new()
var combat := preload("res://game/combat.gd").new()
var chests: Array[Dictionary] = []
var opened_id := 0
var attack_pose := 0.0
var attack_facing := 1
var notice := ""
var notice_time := 0.0
var last_reason := ""
var discoveries: Array[String] = []
var landmarks: Dictionary[Vector2, int] = {}
var surveyed: Dictionary[Vector2, int] = {}
var map_pickup := Vector2.ZERO

var state := SELECT
var choice := 0
var hero := 0
var clock := 0.0
var elapsed := 0.0
var pos := Vector2.ZERO
var facing := 1
var walking := false
var health := 100
var max_health := 100
var sanity := 100.0
var xp := 0
var level := 1
var kills := 0
var offers: Array[int] = []
var enemies: Array[Dictionary] = []
var gems: Array[Dictionary] = []
var effects: Array[Dictionary] = []
var warnings: Array[Dictionary] = []
var boss: Dictionary = {}
var boss_spawned := false
var spawn_delay := 0.0
var hurt := 0.0
var ritual_delay := 0.0
var stick_latched := false
var pad := -1
var pad_ui := false
var sounds: Array[AudioStreamPlayer] = []

var survived := false
var boss_defeated := false
var survival_reward := 0
var max_sanity := 100.0
var combat_time := 0.0
var anomaly_delay := 0.0
var run_id := ""
var next_enemy_id := 0

func _dossier_percent() -> int:
	# Stage 2 has one local artifact, one elite, one miniboss and no secrets yet.
	var found := 0
	for i in ELITE:
		if profile.get_value("dunwich", ENEMY_IDS[i], false):
			found += 1
	var score := floori(10.0 * found / ELITE)
	for id in [ENEMY_IDS[ELITE], ENEMY_IDS[WILBUR]]:
		if profile.get_value("dunwich", id, false):
			score += 10
	if profile.get_value("dunwich", "survived", false):
		score += 20
	if profile.get_value("dunwich", ENEMY_IDS[HORROR], false):
		score += 20
	return score + (15 if _has_map() else 0)

func _play(i: int) -> void:
	if i < sounds.size() and sounds[i].stream != null:
		sounds[i].play()

func _survey_area() -> void:
	var visible_area := Rect2(pos - Vector2(307, 135), Vector2(614, 308))
	for point in landmarks:
		if not surveyed.has(point) and visible_area.has_point(point):
			surveyed[point] = landmarks[point]

func _event(fields: Dictionary = {}) -> Dictionary:
	return fields.merged({
		"run_id": run_id, "location_id": "dunwich",
		"investigator_id": "legrasse" if hero == 0 else "silas_mercer", "elapsed_s": elapsed
	})

func _menu(next: int) -> void:
	state = next
	choice = hero if state == SELECT else 0
	stick_latched = true

func _start(id: int) -> void:
	hero = id
	new_achievements.clear()
	if not profile_error.is_empty() and not profile_invalid:
		_save_profile()
	run_id = "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	survived = false
	boss_defeated = false
	survival_reward = 0
	new_recipes.clear()
	discoveries.clear()
	chests.clear()
	offers.clear()
	opened_id = 0
	last_reason = ""
	notice_time = 0.0
	attack_pose = 0.0
	gear.reset(hero)
	combat.reset()
	combat_time = 0.0
	anomaly_delay = 0.0
	next_enemy_id = 0
	map_found_this_run = false
	surveyed.clear()
	map_notice = 0.0
	pickup_cooldown = 0.0
	elapsed = 0.0
	pos = Vector2.ZERO
	_survey_area()
	facing = 1
	walking = false
	max_health = 100 if hero == 0 else 160
	health = max_health
	max_sanity = 110.0 if hero == 0 else 80.0
	sanity = max_sanity
	xp = 0
	level = 1
	kills = 0
	enemies.clear()
	gems.clear()
	effects.clear()
	warnings.clear()
	boss = {}
	boss_spawned = false
	spawn_delay = 0.0
	hurt = 0.0
	ritual_delay = 0.0
	_menu(RUN)
	run_started.emit(_event())

func _choice_count() -> int:
	match state:
		UPGRADE, CHEST: return offers.size()
		SELECT, LOST, WON: return 3
	return 2

func _move_choice(step: int) -> void:
	choice = posmod(choice + step, _choice_count())

func _confirm() -> void:
	match state:
		SELECT:
			if choice == 2:
				_menu(ARCHIVE)
			else:
				_start(choice)
		ARCHIVE:
			if choice == 1:
				_menu(SELECT)
			elif _buy_mythology():
				_play(2)
				choice = 1
		UPGRADE:
			var id := offers[choice]
			if not gear.take(id):
				return
			item_collected.emit(_event({"item_id": id, "source": "level", "level": gear.ranks[id]}))
			_menu(RUN)
			_level_up()
		CHEST:
			var id := offers[choice]
			if not gear.evolve(id):
				return
			_discover_recipe(id)
			weapon_evolved.emit(_event({"weapon_id": id, "evolution_id": id, "chest_id": opened_id}))
			_notify(gear.evolution_name(id))
			_menu(RUN)
			_level_up()
		PAUSE:
			if choice == 0:
				_menu(RUN)
			else:
				_finish("withdrawn")
		LOST, WON:
			if choice == 0:
				_start(hero)
			else:
				_menu(ARCHIVE if choice == 2 else SELECT)

func _notify(message: String) -> void:
	notice = message
	notice_time = 2.8

func _open_chest(chest: Dictionary) -> void:
	if state != RUN or survived or not chests.has(chest):
		return
	chests.erase(chest)
	opened_id = chest.id
	chest_opened.emit(_event({"chest_id": opened_id, "elite_instance_id": opened_id}))
	offers = gear.eligible_evolutions()
	_play(2)
	if not offers.is_empty():
		_menu(CHEST)
		return
	var healing := mini(max_health - health, 30)
	health += healing
	xp += 25
	_notify("Skrzynia   +25 PD" + ("   +%d PŻ" % healing if healing else ""))
	_level_up()

func _result(reason: String) -> Dictionary:
	return _event({"survived": survived, "boss_slain": boss_defeated, "reason": reason,
		"kills": kills, "level": level, "reward": survival_reward})

func _finish(reason: String) -> void:
	last_reason = reason
	var result := _result(reason)
	profile.set_value("dunwich", "last_run", result)
	_save_profile()
	_menu(WON if survived else (SELECT if reason == "withdrawn" else LOST))
	if boss_defeated:
		boss_slain.emit(_event({"boss_id": ENEMY_IDS[HORROR]}))
	run_finished.emit(result)

func _need() -> int:
	return 5 + level * 3

func _level_up() -> void:
	if xp < _need():
		return
	offers = gear.roll_offers()
	if offers.is_empty():
		xp = 0
		return
	xp -= _need()
	level += 1
	_play(2)
	_menu(UPGRADE)

func _spawn(kind: int) -> void:
	var p := pos + Vector2.RIGHT.rotated(randf() * TAU) * 375
	# Keep spawns outside the viewport even when the player hugs a boundary.
	if absf(p.x) > FIELD.x:
		p.x = 2 * pos.x - p.x
	if absf(p.y) > FIELD.y:
		p.y = 2 * pos.y - p.y
	var hp: int = HIT_POINTS[kind]
	if kind < WILBUR:
		hp = roundi(hp * (1.0 + elapsed / 730))
	next_enemy_id += 1
	var rank := "normal"
	match kind:
		ELITE: rank = "elite"
		WILBUR: rank = "miniboss"
		HORROR: rank = "boss"
	var e := {
		"p": p, "kind": kind, "hp": hp, "max_hp": hp, "rank": rank, "instance_id": next_enemy_id,
		"speed": float(SPEEDS[kind]) * randf_range(0.9, 1.1),
		"hit": 0.0, "push": Vector2.ZERO, "phase": randf() * TAU, "cooldown": randf_range(1.0, 3.0)
	}
	enemies.append(e)
	if kind == HORROR:
		boss = e
		boss_spawned = true
		ritual_delay = 2.0

func _begin_duel() -> void:
	if survived or health <= 0 or state != RUN:
		return
	survived = true
	# Despawning a wave must never produce a kill, drop or achievement.
	enemies.clear()
	warnings.clear()
	effects.clear()
	chests.clear()
	gems.clear()
	combat.reset(true)
	attack_pose = 0.0
	notice_time = 0.0
	survival_reward = 1
	profile.set_value("dunwich", "survived", true)
	profile.set_value("dunwich", "last_run", _result("duel"))
	_grant_survival(_event())
	run_survived.emit(_event({"delta": survival_reward, "balance": knowledge}))
	_spawn(HORROR)

func _can_harm_boss() -> bool:
	return mythology_unlocked and not gear.evolved.is_empty()

func _warn(p: Vector2, kind: int, radius: float, duration: float) -> void:
	warnings.append({"p": p, "kind": kind, "t": duration, "duration": duration, "radius": radius})

func _waves(dt: float) -> void:
	var before := elapsed
	elapsed = minf(elapsed + dt, DURATION)
	if elapsed >= DURATION:
		_begin_duel()
		return
	for minute in ELITE_MINUTES:
		if before < minute * 60 and elapsed >= minute * 60:
			_spawn(ELITE)
	if before < 600 and elapsed >= 600:
		_spawn(WILBUR)
	if elapsed >= 600:
		anomaly_delay -= dt
		if anomaly_delay <= 0:
			anomaly_delay = 6.0
			_warn(pos, ASTRAL, 35, 1.7)
	spawn_delay -= dt
	if spawn_delay <= 0:
		spawn_delay = 0.18 if elapsed >= 1080 else maxf(0.29, 0.97 - elapsed * 0.00072)
		if enemies.size() < 220:
			var wave := int(elapsed >= 180) + int(elapsed >= 360) + int(elapsed >= 780)
			_spawn(WAVES[wave].pick_random())

func _damage(amount: int, physical := true) -> void:
	if state != RUN or hurt > 0:
		return
	health -= maxi(1, roundi(amount * 0.9) if hero == 1 and physical else amount)
	sanity = maxf(0, sanity - 4 * (1.0 - 0.15 * gear.ranks[18]))
	hurt = 0.72 + 0.5 * gear.ranks[9]
	_play(3)
	if health <= 0:
		health = 0
		_finish("death")

func _tick(dt: float, dir: Vector2) -> void:
	if state != RUN:
		return
	combat_time += dt
	if not survived:
		_waves(dt)
	hurt -= dt
	attack_pose -= dt
	notice_time -= dt
	sanity = maxf(0, sanity - dt * 0.058 * (1.0 - 0.15 * gear.ranks[18]))
	walking = dir.length_squared() > 0
	if dir.x != 0:
		facing = int(signf(dir.x))
	pos = (pos + dir * (92.0 if hero == 0 else 82.8) * dt).clamp(-FIELD, FIELD)
	map_notice -= dt
	pickup_cooldown -= dt
	if walking:
		_survey_area()
	if not _has_map() and pickup_cooldown <= 0 and pos.distance_squared_to(map_pickup) <= 16 * 16:
		_collect_map()
	if not boss.is_empty():
		ritual_delay -= dt
		if ritual_delay <= 0:
			ritual_delay = 2.6
			for i in 3:
				_warn(pos + Vector2.RIGHT.rotated(combat_time + i * 2.1) * i * 43, HORROR, 32, 1.45)
	for i in range(warnings.size() - 1, -1, -1):
		var w := warnings[i]
		w.t -= dt
		if w.t <= 0:
			warnings.remove_at(i)
			if pos.distance_to(w.p) <= w.radius:
				_damage(25 if w.kind == HORROR else DAMAGE[w.kind], w.kind == GUNNER)
				if state != RUN:
					return
	for i in range(effects.size() - 1, -1, -1):
		effects[i].t -= dt
		if effects[i].t <= 0:
			effects.remove_at(i)
	for e in enemies:
		var to_player: Vector2 = pos - e.p
		var distance := to_player.length()
		e.hit -= dt
		if e.get("frenzy", 0.0) > combat_time:
			e.moving = false
			continue
		var speed: float = e.speed * (1 + elapsed * 0.0002 + (0.12 if sanity < max_sanity * 0.25 else 0.0))
		if e.kind == GUNNER or e.kind == WILBUR:
			e.cooldown -= dt
			if distance < 145 and e.kind == GUNNER:
				speed = 0.0
			if distance < 190 and e.cooldown <= 0:
				e.cooldown = 3.6
				if e.kind == GUNNER:
					_warn(pos, GUNNER, 16, 0.95)
				else:
					for side in range(-1, 2):
						_warn(pos + to_player.normalized().orthogonal() * side * 48, WILBUR, 24, 1.15)
		e.moving = speed > 0
		e.p += (to_player.normalized() * speed + e.push) * dt
		e.push = e.push.lerp(Vector2.ZERO, minf(1, dt * 10))
		if distance < CONTACT_RADII[e.kind]:
			_damage(DAMAGE[e.kind], e.kind != ASTRAL)
			if state != RUN:
				return
	combat.tick(self, dt)
	if survived or state != RUN:
		return
	for chest in chests:
		if pos.distance_squared_to(chest.p) <= 23 * 23:
			_open_chest(chest)
			return
	for i in range(gems.size() - 1, -1, -1):
		var gem := gems[i]
		if pos.distance_squared_to(gem.p) < pow(46 * (1.0 + gear.ranks[19] * 0.25), 2):
			gem.p = gem.p.move_toward(pos, 245 * dt)
			if pos.distance_to(gem.p) < 10:
				xp += gem.value
				gems.remove_at(i)
	_level_up()

func _strike(e: Dictionary, dir: Vector2, power: float, push := 0.0, crit := false) -> void:
	if e.is_empty() or e.hp <= 0 or state != RUN:
		return
	if e.kind == HORROR and not _can_harm_boss():
		return
	var amount := roundi(power)
	if amount <= 0:
		return
	e.hp -= amount
	e.hit = 0.12
	if e.kind < ELITE and push > 0:
		e.push = dir * push
	effects.append({"p": e.p, "value": amount, "crit": crit, "t": 0.42})
	if e.hp <= 0:
		kills += 1
		enemies.erase(e)
		if e.kind < ELITE:
			combat.fallen(self, e)
		if e.kind == HORROR:
			boss_defeated = true
			boss = {}
			warnings.clear()
			profile.set_value("dunwich", ENEMY_IDS[HORROR], true)
			_unlock("hill_tracks")
			_finish("boss_slain")
			return
		if not profile.get_value("dunwich", ENEMY_IDS[e.kind], false):
			discoveries.append(["Kultysta", "Zdziczały pies", "Ghul", "Strzelec", "Mutant", "Istota astralna", "Strach na wróble", "Wilbur Whateley"][e.kind])
			profile.set_value("dunwich", ENEMY_IDS[e.kind], true)
			_save_profile()
		if e.kind == ELITE:
			chests.append({"id": e.instance_id, "p": e.p.clamp(-FIELD, FIELD)})
		enemy_defeated.emit(_event({"enemy_id": ENEMY_IDS[e.kind], "instance_id": e.instance_id, "rank": e.rank}))
		var value: int = DROPS[e.kind]
		if gems.size() >= 350:
			gems[0].value += value
		else:
			gems.append({"p": e.p, "value": value})
