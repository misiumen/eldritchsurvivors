extends RefCounted

# Three poses per investigator, then two sheets in combat ID order.
const REGIONS := [
	Rect2(78, 22, 325, 451), Rect2(554, 24, 293, 449), Rect2(1002, 28, 483, 447),
	Rect2(68, 510, 341, 487), Rect2(546, 510, 313, 483), Rect2(936, 526, 575, 467),
	Rect2(68, 30, 263, 317), Rect2(432, 90, 371, 205), Rect2(842, 94, 387, 227),
	Rect2(22, 388, 387, 331), Rect2(418, 372, 401, 333), Rect2(834, 380, 393, 331),
	Rect2(36, 740, 309, 479), Rect2(387, 746, 383, 473), Rect2(775, 740, 467, 479),
	Rect2(60, 29, 297, 319), Rect2(444, 89, 359, 205), Rect2(838, 92, 407, 227),
	Rect2(24, 384, 388, 334), Rect2(416, 369, 408, 335), Rect2(870, 382, 342, 331),
	Rect2(33, 738, 316, 485), Rect2(370, 742, 372, 481), Rect2(807, 738, 438, 483),
]
# Wilbur's hand and the Horror's tendrils cross the column boundary at different heights.
const OVERHANG := {22: Rect2(742, 865, 53, 89), 23: Rect2(760, 1040, 47, 175)}
# Horizontal pivot within each crop. Extended weapons must not shift the body.
const PIVOTS := [150, 139, 178, 162, 139, 189, 117, 183, 168, 143, 142, 202, 156, 164, 230,
	125, 171, 172, 141, 144, 166, 159, 181, 198]
const STRIDE_FPS := [6, 10, 7, 5, 6, 4, 4, 5, 3]

var actors: Texture2D
var foes: Texture2D
var motion: Texture2D

func _init() -> void:
	actors = _atlas("res://art/actors.png")
	foes = _atlas("res://art/foes.png")
	motion = _atlas("res://art/foes_motion.png")
	assert(REGIONS.size() == PIVOTS.size())
	assert(REGIONS.size() == 6 + STRIDE_FPS.size() * 2)
	for i in REGIONS.size():
		var texture := actors if i < 6 else (foes if i < 15 else motion)
		var bounds := Rect2(Vector2.ZERO, texture.get_size())
		assert(bounds.encloses(REGIONS[i]))
		if i in OVERHANG:
			assert(bounds.encloses(OVERHANG[i]))

func _atlas(path: String) -> Texture2D:
	if FileAccess.file_exists(path):
		return ImageTexture.create_from_image(Image.load_from_file(path))
	return load(path) as Texture2D

func draw(canvas: Node2D, id: int, feet: Vector2, height: float, left: bool, phase: float, tint: Color, attacking: bool = false) -> void:
	var frame := id + 4
	var atlas := foes
	if id < 2:
		atlas = actors
		frame = id * 3 + (2 if attacking else int(phase * 7) % 2)
	elif int(phase * STRIDE_FPS[id - 2]) % 2 == 1:
		atlas = motion
		frame += STRIDE_FPS.size()
	var region: Rect2 = REGIONS[frame]
	var scale := height / region.size.y
	var dest := Rect2(Vector2(-PIVOTS[frame], -region.size.y), region.size)
	canvas.draw_set_transform(feet.round(), 0, Vector2(-scale if left else scale, scale))
	canvas.draw_texture_rect_region(atlas, dest, region, tint)
	if frame in OVERHANG:
		var part: Rect2 = OVERHANG[frame]
		canvas.draw_texture_rect_region(atlas, Rect2(dest.position + part.position - region.position, part.size), part, tint)
	canvas.draw_set_transform(Vector2.ZERO)

func is_ground_fx(fx: Dictionary) -> bool:
	match fx.get("weapon", -1):
		3: return fx.secondary
		4, 6: return true
		7: return not fx.secondary
	return false

func draw_fx(canvas: Node2D, fx: Dictionary, camera: Vector2) -> void:
	var p: Vector2 = fx.p + camera
	if not fx.has("end") and not canvas.get_viewport_rect().grow(fx.get("radius", 12) + 16).has_point(p):
		return
	var life: float = fx.t / fx.duration
	var age: float = fx.duration - fx.t
	var ink := Color("7fd9cc") if fx.secondary else Color("ed4b26")
	var light := Color("dbfff0") if fx.secondary else Color("ffe6bc")
	match fx.weapon:
		0:
			var muzzle := p + Vector2(0, -6)
			if fx.from_hand:
				muzzle = canvas.get_viewport_rect().size * 0.5 + Vector2(29 if fx.end.x >= fx.p.x else -29, -24)
			var end: Vector2 = fx.end + camera + Vector2(0, -6)
			canvas.draw_dashed_line(muzzle, end, Color(ink, life), 1.8, 8)
			for i in 7:
				var ray := Vector2.RIGHT.rotated(fx.angle + i * TAU / 7)
				canvas.draw_line(muzzle, muzzle + ray * (10 if i % 2 == 0 else 6) * life, light, 1.5)
			canvas.draw_circle(end, 2.5 * life, light)
		1:
			var sweep := acos(-0.22)
			var start: float = fx.angle - sweep
			var edge := start + 2 * sweep * minf(1, (1.1 - life) * 1.5)
			canvas.draw_arc(p, fx.radius - 4, start, edge, 24, Color(ink, life * 0.55), 8)
			canvas.draw_arc(p, fx.radius, start, edge, 24, Color(light, life), 1.6)
			canvas.draw_circle(p + Vector2.RIGHT.rotated(edge) * fx.radius, 4 * life, light)
		2:
			var end: Vector2 = fx.end + camera
			var side := p.direction_to(end).orthogonal() * minf(7, p.distance_to(end) * 0.12)
			if int(age * 20) % 2:
				side = -side
			var bolt := PackedVector2Array([p, p.lerp(end, 0.35) + side, p.lerp(end, 0.54) - side, end])
			var glow := Color("e85938") if fx.secondary else Color("80dcd5")
			canvas.draw_polyline(bolt, Color(glow, life * 0.55), 5 if fx.evolved else 3)
			canvas.draw_polyline(bolt, Color(light, life), 1.3)
			canvas.draw_circle(end, 3 * life, glow)
		3:
			if fx.secondary:
				canvas.draw_circle(p, fx.radius, Color("dd5b252e"))
				var flame := Color("ffae4bc9") if fx.evolved else Color("f37c38b8")
				for i in 7:
					var base: Vector2 = p + Vector2.RIGHT.rotated(i * 2.4) * fx.radius * sqrt(i / 7.0)
					var flicker := sin(age * 17 + 3 * i)
					var tip := base + Vector2(flicker * 3, -9 - flicker * 4)
					canvas.draw_line(base, tip, flame, 4)
					canvas.draw_line(base, base.lerp(tip, 0.55), Color("ffe1a3"), 1.5)
			else:
				var end: Vector2 = fx.end + camera
				var side: Vector2 = p.direction_to(end).orthogonal() * fx.radius
				for i in range(-1, 2):
					var tip := end + side * i * (0.65 + 0.2 * sin(age * 35 + i))
					canvas.draw_line(p, tip, Color(ink, life * 0.55), 6)
					canvas.draw_line(p, p.lerp(tip, 0.8), Color(light, life), 1.7)
		4:
			var mist := Color("9bd3aa") if fx.evolved else Color("c2d682")
			canvas.draw_circle(p, fx.radius, Color(mist, 0.13))
			for i in 5:
				var turn := age * 0.7 + i * TAU / 5
				var center: Vector2 = p + Vector2.RIGHT.rotated(turn) * fx.radius * 0.6
				var r: float = fx.radius * (0.33 + 0.07 * sin(age * 3 + i))
				canvas.draw_circle(center, r, Color(mist, 0.15))
				canvas.draw_arc(center, r, turn - 1.35, turn + 1.35, 10, Color(mist, 0.55), 1)
		5:
			var radius: float = fx.radius * (1 - life)
			var wave := Color("ee947c") if fx.evolved else Color("ddc4de")
			for i in 3:
				var r := radius - i * 5
				if r > 0:
					canvas.draw_circle(p, r, Color(wave, sqrt(life) * (0.95 - i * 0.25)), false, 1)
		6:
			var radius: float = fx.radius
			if fx.secondary:
				if fx.evolved:
					canvas.draw_circle(p, radius * life, Color("071413ac"))
				canvas.draw_circle(p, maxf(2, radius * (life if fx.evolved else 1 - life)), Color(light, life), false, 3)
			else:
				canvas.draw_arc(p, radius, -PI / 2, -PI / 2 + TAU * maxf(0.01, 1 - life), 36, light, 1.5)
				for i in 5:
					var ray := Vector2.UP.rotated(i * TAU / 5)
					canvas.draw_line(p + ray * radius, p + ray.rotated(2 * TAU / 5) * radius, Color("f5e1b4ac"), 1)
		7:
			if fx.secondary:
				var end: Vector2 = fx.end + camera
				canvas.draw_line(p, end, Color(ink, life), 3)
				canvas.draw_line(p.lerp(end, 0.6), end, Color(light, life), 1)
			else:
				var tint := Color(0.55, 1.5, 1.35, minf(0.87, fx.t * 3))
				draw(canvas, fx.kind + 2, p, 31 if fx.evolved else 26, cos(fx.angle) < 0, age, tint)
				canvas.draw_arc(p, 9, 0, PI, 12, Color("82f9d4"), 2)
