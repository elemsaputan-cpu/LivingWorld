extends Node
## Authoritative simulation time. Two real seconds are one game minute.

signal minute_passed(total_minutes: int)

const SECONDS_PER_GAME_MINUTE := 2.0
const START_MINUTES := 8 * 60

var total_minutes: int = START_MINUTES
var _accumulator := 0.0


func _ready() -> void:
	add_to_group("persist")


func _process(delta: float) -> void:
	# Clients will receive time from the host; they must not run their own.
	if not NetSession.is_authority():
		return
	# A long stall (the app resuming) must not replay time here.
	_accumulator += minf(delta, 1.0)
	while _accumulator >= SECONDS_PER_GAME_MINUTE:
		_accumulator -= SECONDS_PER_GAME_MINUTE
		advance(1)


func advance(minutes: int) -> void:
	for i in minutes:
		total_minutes += 1
		minute_passed.emit(total_minutes)


## Game minutes including the fraction, for smooth movement.
func now_precise() -> float:
	return total_minutes + _accumulator / SECONDS_PER_GAME_MINUTE


func formatted() -> String:
	@warning_ignore("integer_division")
	var day := total_minutes / 1440 + 1
	@warning_ignore("integer_division")
	var hour := (total_minutes % 1440) / 60
	return "Day %d  %02d:%02d" % [day, hour, total_minutes % 60]


func save_id() -> String:
	return "clock"


func get_save_data() -> Dictionary:
	return {"total_minutes": total_minutes}


func apply_save_data(data: Dictionary) -> void:
	var value: Variant = data.get("total_minutes")
	if value is float or value is int:
		total_minutes = maxi(int(value), 0)
	else:
		total_minutes = START_MINUTES
	_accumulator = 0.0
