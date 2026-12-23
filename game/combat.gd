extends RefCounted

# Rows follow encounter.ENEMY_IDS. Columns are physical, magic, poison, fire, electric, psychic (%).
const RESISTANCES := [
	[0, 20, 0, 0, 0, 0],
	[0, 0, 0, -10, 0, 0],
	[20, 0, 80, -30, 0, 0],
	[0, 10, 0, 0, 0, -15],
	[10, 0, 30, -15, -20, 0],
	[80, -30, 100, 20, 0, 0],
	[10, 0, 20, -20, 0, 10],
	[15, -10, 20, 0, 0, 20],
	[20, -15, 20, 0, 0, 10],
]

const POWER := [17.0, 33.0, 21.0, 14.0, 7.0, 19.0, 42.0, 16.0]
const DELAY := [0.28, 0.72, 1.15, 0.98, 1.25, 1.45, 1.95, 2.75]
const REACH := [235.0, 58.0, 186.0, 111.0, 155.0, 140.0, 218.0, 450.0]
const ELEMENT := [0, 0, 4, 3, 2, 5, 1, 0]

var cooldowns := PackedFloat32Array()
var rounds := 6
var echoes: Array[Dictionary] = []
var active: Array[Dictionary] = []
var corpse := {}
var last_pos := Vector2.ZERO
var pulse := 0.0

func reset(duel := false) -> void:
	cooldowns.resize(8)
	cooldowns.fill(0.0)
	rounds = 6
	echoes.clear()
	active.clear()
	pulse = 0.0
	if not duel:
		corpse.clear()
		last_pos = Vector2.ZERO

func fallen(g, e: Dictionary) -> void:
	if g.gear.ranks[7] and e.kind < 6:
		corpse = {"kind": e.kind, "p": e.p, "fresh": true}

func damage(kind: int, parts: Array, penetration: float = 0.0) -> float:
	var total := 0.0
	for i in parts.size():
		var resistance: float = RESISTANCES[kind][i]
		if i == 1:
			resistance -= penetration
		total += parts[i] * (1.0 - resistance * 0.01)
	return total

func _nearest(g, origin: Vector2, reach: float, skip: Array = []) -> Dictionary:
	var closest := reach * reach
	var target := {}
	for enemy in g.enemies:
		var distance := origin.distance_squared_to(enemy.p)
		if distance <= closest and (skip.is_empty() or enemy.instance_id not in skip):
			target = enemy
			closest = distance
	return target

func _hit(g, e: Dictionary, dir: Vector2, power: float, push: float, weapon := 0) -> void:
	var ranks: PackedInt32Array = g.gear.ranks
	if weapon == 7:
		power *= 1.0 + ranks[13] * 0.15
	var parts := [0.0, power * 0.15 * ranks[8], power * 0.1 * ranks[14], 0.0, 0.0, 0.0]
	if weapon == 7:
		parts[0] = power * 0.6
		parts[2] += power * 0.4
	else:
		parts[ELEMENT[weapon]] += power
	parts[5] *= 1.0 + ranks[15] * 0.15
	var amount := damage(e.kind, parts, ranks[10] * 10.0)
	var crit := randf() < 0.05
	g._strike(e, dir, amount * (2 if crit else 1), push * (1.25 if g.hero == 1 else 1.0), crit)

func _fire(g, weapon: int, origin: Vector2, aim: Vector2, reach: float, power: float, target: Dictionary, secondary: bool) -> void:
	var lifetime := 0.105 if weapon == 0 else 0.19
	var fx := _fx(g, weapon, origin, lifetime, secondary)
	fx.angle = aim.angle()
	fx.from_hand = weapon == g.hero and not secondary
	if not secondary:
		g._play(weapon)
		if weapon == g.hero:
			g.attack_pose = lifetime
			g.attack_facing = 1 if aim.x >= 0 else -1
		if weapon in g.gear.evolved:
			echoes.append({"weapon": weapon, "p": origin, "aim": aim, "reach": reach,
				"power": power, "point": target.p, "t": 0.13 if weapon == 0 else 0.26})
	if weapon == 0:
		fx["end"] = target.p
		_hit(g, target, aim, power, 60.0)
	else:
		fx.radius = reach
		for i in range(g.enemies.size() - 1, -1, -1):
			var e: Dictionary = g.enemies[i]
			var v: Vector2 = e.p - origin
			if v.length_squared() <= reach * reach and v.normalized().dot(aim) > -0.22:
				_hit(g, e, v.normalized(), power, 250.0)

func _fx(g, weapon: int, p: Vector2, lifetime: float, secondary := false) -> Dictionary:
	var fx := {"weapon": weapon, "p": p, "angle": 0.0, "t": lifetime, "duration": lifetime,
		"secondary": secondary, "from_hand": false, "evolved": weapon in g.gear.evolved}
	g.effects.append(fx)
	return fx

func _arc(g, origin: Vector2, end: Vector2, secondary := false) -> void:
	var fx := _fx(g, 2, origin, 0.18, secondary)
	fx["end"] = end
	fx.angle = origin.angle_to_point(end)

func _lightning(g, target: Dictionary, power: float, area: float) -> void:
	var origin: Vector2 = g.pos
	var visited := []
	var previous := {}
	for step in 3 + g.gear.ranks[16]:
		if step > 0:
			target = _nearest(g, origin, 90.0 * area, visited)
			if target.is_empty():
				break
		visited.append(target.instance_id)
		_arc(g, origin, target.p)
		_hit(g, target, Vector2.ZERO, power, 0, 2)
		if step > 0 and 2 in g.gear.evolved:
			_arc(g, target.p, origin)
			if previous.hp > 0:
				_hit(g, previous, Vector2.ZERO, power * 0.7, 0, 2)
			if target.hp > 0:
				_hit(g, target, Vector2.ZERO, power * 0.7, 0, 2)
		previous = target
		origin = target.p

func _field(g, id: int, p: Vector2, radius: float, life: float, power: float) -> Dictionary:
	if id == 3 or id == 4:
		for old in active:
			if old.weapon == id and p.distance_squared_to(old.p) < 225:
				old.t = life
				old.duration = life
				old.radius = maxf(old.radius, radius)
				old.power = power
				old.evolved = id in g.gear.evolved
				return old
	var fx := _fx(g, id, p, life, id == 3)
	fx.radius = radius
	fx.power = power
	active.append(fx)
	return fx

func _flame(g, target: Dictionary, aim: Vector2, reach: float, power: float, duration: float) -> void:
	var jet := _fx(g, 3, g.pos, 0.31)
	jet["end"] = g.pos + aim * reach
	jet.angle = aim.angle()
	jet.radius = reach * 0.32
	_field(g, 3, target.p, jet.radius, 1.65 * duration, power)
	for i in range(g.enemies.size() - 1, -1, -1):
		var e: Dictionary = g.enemies[i]
		var v: Vector2 = e.p - g.pos
		if v.length_squared() <= reach * reach and (v.is_zero_approx() or v.normalized().dot(aim) > 0.94):
			e.burning = g.combat_time + 1.35 * duration
			e.fire_power = power * 0.45
			_hit(g, e, aim, power, 0, 3)

func _exposure(g, fx: Dictionary, duration: float) -> void:
	for e in g.enemies:
		if fx.p.distance_squared_to(e.p) > fx.radius * fx.radius:
			continue
		if fx.weapon == 3:
			e.burning = g.combat_time + 1.35 * duration
			e.fire_power = fx.power * 0.45
		else:
			var doses: int = e.get("doses", 0) if e.get("poisoned", 0.0) > g.combat_time else 0
			e.doses = mini(doses + 1, 4)
			e.poisoned = g.combat_time + 1.2 * duration
			e.poison_power = fx.power

func _afflictions(g, duration: float) -> void:
	var drained := false
	for i in range(g.enemies.size() - 1, -1, -1):
		var e: Dictionary = g.enemies[i]
		if e.get("burning", 0.0) > g.combat_time:
			if 3 in g.gear.evolved and not e.has("spread"):
				e.spread = true
				for other in g.enemies:
					if other.get("burning", 0.0) <= g.combat_time and e.p.distance_squared_to(other.p) < 42 * 42:
						other.burning = g.combat_time + 1.35 * duration
						other.fire_power = e.fire_power
						var flame := _fx(g, 3, e.p, 0.21)
						flame["end"] = other.p
						flame.radius = 8.0
						flame.angle = e.p.angle_to_point(other.p)
						break
			_hit(g, e, Vector2.ZERO, e.fire_power, 0, 3)
		if e.hp > 0 and e.get("poisoned", 0.0) > g.combat_time:
			var hp: int = e.hp
			_hit(g, e, Vector2.ZERO, e.poison_power * e.doses, 0, 4)
			drained = drained or e.hp < hp
	if drained and 4 in g.gear.evolved:
		g.health = mini(g.max_health, g.health + 1)

func _wave(g, fx: Dictionary, duration: float) -> void:
	var radius: float = fx.radius * (1.0 - maxf(fx.t, 0.0) / fx.duration)
	for e in g.enemies.duplicate():
		if e.hp <= 0 or fx.hits.has(e.instance_id) or fx.p.distance_squared_to(e.p) > radius * radius:
			continue
		fx.hits[e.instance_id] = true
		if fx.evolved and e.kind < 6:
			var other := _nearest(g, e.p, 84.0, [e.instance_id])
			if not other.is_empty():
				e.frenzy = g.combat_time + 0.85 * duration
				_arc(g, e.p, other.p, true)
				_hit(g, other, Vector2.ZERO, fx.power * 0.8, 0, 5)
		_hit(g, e, Vector2.ZERO, fx.power, 0, 5)

func _seal(g, target: Dictionary, area: float, power: float) -> void:
	var center := Vector2.ZERO
	var count := 0
	for e in g.enemies:
		if target.p.distance_squared_to(e.p) <= 68 * 68:
			center += e.p
			count += 1
	_field(g, 6, center / count, 56.0 * area, 0.7, power)

func _detonate(g, fx: Dictionary) -> void:
	var blast := _fx(g, 6, fx.p, 0.45 if fx.evolved else 0.22, true)
	blast.radius = fx.radius
	for i in range(g.enemies.size() - 1, -1, -1):
		var e: Dictionary = g.enemies[i]
		var v: Vector2 = fx.p - e.p
		if v.length_squared() <= fx.radius * fx.radius:
			if fx.evolved and e.kind < 6:
				e.p = fx.p
				_hit(g, e, Vector2.ZERO, maxf(fx.power, 2.0 * e.hp), 0, 6)
			else:
				_hit(g, e, Vector2.ZERO, fx.power, 0, 6)

func _ally(g, fx: Dictionary, dt: float) -> void:
	fx.delay -= dt
	if fx.target.is_empty() or fx.target.hp <= 0:
		fx.target = _nearest(g, fx.p, REACH[7])
		if fx.target.is_empty():
			return
	var dir: Vector2 = fx.p.direction_to(fx.target.p)
	fx.angle = dir.angle()
	fx.p = fx.p.move_toward(fx.target.p, fx.speed * dt)
	if fx.delay <= 0 and fx.p.distance_squared_to(fx.target.p) <= fx.radius * fx.radius:
		fx.delay = 0.6
		var swipe := _fx(g, 7, fx.p, 0.18, true)
		swipe.kind = fx.kind
		swipe.angle = fx.angle
		swipe["end"] = fx.target.p
		_hit(g, fx.target, dir, fx.power, 55.0, 7)

func _lasting(g, dt: float, duration: float) -> void:
	pulse -= dt
	for i in range(active.size() - 1, -1, -1):
		var fx := active[i]
		if fx.t <= 0:
			active.remove_at(i)
			if fx.weapon == 6:
				_detonate(g, fx)
			elif fx.weapon == 5:
				_wave(g, fx, duration)
			continue
		match fx.weapon:
			3, 4:
				if fx.weapon == 4 and fx.evolved:
					fx.radius = minf(fx.radius + 22.0 * dt, 104.0)
				if pulse <= 0:
					_exposure(g, fx, duration)
			5: _wave(g, fx, duration)
			7: _ally(g, fx, dt)
	if pulse <= 0:
		pulse += 0.45
		if g.gear.ranks[3] or g.gear.ranks[4]:
			_afflictions(g, duration)

func tick(g, dt: float) -> void:
	for i in range(echoes.size() - 1, -1, -1):
		var echo := echoes[i]
		echo.t -= dt
		if echo.t > 0:
			continue
		echoes.remove_at(i)
		if echo.weapon == 0:
			var target := _nearest(g, echo.point, echo.reach)
			if not target.is_empty():
				var aim: Vector2 = echo.aim.orthogonal()
				_fire(g, 0, target.p - aim * 95, aim, echo.reach, echo.power, target, true)
		else:
			_fire(g, 1, echo.p, echo.aim, echo.reach, echo.power, {}, true)
	var ranks: PackedInt32Array = g.gear.ranks
	var area := 1.0 + ranks[12] * 0.1
	var duration := 1.0 + ranks[11] * 0.15
	_lasting(g, dt, duration)
	for id in 8:
		if ranks[id] == 0:
			continue
		cooldowns[id] -= dt
		if cooldowns[id] > 0:
			continue
		if id == 0 and rounds == 0:
			rounds = 6
		var reach: float = REACH[id] * area
		var power: float = POWER[id] * (1.0 + (ranks[id] - 1) * 0.25)
		power *= 1.5 - g.sanity / g.max_sanity * 0.5
		var delay: float = DELAY[id] * (1.0 - ranks[17] * 0.08)
		if id == 7:
			if corpse.is_empty() or (not corpse.fresh and not g.survived):
				continue
			corpse.fresh = false
			var origin: Vector2 = g.pos if g.survived else corpse.p
			var ally := _field(g, 7, origin, 26.0 * area, 4.2 * duration, power)
			ally.kind = corpse.kind
			ally.target = {}
			ally.delay = 0.0
			ally.speed = 128.0
			if ally.evolved:
				ally.speed += g.SPEEDS[ally.kind]
				ally.power *= 1.0 + g.DAMAGE[ally.kind] * 0.05
				if ally.kind == g.GUNNER:
					ally.radius = 145.0 * area
			cooldowns[id] = delay
			continue
		var target := _nearest(g, g.pos, reach)
		if target.is_empty():
			continue
		var aim: Vector2 = g.pos.direction_to(target.p)
		if aim == Vector2.ZERO:
			aim = Vector2.RIGHT
		if id == 0:
			rounds -= 1
			if rounds == 0:
				delay = 1.2 * (0.85 if g.hero == 0 else 1.0) * (1.0 - ranks[17] * 0.08)
		cooldowns[id] = delay
		match id:
			0, 1: _fire(g, id, g.pos, aim, reach, power, target, false)
			2: _lightning(g, target, power, area)
			3: _flame(g, target, aim, reach, power, duration)
			4: _field(g, 4, g.pos - last_pos.direction_to(g.pos) * 12.0, 54.0 * area, 2.5 * duration, power)
			5:
				var wave := _field(g, 5, g.pos, reach, 0.6, power)
				wave.hits = {}
			6: _seal(g, target, area, power)
	last_pos = g.pos
