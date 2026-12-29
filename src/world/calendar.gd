extends RefCounted
## One calendar for the whole game. A year is 12 months of 5 days.

const DAYS_PER_MONTH := 5
const DAYS_PER_YEAR := 60
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const WEEKDAYS := ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]


static func month(day: int) -> int:
	@warning_ignore("integer_division")
	return (day % DAYS_PER_YEAR) / DAYS_PER_MONTH


static func year(day: int) -> int:
	@warning_ignore("integer_division")
	return day / DAYS_PER_YEAR + 1


static func season(day: int) -> int:
	@warning_ignore("integer_division")
	return month(day) / 3


static func text(day: int) -> String:
	return "%s %d %s, Year %d, %s" % [WEEKDAYS[day % 7], day % DAYS_PER_MONTH + 1, MONTHS[month(day)], year(day), SEASONS[season(day)]]
