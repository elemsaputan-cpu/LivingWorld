extends Node
## Banking, businesses, supply, wages, taxes and bills. All money goes through the ledger.
## The population drives the daily close so events always happen in the same order.

const Ledger := preload("res://src/economy/ledger.gd")
const Business := preload("res://src/economy/business.gd")
const Population := preload("res://src/population/population.gd")
const Person := preload("res://src/population/person.gd")
const Household := preload("res://src/population/household.gd")
const Services := preload("res://src/world/building_services.gd")

const RETAIL := ["shop", "restaurant"]
const PUBLIC := ["school", "town_hall", "clinic", "police", "fire", "hospital"]
const EDUCATION_NEEDED := {"police": 2, "fire": 2, "hospital": 3}
const BASE_FOOD := 40
const BASE_GOODS := 90
const FARM_PRICE := 14
const FACTORY_FOOD_PRICE := 22
const FACTORY_GOODS_PRICE := 55
const IMPORT_FOOD := 30
const IMPORT_GOODS := 70
const UNITS_PER_HOUR := {"field": 8.0, "barn": 8.0, "food": 10.0, "goods": 4.0}
const SERVICE_PER_HOUR := {"office": 160, "warehouse": 100, "clinic": 60}
const INPUT_SHARE := 0.3
const EXPORT_SHARE := 0.85
const PENSION := 300
const RENT := {"house": 100, "farmhouse": 70, "apartment": 90}
const UTILITIES := 25
const LOAN_LIMIT := 10000
const STOCK_KEPT := 200

var world: Node3D
## set by the transport and public service nodes when they join
var transport: Node
var services: Node
var society: Node
## set by the government
var income_tax := 10
var sales_tax := 5
var profit_tax := 15
var benefit := 150
## debts that ended with a household
var written_off := 0
## the player's needs and home, when present
var life: Node
var player_education := 2
var population: Population
var ledger := Ledger.new()
var businesses := {}
## account id -> amount owed to the bank
var loans := {}
## "account|payee|kind" -> bills not yet paid
var arrears := {}
## wages still owed to the player: building id -> amount
var player_owed := {}
## principal that did not pass through the ledger: migrated debts and interest
var opening_debt := 0
var interest := 0
var last_closed := 0
var cycle := 1.0
var harvest := 1.0
var _shock := 0.0
var _rng := RandomNumberGenerator.new()
var _restored := false
var _types := {}

var player_job := ""
var player_due := 0.0
var player_minutes := 0
var player_level := 0
var player_absent := 0
var player_worked := false
var player_food := 0
var player_goods := 0


func setup(game_world: Node3D, residents: Population) -> void:
	world = game_world
	population = residents


func _ready() -> void:
	add_to_group("persist")
	population.economy = self
	reset()
	GameClock.minute_passed.connect(_on_minute)


## Fresh books. Household money already present becomes opening balances.
func reset() -> void:
	ledger = Ledger.new()
	businesses = {}
	loans = {}
	arrears = {}
	player_owed = {}
	opening_debt = 0
	interest = 0
	written_off = 0
	world.services.managed = true
	cycle = 1.0
	harvest = 1.0
	_shock = 0.0
	_rng.seed = world.data.world_seed + 77
	player_job = ""
	player_due = 0.0
	player_minutes = 0
	player_level = 0
	player_absent = 0
	player_worked = false
	player_food = 0
	player_goods = 0
	player_education = 2
	@warning_ignore("integer_division")
	last_closed = GameClock.total_minutes / 1440
	ledger.day = last_closed
	for h in population.households.values():
		h.ledger = null
	bind_households()
	ledger.transfer("world", "player:wallet", 1000, "opening balance")
	ledger.transfer("world", "player:bank", 4000, "opening balance")
	_sync_businesses()
	# Public posts and vehicles belong to the current set of residents.
	if services != null:
		services.reset()
	if transport != null:
		transport.reset()
	if life != null:
		life.reregister()
	if society != null:
		society.reset()


## Gives each household its accounts. A debt from an old save becomes a loan.
func bind_households() -> void:
	for h in population.households.values():
		var account: String = "hh:" + h.id
		if not ledger.accounts.has(account):
			ledger.open(account)
			var opening := roundi(h.opening_money())
			ledger.transfer("world", account, maxi(opening, 0), "opening balance")
			if opening < 0:
				loans[account] = -opening
				opening_debt -= opening
		h.ledger = ledger


## A household with nobody left: money goes to the estate, debts end.
func close_household(h: Household) -> void:
	var wallet: String = "hh:" + h.id
	for account in [wallet, "sav:" + h.id]:
		ledger.transfer(account, "gov", ledger.balance(account), "estate")
	written_off += int(loans.get(wallet, 0))
	loans.erase(wallet)
	for key in arrears.keys():
		if str(key).begins_with(wallet + "|"):
			arrears.erase(key)
	if transport != null:
		transport.remove_vehicle(h.id)


## Player-initiated movement of money: only from accounts the player controls,
## and only to an account that really exists.
func request_transfer(actor: String, from: String, to: String, amount: int) -> bool:
	if not NetSession.is_authority() or not owns(actor, from) or not is_account(to):
		return false
	return ledger.transfer(from, to, amount, "transfer")


## The player's, a household's or a business's account.
func is_account(account: String) -> bool:
	if account in ["player:wallet", "player:bank"]:
		return true
	if account.begins_with("hh:") or account.begins_with("sav:"):
		return population.households.has(account.get_slice(":", 1))
	return account.begins_with("biz:") and businesses.has(account.substr(4))


func owns(actor: String, account: String) -> bool:
	if actor != "player":
		return false
	if account in ["player:wallet", "player:bank"]:
		return true
	if account.begins_with("biz:"):
		var id := account.substr(4)
		return businesses.has(id) and businesses[id].owner == "player"
	return false


func deposit(amount: int) -> bool:
	return request_transfer("player", "player:wallet", "player:bank", amount)


func withdraw(amount: int) -> bool:
	return request_transfer("player", "player:bank", "player:wallet", amount)


## Pays from a wallet, topping it up from savings. No borrowing.
func pay(wallet: String, savings: String, payee: String, amount: int, kind: String) -> bool:
	if not NetSession.is_authority() or amount <= 0:
		return false
	var short := amount - ledger.balance(wallet)
	if short > 0:
		if ledger.balance(savings) < short:
			return false
		ledger.transfer(savings, wallet, short, "withdrawal")
	return ledger.transfer(wallet, payee, amount, kind)


## A charge that must be met: savings, then a loan, then recorded arrears.
func collect(wallet: String, savings: String, payee: String, amount: int, kind: String) -> void:
	if NetSession.is_authority() and amount > 0:
		_charge(wallet, savings, payee, amount, kind)


func borrow(account: String, amount: int) -> bool:
	if not NetSession.is_authority() or not is_account(account) or account.begins_with("biz:") or amount <= 0 or int(loans.get(account, 0)) + amount > LOAN_LIMIT:
		return false
	if not ledger.transfer("bank", account, amount, "loan"):
		return false
	loans[account] = int(loans.get(account, 0)) + amount
	return true


func repay(account: String, amount: int) -> bool:
	var paid := mini(amount, int(loans.get(account, 0)))
	if not is_account(account):
		return false
	if not NetSession.is_authority() or not ledger.transfer(account, "bank", paid, "loan repayment"):
		return false
	loans[account] = int(loans[account]) - paid
	return true


# ---- businesses

## The business run from a building, created on first use. Null for homes and parks.
func business(id: String) -> Business:
	if businesses.has(id):
		return businesses[id]
	var record: Dictionary = world.services.record(id)
	# Opening a business creates capital, so only the authority may do it.
	if record.is_empty() or int(record["jobs"]) <= 0 or not NetSession.is_authority():
		return null
	var b := Business.new()
	b.id = id
	b.settlement = record["settlement"]
	b.type = "shop" if record["kind"] == "market" else record["kind"]
	if record["kind"] == "shop" and absi(hash(id)) % 4 == 0:
		b.type = "restaurant"
	if b.type == "restaurant":
		b.price_food = BASE_FOOD + 10
	if b.type in RETAIL:
		b.food = 80
		b.goods = 40
	businesses[id] = b
	_types = {}
	ledger.transfer("world", b.account(), 4000 + 800 * mini(int(record["jobs"]), 10), "seed capital")
	return b


## Unstaffed shops are run by their owners, so they exist wherever households shop.
func _sync_businesses() -> void:
	for p in population.people.values():
		if p.job != "":
			var b := business(p.job)
			if b != null and b.owner == "" and not b.type in PUBLIC:
				b.owner = p.household
	for h in population.households.values():
		business(population.nearest_shop(h.home))


func _of_type(kinds: Array) -> Array:
	var key := ",".join(PackedStringArray(kinds))
	if not _types.has(key):
		var found: Array = []
		for b in businesses.values():
			if b.type in kinds:
				found.append(b)
		_types[key] = found
	return _types[key]


func staff(id: String) -> int:
	return int(world.services.record(id).get("jobs", 0)) - world.services.open_jobs(id)


func is_hiring(id: String) -> bool:
	var b: Business = businesses.get(id)
	return b == null or (b.closed_until <= last_closed and b.losses < 3)


func price(b: Business, item: String) -> int:
	return b.price_food if item == "food" else b.price_goods


## Sells stock to an account. Never sells more than is held or can be paid for.
func sell(shop: String, buyer: String, item: String, wanted: int) -> int:
	var b := business(shop)
	if b == null or not b.type in RETAIL or wanted <= 0 or not NetSession.is_authority():
		return 0
	var unit := price(b, item)
	if ledger.balance(buyer) < unit * wanted and buyer.begins_with("hh:"):
		var savings := "sav:" + buyer.substr(3)
		ledger.transfer(savings, buyer, mini(unit * wanted - ledger.balance(buyer), ledger.balance(savings)), "withdrawal")
	@warning_ignore("integer_division")
	var amount := mini(wanted, ledger.balance(buyer) / unit)
	var held: int = b.food if item == "food" else b.goods
	if held < amount and b.closed_until <= last_closed:
		_import(b, item, amount - held + 40)
		held = b.food if item == "food" else b.goods
	amount = mini(amount, held)
	if amount <= 0 or not ledger.transfer(buyer, b.account(), amount * unit, "sale"):
		return 0
	if item == "food":
		b.food -= amount
		b.sold_food += amount
	else:
		b.goods -= amount
		b.sold_goods += amount
	b.income += amount * unit
	# Tax is assessed on what was actually charged, whatever the price is later.
	b.sales += amount * unit
	return amount


func pay_fee(buyer: String, provider: String, fee: int) -> void:
	var b := business(provider)
	if NetSession.is_authority() and b != null and ledger.transfer(buyer, b.account(), fee, "service fee"):
		b.income += fee


func add_hours(id: String, hours: float) -> void:
	var b := business(id)
	if b != null:
		b.hours += hours


func _import(b: Business, item: String, amount: int) -> void:
	var unit := IMPORT_FOOD if item == "food" else IMPORT_GOODS
	@warning_ignore("integer_division")
	var bought := mini(amount, ledger.balance(b.account()) / unit)
	if bought <= 0 or not ledger.transfer(b.account(), "world", bought * unit, "import"):
		return
	_stock(b, item, bought)
	b.costs += bought * unit


func _stock(b: Business, item: String, amount: int) -> void:
	if item == "food":
		b.food += amount
	else:
		b.goods += amount


# ---- wages

## Pays what a resident has earned. The fraction and any unpaid part stay owed.
func settle(p: Person) -> void:
	if not NetSession.is_authority() or p.job == "" or p.due < 1.0:
		return
	var paid := _pay(p.job, "hh:" + p.household, floori(p.due), "pay:%s:%s:%d" % [p.id, p.job, ledger.day])
	p.due -= paid
	population.counters["wages_paid"] += paid


## Call before someone leaves a job, so any shortfall remains that employer's debt.
func separate(p: Person) -> void:
	settle(p)
	if p.job != "" and p.due >= 1.0:
		p.owed[p.job] = int(p.owed.get(p.job, 0)) + floori(p.due)
		p.due -= floori(p.due)


func pay_owed(p: Person) -> void:
	for job in p.owed.keys():
		var paid := _pay(job, "hh:" + p.household, int(p.owed[job]), "owed:%s:%s:%d" % [p.id, job, ledger.day])
		population.counters["wages_paid"] += paid
		p.owed[job] = int(p.owed[job]) - paid
		if int(p.owed[job]) <= 0:
			p.owed.erase(job)


func _pay(job: String, to: String, gross: int, key: String) -> int:
	var b := business(job)
	if b == null:
		return 0
	if b.type in PUBLIC:
		ledger.transfer("gov", b.account(), maxi(gross - ledger.balance(b.account()), 0), "public funding")
	var amount := mini(gross, ledger.balance(b.account()))
	@warning_ignore("integer_division")
	var tax := amount * income_tax / 100
	if not ledger.transfer(b.account(), to, amount - tax, "wages", key):
		return 0
	ledger.transfer(b.account(), "gov", tax, "income tax")
	b.costs += amount
	return amount


# ---- daily close

## Runs once per game day however often it is asked.
func close_day(day: int) -> void:
	if day <= last_closed or not NetSession.is_authority():
		return
	last_closed = day
	ledger.day = day
	_fluctuate(day)
	var owed_loan := int(loans.get("player:wallet", 0))
	if owed_loan > 0:
		loans["player:wallet"] = owed_loan + ceili(owed_loan * 0.002)
		interest += ceili(owed_loan * 0.002)
	_sync_businesses()
	_produce()
	_supply()
	_crowd_sales()
	_sell_services()
	for p in population.people.values():
		pay_owed(p)
		settle(p)
	_settle_player()
	_households()
	_collect_arrears("player:wallet", "player:bank")
	if transport != null:
		transport.daily(day)
	if services != null:
		services.daily()
	if life != null:
		life.daily()
	_manage(day)
	ledger.prune_keys()
	if society != null:
		society.daily(day)


func _fluctuate(day: int) -> void:
	_shock = clampf(_shock + _rng.randf_range(-0.03, 0.03), -0.12, 0.12)
	cycle = 1.0 + 0.1 * sin(TAU * day / 28.0) + _shock
	if day % 7 == 0:
		harvest = _rng.randf_range(0.75, 1.25)


## Turns the day's work into stock. Food factories buy their inputs from farms.
func _produce() -> void:
	for b in _of_type(["field", "barn"]):
		world.services.add_stock(b.id, roundi(b.hours * UNITS_PER_HOUR[b.type] * harvest * (society.weather.factor("harvest") if society != null else 1.0)))
	for b in _of_type(["factory"]):
		var edible: bool = world.services.record(b.id)["product"] == "processed food"
		var units := roundi(b.hours * UNITS_PER_HOUR["food" if edible else "goods"])
		var unit_cost := roundi((FACTORY_FOOD_PRICE if edible else FACTORY_GOODS_PRICE) * INPUT_SHARE)
		@warning_ignore("integer_division")
		units = mini(units, ledger.balance(b.account()) / unit_cost)
		units = mini(units, Services.STOCK_LIMIT - world.services.stock(b.id))
		if units <= 0:
			continue
		var from_farms := 0
		if edible:
			for farm in _of_type(["field", "barn"]):
				var take: int = world.services.take_stock(farm.id, units - from_farms)
				if take > 0 and ledger.transfer(b.account(), farm.account(), take * unit_cost, "farm produce"):
					farm.income += take * unit_cost
					b.costs += take * unit_cost
					from_farms += take
				if from_farms >= units:
					break
		var rest := units - from_farms
		if ledger.transfer(b.account(), "world", rest * unit_cost, "raw materials"):
			b.costs += rest * unit_cost
		world.services.add_stock(b.id, units)


## Shops restock from local producers first and import what is missing.
func _supply() -> void:
	var food_sources: Array = []
	var goods_sources: Array = []
	for b in _of_type(["factory"]):
		if world.services.record(b.id)["product"] == "processed food":
			food_sources.append([b, FACTORY_FOOD_PRICE])
		else:
			goods_sources.append([b, FACTORY_GOODS_PRICE])
	for b in _of_type(["field", "barn"]):
		food_sources.append([b, FARM_PRICE])
	var hauliers := _of_type(["warehouse"])
	for shop in _of_type(RETAIL):
		if shop.closed_until > last_closed:
			continue
		for item in ["food", "goods"]:
			var held: int = shop.food if item == "food" else shop.goods
			var sold: int = shop.sold_food if item == "food" else shop.sold_goods
			var need := clampi(sold * 2 + 40, 40, 800) - held
			for source in food_sources if item == "food" else goods_sources:
				if need <= 0:
					break
				need -= _wholesale(source[0], shop, item, need, source[1], hauliers)
			if need > 0:
				_import(shop, item, need)
	# Producers export what local shops did not take.
	for b in _of_type(["field", "barn", "factory"]):
		var surplus: int = world.services.stock(b.id) - STOCK_KEPT
		if surplus <= 0:
			continue
		var unit := FARM_PRICE
		if b.type == "factory":
			unit = FACTORY_FOOD_PRICE if world.services.record(b.id)["product"] == "processed food" else FACTORY_GOODS_PRICE
		var value := roundi(surplus * unit * EXPORT_SHARE * cycle)
		if ledger.transfer("world", b.account(), value, "export"):
			world.services.take_stock(b.id, surplus)
			b.income += value


func _wholesale(source: Business, shop: Business, item: String, wanted: int, unit: int, hauliers: Array) -> int:
	var a: Vector3 = world.services.record(source.id)["position"]
	var z: Vector3 = world.services.record(shop.id)["position"]
	# Transport costs one credit per unit for each started two kilometres.
	var haul := 1 + floori(a.distance_to(z) / 2000.0)
	@warning_ignore("integer_division")
	var affordable := ledger.balance(shop.account()) / (unit + haul)
	var amount := mini(mini(wanted, affordable), world.services.stock(source.id))
	if amount <= 0 or not ledger.transfer(shop.account(), source.account(), amount * unit, "wholesale"):
		return 0
	world.services.take_stock(source.id, amount)
	var carrier := "world"
	if not hauliers.is_empty():
		var h: Business = hauliers[absi(hash(shop.id)) % hauliers.size()]
		carrier = h.account()
		h.income += amount * haul
	ledger.transfer(shop.account(), carrier, amount * haul, "transport")
	shop.costs += amount * (unit + haul)
	source.income += amount * unit
	_stock(shop, item, amount)
	return amount


## Households that are not simulated individually still shop, as one daily total.
func _crowd_sales() -> void:
	var named := {}
	for h in population.households.values():
		named[h.settlement] = int(named.get(h.settlement, 0)) + 1
	var shops := {}
	for b in _of_type(RETAIL):
		if b.closed_until <= last_closed:
			if not shops.has(b.settlement):
				shops[b.settlement] = []
			shops[b.settlement].append(b)
	for settlement in shops:
		var others := maxi(int(world.layout.totals[settlement]["households"]) - int(named.get(settlement, 0)), 0)
		var list: Array = shops[settlement]
		for b in list:
			var capacity := 60 * (1 + staff(b.id))
			for item in ["food", "goods"]:
				var demand: float = others * (6.0 if item == "food" else 0.5) * cycle / list.size()
				demand = demand_at(BASE_FOOD if item == "food" else BASE_GOODS, price(b, item), demand)
				var held: int = b.food if item == "food" else b.goods
				var amount := mini(mini(roundi(demand), capacity), held)
				if amount <= 0 or not ledger.transfer("world", b.account(), amount * price(b, item), "town sales"):
					continue
				b.income += amount * price(b, item)
				b.sales += amount * price(b, item)
				if item == "food":
					b.food -= amount
					b.sold_food += amount
				else:
					b.goods -= amount
					b.sold_goods += amount


## Demand falls faster than price rises, so overcharging loses revenue.
static func demand_at(base: int, charged: int, quantity: float) -> float:
	var ratio := float(base) / maxi(charged, 1)
	return quantity * ratio * ratio


func _sell_services() -> void:
	for b in _of_type(SERVICE_PER_HOUR.keys()):
		var value := roundi(b.hours * SERVICE_PER_HOUR[b.type] * cycle)
		var payer := "gov" if b.type == "clinic" else "world"
		if ledger.transfer(payer, b.account(), value, "services"):
			b.income += value


func _households() -> void:
	for h in population.households.values():
		var wallet: String = "hh:" + h.id
		var savings: String = "sav:" + h.id
		for id in h.members:
			var p: Person = population.people[id]
			if p.stage() == "elder":
				ledger.transfer("gov", wallet, PENSION, "pension", "pension:%s:%d" % [id, ledger.day])
			elif p.stage() == "adult" and p.job == "":
				ledger.transfer("gov", wallet, benefit, "benefit", "benefit:%s:%d" % [id, ledger.day])
		var home: String = world.services.record(h.home).get("kind", "house")
		_charge(wallet, savings, "landlords", int(RENT.get(home, 100)), "rent")
		_charge(wallet, savings, "utility", UTILITIES * h.members.size(), "utilities")
		_collect_arrears(wallet, savings)
		h.cleanliness = maxf(h.cleanliness - 10.0, 0.0)
		h.supplies = maxf(h.supplies - 0.5 * h.members.size(), 0.0)
		# Interest, repayment, saving and spending.
		var owed := int(loans.get(wallet, 0))
		if owed > 0:
			loans[wallet] = owed + ceili(owed * 0.002)
			interest += ceili(owed * 0.002)
			if ledger.balance(wallet) > 1000:
				repay(wallet, mini(ledger.balance(wallet) - 1000, maxi(owed / 20, 100)))
		if ledger.balance(wallet) > 4000:
			ledger.transfer(wallet, savings, ledger.balance(wallet) - 4000, "deposit")
		ledger.transfer("bank", savings, floori(ledger.balance(savings) * 0.0005), "interest")
		var spare := ledger.balance(wallet) + ledger.balance(savings) - 12000
		if spare > 0:
			var thrift: float = population.people[h.members[0]].traits["thrift"]
			var shop := business(population.nearest_shop(h.home))
			if shop != null:
				var units := roundi(spare * (0.12 - 0.08 * thrift) / shop.price_goods)
				h.supplies += sell(shop.id, wallet, "goods", units)


## A bill is paid from the wallet, then savings, then a loan. Past the loan
## limit the unpaid part is recorded and collected later.
func _charge(wallet: String, savings: String, payee: String, amount: int, kind: String) -> void:
	var short := amount - ledger.balance(wallet)
	if short > 0:
		ledger.transfer(savings, wallet, mini(short, ledger.balance(savings)), "withdrawal")
	short = amount - ledger.balance(wallet)
	if short > 0:
		borrow(wallet, mini(short, LOAN_LIMIT - int(loans.get(wallet, 0))))
	var paid := mini(amount, ledger.balance(wallet))
	ledger.transfer(wallet, payee, paid, kind)
	if paid < amount:
		var key := "%s|%s|%s" % [wallet, payee, kind]
		arrears[key] = int(arrears.get(key, 0)) + amount - paid


func _collect_arrears(wallet: String, savings: String) -> void:
	for key in arrears.keys():
		var parts: PackedStringArray = str(key).split("|")
		if parts[0] != wallet:
			continue
		var owed := int(arrears[key])
		if ledger.balance(wallet) < owed:
			ledger.transfer(savings, wallet, mini(owed - ledger.balance(wallet), ledger.balance(savings)), "withdrawal")
		var paid := mini(owed, ledger.balance(wallet))
		if ledger.transfer(wallet, parts[1], paid, parts[2]):
			arrears[key] = owed - paid
			if owed == paid:
				arrears.erase(key)


## Every borrowed credit must be accounted for.
func loan_error() -> int:
	var outstanding := 0
	for account in loans:
		outstanding += int(loans[account])
	return outstanding + written_off - (opening_debt + interest + ledger.total("loan") - ledger.total("loan repayment"))


## Overheads, tax, prices, dismissals and dividends.
func _manage(day: int) -> void:
	for b in businesses.values():
		var workers := staff(b.id)
		if not b.type in PUBLIC and workers > 0:
			var overhead := mini(50 + 20 * workers, ledger.balance(b.account()))
			if ledger.transfer(b.account(), "landlords", overhead, "rent and utilities"):
				b.costs += overhead
		if b.type in RETAIL:
			@warning_ignore("integer_division")
			var due_tax := mini(b.sales * sales_tax / 100, ledger.balance(b.account()))
			if ledger.transfer(b.account(), "gov", due_tax, "sales tax"):
				b.costs += due_tax
			_reprice(b)
		var profit: int = b.income - b.costs
		if profit > 0 and not b.type in PUBLIC:
			@warning_ignore("integer_division")
			var levy := mini(profit * profit_tax / 100, ledger.balance(b.account()))
			if ledger.transfer(b.account(), "gov", levy, "profit tax"):
				profit -= levy
		b.profits.append(profit)
		while b.profits.size() > 7:
			b.profits.pop_front()
		b.losses = b.losses + 1 if profit < 0 and workers > 0 else 0
		if b.losses >= 3 and not b.type in PUBLIC and ledger.balance(b.account()) < workers * 1500:
			population.lay_off(b.id)
			b.losses = 0
			if staff(b.id) == 0 and ledger.balance(b.account()) < 500 and b.owner != "player":
				b.closed_until = day + 5
				ledger.transfer("world", b.account(), 4000, "new capital")
		if not b.type in PUBLIC and b.owner != "player" and ledger.balance(b.account()) > 20000:
			@warning_ignore("integer_division")
			var dividend := (ledger.balance(b.account()) - 20000) / 5
			var to: String = "hh:" + b.owner if population.households.has(b.owner) else "world"
			ledger.transfer(b.account(), to, dividend, "dividend")
		b.hours = 0.0
		b.income = 0
		b.costs = 0
		b.sold_food = 0
		b.sold_goods = 0
		b.sales = 0


## Selling out raises prices; unsold stock lowers them.
func _reprice(b: Business) -> void:
	var floor_food := BASE_FOOD + (10 if b.type == "restaurant" else 0)
	if b.food < 10:
		b.price_food = mini(b.price_food + 2, floor_food * 3 / 2)
	elif b.food > b.sold_food * 2 + 40:
		b.price_food = maxi(b.price_food - 1, floor_food * 3 / 4)
	if b.goods < 5:
		b.price_goods = mini(b.price_goods + 4, BASE_GOODS * 3 / 2)
	elif b.goods > b.sold_goods * 2 + 40:
		b.price_goods = maxi(b.price_goods - 2, BASE_GOODS * 3 / 4)


func unemployment() -> float:
	var adults := 0
	var idle := 0
	for p in population.people.values():
		if p.stage() == "adult":
			adults += 1
			idle += 1 if p.job == "" else 0
	return float(idle) / maxi(adults, 1)


# ---- the player

## Vacancies, nearest first.
func listings(from: Vector3, limit: int) -> Array:
	var found: Array = []
	for list in world.layout.buildings_by_chunk.values():
		for record in list:
			var id: String = record["id"]
			if record["jobs"] > 0 and world.services.open_jobs(id) > 0 and is_hiring(id):
				found.append([from.distance_to(record["position"]), id])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var ids: Array = []
	for i in mini(limit, found.size()):
		ids.append(found[i][1])
	return ids


func apply_for_job(id: String) -> String:
	if not NetSession.is_authority():
		return "Only the host can hire"
	if player_job != "":
		return "Resign from your job first"
	var record: Dictionary = world.services.record(id)
	if life != null and not life.presentable():
		return "Wash before applying for a job"
	if record.is_empty() or not is_hiring(id) or player_education < int(EDUCATION_NEEDED.get(record["kind"], 0)):
		return "Application refused"
	if not world.services.hire(id, "player"):
		return "No vacancy there"
	player_job = id
	player_minutes = 0
	player_level = 0
	player_absent = 0
	player_worked = false
	business(id)
	return "Hired. Work there between 08:00 and 17:00"


func resign() -> String:
	if not NetSession.is_authority():
		return "Only the host can do that"
	if player_job == "":
		return "You have no job"
	_settle_player()
	if player_due >= 1.0:
		player_owed[player_job] = int(player_owed.get(player_job, 0)) + floori(player_due)
		player_due -= floori(player_due)
	world.services.quit("player")
	player_job = ""
	return "You resigned"


func player_wage() -> int:
	var kind: String = world.services.record(player_job).get("kind", "")
	return roundi(Population.WAGES.get(kind, 0) * pow(1.1, player_level))


func _settle_player() -> void:
	if not NetSession.is_authority():
		return
	for job in player_owed.keys():
		var paid := _pay(job, "player:wallet", int(player_owed[job]), "owed:player:%s:%d" % [job, ledger.day])
		player_owed[job] = int(player_owed[job]) - paid
		if int(player_owed[job]) <= 0:
			player_owed.erase(job)
	if player_job == "" or player_due < 1.0:
		return
	player_due -= _pay(player_job, "player:wallet", floori(player_due), "pay:player:%s:%d:%d" % [player_job, ledger.day, ledger.sequence])


func _on_minute(now: int) -> void:
	if player_job == "" or not NetSession.is_authority():
		return
	var minute := now % 1440
	if minute >= 480 and minute < 1020 and (life == null or life.can_work()) and world.building_at(population.player.position).get("id", "") == player_job:
		player_due += player_wage() / 60.0
		player_minutes += 1
		player_worked = true
		add_hours(player_job, 1.0 / 60.0)
		if player_minutes >= 2400 * (player_level + 1) and player_level < 5:
			player_level += 1
	# Five days in a row without turning up ends the job.
	if minute == 1439:
		player_absent = 0 if player_worked else player_absent + 1
		player_worked = false
		if player_absent >= 5:
			resign()


func buying_price(id: String) -> int:
	var b := business(id)
	if b == null or b.type in PUBLIC:
		return 0
	return maxi(3000, ledger.balance(b.account())) + 1000 * int(world.services.record(id)["jobs"])


func buy_business(id: String) -> bool:
	var cost := buying_price(id)
	if cost <= 0 or businesses[id].owner == "player" or not NetSession.is_authority():
		return false
	var previous: String = businesses[id].owner
	var seller := "hh:" + previous if population.households.has(previous) else "world"
	if not ledger.transfer("player:wallet", seller, cost, "business purchase"):
		return false
	businesses[id].owner = "player"
	return true


func set_price(id: String, item: String, value: int) -> bool:
	if not owns("player", "biz:" + id) or not NetSession.is_authority():
		return false
	if item == "food":
		businesses[id].price_food = clampi(value, 10, 120)
	else:
		businesses[id].price_goods = clampi(value, 20, 270)
	return true


func manage_staff(id: String, hiring: bool) -> bool:
	if not owns("player", "biz:" + id) or not NetSession.is_authority():
		return false
	return population.hire_for(id) if hiring else population.lay_off(id)


func shop_for_player(id: String, item: String, amount: int) -> int:
	var bought := sell(id, "player:wallet", item, amount)
	if item == "food":
		player_food += bought
	else:
		player_goods += bought
	return bought


# ---- persistence

func save_id() -> String:
	return "economy"


func get_save_data() -> Dictionary:
	var list: Array = []
	for b in businesses.values():
		list.append(b.to_data())
	return {
		"ledger": ledger.to_data(), "businesses": list, "loans": loans.duplicate(),
		"arrears": arrears.duplicate(), "player_owed": player_owed.duplicate(),
		"opening_debt": opening_debt, "interest": interest, "written_off": written_off,
		"last_closed": last_closed, "cycle": cycle, "harvest": harvest, "shock": _shock, "rng": str(_rng.state),
		"player": {"job": player_job, "due": player_due, "minutes": player_minutes, "level": player_level,
			"absent": player_absent, "worked": player_worked, "food": player_food, "goods": player_goods, "education": player_education},
	}


## Rejects tampered or damaged books before anything in the game is changed.
func validate_save_data(data: Dictionary) -> bool:
	var saved: Variant = data.get("ledger")
	if not saved is Dictionary or not saved.get("accounts") is Dictionary:
		return false
	for entry in saved["accounts"].values():
		if not entry is Array or entry.size() != 3:
			return false
	for row in saved.get("journal", []):
		if not row is Array or row.size() != 6:
			return false
	var books := Ledger.new()
	books.apply_data(saved)
	if not books.audit():
		return false
	for entry in data.get("businesses", []):
		if not entry is Dictionary or float(entry.get("food", 0)) < 0.0 or float(entry.get("goods", 0)) < 0.0:
			return false
	for table in ["loans", "arrears", "player_owed"]:
		for value in data.get(table, {}).values():
			if float(value) < 0.0:
				return false
	return true


func apply_save_data(data: Dictionary) -> void:
	var saved: Variant = data.get("ledger")
	if not saved is Dictionary:
		return
	ledger.apply_data(saved)
	businesses = {}
	_types = {}
	for entry in data.get("businesses", []):
		var b := Business.new()
		b.apply_data(entry)
		businesses[b.id] = b
	loans = {}
	var saved_loans: Dictionary = data.get("loans", {})
	for account in saved_loans:
		loans[account] = int(saved_loans[account])
	arrears = {}
	var saved_arrears: Dictionary = data.get("arrears", {})
	for key in saved_arrears:
		arrears[key] = int(saved_arrears[key])
	player_owed = {}
	var saved_owed: Dictionary = data.get("player_owed", {})
	for job in saved_owed:
		player_owed[job] = int(saved_owed[job])
	interest = int(data.get("interest", 0))
	written_off = int(data.get("written_off", 0))
	# 0.4.0 saves did not track these, so the difference becomes the opening figure.
	opening_debt = int(data.get("opening_debt", 0))
	if not data.has("opening_debt"):
		opening_debt = loan_error()
	world.services.managed = true
	last_closed = int(data.get("last_closed", 0))
	cycle = float(data.get("cycle", 1.0))
	harvest = float(data.get("harvest", 1.0))
	_shock = float(data.get("shock", 0.0))
	_rng.state = str(data.get("rng", "0")).to_int()
	var me: Dictionary = data.get("player", {})
	player_job = str(me.get("job", ""))
	player_due = float(me.get("due", 0.0))
	player_minutes = int(me.get("minutes", 0))
	player_level = int(me.get("level", 0))
	player_absent = int(me.get("absent", 0))
	player_worked = bool(me.get("worked", false))
	player_food = int(me.get("food", 0))
	player_goods = int(me.get("goods", 0))
	player_education = int(me.get("education", 2))
	_restored = true


## Saves made before the economy have no books, so they are opened afresh.
func after_load() -> void:
	if _restored:
		bind_households()
		# Buildings that have since become public stations trade as such.
		for b in businesses.values():
			var kind: String = world.services.record(b.id).get("kind", "")
			if kind in PUBLIC:
				b.type = kind
		_types = {}
	else:
		reset()
	_restored = false
