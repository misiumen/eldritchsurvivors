extends RefCounted

var listeners := {}

func _watch(event: Signal) -> Array:
	assert(not listeners.has(event))
	var log := []
	var capture := func(value): log.append(value)
	event.connect(capture)
	listeners[event] = capture
	return log

func run(g) -> void:
	if not g.profile_path.begins_with("user://self-test-"):
		push_error("Encounter tests require an isolated profile.")
		return
	assert(g._has_map() and g.knowledge == 0 and not g._buy_mythology())
	var outcomes := _watch(g.run_finished)
	var unlocks := _watch(g.achievement_unlocked)
	_weapons(g)
	_offers(g)
	var defeats := _watch(g.enemy_defeated)
	_waves(g, defeats)
	assert(outcomes.size() == 2 and unlocks.is_empty())
	_duels(g, outcomes, defeats)
	_arsenal(g)
	_chest_choices(g)
	assert(unlocks == ["dunwich_dawn", "singularity", "miskatonic_scholar", "hill_tracks"])
	for id in unlocks:
		assert(g.profile.get_value("achievements", id, false))
	for event in listeners:
		event.disconnect(listeners[event])
	listeners.clear()
	print("Dunwich self-test OK")

func _weapons(g) -> void:
	assert(is_equal_approx(g.combat.damage(g.ASTRAL, [100, 15, 0, 0, 0, 0]), 39.5))
	assert(g.combat.damage(g.ASTRAL, [0, 0, 100, 0, 0, 0]) == 0)
	assert(is_equal_approx(g.combat.damage(g.GHOUL, [0, 0, 0, 100, 0, 0]), 130.0))
	assert(is_equal_approx(g.combat.damage(g.CULTIST, [0, 100, 0, 0, 0, 0], 10), 90.0))
	var items := _watch(g.item_collected)
	for id in 2:
		g._start(id)
		assert(g.health == [100, 160][id] and g.enemies.is_empty() and g.gear.ranks[id] == 1)
		for i in 3:
			g._spawn(g.CULTIST)
			g.enemies[i].p = Vector2(25, 5 * i)
		g._tick(0.01, Vector2.ZERO)
		assert(g.kills == [1, 3][id])
		g.xp = g._need()
		g._tick(0.01, Vector2.ZERO)
		assert(g.state == g.UPGRADE and g.level == 2 and g.offers.size() == 3)
		assert(g.offers.has(id))
		for offer in g.offers:
			assert(g.offers.count(offer) == 1)
		var item: int = g.offers[0]
		g._confirm()
		assert(g.state == g.RUN and items.size() == id + 1 and items.back().item_id == item)
		g.elapsed = 1199.9
		g._damage(300)
		assert(g.state == g.LOST and not g.survived)
		g._confirm()
		assert(g.state == g.RUN and g.kills == 0 and g.xp == 0 and g.knowledge == 0)
		assert(g.elapsed == 0 and not g.survived and g.boss.is_empty())
	g._start(0)
	g._spawn(g.WILBUR)
	g.enemies[0].p = Vector2(100, 0)
	for shot in 6:
		g.combat.tick(g, 0.3)
		assert(g.combat.rounds == 5 - shot)
	g.combat.tick(g, 0.3)
	assert(g.combat.rounds == 0)
	g.combat.tick(g, 0.8)
	assert(g.combat.rounds == 5)

func _offers(g) -> void:
	g._start(0)
	var gear = g.gear
	for item in [8, 9, 10, 12]:
		for rank in gear.MAX_ARTIFACT:
			assert(gear.take(item))
		assert(not gear.take(item))
	assert(gear.take(1))
	for item in range(2, gear.SLOTS):
		for rank in gear.MAX_WEAPON:
			assert(gear.take(item))
	assert(not gear.take(19) and not gear.take(4))
	for count in [2, 1, 0]:
		g.xp = g._need()
		g._level_up()
		assert(g.offers.size() == count)
		if count == 0:
			assert(g.state == g.RUN)
			break
		assert(g.state == g.UPGRADE)
		g._move_choice(-1)
		assert(g.choice == count - 1)
		var selected: int = g.offers[g.choice]
		g._confirm()
		for rank in range(gear.ranks[selected], gear.MAX_WEAPON):
			assert(gear.take(selected))
		assert(not gear.take(selected))

func _waves(g, defeats: Array) -> void:
	g._start(0)
	g.spawn_delay = 9999
	for minute in g.ELITE_MINUTES:
		g.elapsed = minute * 60 - 0.01
		g._tick(0.02, Vector2.ZERO)
		assert(g.enemies.back().kind == g.ELITE)
	assert(g.enemies.size() == 6)
	g._strike(g.enemies.back(), Vector2.RIGHT, 1000)
	assert(defeats.back().rank == "elite" and g.chests.size() == 1)
	assert(g.chests[0].id == defeats.back().instance_id)
	g.elapsed = 599.99
	g._tick(0.02, Vector2.ZERO)
	assert(g.enemies.back().kind == g.WILBUR)
	g._strike(g.enemies.back(), Vector2.RIGHT, 1000)
	assert(defeats.back().rank == "miniboss" and not g.boss_defeated and g.chests.size() == 1)
	for kind in g.ELITE:
		g._spawn(kind)
		g._strike(g.enemies.back(), Vector2.RIGHT, 1000)
	assert(g._dossier_percent() == 45)
	g._strike(g.enemies.back(), Vector2.RIGHT, 1000)
	g._load_profile()
	assert(g.profile_error.is_empty() and g._dossier_percent() == 45)
	var chest: Dictionary = g.chests[0]
	g._open_chest(chest)
	assert(g.gear.evolved.is_empty() and g.state == g.UPGRADE)
	for level in 2:
		assert(g.state == g.UPGRADE)
		g._confirm()
	assert(g.state == g.RUN and g.level == 3)
	var xp: int = g.xp
	g._open_chest(chest)
	assert(g.xp == xp and g.state == g.RUN)

func _evolve(g, weapon: int) -> void:
	var gear = g.gear
	var artifact: int = gear.recipe(weapon)
	assert(not g._knows_recipe(weapon))
	assert(gear.take(artifact) and gear.eligible_evolutions().is_empty())
	gear.reset(g.hero)
	for level in range(gear.ranks[weapon], gear.MAX_WEAPON):
		assert(gear.take(weapon))
	assert(gear.eligible_evolutions().is_empty())
	g._spawn(g.ELITE)
	g._strike(g.enemies.back(), Vector2.RIGHT, 1000)
	var chest: Dictionary = g.chests[0]
	assert(gear.take(artifact))
	assert(gear.evolved.is_empty() and not g._knows_recipe(weapon))
	g._open_chest(chest)
	assert(g.state == g.CHEST and g.offers == [weapon])
	g._confirm()
	assert(g.state == g.RUN and gear.evolved == [weapon] and g._knows_recipe(weapon))
	g._open_chest(chest)
	assert(g.state == g.RUN and gear.eligible_evolutions().is_empty())

func _archive(g) -> void:
	var purchases := _watch(g.meta_upgraded)
	g.choice = 2
	g._confirm()
	assert(g.state == g.ARCHIVE)
	var path: String = g.profile_path
	# A regular file cannot also contain a profile. No extra directory is created.
	g.profile_path = path + "/unwritable.cfg"
	var bought: bool = g._buy_mythology()
	g.profile_path = path
	assert(not bought and not g.mythology_unlocked and g.knowledge == 2 and purchases.is_empty())
	g._confirm()
	g._load_profile()
	assert(g.mythology_unlocked and not g._buy_mythology() and g.knowledge == 1)
	assert(purchases.size() == 1 and purchases[0].cost == 1)
	g._confirm()
	assert(g.state == g.SELECT)

func _duels(g, outcomes: Array, defeats: Array) -> void:
	var victories := _watch(g.run_survived)
	var slain := _watch(g.boss_slain)
	var changes := _watch(g.knowledge_changed)
	var opened := _watch(g.chest_opened)
	var evolved := _watch(g.weapon_evolved)
	for trial in 4:
		if trial == 2:
			_archive(g)
			assert(changes.size() == 3 and changes.back().delta == -1)
		g._start(0 if trial < 2 else 1)
		assert(g.gear.evolved.is_empty() and not g.survived and not g.boss_defeated)
		assert(g.mythology_unlocked == (trial >= 2))
		if trial % 2:
			_evolve(g, g.hero)
			assert(opened.size() == evolved.size() and opened.size() == g.hero + 1)
			assert(opened.back().chest_id == evolved.back().chest_id)
		assert(g.gear.take(6))
		var kills: int = g.kills
		var prev := defeats.size()
		var balance: int = g.knowledge
		g._spawn(g.ELITE)
		g._spawn(g.WILBUR)
		g._warn(g.pos, g.GUNNER, 20, 0.01)
		g.elapsed = 1199.9
		g._tick(0.2, Vector2.RIGHT)
		assert(g.pos.x > 0 and g.elapsed == g.DURATION and g.health == g.max_health)
		assert(g.survived and not g.boss_defeated and g.state == g.RUN)
		assert(g.enemies.size() == 1 and g.boss.kind == g.HORROR and g.warnings.is_empty())
		assert(defeats.size() == prev and g.kills == kills and g.gems.is_empty() and g.chests.is_empty())
		var boss_pos: Vector2 = g.boss.p
		g._menu(g.PAUSE)
		g._tick(0.5, Vector2.RIGHT)
		assert(g.boss.p == boss_pos)
		g._confirm()
		g._tick(0.05, Vector2.ZERO)
		assert(g.state == g.RUN and g.boss.p != boss_pos and g.elapsed == g.DURATION)
		g._begin_duel()
		assert(victories.size() == trial + 1 and victories.back().elapsed_s == g.DURATION)
		g._load_profile()
		g._grant_survival(g._event())
		assert(g.knowledge == balance + 1 and g.survival_reward == 1 and changes.back().delta == 1)
		assert(g.profile.get_value("dunwich", "last_run").reason == "duel")
		assert(g._dossier_percent() == 65)
		g.boss.p = g.pos + Vector2(40, 0)
		g.boss.speed = 0.0
		g.ritual_delay = 30.0
		# Only the delayed detonation can reach the boss during this interval.
		g.combat.cooldowns[g.hero] = 2.0
		for step in 28:
			g._tick(0.05, Vector2.ZERO)
		assert((g.boss.hp < g.boss.max_hp) == (trial == 3))
		for step in 400:
			g._tick(0.05, Vector2.ZERO)
			if g.state == g.WON:
				break
		if trial < 3:
			assert(g.state == g.RUN and g.boss.hp == g.boss.max_hp and slain.is_empty())
			if trial == 2:
				g._menu(g.PAUSE)
				g.choice = 1
				g._confirm()
			else:
				g._damage(300)
		assert(g.state == g.WON and outcomes.back().survived)
		assert(outcomes.back().boss_slain == (trial == 3))
		g._load_profile()
		var saved: Dictionary = g.profile.get_value("dunwich", "last_run")
		assert(saved.run_id == g.run_id and saved.survived and saved.boss_slain == (trial == 3))
		assert(g.knowledge == balance + 1 and g._knows_recipe(0) == (trial >= 1))
		g.choice = 1
		g._confirm()
		assert(g.state == g.SELECT)
	assert(slain.size() == 1 and outcomes.size() == 6 and changes.size() == 5)
	assert(g._dossier_percent() == 85 and g._knows_recipe(1))

func _arsenal(g) -> void:
	var gear = g.gear
	assert(gear.ITEMS.size() == 20 and gear.EVOLUTIONS.size() == 8)
	for item in range(gear.WEAPON_COUNT, gear.ITEMS.size()):
		g._start(0)
		for rank in gear.MAX_ARTIFACT:
			assert(gear.take(item) and gear.ranks[item] == rank + 1)
		assert(not gear.take(item))
		assert(item not in gear.roll_offers() and gear.eligible_evolutions().is_empty())
	g._start(0)
	assert(gear.take(9) and gear.take(18) and gear.take(19))
	g._damage(10)
	assert(is_equal_approx(g.hurt, 1.22) and is_equal_approx(g.max_sanity - g.sanity, 3.4))
	g.gems.append({"value": 2, "p": Vector2(55, 0)})
	g._tick(0.05, Vector2.ZERO)
	assert(g.gems[0].p.x < 55.0)
	for weapon in range(2, gear.WEAPON_COUNT):
		for evolved in [false, true]:
			g._start(0)
			g.spawn_delay = 9999
			assert(gear.take(weapon))
			if evolved:
				_evolve(g, weapon)
			g.combat.cooldowns[0] = 999
			for i in 4:
				g._spawn(g.WILBUR)
				g.enemies.back().p = Vector2(30, i * 4)
				g.enemies.back().speed = 0.0
			if weapon == 7:
				g._spawn(g.CULTIST)
				g.enemies.back().p = Vector2(35, 0)
				g._strike(g.enemies.back(), Vector2.RIGHT, 1000)
			var seen := false
			for step in 40:
				g._tick(0.05, Vector2.ZERO)
				for fx in g.effects:
					if fx.get("weapon") == weapon and fx.get("evolved") == evolved:
						seen = true
			assert(seen and g.enemies.any(func(e): return e.hp < e.max_hp))
	g._damage(300)
	g._load_profile()
	for weapon in gear.WEAPON_COUNT:
		assert(g._knows_recipe(weapon))

func _chest_choices(g) -> void:
	g._start(0)
	var gear = g.gear
	for weapon in gear.SLOTS:
		for rank in range(gear.ranks[weapon], gear.MAX_WEAPON):
			assert(gear.take(weapon))
		assert(gear.take(gear.recipe(weapon)))
	for i in 3:
		g._spawn(g.ELITE)
		g._strike(g.enemies.back(), Vector2.RIGHT, 1000)
		var chest: Dictionary = g.chests[0]
		g._open_chest(chest)
		if i == 2:
			assert(g.state == g.UPGRADE and gear.evolved.size() == 2)
			break
		assert(g.state == g.CHEST and g.offers.size() == gear.SLOTS - i)
		g._move_choice(-1)
		var selected: int = g.offers[g.choice]
		g._confirm()
		g._open_chest(chest)
		assert(g.state == g.RUN and gear.evolved.size() == i + 1 and gear.evolved.back() == selected)
		assert(g.new_recipes.is_empty())

# Windowed inspection on a fresh test profile. Space advances a still screen.
func _inspect(g, seconds := 15.0) -> void:
	g.queue_redraw()
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < seconds * 1000:
		await g.get_tree().process_frame
		if Input.is_action_just_pressed("ui_select"):
			return

func preview(g) -> void:
	assert(g.profile_path.begins_with("user://self-test-"))
	seed(1928)
	g._load_profile()
	g._start(0)
	g.xp = g._need()
	g._level_up()
	g.offers.assign([0, 14, 16])
	await _inspect(g)
	g._confirm()
	for id in [0, 2, 4, 6]:
		while g.gear.take(id):
			pass
		while g.gear.take(g.gear.recipe(id)):
			pass
	g._spawn(g.ELITE)
	g._strike(g.enemies.back(), Vector2.RIGHT, 1000)
	g._open_chest(g.chests[0])
	await _inspect(g)
	g._confirm()
	g._collect_map()
	g._menu(g.PAUSE)
	await _inspect(g)
	g._confirm()
	g.elapsed = 1188.0
	g.combat_time = g.elapsed
	for i in 220:
		g._spawn(i % g.ELITE)
		g.enemies.back().p = Vector2.RIGHT.rotated(i * 2.4) * randf_range(70, 315)
	var start := Time.get_ticks_usec()
	var last := start
	var frames := 0
	while not g.survived and g.state == g.RUN:
		await g.get_tree().process_frame
		var now := Time.get_ticks_usec()
		g._tick(minf((now - last) * 0.000001, 0.05), Vector2.RIGHT.rotated(g.combat_time))
		last = now
		g.queue_redraw()
		frames += 1
	print("Window stress, initial enemies=220, mean FPS=", snappedf(frames * 1000000.0 / (last - start), 0.1))
	assert(g.survived)
	while g.state == g.RUN and g.combat_time < 1208:
		await g.get_tree().process_frame
		var now := Time.get_ticks_usec()
		g._tick(minf((now - last) * 0.000001, 0.05), Vector2.ZERO)
		last = now
		g.queue_redraw()
	if g.state == g.RUN:
		g._finish("withdrawn")
	await _inspect(g)
