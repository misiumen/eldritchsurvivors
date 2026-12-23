extends RefCounted

const SCREEN := Rect2(0, 0, 640, 360)
const INK := Color("09231c")
const PAPER := Color("ffe6bc")
const PENCIL := Color("d73616")
const LABELS := [Vector2(137, 285), Vector2(335, 289), Vector2(539, 287)]
const ANGLES := [-0.029, -0.015, -0.076]
const STAMP := Color("8c2c19")
const ITEMS := {
	8: Rect2(44, 16, 352, 368), 9: Rect2(1599, 418, 366, 354),
	10: Rect2(418, 426, 328, 332), 11: Rect2(1287, 20, 208, 368),
	12: Rect2(804, 428, 388, 314), 17: Rect2(430, 20, 350, 362),
	18: Rect2(52, 410, 308, 362), 19: Rect2(1572, 76, 380, 288),
}
const ARSENAL := {
	0: Rect2(10, 82, 339, 227), 1: Rect2(383, 17, 326, 336),
	2: Rect2(807, 8, 182, 345), 3: Rect2(1087, 72, 361, 238),
	4: Rect2(88, 376, 228, 323), 5: Rect2(366, 362, 331, 353),
	6: Rect2(749, 386, 312, 314), 7: Rect2(1105, 369, 329, 341),
	13: Rect2(23, 735, 319, 331), 14: Rect2(381, 758, 322, 292),
	15: Rect2(760, 732, 281, 337), 16: Rect2(1123, 751, 286, 307),
}

var font := SystemFont.new()
var dossier := _texture("res://art/dossier.png")
var desk := _texture("res://art/desk.png")
var items := _texture("res://art/items.png")
var arsenal := _texture("res://art/arsenal.png")
var archive := _texture("res://art/archive.png")

func _init() -> void:
	font.font_names = PackedStringArray(["Courier New", "Liberation Mono", "Consolas"])
	font.font_weight = 700
	for id in 20:
		assert(ITEMS.has(id) != ARSENAL.has(id))
		if ITEMS.has(id):
			assert(Rect2(Vector2.ZERO, items.get_size()).encloses(ITEMS[id]))
		else:
			assert(Rect2(Vector2.ZERO, arsenal.get_size()).encloses(ARSENAL[id]))

func _texture(path: String) -> Texture2D:
	if FileAccess.file_exists(path):
		return ImageTexture.create_from_image(Image.load_from_file(path))
	return load(path) as Texture2D

func _type(canvas: Node2D, text: String, at: Vector2, size: int, color: Color, width := 640.0) -> void:
	var length := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	while length > width and size > 8:
		size -= 1
		length = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var origin := at - Vector2(length * 0.5, 0)
	canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	if size >= 12:
		canvas.draw_string(font, origin + Vector2(size * 0.028, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

# Two uneven strokes of a grease pencil. Keep their shape stable between frames.
func _mark(canvas: Node2D, center: Vector2, radius: Vector2, tick: Vector2) -> void:
	for pass_id in 2:
		var line := PackedVector2Array()
		for i in 97:
			var t := i * TAU / 96.0 + pass_id * 2.1
			var point := Vector2.from_angle(t) * (radius + Vector2(3, -2) * pass_id)
			point.y += sin(3 * t + pass_id) + 0.35 * sin(17 * t) - 0.025 * point.x
			point.x += 1.5 * cos(4 * t + pass_id) + 0.4 * cos(23 * t)
			line.append(center + point)
		canvas.draw_polyline(line, PENCIL, 1.5 - pass_id * 0.5, true)
	canvas.draw_polyline(PackedVector2Array([tick + Vector2(-5, -2), tick + Vector2(-1, 5),
			tick + Vector2(4, -4), tick + Vector2(11, -11)]), PENCIL, 2.5, true)

func _controls(canvas: Node2D, pad_ui: bool, action: String, ink: Color) -> void:
	var keys := "Drążek  Wybór     A  " if pad_ui else "← →  Wybór     Enter  "
	_type(canvas, keys + action, Vector2(320, 344), 12, ink)

func archive_rect() -> Rect2:
	return Rect2(172, 312, 296, 22)

func selection(canvas) -> void:
	canvas.draw_texture_rect(dossier, SCREEN, false)
	canvas.draw_set_transform(Vector2(312, 47), -0.023)
	_type(canvas, "Kto jedzie do Dunwich?", Vector2.ZERO, 25, INK)
	canvas.draw_set_transform(Vector2.ZERO)
	_type(canvas, "John Raymond Legrasse", Vector2(185, 288), 14, INK, 205)
	_type(canvas, "Silas Mercer", Vector2(439, 288), 14, INK)
	_type(canvas, "Inspektor / Rewolwer", Vector2(185, 306), 11, INK)
	_type(canvas, "Kamieniarz / Młot", Vector2(439, 306), 11, INK)
	if canvas.choice == 0:
		_mark(canvas, Vector2(185, 284), Vector2(101, 14), Vector2(299, 283))
	elif canvas.choice == 1:
		_mark(canvas, Vector2(439, 284), Vector2(74, 15), Vector2(529, 282))
	var opened: bool = canvas.choice == 2
	canvas.draw_rect(archive_rect(), INK if opened else STAMP, opened)
	var label := "ARCHIWUM   /   WIEDZA %d   /   AKTA %d%%" % [canvas.knowledge, canvas._dossier_percent()]
	_type(canvas, label, Vector2(320, 327), 11, PAPER if opened else STAMP, 284)
	_controls(canvas, canvas.pad_ui, "Otwórz" if opened else "Wyrusz", INK)

func icon(g, id: int, center: Vector2, size: float) -> void:
	var texture := items if ITEMS.has(id) else arsenal
	var region: Rect2 = ITEMS[id] if ITEMS.has(id) else ARSENAL[id]
	var scaled := region.size * (size / maxf(region.size.x, region.size.y))
	var dest := Rect2(center - scaled * 0.5, scaled)
	if size > 40:
		g.draw_texture_rect_region(texture, Rect2(dest.position + Vector2(5, 7), scaled), region, Color("021512ab"))
	g.draw_texture_rect_region(texture, dest, region)

# The background has three printed tags. Use the middle one or the outer pair.
func _slot(i: int, count: int) -> int:
	return 1 if count == 1 else (2 * i if count == 2 else i)

func offer_rect(i: int, count: int) -> Rect2:
	if count == 4:
		return Rect2(6 + 157 * i, 52, 157, 265)
	return Rect2(35 + 202 * _slot(i, count), 52, 191, 263)

func upgrade(g, chest: bool) -> void:
	g.draw_texture_rect(desk, SCREEN, false)
	var count: int = g.offers.size()
	var title := "Którą broń przemienić?" if chest else "Co zabierasz ze sobą?"
	if chest and count == 1:
		title = "Przemiana broni"
	_type(g, title, Vector2(320, 30), 23, PAPER)
	_type(g, "SKRZYNIA ELITY" if chest else "POZIOM %d" % g.level, Vector2(556, 26), 11, PAPER)
	if count == 4:
		g.draw_rect(Rect2(0, 241, 640, 82), INK)
	for i in count:
		var id: int = g.offers[i]
		var slot := _slot(i, count)
		var center := Vector2(offer_rect(i, count).get_center().x, 153)
		icon(g, id, center, 117 if count == 4 else 150)
		if i == g.choice:
			var radius := Vector2(70, 80) if count == 4 else Vector2(88, 98)
			_mark(g, center, radius, center + radius * Vector2(0.8, -0.85))
		if count == 4:
			g.draw_set_transform(Vector2(center.x, 280), ANGLES[i % 3])
			g.draw_rect(Rect2(-74, -25, 148, 51), PAPER)
			g.draw_rect(Rect2(-71, -22, 142, 45), STAMP, false, 0.6)
		else:
			g.draw_set_transform(LABELS[slot], ANGLES[slot])
		_type(g, g.gear.item_name(id), Vector2(0, -7), 13, INK, 137)
		var rank: int = g.gear.ranks[id]
		var stamp := "BROŃ" if id < g.gear.WEAPON_COUNT else "ARTEFAKT"
		stamp += "  /  POZ. %d" % (rank + 1)
		_type(g, "Ewolucja broni" if chest else g.gear.description(id), Vector2(0, 6), 11, INK, 137)
		if chest:
			stamp = "WYBIERZ JEDNĄ" if count > 1 else "GOTOWA"
		_type(g, stamp, Vector2(0, 18), 9, STAMP)
		g.draw_set_transform(Vector2.ZERO)
	_controls(g, g.pad_ui, "Przemień" if chest else "Zabierz", PAPER)
