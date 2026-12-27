extends Node
## Money, jobs, shopping and business ownership for the player.

const Hud := preload("res://src/ui/hud.gd")
const Economy := preload("res://src/economy/economy.gd")
const Population := preload("res://src/population/population.gd")

var hud: Hud
var economy: Economy
var panel := PanelContainer.new()
var _text := Label.new()
var _message := ""
var _listing := 0
var _timer := 0.0


func _ready() -> void:
	hud.add_button("Money", _toggle)
	panel.visible = false
	panel.add_to_group("hud_panels")
	hud.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_top = Hud.TOP_BAR_HEIGHT
	var column := VBoxContainer.new()
	panel.add_child(column)
	var buttons := HFlowContainer.new()
	column.add_child(buttons)
	for entry in [
		["Deposit 500", _deposit], ["Withdraw 500", _withdraw], ["Borrow 1000", _borrow], ["Repay 500", _repay],
		["Give 100", _give], ["Next job", _next], ["Apply", _apply], ["Resign", _resign],
		["Buy food", _buy_food], ["Buy goods", _buy_goods], ["Buy business", _acquire], ["Price -", _cheaper],
		["Price +", _dearer], ["Hire", _hire], ["Dismiss", _dismiss], ["Invest 500", _invest],
		["Take 500", _take], ["Close", _toggle]]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size = Vector2(190, 60)
		button.pressed.connect(entry[1])
		buttons.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_text.add_theme_font_size_override("font_size", 22)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(_text)


func _process(delta: float) -> void:
	_timer -= delta
	if panel.visible and _timer <= 0.0:
		_timer = 1.0
		_text.text = describe()


## The building the player is standing in.
func _here() -> String:
	return economy.world.building_at(economy.population.player.position).get("id", "")


func _label(id: String) -> String:
	var record: Dictionary = economy.world.services.record(id)
	if record.is_empty():
		return "nothing"
	return "%s in %s" % [str(record["kind"]).replace("_", " "), str(record["settlement"]).capitalize()]


func _vacancy() -> String:
	var found: Array = economy.listings(economy.population.player.position, 10)
	return "" if found.is_empty() else str(found[_listing % found.size()])


func describe() -> String:
	var books := economy.ledger
	var lines := PackedStringArray()
	if _message != "":
		lines.append("> " + _message)
	lines.append("Wallet %d   Bank %d   Loan %d   Meals %d   Goods %d" % [books.balance("player:wallet"), books.balance("player:bank"), int(economy.loans.get("player:wallet", 0)), economy.player_food, economy.player_goods])
	lines.append("Job: %s" % ("%s, %d per hour, owed %d" % [_label(economy.player_job), economy.player_wage(), int(economy.player_due)] if economy.player_job != "" else "none"))
	var vacancy := _vacancy()
	if vacancy != "":
		var record: Dictionary = economy.world.services.record(vacancy)
		var distance: float = economy.population.player.position.distance_to(record["position"])
		lines.append("Vacancy: %s, %d per hour, %d m away" % [_label(vacancy), Population.WAGES.get(record["kind"], 0), int(distance)])
	var here := _here()
	var b = economy.business(here) if here != "" else null
	if b != null:
		lines.append("Here: %s (%s), %s" % [b.type, _label(here), "yours" if b.owner == "player" else "buy for %d" % economy.buying_price(here)])
		lines.append("  Cash %d   Food %d at %d   Goods %d at %d   Staff %d" % [books.balance(b.account()), b.food, b.price_food, b.goods, b.price_goods, economy.staff(here)])
		lines.append("  Daily profit, last week: %s" % str(b.profits))
	lines.append("Economy: cycle %d%%, unemployment %d%%, businesses %d, government %d, taxes %d" % [int(economy.cycle * 100), int(economy.unemployment() * 100), economy.businesses.size(), books.balance("gov"), books.total("income tax") + books.total("sales tax") + books.total("profit tax")])
	lines.append("Books balanced: %s" % ("yes" if books.audit() and economy.loan_error() == 0 else "NO"))
	for job in economy.player_owed:
		lines.append("Unpaid wages owed to you: %d" % economy.player_owed[job])
	lines.append("Your recent records:")
	for row in books.history_of("player:wallet", 10):
		var incoming: bool = row[3] == "player:wallet"
		lines.append("  Day %d  %s%d  %s" % [row[1] + 1, "+" if incoming else "-", row[4], row[5]])
	return "\n".join(lines)


func _done(ok: bool, what: String) -> void:
	_message = what if ok else what + " not possible"
	_timer = 0.0


func _deposit() -> void:
	_done(economy.deposit(500), "Deposit")


func _withdraw() -> void:
	_done(economy.withdraw(500), "Withdrawal")


func _borrow() -> void:
	_done(economy.borrow("player:wallet", 1000), "Loan")


func _repay() -> void:
	_done(economy.repay("player:wallet", 500), "Repayment")


## A gift to the household of the nearest resident.
func _give() -> void:
	var best := ""
	var best_distance := 30.0
	for p in economy.population.people.values():
		var distance: float = economy.population.position_of(p).distance_to(economy.population.player.position)
		if distance < best_distance:
			best_distance = distance
			best = p.household
	_done(best != "" and economy.request_transfer("player", "player:wallet", "hh:" + best, 100), "Gift to a nearby household")


func _next() -> void:
	_listing += 1
	_timer = 0.0


func _apply() -> void:
	_message = economy.apply_for_job(_vacancy())
	_timer = 0.0


func _resign() -> void:
	_message = economy.resign()
	_timer = 0.0


func _buy_food() -> void:
	_done(economy.shop_for_player(_here(), "food", 3) > 0, "Buying food")


func _buy_goods() -> void:
	_done(economy.shop_for_player(_here(), "goods", 1) > 0, "Buying goods")


func _acquire() -> void:
	_done(economy.buy_business(_here()), "Purchase")


func _cheaper() -> void:
	_reprice(-5)


func _dearer() -> void:
	_reprice(5)


func _reprice(change: int) -> void:
	var here := _here()
	var ok := economy.owns("player", "biz:" + here)
	if ok:
		var b = economy.businesses[here]
		economy.set_price(here, "food", b.price_food + change)
		economy.set_price(here, "goods", b.price_goods + change * 2)
	_done(ok, "Price change")


func _hire() -> void:
	_done(economy.manage_staff(_here(), true), "Hiring")


func _dismiss() -> void:
	_done(economy.manage_staff(_here(), false), "Dismissal")


func _invest() -> void:
	var here := _here()
	_done(economy.owns("player", "biz:" + here) and economy.request_transfer("player", "player:wallet", "biz:" + here, 500), "Investment")


func _take() -> void:
	_done(economy.request_transfer("player", "biz:" + _here(), "player:wallet", 500), "Withdrawal from business")


func _toggle() -> void:
	hud.toggle_panel(panel)
	_message = ""
	_timer = 0.0
