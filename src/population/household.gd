extends RefCounted
## People sharing a home, money and food.

var id := ""
var settlement := ""
var home := ""
var members: Array = []
var money := 3000.0
var pantry := 8.0
var cleanliness := 80.0
## soap, fuel and other household goods
var supplies := 10.0


func to_data() -> Dictionary:
	return {
		"id": id, "settlement": settlement, "home": home, "members": members.duplicate(),
		"money": money, "pantry": pantry, "cleanliness": cleanliness, "supplies": supplies,
	}


func apply_data(data: Dictionary) -> void:
	id = str(data.get("id", ""))
	settlement = str(data.get("settlement", ""))
	home = str(data.get("home", ""))
	var list: Variant = data.get("members")
	members = list.duplicate() if list is Array else []
	money = float(data.get("money", 0.0))
	pantry = float(data.get("pantry", 0.0))
	cleanliness = float(data.get("cleanliness", 80.0))
	supplies = float(data.get("supplies", 10.0))
