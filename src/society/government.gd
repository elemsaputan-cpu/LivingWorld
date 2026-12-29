extends Node
## Taxes, benefits, the minimum wage and road upkeep, reviewed every month.

const Calendar := preload("res://src/world/calendar.gd")
const Economy := preload("res://src/economy/economy.gd")
const UPKEEP := 1500
## below this the treasury cannot pay for the roads
const CREDIT_LIMIT := -600000
const DEFICIT := -100000
const SURPLUS := 100000

var economy: Economy
var income_tax := 10
var sales_tax := 5
var profit_tax := 15
var benefit := 150
var minimum_wage := 60
var road_condition := 100.0


func _ready() -> void:
	add_to_group("persist")
	reset()


func reset() -> void:
	income_tax = 10
	sales_tax = 5
	profit_tax = 15
	benefit = 150
	minimum_wage = 60
	road_condition = 100.0
	enact()


## Puts the current policy into force.
func enact() -> void:
	economy.income_tax = income_tax
	economy.sales_tax = sales_tax
	economy.profit_tax = profit_tax
	economy.benefit = benefit


## Returns a news line when policy changes, otherwise "".
func daily(day: int) -> String:
	var funded: bool = economy.ledger.balance("gov") > CREDIT_LIMIT
	if funded:
		economy.ledger.transfer("gov", "world", UPKEEP, "road upkeep", "roads:%d" % day)
	road_condition = clampf(road_condition + (2.0 if funded else -3.0), 20.0, 100.0)
	return review() if day % Calendar.DAYS_PER_MONTH == 0 else ""


func review() -> String:
	var balance: int = economy.ledger.balance("gov")
	var message := ""
	if balance < DEFICIT and income_tax < 20:
		income_tax += 1
		sales_tax = mini(sales_tax + 1, 10)
		benefit = maxi(benefit - 10, 100)
		message = "The government raised taxes: income %d%%, sales %d%%" % [income_tax, sales_tax]
	elif balance > SURPLUS and income_tax > 5:
		income_tax -= 1
		sales_tax = maxi(sales_tax - 1, 2)
		benefit = mini(benefit + 10, 200)
		minimum_wage = mini(minimum_wage + 2, 90)
		message = "The government cut income tax to %d%% and set the minimum wage at %d" % [income_tax, minimum_wage]
	enact()
	return message


func save_id() -> String:
	return "government"


func get_save_data() -> Dictionary:
	return {"income_tax": income_tax, "sales_tax": sales_tax, "profit_tax": profit_tax,
		"benefit": benefit, "minimum_wage": minimum_wage, "road_condition": road_condition}


func apply_save_data(data: Dictionary) -> void:
	income_tax = clampi(int(data.get("income_tax", 10)), 0, 30)
	sales_tax = clampi(int(data.get("sales_tax", 5)), 0, 20)
	profit_tax = clampi(int(data.get("profit_tax", 15)), 0, 40)
	benefit = clampi(int(data.get("benefit", 150)), 0, 500)
	minimum_wage = clampi(int(data.get("minimum_wage", 60)), 0, 200)
	road_condition = clampf(float(data.get("road_condition", 100.0)), 20.0, 100.0)
	enact()
