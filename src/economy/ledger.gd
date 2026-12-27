extends RefCounted
## The only place money moves. Whole credits, double entry: all accounts sum to zero.

## Stand-ins for the world outside the simulation. Only these may go below zero.
const EXTERNAL := ["world", "gov", "bank", "utility", "landlords"]
const JOURNAL_LIMIT := 400
const KEY_DAYS := 3

## id -> [balance, total in, total out]
var accounts := {}
## [sequence, day, from, to, amount, kind], most recent last
var journal: Array = []
var totals := {}
var day := 0
var sequence := 0
var _keys := {}


func balance(id: String) -> int:
	return int(accounts[id][0]) if accounts.has(id) else 0


## Returns false, changing nothing, for a bad amount, an overdraft or a repeated key.
func transfer(from: String, to: String, amount: int, kind: String, key: String = "") -> bool:
	if amount <= 0 or from == to:
		return false
	if key != "" and _keys.has(key):
		return false
	if not from in EXTERNAL and balance(from) < amount:
		return false
	var source := _account(from)
	var target := _account(to)
	source[0] -= amount
	source[2] += amount
	target[0] += amount
	target[1] += amount
	sequence += 1
	journal.append([sequence, day, from, to, amount, kind])
	if journal.size() > JOURNAL_LIMIT:
		journal.pop_front()
	totals[kind] = int(totals.get(kind, 0)) + amount
	if key != "":
		_keys[key] = day
	return true


## Creates an empty account so it is never opened twice.
func open(id: String) -> void:
	_account(id)


func total(kind: String) -> int:
	return int(totals.get(kind, 0))


func history_of(id: String, limit: int) -> Array:
	var found: Array = []
	for i in range(journal.size() - 1, -1, -1):
		if journal[i][2] == id or journal[i][3] == id:
			found.append(journal[i])
			if found.size() >= limit:
				break
	return found


func imbalance() -> int:
	var sum := 0
	for id in accounts:
		sum += int(accounts[id][0])
	return sum


## True when every balance matches its history and no real account is negative.
func audit() -> bool:
	for id in accounts:
		var entry: Array = accounts[id]
		if int(entry[0]) != int(entry[1]) - int(entry[2]):
			return false
		if not id in EXTERNAL and int(entry[0]) < 0:
			return false
	return imbalance() == 0


func prune_keys() -> void:
	for key in _keys.keys():
		if int(_keys[key]) < day - KEY_DAYS:
			_keys.erase(key)


func to_data() -> Dictionary:
	return {
		"accounts": accounts.duplicate(true), "journal": journal.duplicate(true),
		"totals": totals.duplicate(), "day": day, "sequence": sequence, "keys": _keys.duplicate(),
	}


func apply_data(data: Dictionary) -> void:
	accounts = {}
	journal = []
	totals = {}
	_keys = {}
	var saved: Dictionary = data.get("accounts", {})
	for id in saved:
		accounts[id] = [int(saved[id][0]), int(saved[id][1]), int(saved[id][2])]
	for row in data.get("journal", []):
		journal.append([int(row[0]), int(row[1]), str(row[2]), str(row[3]), int(row[4]), str(row[5])])
	var saved_totals: Dictionary = data.get("totals", {})
	for kind in saved_totals:
		totals[kind] = int(saved_totals[kind])
	var saved_keys: Dictionary = data.get("keys", {})
	for key in saved_keys:
		_keys[key] = int(saved_keys[key])
	day = int(data.get("day", 0))
	sequence = int(data.get("sequence", 0))


func _account(id: String) -> Array:
	if not accounts.has(id):
		accounts[id] = [0, 0, 0]
	return accounts[id]
