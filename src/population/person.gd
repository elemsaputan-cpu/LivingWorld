extends RefCounted
## One resident. Plain data so thousands can exist without scene nodes.

const FIELDS := [
	"id", "first_name", "last_name", "age", "traits", "tags", "household", "spouse",
	"parents", "children", "friends", "job", "wage", "job_level", "experience", "earned",
	"education", "study", "due", "owed", "mode", "skills", "health", "hunger", "thirst", "energy", "hygiene", "fun",
	"activity", "location", "from_location", "depart", "arrive", "until",
	"next_activity", "next_minutes", "updated", "history",
]
const HISTORY_LIMIT := 20
const FRIEND_LIMIT := 8

var id := ""
var first_name := ""
var last_name := ""
var age := 30.0
var traits := {"sociability": 0.5, "diligence": 0.5, "thrift": 0.5}
var tags: Array = []
var household := ""
var spouse := ""
var parents: Array = []
var children: Array = []
## person id -> affinity 0..100
var friends := {}
## building id of the workplace, empty when unemployed
var job := ""
var wage := 0
var job_level := 0
var experience := 0.0
var earned := 0.0
## wages worked for but not yet paid
var due := 0.0
## unpaid wages from earlier jobs: building id -> amount
var owed := {}
## how the current or last trip was made
var mode := "walk"
var education := 0
var study := 0.0
var skills := {}
var health := 100.0
var hunger := 80.0
var thirst := 80.0
var energy := 80.0
var hygiene := 80.0
var fun := 70.0
var activity := "rest"
var location := ""
var from_location := ""
var depart := 0
var arrive := 0
var until := 0
var next_activity := ""
var next_minutes := 0
var updated := 0
var history: Array = []


func full_name() -> String:
	return first_name + " " + last_name


func stage() -> String:
	if age < 6.0:
		return "young child"
	if age < 19.0:
		return "student"
	if age < 65.0:
		return "adult"
	return "elder"


func remember(day: int, event: String) -> void:
	history.append("Day %d: %s" % [day, event])
	while history.size() > HISTORY_LIMIT:
		history.pop_front()


## Raises affinity and returns true when this person has just become a friend.
func bond(other: String, amount: float) -> bool:
	var before := float(friends.get(other, 0.0))
	friends[other] = minf(before + amount, 100.0)
	if friends.size() > FRIEND_LIMIT:
		var weakest := other
		for key in friends:
			if float(friends[key]) < float(friends[weakest]):
				weakest = key
		friends.erase(weakest)
	return friends.has(other) and before < 40.0 and float(friends[other]) >= 40.0


func to_data() -> Dictionary:
	var data := {}
	for field in FIELDS:
		var value: Variant = get(field)
		data[field] = value.duplicate(true) if value is Dictionary or value is Array else value
	return data


## JSON turns integers into floats, so values are converted back by field type.
func apply_data(data: Dictionary) -> void:
	for field in FIELDS:
		var value: Variant = data.get(field)
		var current: Variant = get(field)
		if field == "traits" and value is Dictionary:
			traits.merge(value, true)
		elif current is int and value is float:
			set(field, int(value))
		elif typeof(value) == typeof(current):
			set(field, value)
