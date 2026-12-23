extends Node2D

signal meta_artifact_found(artifact_id: String)
signal achievement_unlocked(achievement_id: String)
signal knowledge_changed(event: Dictionary)
signal meta_upgraded(event: Dictionary)

const ACHIEVEMENTS := {
	"cartographer": "Kartograf",
	"dunwich_dawn": "Świt nad Dunwich",
	"hill_tracks": "Ślady na wzgórzu",
	"singularity": "Osobliwość",
	"miskatonic_scholar": "Stypendysta Miskatonic"
}

var profile_path := "user://profile.cfg"
var profile := ConfigFile.new()
var profile_error := ""
var profile_invalid := false
var knowledge := 0
var mythology_unlocked := false
var new_achievements: Array[String] = []
var new_recipes: Array[int] = []
var pending_achievements: Array[String] = []
var pending_rewards: Array[Dictionary] = []
var map_found_this_run := false
var map_notice := 0.0
var pickup_cooldown := 0.0

func _load_profile() -> void:
	profile = ConfigFile.new()
	profile_error = ""
	profile_invalid = false
	knowledge = 0
	mythology_unlocked = false
	pending_achievements.clear()
	pending_rewards.clear()
	if not FileAccess.file_exists(profile_path):
		return
	var saved := ConfigFile.new()
	var err := saved.load(profile_path)
	var balance: Variant = saved.get_value("profile", "knowledge", 0)
	var mythology: Variant = saved.get_value("research", "mythology", false)
	if (err != OK or saved.get_value("profile", "version", 0) != 1
			or not balance is int or balance < 0 or not mythology is bool):
		profile_invalid = true
		profile_error = "Nie można odczytać profilu. Zapis na dysku zachowany."
		return
	profile = saved
	knowledge = balance
	mythology_unlocked = mythology

func _unlock(id: String) -> void:
	if not profile.get_value("achievements", id, false):
		profile.set_value("achievements", id, true)
		pending_achievements.append(id)

func _cancel_unlock(id: String) -> void:
	if pending_achievements.has(id):
		pending_achievements.erase(id)
		profile.erase_section_key("achievements", id)

func _save_profile() -> bool:
	if profile_invalid:
		return false
	profile.set_value("profile", "version", 1)
	profile.set_value("profile", "knowledge", knowledge)
	var pending := profile_path + ".tmp"
	var err := profile.save(pending)
	if err == OK:
		err = DirAccess.rename_absolute(pending, profile_path)
	if err != OK:
		profile_error = "Błąd zapisu. Ponowienie przy następnym wpisie."
		return false
	profile_error = ""
	var achievements := pending_achievements
	var rewards := pending_rewards
	pending_achievements = []
	pending_rewards = []
	for id in achievements:
		if id == "cartographer":
			meta_artifact_found.emit("survey_map")
		new_achievements.append(ACHIEVEMENTS[id])
		achievement_unlocked.emit(id)
	for reward in rewards:
		knowledge_changed.emit(reward)
	return true

func _has_map() -> bool:
	return profile.get_value("artifacts", "survey_map", false) == true

func _collect_map() -> void:
	if _has_map():
		return
	pickup_cooldown = 2.0
	if profile_invalid:
		return
	profile.set_value("artifacts", "survey_map", true)
	_unlock("cartographer")
	if not _save_profile():
		profile.erase_section_key("artifacts", "survey_map")
		_cancel_unlock("cartographer")
		return
	map_found_this_run = true
	map_notice = 5.0

func _grant_survival(event: Dictionary) -> void:
	if profile_invalid or profile.get_value("dunwich", "rewarded_run", "") == event.run_id:
		return
	knowledge += 1
	profile.set_value("dunwich", "rewarded_run", event.run_id)
	_unlock("dunwich_dawn")
	pending_rewards.append(event.merged({"source_id": "dunwich_survived", "delta": 1, "balance": knowledge}, true))
	_save_profile()

func _buy_mythology() -> bool:
	if profile_invalid or mythology_unlocked or knowledge < 1:
		return false
	knowledge -= 1
	mythology_unlocked = true
	profile.set_value("research", "mythology", true)
	_unlock("miskatonic_scholar")
	if not _save_profile():
		knowledge += 1
		mythology_unlocked = false
		profile.set_value("profile", "knowledge", knowledge)
		profile.erase_section_key("research", "mythology")
		_cancel_unlock("miskatonic_scholar")
		profile_error = "Nie zapisano zakupu. Spróbuj ponownie."
		return false
	knowledge_changed.emit({"source_id": "mythology", "delta": -1, "balance": knowledge})
	meta_upgraded.emit({"research_id": "mythology", "rank": 1, "cost": 1})
	return true

func _knows_recipe(id: int) -> bool:
	return profile.get_value("recipes", str(id), false) == true

func _discover_recipe(id: int) -> void:
	if profile_invalid or id < 0 or id >= 8 or _knows_recipe(id):
		return
	profile.set_value("recipes", str(id), true)
	new_recipes.append(id)
	_unlock("singularity")
	_save_profile()
