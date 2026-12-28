extends RefCounted
## Decides what a person does next, from needs, schedule, money and personality.
## Pure logic: no scene access, so every tier can use it.

const Person := preload("res://src/population/person.gd")
const Household := preload("res://src/population/household.gd")
const MEAL_PRICE := 40.0
const SLEEP_FROM := 22 * 60
const SLEEP_TO := 5 * 60 + 30
const SCHOOL_FROM := 8 * 60
const SCHOOL_TO := 15 * 60


static func variation(p: Person) -> int:
	return absi(hash(p.id))


## Shift as [start, end] in minutes of the day.
static func shift(p: Person, job_kind: String) -> Array:
	var start := 7 * 60 + (variation(p) % 4) * 30
	if job_kind in ["shop", "market"]:
		start += 180
	return [start, start + 9 * 60]


## Two days off in seven, different between people.
static func is_work_day(p: Person, day: int) -> bool:
	return (day + variation(p)) % 7 < 5


## lead is the journey time, so people set off early enough to arrive on time.
static func is_at_work_hours(p: Person, job_kind: String, now: int, lead: int = 0) -> bool:
	var minute := now % 1440
	@warning_ignore("integer_division")
	var day := now / 1440
	if p.health < 30.0:
		return false
	if p.stage() == "student":
		return day % 7 < 5 and minute >= SCHOOL_FROM - lead and minute < SCHOOL_TO
	if p.job == "" or not is_work_day(p, day):
		return false
	var hours := shift(p, job_kind)
	return minute >= hours[0] - lead and minute < hours[1]


## places: home, work, shop, park, clinic, friend (building ids, possibly empty)
## and commute (minutes from home to work).
## Returns [activity, building id, minutes].
static func choose(p: Person, h: Household, now: int, places: Dictionary, job_kind: String) -> Array:
	var minute := now % 1440
	var home: String = h.home
	var here: String = p.location if p.location != "" else home
	var night := minute >= SLEEP_FROM or minute < SLEEP_TO
	var young := p.stage() == "young child"
	if p.thirst < 30.0:
		return ["drink", here, 5]
	var busy: bool = is_at_work_hours(p, job_kind, now, int(places.get("commute", 0))) and places.get("work", "") != ""
	# Someone with an early journey gets up for it unless exhausted.
	if p.energy < 10.0 or (night and p.energy < 92.0 and not (busy and p.energy > 30.0)):
		return ["sleep", home, 60]
	if p.health < 40.0 and not young and places.get("clinic", "") != "":
		return ["see a doctor", places["clinic"], 45]
	var mealtime := (minute >= 360 and minute < 480) or (minute >= 690 and minute < 810) or (minute >= 1080 and minute < 1200)
	if p.hunger < 30.0 or (mealtime and p.hunger < 65.0):
		if busy and p.location == places["work"]:
			return ["eat", here, 30]
		if h.pantry >= 1.0:
			return ["eat", home, 30]
		if not young and places.get("shop", "") != "" and h.money >= MEAL_PRICE:
			return ["buy food", places["shop"], 20]
		return ["eat", home, 30]
	if busy:
		# The block ends with the shift, so nobody is paid for time after it.
		var starts: int = SCHOOL_FROM if p.stage() == "student" else int(shift(p, job_kind)[0])
		# Arriving early is waiting, not paid work.
		if minute < starts and p.location == places["work"]:
			return ["rest", places["work"], maxi(starts - minute, 1)]
		var ends: int = SCHOOL_TO if p.stage() == "student" else int(shift(p, job_kind)[1])
		return ["study at school" if p.stage() == "student" else "work", places["work"], clampi(ends - minute, 5, 60)]
	if night:
		return ["sleep", home, 60]
	if p.hygiene < 50.0:
		return ["wash", home, 30]
	# Young children stay at home.
	if young:
		return ["play", home, 45]
	var grown := p.age >= 19.0
	# Food shopping is one person's errand: the first member of the household.
	var short := h.pantry < h.members.size() * 2.0 or h.supplies < h.members.size()
	if grown and h.members[0] == p.id and short and minute >= 480 and minute < 1200 and h.money >= MEAL_PRICE and places.get("shop", "") != "":
		return ["buy food", places["shop"], 20]
	if grown and h.cleanliness < 50.0:
		return ["clean the house", home, 40]
	if p.fun < 65.0 and minute >= 540 and minute < 1260:
		if float(p.traits["sociability"]) > 0.45:
			var meet: String = places.get("friend", "") if variation(p) % 2 == 0 else ""
			if meet == "":
				meet = places.get("park", "")
			if meet != "":
				return ["socialise", meet, 60]
		return ["relax", home, 45]
	if grown and p.education < 4 and float(p.traits["diligence"]) > 0.65 and minute >= 1020:
		return ["study", home, 60]
	return ["rest", home, 45]
