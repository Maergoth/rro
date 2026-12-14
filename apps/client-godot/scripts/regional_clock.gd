extends RefCounted
## Always use the server's IANA clock. Client time and the finance calendar
## may each have a different date from the restaurant.
static func headline(service: Dictionary) -> String:
	if service.is_empty():return ""
	return "%s local   ·   %s"%[service.localTime,service.label]

static func forecast(service: Dictionary) -> String:
	if service.is_empty():return ""
	return str(service.get("nextLabel",""))+" at "+str(service.get("changeTime",""))

static func details(service: Dictionary) -> String:
	if service.is_empty():return ""
	return str(service.timeZone).replace("_"," ")+"   ·   "+forecast(service)
