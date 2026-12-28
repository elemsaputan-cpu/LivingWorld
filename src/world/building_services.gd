extends Node
## Runtime use of building records: homes, employment, production and stock.
## Only buildings that have been used are stored.

const PRODUCERS := ["factory", "barn", "field"]
const STOCK_LIMIT := 5000

var state := {}
## true while an economy runs production, so output is not created twice
var managed := false
var _records := {}
## household or worker id -> building id, so nobody has two homes or two jobs
var _home_of := {}
var _job_of := {}


func setup(records_by_chunk: Dictionary) -> void:
	for list in records_by_chunk.values():
		for entry in list:
			_records[entry["id"]] = entry


func _ready() -> void:
	add_to_group("persist")
	GameClock.minute_passed.connect(_on_minute)


func record(id: String) -> Dictionary:
	return _records.get(id, {})


func vacancies(id: String) -> int:
	return int(record(id).get("households", 0)) - _list(id, "households").size()


func open_jobs(id: String) -> int:
	return int(record(id).get("jobs", 0)) - _list(id, "workers").size()


func stock(id: String) -> int:
	return int(state.get(id, {}).get("stock", 0))


func move_in(id: String, household: String) -> bool:
	if not NetSession.is_authority() or _home_of.has(household) or vacancies(id) <= 0:
		return false
	_entry(id)["households"].append(household)
	_home_of[household] = id
	return true


func move_out(household: String) -> void:
	if NetSession.is_authority() and _home_of.has(household):
		_list(_home_of[household], "households").erase(household)
		_home_of.erase(household)


func hire(id: String, worker: String) -> bool:
	if not NetSession.is_authority() or _job_of.has(worker) or open_jobs(id) <= 0:
		return false
	_entry(id)["workers"].append(worker)
	_job_of[worker] = id
	return true


func is_employed_at(worker: String, id: String) -> bool:
	return _job_of.get(worker, "") == id


func quit(worker: String) -> void:
	if NetSession.is_authority() and _job_of.has(worker):
		_list(_job_of[worker], "workers").erase(worker)
		_job_of.erase(worker)


func add_stock(id: String, amount: int) -> void:
	if NetSession.is_authority() and _records.has(id) and amount > 0:
		_entry(id)["stock"] = mini(stock(id) + amount, STOCK_LIMIT)


## Removes up to amount (a sale or delivery) and returns how much was removed.
func take_stock(id: String, amount: int) -> int:
	if not NetSession.is_authority() or amount <= 0:
		return 0
	var taken := mini(amount, stock(id))
	if taken > 0:
		_entry(id)["stock"] = stock(id) - taken
	return taken


## Each staffed factory, barn and field makes one unit per worker per game hour.
func _on_minute(total_minutes: int) -> void:
	if managed or total_minutes % 60 != 0:
		return
	for id in state:
		if record(id).get("kind", "") in PRODUCERS:
			add_stock(id, _list(id, "workers").size())


func _list(id: String, field: String) -> Array:
	return state.get(id, {}).get(field, [])


func _entry(id: String) -> Dictionary:
	if not state.has(id):
		state[id] = {"households": [], "workers": [], "stock": 0}
	return state[id]


func save_id() -> String:
	return "buildings"


func get_save_data() -> Dictionary:
	return state.duplicate(true)


func apply_save_data(data: Dictionary) -> void:
	state = {}
	_home_of = {}
	_job_of = {}
	for id in data:
		var saved: Variant = data[id]
		if not _records.has(id) or not saved is Dictionary:
			continue
		var households: Variant = saved.get("households")
		if households is Array:
			for household in households:
				move_in(id, str(household))
		var workers: Variant = saved.get("workers")
		if workers is Array:
			for worker in workers:
				hire(id, str(worker))
		var amount: Variant = saved.get("stock")
		if amount is float or amount is int:
			add_stock(id, int(amount))
