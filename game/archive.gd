extends RefCounted

const INK := Color("102b22")
const RED := Color("922f1c")
const RULE := Color("394e4070")

func card(i: int) -> Rect2:
	return Rect2(52, 130 if i == 0 else 278, 238, 25)

func _button(g, i: int, label: String) -> void:
	var rect := card(i)
	var selected: bool = g.choice == i
	g.draw_rect(rect, INK, selected, -1.0 if selected else 1.0)
	g._text(label, rect.get_center().x, rect.position.y + 17, 12, g.PAPER if selected else INK)

func draw(g) -> void:
	g.draw_texture_rect(g.desk.archive, g.desk.SCREEN, false)
	g._text("Archiwum Miskatonic", 171, 49, 18, INK, true, true)
	g._text("WIEDZA ZAKAZANA   /   %d" % g.knowledge, 171, 67, 12, RED, true, true)
	g.draw_line(Vector2(50, 75), Vector2(292, 75), RULE)
	g._text("Mitologia", 171, 94, 15, INK, true, true)
	g._text("Wyewoluowana broń może ranić", 171, 108, 11, INK)
	g._text("Koszmar z Dunwich.", 171, 121, 11, INK)
	var action := "Kup badanie za 1 pkt Wiedzy"
	if g.mythology_unlocked:
		action = "Badanie ukończone"
	elif g.knowledge < 1:
		action = "Brakuje 1 pkt Wiedzy"
	_button(g, 0, action)
	g._text("Osiągnięcia", 171, 177, 14, INK, true, true)
	var y := 193
	for id in g.ACHIEVEMENTS:
		var earned: bool = g.profile.get_value("achievements", id, false)
		g._text("[X]" if earned else "[ ]", 64, y, 11, RED if earned else INK, false, true)
		g._text(g.ACHIEVEMENTS[id], 95, y, 11, INK, false)
		y += 15
	if not g.profile_error.is_empty():
		g.desk._type(g, g.profile_error, Vector2(171, 270), 10, RED, 258)
	elif not g.mythology_unlocked and g.knowledge == 0:
		g._text("Przetrwaj do 20:00, by zdobyć Wiedzę.", 171, 270, 10, RED)
	_button(g, 1, "Powrót")
	g._text("Drążek  /  A wybór  /  B powrót" if g.pad_ui else "↑ ↓  /  Enter wybór  /  Esc powrót", 171, 320, 10, INK)
	_case_file(g)

func _case_file(g) -> void:
	g._text("Dunwich   /   %d%%" % g._dossier_percent(), 469, 49, 18, INK, true, true)
	var known := 0
	for i in g.ELITE:
		if g.profile.get_value("dunwich", g.ENEMY_IDS[i], false):
			known += 1
	var elite := int(g.profile.get_value("dunwich", g.ENEMY_IDS[g.ELITE], false))
	var wilbur := int(g.profile.get_value("dunwich", g.ENEMY_IDS[g.WILBUR], false))
	var dawn := int(g.profile.get_value("dunwich", "survived", false))
	var horror := int(g.profile.get_value("dunwich", g.ENEMY_IDS[g.HORROR], false))
	g._text("Wrogowie %d/%d    Elita %d/1    Wilbur %d/1" % [known, g.ELITE, elite, wilbur], 469, 64, 10, INK)
	g._text("Mapa %d/1    Świt %d/1    Koszmar %d/1" % [int(g._has_map()), dawn, horror], 469, 77, 10, INK)
	g._text("Dziennik ewolucji", 469, 97, 14, RED, true, true)
	var y := 113
	for id in g.gear.WEAPON_COUNT:
		if not g._knows_recipe(id):
			continue
		g._text(g.gear.evolution_name(id), 469, y, 11, INK, true, true)
		var pair := "%s + %s" % [g.gear.item_name(id), g.gear.item_name(g.gear.recipe(id))]
		g.desk._type(g, pair, Vector2(469, y + 12), 10, INK, 250)
		y += 28
	for line in 8:
		g.draw_line(Vector2(345, 129 + 28 * line), Vector2(593, 129 + 28 * line), RULE)
	if y == 113:
		g._text("Brak odkrytych receptur", 469, 122, 12, INK, true, true)
		g._text("Otwórz skrzynię po pokonaniu elity.", 469, 178, 11, INK)
		g._text("Broń na najwyższym poziomie", 469, 206, 11, INK)
		g._text("i odpowiedni artefakt pozwolą ją przemienić.", 469, 234, 11, INK)
