extends RefCounted
## The whole crew shares one delivery target per course. No heat duration,
## guest standards, or hidden ticket clock can be inferred from a target.

# The flag follows the actual plate, including remakes and single extras.
# Only pre-starter tickets infer the tomato from its old position.
static func is_tomato(dish: Dictionary) -> bool:
	if dish.has("tomato"):return bool(dish.tomato)
	return dish.get("course",1)==2 and dish.get("menuId",dish.get("id","tasting"))=="tasting"

static func plate_name(recipe: Dictionary) -> String:
	if recipe.get("extra"):return str(recipe.name)
	if recipe.get("id")=="tasting" and recipe.get("name","") in ["","Onion steak duo","Onion steak","Grilled tomato"]:
		return "Grilled tomato" if is_tomato(recipe) else "Onion steak"
	return str(recipe.name)

static func duration(seconds: int) -> String:
	if seconds<60:return "%ds"%seconds
	var minutes:=floori(seconds/60.)
	if seconds%60==0:return "%d min"%minutes
	return "%d:%02d"%[minutes,seconds%60]

# Public recipe references only. A heading is never a running heat clock.
static func cook_time(seconds: float) -> String:
	var rounded:=roundi(seconds)
	return "%d:%02d"%[floori(rounded/60.),rounded%60]

static func grill_guide(dish: Dictionary) -> String:
	var times: Array=dish.get("heatSeconds",[])
	if times.is_empty():return ""
	var steps:=PackedStringArray()
	var labels:=["Grill","Baste","Finish onions"]
	for i in mini(times.size(),labels.size()):
		steps.append(labels[i]+" "+cook_time(times[i]))
	return "   ·   ".join(steps)

static func card(dish: Dictionary) -> String:
	if not dish.get("targetSeconds"):return ""
	if dish.get("secondCourse",{}).get("targetSeconds"):
		if dish.get("firstCourse",{}).get("targetSeconds"):
			return "Starter %s · Main %s"%[duration(dish.firstCourse.targetSeconds),duration(dish.secondCourse.targetSeconds)]
		return "1st %s   ·   2nd %s"%[duration(dish.targetSeconds),duration(dish.secondCourse.targetSeconds)]
	return "Serve in "+duration(dish.targetSeconds)

static func hint(ctx: Dictionary) -> String:
	return card(ctx)

static func live(ctx: Dictionary,now_ms: int) -> String:
	if not ctx.get("targetSeconds"):return ""
	var goal:=int(ctx.targetSeconds)
	var text:="Table target "+duration(goal)
	# Preserve the private kitchen reading. Do not reconstruct an exact
	# timer out of the target and a hidden order time.
	if not now_ms or not ctx.get("orderedAt") or ctx.has("kitchenSense"):return text
	text=duration(goal)+" target  ·  "
	var over_ms:=now_ms-int(ctx.orderedAt)-goal*1000
	if over_ms<=0:
		return text+(duration(ceili(-over_ms/1000.))+" left" if over_ms<0 else "Due now")
	return text+"Past target"

static func receipt(data: Dictionary) -> String:
	var notes:=PackedStringArray()
	if data.get("traySpilled"):notes.append("Tray spilled")
	for seat in data.get("thinCuts",[]):notes.append("Seat %d   “That cut looks a little thin.”"%int(seat))
	var returned:=int(data.get("returnedPlates",0))
	var unavailable:=int(data.get("unavailablePlates",0))
	if returned:notes.append("%d plate%s sent back for a remake"%[returned,"" if returned==1 else "s"])
	if unavailable:notes.append("No replacement for %d plate%s"%[unavailable,"" if unavailable==1 else "s"])
	if data.get("lampLoss"):notes.append("Waited under the lamp")
	if data.get("mealWaitPenalty"):notes.append("Guests waited too long")
	return "   ·   ".join(notes)
