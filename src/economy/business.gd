extends RefCounted
## A trading building: its cash is a ledger account, its goods are held here.

const FIELDS := [
	"id", "type", "settlement", "owner", "food", "goods", "price_food", "price_goods",
	"sold_food", "sold_goods", "sales", "hours", "income", "costs", "profits", "losses", "closed_until",
]

var id := ""
## shop, restaurant, field, barn, factory, office, warehouse, clinic, school, town_hall
var type := ""
var settlement := ""
## "" (none), a household id, or "player"
var owner := ""
var food := 0
var goods := 0
var price_food := 40
var price_goods := 90
var sold_food := 0
var sold_goods := 0
## retail takings since the last close, at the prices actually charged
var sales := 0
## worker hours since the last daily close
var hours := 0.0
var income := 0
var costs := 0
var profits: Array = []
var losses := 0
var closed_until := 0


func account() -> String:
	return "biz:" + id


func to_data() -> Dictionary:
	var data := {}
	for field in FIELDS:
		var value: Variant = get(field)
		data[field] = value.duplicate() if value is Array else value
	return data


func apply_data(data: Dictionary) -> void:
	for field in FIELDS:
		var value: Variant = data.get(field)
		var current: Variant = get(field)
		if current is int and value is float:
			set(field, int(value))
		elif typeof(value) == typeof(current):
			set(field, value)
	profits = profits.map(func(v: Variant) -> int: return int(v))
