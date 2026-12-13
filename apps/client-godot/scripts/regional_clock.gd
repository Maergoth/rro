extends RefCounted
## Always use the server's IANA clock. Client time and the finance calendar
## may each have a different date from the restaurant.
static func headline(service: Dictionary) -> String:
	if service.is_empty():return ""
	return "%s local   ·   %s"%[service.localTime,service.label]

static func forecast(service: Dictionary) -> String:
	if service.is_empty():return ""
	if service.rush:
		return "Until 20:00   ·   Faster tables, +10% table pay and +5% base sales. Quieter service follows."
	return "Until 17:00   ·   +2 for correct, on-time table steps. Reviews matter 1.5× as much. Rush runs 17:00–20:00."

static func details(service: Dictionary) -> String:
	if service.is_empty():return ""
	return str(service.timeZone).replace("_"," ")+"   ·   "+headline(service)+"\n"+\
		"17:00–20:00   Dinner rush\n35% more regional customers. Arrivals checked every 6 seconds.\nNPC tables allow 15% less time. +10% table pay and +5% base sales.\n\n"+\
		"All other hours   Focused service\nArrivals checked every 12 seconds. +2 on correct, on-time table steps.\nGood and bad reviews move your rating 1.5× as much.\n\n"+\
		"Each table keeps its arrival terms through payment. Bills still follow New York time."
