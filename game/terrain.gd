extends RefCounted

const PATH := "res://art/dunwich.png"
const HALF := Vector2(950, 600)
const FIELD := Vector2(630, 420)
const INK := Color("153b32")
const PAPER := Color("e6d3aa")
const FARM := Vector2(-440, -144)
const PIT := Vector2(491, 243)

# Survey coordinates are relative to the spawn, in the same units as the enemies.
var landmarks: Dictionary[Vector2, int] = {
	FARM: 4, Vector2(-569, 380): 4,
	Vector2(-498, -317): 0, Vector2(-233, -365): 0, Vector2(-39, -389): 0,
	Vector2(361, -302): 0, Vector2(225, -68): 0,
	Vector2(599, -340): 1, Vector2(555, -335): 1,
	Vector2(-580, -22): 2, Vector2(-137, -390): 2, Vector2(612, -213): 2,
	Vector2(184, 348): 3, Vector2(80, -304): 3, Vector2(502, -153): 3,
	Vector2(-191, -60): 5, Vector2(-225, 127): 6,
}
var map_pickup := FARM + Vector2(0, 20)
var terrain: Texture2D

func _init() -> void:
	if FileAccess.file_exists(PATH):
		terrain = ImageTexture.create_from_image(Image.load_from_file(PATH))
	else:
		terrain = load(PATH)

func draw(canvas: Node2D, camera: Vector2, time: float, boss: Dictionary) -> void:
	canvas.draw_texture_rect(terrain, Rect2(camera - HALF, HALF * 2), false)
	if boss.is_empty():
		# Wind-borne leaves in world space, wrapping just outside the viewport.
		for i in 16:
			var phase := time * 2.4 + i * 7.3
			var x := camera.x + i * 139 + time * (14 + i % 4) + 6 * sin(phase)
			var y := camera.y + i * 83 + time * 3 + 5 * cos(phase)
			var p := Vector2(fposmod(x, 660) - 10, fposmod(y, 380) - 10).round()
			canvas.draw_line(p, p + Vector2(3, roundf(2 * sin(phase))), Color("d3bf795d"), 1)
	else:
		_distortion(canvas, camera + boss.p, time)
	# Keep the edge readable even at the orchard and in the sinkhole.
	for side in [-1, 1]:
		var edge: Vector2 = camera + FIELD * side
		var shade := Color("03130ed0")
		canvas.draw_rect(Rect2(edge.x, camera.y - FIELD.y, side * 320, FIELD.y * 2).abs(), shade)
		canvas.draw_rect(Rect2(camera.x - HALF.x, edge.y, HALF.x * 2, side * 180).abs(), shade)
		canvas.draw_dashed_line(Vector2(edge.x, camera.y - FIELD.y), Vector2(edge.x, camera.y + FIELD.y), PAPER, 1, 5)
		canvas.draw_dashed_line(Vector2(camera.x - FIELD.x, edge.y), Vector2(camera.x + FIELD.x, edge.y), PAPER, 1, 5)
	if not boss.is_empty():
		_crows(canvas, time - 1200.0)

func _distortion(canvas: Node2D, center: Vector2, time: float) -> void:
	if not Rect2(-90, -60, 820, 480).has_point(center):
		return
	for ring in 6:
		var line := PackedVector2Array()
		for step in 49:
			var a := TAU * step / 48
			var radius := 25 + ring * 9 + 4 * sin(5 * a + time * 2 + ring * 0.6)
			radius += 2.5 * cos(9 * a - time * 3)
			line.append(center + Vector2(cos(a), sin(a) * 0.6) * radius)
		canvas.draw_polyline(line, Color(PAPER, 0.68 - ring * 0.1), 1)

func _crows(canvas: Node2D, seconds: float) -> void:
	if seconds >= 3:
		return
	for i in 11:
		var t := seconds - i * 0.045
		if t < 0:
			continue
		var side := -1 if i % 2 == 0 else 1
		var x := 320 + side * (270 - t * (70 + 7 * i)) + 18 * sin(i * 5.0)
		var y := 210 + (i * 43) % 120 - 92 * t - 42 * t * t
		var p := Vector2(x, y).round()
		var wing := roundf(6 * sin(22 * t + i))
		var wings := PackedVector2Array([p + Vector2(-11, wing), p + Vector2(-5, wing * 0.4 - 3),
			p, p + Vector2(5, wing * 0.4 - 3), p + Vector2(11, wing)])
		canvas.draw_polyline(wings, Color("b8bf9460"), 3)
		canvas.draw_polyline(wings, Color("02100f"), 2)
		canvas.draw_line(p + Vector2(0, -3), p + Vector2(side, 4), Color("02100f"), 3)

# Trace only paths and contours. The caller adds landmarks the player has visited.
const TRACKS := [
	[Vector2(-414, -141), Vector2(-372, -123), Vector2(-354, -102), Vector2(-361, -86),
		Vector2(-442, -43), Vector2(-451, -17), Vector2(-442, 9), Vector2(-373, 44),
		Vector2(-367, 63), Vector2(-381, 87), Vector2(-438, 122), Vector2(-463, 156),
		Vector2(-457, 186), Vector2(-390, 215), Vector2(-274, 241), Vector2(-223, 262),
		Vector2(-201, 289), Vector2(-240, 335), Vector2(-411, 409), Vector2(-428, 419)],
	[Vector2(-412, 24), Vector2(-311, 10), Vector2(-263, -20), Vector2(-177, -36),
		Vector2(-84, -57), Vector2(-31, -51), Vector2(37, -19), Vector2(125, -26),
		Vector2(214, -9), Vector2(291, -34), Vector2(420, -80), Vector2(487, -90),
		Vector2(563, -76), Vector2(630, -104)],
	[Vector2(-201, 289), Vector2(-184, 314), Vector2(-131, 330), Vector2(-2, 315),
		Vector2(64, 336), Vector2(79, 354), Vector2(205, 399), Vector2(255, 419)],
	[Vector2(-177, -341), Vector2(-122, -351), Vector2(-31, -365), Vector2(61, -419)],
]

func draw_chart(canvas: Node2D, bounds: Rect2) -> void:
	canvas.draw_rect(bounds, Color("d2c9a0"))
	canvas.draw_set_transform(bounds.get_center(), 0, bounds.size / (FIELD * 2))
	for ring in 11:
		var points := PackedVector2Array()
		for step in 65:
			var a := TAU * step / 64
			var x := (66 + 25 * ring) * cos(a) - 20 * ring
			var y := (44 + 9 * ring) * sin(a) + 10 * sin(5 * a + ring * 0.3)
			points.append(PIT + Vector2(x, y))
		canvas.draw_polyline(points, Color("506e538c"), 2)
	for width in [14, 8]:
		for track in TRACKS:
			canvas.draw_polyline(PackedVector2Array(track), INK if width == 14 else PAPER, width)
	canvas.draw_set_transform(Vector2.ZERO)
