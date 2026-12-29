extends Node
## Saves when the app leaves the screen and catches the world up on return.
## Nothing runs while Android has the app suspended or closed.

const Population := preload("res://src/population/population.gd")
const Life := preload("res://src/life/life.gd")
const Society := preload("res://src/society/society.gd")
const Hud := preload("res://src/ui/hud.gd")
const AUTOSAVE := "user://autosave.json"
## at most two game days are replayed however long the absence
const MAX_MINUTES := 2880
const MIN_MINUTES := 30
const STEP := 60

var population: Population
var life: Life
var society: Society
var hud: Hud
var path := AUTOSAVE
var pending := 0
var total := 0
var saved_at := 0.0
var _paused_at := 0.0


func _ready() -> void:
	add_to_group("persist")
	if FileAccess.file_exists(path):
		restore()


func now_seconds() -> float:
	return Time.get_unix_time_from_system()


func restore() -> bool:
	saved_at = 0.0
	if not SaveManager.load_game(path):
		return false
	if saved_at > 0.0:
		catch_up(now_seconds() - saved_at)
	return true


func autosave() -> bool:
	# Never record a half finished catch up, or it would be applied twice.
	if not life.created or pending > 0:
		return false
	return SaveManager.save_game(path)


## Turns time away into game minutes. A clock set backwards counts as none.
func catch_up(seconds: float) -> int:
	var minutes := int(clampf(seconds / GameClock.SECONDS_PER_GAME_MINUTE, 0.0, MAX_MINUTES))
	if minutes < MIN_MINUTES or pending > 0 or not NetSession.is_authority():
		return 0
	pending = minutes
	total = minutes
	population.coarse = true
	life.away = true
	population.retier()
	return minutes


func _process(_delta: float) -> void:
	if pending <= 0:
		return
	var step := mini(STEP, pending)
	GameClock.advance(step)
	pending -= step
	@warning_ignore("integer_division")
	hud.notify("The world carried on while you were away... %d%%" % ((total - pending) * 100 / total))
	if pending == 0:
		population.coarse = false
		life.away = false
		population.retier()
		@warning_ignore("integer_division")
		var summary := "While you were away, %d game hours passed" % (total / 60)
		society.record(summary)
		hud.notify(summary)
		autosave()


func _notification(what: int) -> void:
	if population == null:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_paused_at = now_seconds()
		autosave()
	elif what == NOTIFICATION_APPLICATION_RESUMED and _paused_at > 0.0:
		catch_up(now_seconds() - _paused_at)
		_paused_at = 0.0
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_WM_CLOSE_REQUEST:
		autosave()


func save_id() -> String:
	return "meta"


func get_save_data() -> Dictionary:
	return {"saved_at": now_seconds()}


func apply_save_data(data: Dictionary) -> void:
	saved_at = float(data.get("saved_at", 0.0))
