extends "res://game/encounter.gd"

const INK := Color("0c231c")
const PAPER := Color("ffe6bc")
const RED := Color("ed4b26")
const MINT := Color("bdd49d")
const MAP_CENTER := Vector2(214, 180)
const MAP_SCALE := 0.27
const MAP_INK := Color("153b32")
const MAP_RED := Color("b13520")
const MAP_PAPER := Color("e6d3aa")
const HEIGHTS := [34, 22, 25, 34, 41, 36, 54, 60, 88]
const VIEW := Rect2(-50, -20, 740, 480)

var field := preload("res://game/terrain.gd").new()
var actors := preload("res://game/actors.gd").new()
var desk := preload("res://game/desk.gd").new()
var archive := preload("res://game/archive.gd").new()
var audio := preload("res://game/soundscape.gd").new()
var body_font := SystemFont.new()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	body_font.font_names = PackedStringArray(["Segoe UI", "Arial"])
	body_font.font_weight = 600
	landmarks = field.landmarks
	map_pickup = field.map_pickup
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		pad = pads[0]
	Input.joy_connection_changed.connect(_controller)
	var args := OS.get_cmdline_user_args()
	var preview := "--test-map" in args
	var automated := "--self-test" in args or "--test-scenes" in args
	if (automated or preview or "--test-window" in args) and not OS.is_debug_build():
		get_tree().quit(1)
		return
	if automated:
		set_process(false)
		set_process_input(false)
		profile_path = "user://self-test-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
		if "--test-scenes" in args:
			await preload("res://game/tests.gd").new().preview(self)
		else:
			await _self_test()
			_clear_test_profile()
			_campaign_test()
		_clear_test_profile()
		get_tree().quit()
		return
	if preview or "--test-window" in args:
		profile_path = "user://dunwich-map-test.cfg" if preview else "user://dunwich-window-test.cfg"
	_load_profile()
	if preview:
		print("Map preview, loaded survey_map=", _has_map(), ", cartographer=", profile.get_value("achievements", "cartographer", false))
		if not _has_map():
			_collect_map()
		_start(1)
		_menu(PAUSE)
	audio.setup(self, sounds)

func _controller(id: int, connected: bool) -> void:
	if connected:
		pad = id
	elif pad == id:
		pad = -1
		pad_ui = false
		if state == RUN:
			_menu(PAUSE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == RUN and is_processing():
		_menu(PAUSE)

func _card(i: int) -> Rect2:
	if state == ARCHIVE:
		return archive.card(i)
	if state in [LOST, WON]:
		return Rect2(69 + 169 * i, 278, 158, 28)
	if state == SELECT:
		if i == 2:
			return desk.archive_rect()
		return Rect2(68 + 252 * i, 65, 242, 245)
	if state in [UPGRADE, CHEST]:
		return desk.offer_rect(i, offers.size())
	if state == PAUSE and _has_map():
		return Rect2(413, 201 + i * 35, 182, 29)
	return Rect2(216, 179 + i * 35, 208, 29)

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		if state == RUN:
			return
		var point := get_local_mouse_position()
		var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		if click:
			for i in _choice_count():
				if _card(i).has_point(point):
					pad_ui = false
					choice = i
					_confirm()
					return
		return
	var key := 0
	var button := -1
	if event is InputEventKey and event.pressed and not event.echo:
		key = event.keycode
		pad_ui = false
	elif event is InputEventJoypadButton and event.pressed:
		pad = event.device
		button = event.button_index
		pad_ui = true
	else:
		return
	if key in [KEY_ESCAPE, KEY_P] or button in [JOY_BUTTON_START, JOY_BUTTON_B]:
		if state == RUN:
			_menu(PAUSE)
		elif state == PAUSE:
			_menu(RUN)
		elif state == ARCHIVE:
			_menu(SELECT)
	elif state != RUN:
		if key in [KEY_LEFT, KEY_UP, KEY_A, KEY_W] or button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP]:
			_move_choice(-1)
		elif key in [KEY_RIGHT, KEY_DOWN, KEY_D, KEY_S] or button in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]:
			_move_choice(1)
		elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] or button == JOY_BUTTON_A:
			_confirm()

func _process(delta: float) -> void:
	clock += delta
	var stick := Vector2.ZERO
	if pad >= 0:
		stick = Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if stick.length() < 0.22:
			stick = Vector2.ZERO
	if state == RUN:
		var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		var keys := Vector2(int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)),
			int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W)))
		if keys != Vector2.ZERO:
			dir = keys.normalized()
		elif stick != Vector2.ZERO:
			dir = stick.limit_length()
			pad_ui = true
		_tick(minf(delta, 0.05), dir)
	elif stick.length() < 0.3:
		stick_latched = false
	elif not stick_latched and stick.length() > 0.65:
		stick_latched = true
		pad_ui = true
		_move_choice(int(signf(stick.x if absf(stick.x) > absf(stick.y) else stick.y)))
	audio.update(state in [RUN, PAUSE, UPGRADE, CHEST], state in [PAUSE, UPGRADE, CHEST], survived)
	queue_redraw()

func _box(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(x, y, w, h), c)

func _text(s: String, x: float, y: float, size: int, c: Color, centered := true, serif := false) -> void:
	var font: Font = desk.font if serif else body_font
	var width := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x if centered else 0.0
	draw_string(font, Vector2(x - width / 2, y).round(), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)

func _draw_pickup(p: Vector2) -> void:
	if not Rect2(-20, 15, 680, 370).has_point(p):
		return
	p = p.round()
	_box(p.x - 10, p.y + 3, 21, 4, Color("101913"))
	p.y += roundf(2 * sin(elapsed * 3))
	draw_circle(p, 14, Color("efe7b833"))
	_box(p.x - 11, p.y - 7, 22, 14, MAP_INK)
	_box(p.x - 10, p.y - 6, 20, 12, MAP_PAPER)
	_box(p.x - 4, p.y - 8, 7, 13, PAPER)
	_box(p.x + 3, p.y - 6, 1, 12, Color("b69e73"))
	draw_line(p + Vector2(-8, 2), p + Vector2(1, -3), MAP_RED, 1.5)
	draw_circle(p + Vector2(5, -2), 2, MAP_RED)
	_box(p.x - 1, p.y - 16, 2, 6, PAPER)
	_box(p.x - 3, p.y - 14, 6, 2, PAPER)

func _map_symbol(p: Vector2, kind: int) -> void:
	match kind:
		0:
			for i in 3:
				_box(p.x - 1 - i, p.y - 5 + i * 2, 3 + i * 2, 2, MAP_INK)
			_box(p.x - 1, p.y + 1, 2, 3, MAP_INK)
		1:
			_box(p.x - 1, p.y - 5, 2, 10, MAP_INK)
			_box(p.x - 3, p.y - 2, 6, 2, MAP_INK)
		2:
			for i in 3:
				_box(p.x - 5 + i * 4, p.y - 2, 1, 5, MAP_INK)
			_box(p.x - 6, p.y, 11, 1, MAP_INK)
		3:
			_box(p.x - 4, p.y, 8, 2, MAP_INK)
			_box(p.x - 2, p.y - 2, 4, 2, MAP_INK)
		4:
			_box(p.x - 4, p.y - 1, 8, 5, MAP_INK)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-6, 0), p + Vector2(0, -5), p + Vector2(6, 0)]), MAP_INK)
			_box(p.x - 1, p.y + 1, 2, 3, MAP_PAPER)

		5:
			draw_line(p + Vector2(0, -2), p + Vector2(0, 5), MAP_INK, 1)
			for i in 4:
				draw_line(p + Vector2(0, -2), p + Vector2(4, 1).rotated(i * PI / 2), MAP_INK, 1.5)
		6:
			draw_circle(p, 4, MAP_INK, false, 1.5)
			draw_circle(p, 1, MAP_INK)

func _draw_survey() -> void:
	_box(29, 32, 588, 304, Color("00000088"))
	_box(26, 28, 588, 304, MAP_PAPER)
	draw_rect(Rect2(32, 34, 576, 292), MAP_INK, false)
	_text("DUNWICH", 44, 56, 17, MAP_INK, false, true)
	_text("MASSACHUSETTS   /   1928", 315, 54, 10, MAP_INK)
	# Terrain and marker use the same world coordinates. Contours are decorative.
	var bounds := Rect2(MAP_CENTER - FIELD * MAP_SCALE, FIELD * MAP_SCALE * 2)
	field.draw_chart(self, bounds)
	draw_rect(bounds, MAP_INK, false, 1.5)
	for i in 18:
		for y in [67, 290]:
			_box(44 + 20 * i, y, 1, 4, MAP_INK)
	for i in 12:
		for x in [44, 381]:
			_box(x, 70 + 20 * i, 4, 1, MAP_INK)
	for point in surveyed:
		_map_symbol((MAP_CENTER + point * MAP_SCALE).round(), surveyed[point])
	var marker := MAP_CENTER + pos * MAP_SCALE
	draw_circle(marker, 7, MAP_PAPER)
	draw_circle(marker, 7, MAP_RED, false, 1.5)
	draw_circle(marker, 3.5, MAP_RED)
	_box(397, 35, 1, 290, MAP_INK)
	_text("Punkty rozpoznane podczas tej wyprawy", 44, 314, 10, MAP_INK, false)
	draw_line(Vector2(347, 310), Vector2(376, 310), MAP_INK, 1)
	for i in 4:
		_box(347 + 10 * i, 307, 1, 6, MAP_INK)
	_text("PAUZA   /   " + _time_string(), 504, 57, 13, MAP_INK, true, true)
	_text(HEROES[hero], 504, 78, 12, MAP_INK)
	_box(414, 89, 180, 1, MAP_INK)
	draw_circle(Vector2(421, 109), 4, MAP_RED)
	_text("Twoja pozycja", 431, 113, 10, MAP_INK, false)
	for i in 7:
		var key := Vector2(421 + 102 * ((i + 1) % 2), 109 + 21 * floori((i + 1) / 2.0))
		_map_symbol(key, [0, 4, 1, 2, 3, 5, 6][i])
		_text(["Drzewa", "Gospodarstwo", "Nagrobek", "Ogrodzenie", "Głaz", "Wiatrak", "Studnia"][i], key.x + 10, key.y + 4, 10, MAP_INK, false)
	_box(414, 187, 180, 1, MAP_INK)
	for i in 2:
		var r := _card(i)
		if choice == i:
			draw_rect(r, MAP_INK)
		else:
			draw_rect(r, MAP_INK, false, 1.5)
		_text("Wznów" if i == 0 else ("Zakończ" if survived else "Wybór badacza"), 504, r.position.y + 19, 12, MAP_PAPER if choice == i else MAP_INK)
	_text("KARTOGRAF", 504, 290, 12, MAP_RED, true, true)
	_text("Mapa zachowana w Archiwum", 504, 309, 10, MAP_INK)

func _draw_chest(at: Vector2) -> void:
	var p := at.clamp(Vector2(15, 82), Vector2(625, 307)).round()
	if p.distance_to(at) > 2:
		var tip := p.direction_to(at)
		draw_line(p, p + tip * 14, PAPER, 2)
		draw_circle(p + tip * 14, 2, RED)
	draw_set_transform(p)
	draw_circle(Vector2.ZERO, 12 + sin(combat_time * 4), Color("fee6b745"))
	_box(-10, -8, 20, 15, INK)
	_box(-9, -7, 18, 13, PAPER)
	_box(-8, -6, 16, 11, MAP_RED)
	for x in [-6, 5]:
		_box(x, -6, 2, 11, PAPER)
	_box(-9, -2, 18, 2, INK)
	_box(-2, -3, 5, 5, PAPER)
	_box(0, -2, 1, 3, INK)
	draw_set_transform(Vector2.ZERO)

func _world() -> void:
	var camera := CENTER - pos.round()
	field.draw(self, camera, combat_time, boss)
	for fx in effects:
		if actors.is_ground_fx(fx):
			actors.draw_fx(self, fx, camera)
	if not _has_map():
		_draw_pickup(camera + map_pickup)
	if not survived:
		for gem in gems:
			var p: Vector2 = (camera + gem.p).round()
			if VIEW.has_point(p):
				draw_set_transform(p, -0.3)
				_box(-4, -2, 9, 6, INK)
				_box(-4, -3, 8, 6, PAPER)
				_box(0, -3, 3, 3, MAP_RED)
				draw_set_transform(Vector2.ZERO)
	for chest in chests:
		_draw_chest(camera + chest.p)
	for w in warnings:
		var p: Vector2 = camera + w.p
		draw_circle(p, w.radius, Color("bd281b55"))
		draw_circle(p, w.radius, RED, false, 1.5)
		draw_circle(p, maxf(1, w.radius * w.t / w.duration), PAPER, false)
	for e in enemies:
		var p: Vector2 = camera + e.p
		if not VIEW.has_point(p):
			continue
		var kind: int = e.kind
		var h: float = HEIGHTS[kind]
		var phase: float = combat_time * 9 + e.phase
		var tint := Color(2, 1.3, 1.2) if e.hit > 0 else Color(1.14, 1.14, 1.1)
		if kind == HORROR or kind == ASTRAL:
			tint.a = clampf((combat_time - DURATION) * 0.14, 0.0, 0.88) if kind == HORROR else 0.72
		if kind == ASTRAL:
			for i in 3:
				draw_arc(p, 14 + i * 6 + sin(phase) * 2, i, i + 5.2, 24, Color("ddd9a88a"), 1)
		draw_set_transform(p, 0, Vector2(1, 0.27))
		draw_circle(Vector2.ZERO, h * 0.35, Color("03120eba"))
		draw_set_transform(Vector2.ZERO)
		var motion: float = combat_time + e.phase if e.get("moving", false) else 0.0
		actors.draw(self, kind + 2, p + Vector2(0, 3), h, p.x > CENTER.x, motion, tint)
		if kind in [ELITE, WILBUR]:
			_bar(roundi(p.x) - 20, roundi(p.y - h - 5), 40, float(e.hp) / e.max_hp, RED)
			_text("Wilbur Whateley" if kind == WILBUR else "ELITA", p.x, p.y - h - 7, 9, PAPER, true, true)
	var attacking := attack_pose > 0
	var left := (attack_facing if attacking else facing) < 0
	actors.draw(self, hero, CENTER + Vector2(0, 10), 45 if hero else 42, left, combat_time if walking else 0.0,
		Color("ff8368") if hurt > 0.45 else Color.WHITE, attacking)
	for fx in effects:
		if fx.has("value"):
			var p: Vector2 = fx.p + camera
			if VIEW.has_point(p):
				_text(str(fx.value), p.x, p.y - 43 + fx.t * 45, 13 if fx.crit else 10, RED if fx.crit else PAPER, true, true)
		elif not actors.is_ground_fx(fx):
			actors.draw_fx(self, fx, camera)
	if hurt > 0.53 + 0.5 * gear.ranks[9]:
		draw_rect(Rect2(0, 0, 640, 360), Color("ea4c3a77"), false, 10)
	_hud()

func _bar(x: int, y: int, w: int, amount: float, color: Color) -> void:
	_box(x, y, w, 5, Color("31363e"))
	_box(x, y, roundf(w * clampf(amount, 0, 1)), 5, color)

func _time_string() -> String:
	return "%02d:%02d" % [int(elapsed / 60), int(elapsed) % 60]

func _hud() -> void:
	_box(0, 4, 178, 27, MAP_PAPER)
	for i in 11:
		_text(str(i), 10 + 15 * i, 15, 9, INK, true, true)
		_box(10 + 15 * i, 17, 1, 11, INK)
	_bar(10, 20, 150, float(health) / max_health, MAP_RED)
	_box(0, 31, 178, 14, INK)
	_text("PSYCHIKA", 7, 41, 9, PAPER, false, true)
	_bar(60, 35, 100, sanity / max_sanity, MINT)
	_box(542, 3, 98, 43, Color("04150fd9"))
	_text(_time_string(), 590, 25, 23, PAPER, true, true)
	_text("POKONANI %d" % kills, 590, 39, 9, PAPER, true, true)
	var x := 4
	for id in gear.ranks.size():
		if gear.ranks[id] == 0:
			continue
		_box(x, 48, 23, 24, Color("04150fea"))
		desk.icon(self, id, Vector2(x + 11, 59), 19)
		_box(x + 13, 61, 10, 11, MAP_RED if id in gear.evolved else INK)
		_text("★" if id in gear.evolved else str(gear.ranks[id]), x + 18, 70, 9, PAPER)
		x += 24
	if gear.ranks[0] > 0:
		_box(0, 73, 68, 13, INK)
		if combat.rounds == 0:
			_text("Ładowanie…", 34, 83, 9, PAPER)
		else:
			for i in 6:
				_box(7 + i * 10, 76, 5, 7, PAPER if i < combat.rounds else MAP_INK)
	_box(0, 326, 163, 34, Color("071a14df"))
	_text("DUNWICH  /  1928", 10, 340, 11, PAPER, false, true)
	_text("POZ. %d" % level, 10, 354, 10, PAPER, false, true)
	_bar(62, 348, 90, float(xp) / _need(), PAPER)
	if notice_time > 0 and map_notice <= 0 and profile_error.is_empty():
		_box(204, 10, 232, 24, MAP_PAPER)
		_text(notice, 320, 27, 13, MAP_RED, true, true)
	if not profile_error.is_empty() or map_notice > 0:
		_box(200, 49, 288, 35, MAP_PAPER)
		if profile_error.is_empty():
			_text("Osiągnięcie   /   Kartograf", 344, 63, 12, MAP_RED, true, true)
			_text("Mapa zachowana w Archiwum. Naciśnij " + ("Start" if pad_ui else "Esc"), 344, 77, 10, MAP_INK)
		else:
			_text(profile_error, 344, 70, 10, MAP_RED)
	if survived and not boss.is_empty():
		_box(161, 303, 330, 57, INK)
		_text("KOSZMAR Z DUNWICH", 326, 319, 14, PAPER, true, true)
		_bar(189, 325, 274, float(boss.hp) / boss.max_hp, RED)
		var message := "Przetrwano 20 minut. Wiedza +1"
		if not _can_harm_boss():
			message = "Przetrwano. Brak " + _missing() + "."
		_text(message, 326, 346, 11, PAPER)
		if pos.distance_to(boss.p) > 160:
			var marker := CENTER + pos.direction_to(boss.p) * 120
			draw_circle(marker, 5, RED)
			draw_circle(marker, 2, PAPER)
	elif elapsed < 5:
		_box(175, 326, 295, 26, INK)
		_text("Zbieraj kartki wiedzy. Broń atakuje sama.", 322, 343, 11, PAPER)
	elif sanity < max_sanity * 0.25:
		_text("Obłęd   •   silniejsze ataki, szybsze potwory", 320, 343, 10, PAPER)

func _missing() -> String:
	if mythology_unlocked:
		return "ewolucji broni"
	return "Mitologii i ewolucji" if gear.evolved.is_empty() else "Mitologii"

func _report() -> void:
	_box(43, 26, 558, 312, Color("00000080"))
	_box(40, 22, 558, 312, MAP_PAPER)
	draw_rect(Rect2(46, 28, 546, 300), MAP_INK, false)
	_text("AKTA DUNWICH    /    RAPORT Z WYPRAWY    /    1928", 320, 49, 12, MAP_RED, true, true)
	var heading := "Świt nad Dunwich" if survived else "Zaginiony"
	_text("Koszmar pokonany" if boss_defeated else heading, 320, 80, 24, INK, true, true)
	var verdict := "Wyprawa przerwana przed świtem"
	if survived:
		verdict = "Wyprawa wygrana   •   " + {"death": "badacz zaginął w pojedynku", "withdrawn": "wycofano się z pojedynku", "boss_slain": "pojedynek wygrany"}[last_reason]
	_text(verdict, 320, 101, 12, MAP_RED)
	_text("%s   •   %s   •   Pokonani %d   •   Poz. %d" % [HEROES[hero], _time_string(), kills, level], 320, 121, 11, INK)
	_box(71, 133, 496, 1, MAP_INK)
	_text("Teczka %d%%    /    Wiedza %d %s" % [_dossier_percent(), knowledge, "(+1)" if survival_reward and profile_error.is_empty() else ""], 320, 153, 14, INK, true, true)
	var finds := "Nowe wpisy w bestiariuszu   %d" % discoveries.size()
	if map_found_this_run:
		finds += "    •    Mapa Dunwich"
	_text(finds, 320, 174, 12, INK)
	var learned: Array[String] = []
	for id in new_recipes:
		learned.append(gear.evolution_name(id))
	if not learned.is_empty():
		_text("Nowe receptury   /   " + "   •   ".join(learned), 320, 193, 11, INK)
	if not new_achievements.is_empty():
		_text("   •   ".join(new_achievements), 320, 212, 11, MAP_RED)
	_box(71, 226, 496, 1, MAP_INK)
	var hint := "Przetrwaj do 20:00, by zdobyć Wiedzę Zakazaną."
	if not mythology_unlocked and knowledge > 0:
		hint = "W Archiwum możesz już kupić badanie Mitologii."
	elif mythology_unlocked:
		hint = "Otwórz skrzynię elity z bronią na maksymalnym poziomie i artefaktem."
	if boss_defeated:
		hint = "Sprawdź pozostałe wpisy w Archiwum Miskatonic."
	elif survived and _can_harm_boss():
		hint = "Ochrona przełamana. W kolejnej wyprawie ponownie rozwiń broń."
	_text(profile_error if not profile_error.is_empty() else hint, 320, 252, 12, MAP_RED)
	for i in 3:
		var r := _card(i)
		draw_rect(r, MAP_INK, i == choice)
		_text(["Spróbuj ponownie", "Wybór badacza", "Archiwum"][i], r.get_center().x, 297, 12, PAPER if i == choice else INK, true, true)

func _overlay() -> void:
	_box(0, 0, 640, 360, Color("030e0ad5"))
	if state in [LOST, WON]:
		_report()
		return
	if _has_map():
		_draw_survey()
		return
	_box(117, 55, 406, 250, MAP_PAPER)
	draw_rect(Rect2(122, 60, 396, 240), MAP_INK, false, 1.5)
	_text("DUNWICH   /   1928", 320, 82, 11, MAP_RED, true, true)
	_text("Pauza", 320, 111, 23, INK, true, true)
	_text("%s   •   %s   •   Pokonani %d   •   Poz. %d" % [HEROES[hero], _time_string(), kills, level], 320, 131, 11, INK)
	_text("Akta %d%%    Wiedza %d    %s" % [_dossier_percent(), knowledge, "(+1)" if survival_reward else ""], 320, 154, 12, MAP_RED, true, true)
	for i in 2:
		var r := _card(i)
		draw_rect(r, MAP_INK, i == choice)
		var label := "Wznów" if i == 0 else ("Zakończ" if survived else "Wybór badacza")
		_text(label, 320, r.position.y + 19, 12, PAPER if i == choice else INK, true, true)
	if not profile_error.is_empty():
		_text(profile_error, 320, 276, 11, MAP_RED)

func _draw() -> void:
	match state:
		SELECT: desk.selection(self)
		ARCHIVE: archive.draw(self)
		UPGRADE, CHEST: desk.upgrade(self, state == CHEST)
		_:
			_world()
			if state != RUN:
				_overlay()

func _self_test() -> void:
	seed(1928)
	_load_profile()
	assert(not _has_map())
	var events: Array[String] = []
	meta_artifact_found.connect(func(id: String): events.append(id))
	achievement_unlocked.connect(func(id: String): events.append(id))
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	_start(0)
	_input(esc)
	assert(state == PAUSE and not _has_map())
	_input(esc)
	assert(state == RUN and not surveyed.has(map_pickup - Vector2(0, 20)))
	assert(map_pickup.abs().x < FIELD.x and map_pickup.abs().y < FIELD.y)
	for i in 200:
		if _has_map():
			break
		_tick(0.04, pos.direction_to(map_pickup))
	assert(_has_map() and map_found_this_run and level == 1)
	assert(events == ["survey_map", "cartographer"])
	_input(esc)
	assert(state == PAUSE and surveyed.has(map_pickup - Vector2(0, 20)))
	_input(esc)
	_damage(300)
	assert(state == LOST)
	_load_profile()
	_start(1)
	assert(_has_map() and profile.get_value("achievements", "cartographer"))
	assert(not map_found_this_run and map_notice == 0 and xp == 0)
	pos = map_pickup
	_tick(0.01, Vector2.RIGHT)
	assert(events.size() == 2 and not map_found_this_run)
	_input(start)
	assert(state == PAUSE and pad_ui)
	await get_tree().process_frame
	await get_tree().process_frame
	_input(start)
	assert(state == RUN)
	print("Kartograf self-test OK")
	preload("res://game/tests.gd").new().run(self)
	# Exercise the full clock with a moving player. Extra HP isolates the timeline from balance.
	_start(1)
	health = 100000
	var balance := knowledge
	for step in 24002:
		while state in [UPGRADE, CHEST]:
			_confirm()
		_tick(0.05, Vector2.RIGHT.rotated(step * 0.02))
		if survived:
			break
	assert(elapsed == DURATION and enemies.size() == 1 and enemies[0].kind == HORROR)
	assert(warnings.is_empty() and knowledge == balance + 1 and kills > 0)
	_menu(PAUSE)
	_tick(2.0, Vector2.RIGHT)
	assert(elapsed == DURATION and knowledge == balance + 1)
	print("Dunwich 1200s simulation OK")

func _clear_test_profile() -> void:
	if profile_path.begins_with("user://self-test-") and FileAccess.file_exists(profile_path):
		var cleanup := DirAccess.remove_absolute(profile_path)
		assert(cleanup == OK)

func _campaign_test() -> void:
	_load_profile()
	assert(not _has_map() and not mythology_unlocked and knowledge == 0)
	_trial(0, true)
	assert(state == WON and knowledge == 1 and not boss_defeated)
	var button := InputEventJoypadButton.new()
	button.pressed = true
	for code in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_A, JOY_BUTTON_A, JOY_BUTTON_B]:
		button.button_index = code
		_input(button)
	assert(state == SELECT and knowledge == 0 and mythology_unlocked)
	for id in 2:
		_load_profile()
		assert(mythology_unlocked)
		_trial(id)
		assert(survived and boss_defeated and not gear.evolved.is_empty())
	print("Dunwich fresh profile campaign OK")

# Only movement and choices from real offers. First run needs no recipe knowledge.
func _trial(id: int, first := false) -> void:
	seed(1928 + id)
	_start(id)
	var first_evolution := 0.0
	var max_level_time := 0.0
	for step in 27000:
		while state in [UPGRADE, CHEST]:
			var priorities := [hero, 1 - hero] if first else [hero, gear.recipe(hero), 1 - hero, 12, 17, 9]
			for wanted in priorities:
				if wanted in offers:
					choice = offers.find(wanted)
					break
			_confirm()
		if state != RUN:
			break
		if level == 44 and max_level_time == 0:
			max_level_time = elapsed
		if survived and first:
			_menu(PAUSE)
			_move_choice(1)
			_confirm()
			break
		if first_evolution == 0.0 and not gear.evolved.is_empty():
			first_evolution = elapsed
		var destination := Vector2.RIGHT.rotated(combat_time * 0.8) * 97
		if not chests.is_empty() and (first or not gear.eligible_evolutions().is_empty() or health < max_health * 0.6):
			destination = chests[0].p
		elif not survived and step % 240 < 95 and not gems.is_empty():
			destination = gems.back().p
		_tick(0.05, pos.direction_to(destination))
	print("Trial ", id, " time=", elapsed, " hp=", health, " level=", level,
		" evolution_s=", roundi(first_evolution), " max_level_s=", roundi(max_level_time),
		" kills=", kills, " boss=", boss_defeated)
