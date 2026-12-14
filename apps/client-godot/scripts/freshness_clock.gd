extends RefCounted

static func remaining(minutes:int) -> String:
	if minutes>=1440:return "%dd %dh"%[floori(minutes/1440.),floori((minutes%1440)/60.)]
	if minutes>=60:return "%dh %dm"%[floori(minutes/60.),minutes%60]
	return "%d min"%minutes

static func expiry(count:int,minutes:int) -> String:
	if minutes<=0:return "Checking freshness…"
	return "%d expire%s in %s"%[count,"s" if count==1 else "",remaining(minutes)]

static func fading(item:Dictionary,minutes:int,whole:bool=false) -> bool:
	var tail:=int(item.get("lifeMinutes",0))-int(item.get("qualityDays",0))*1440
	return minutes>0 and minutes<=tail*(2 if whole else 1)
