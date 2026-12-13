extends RefCounted
## The whole crew shares one delivery target per course. No heat duration,
## guest standards, or hidden ticket clock can be inferred from a target.

const WAIT_GUIDE:="Each course gets 10% extra time or 1 minute, whichever is longer. Then wait penalties rise faster."

# The flag follows the actual plate, including remakes and single extras.
# Only pre-starter tickets infer the tomato from its old position.
static func is_tomato(dish: Dictionary) -> bool:
	if dish.has("tomato"):return bool(dish.tomato)
	return dish.get("course",1)==2 and dish.get("menuId",dish.get("id","tasting"))=="tasting"

static func plate_name(recipe: Dictionary) -> String:
	if recipe.get("id")=="tasting":return "Grilled tomato" if is_tomato(recipe) else "Onion steak"
	return str(recipe.name)

static func duration(seconds: int) -> String:
	if seconds<60:return "%ds"%seconds
	var minutes:=floori(seconds/60.)
	if seconds%60==0:return "%d min"%minutes
	return "%d:%02d"%[minutes,seconds%60]

static func grace_ms(goal: int) -> int:
	return maxi(60000,goal*100)

static func allowance(goal: int) -> String:
	var total_ms:=goal*1000+grace_ms(goal)
	var total:=duration(floori(total_ms/1000.))
	if total_ms%1000:total="%d:%04.1f"%[floori(total_ms/60000.),(total_ms%60000)/1000.]
	return "No wait penalty through %s total."%total

static func card(dish: Dictionary) -> String:
	if not dish.get("targetSeconds"):return ""
	if dish.get("secondCourse",{}).get("targetSeconds"):
		if dish.get("firstCourse",{}).get("targetSeconds"):
			return "Starter %s · Main %s"%[duration(dish.firstCourse.targetSeconds),duration(dish.secondCourse.targetSeconds)]
		return "1st %s   ·   2nd %s"%[duration(dish.targetSeconds),duration(dish.secondCourse.targetSeconds)]
	return "Serve in "+duration(dish.targetSeconds)

static func hint(ctx: Dictionary) -> String:
	if not ctx.get("targetSeconds"):return ""
	var start:="the first course arrives" if ctx.get("course",1)==2 else "the order reaches the kitchen"
	var line:="Aim for %s after %s. "%[duration(ctx.targetSeconds),start]+allowance(ctx.targetSeconds)
	if ctx.get("firstCourse",{}).get("targetSeconds") and ctx.get("secondCourse",{}).get("targetSeconds"):
		var first: Dictionary=ctx.firstCourse
		var main: Dictionary=ctx.secondCourse
		line="%s first, within %s of the order. "%[first.label,duration(first.targetSeconds)]+allowance(first.targetSeconds)
		line+="\nServe the %s within %s of the starter arriving. "%[str(main.cut).to_lower(),duration(main.targetSeconds)]+allowance(main.targetSeconds)
	elif ctx.get("secondCourse",{}).get("targetSeconds"):
		line+="\nThen serve the %s within %s. "%[str(ctx.secondCourse.label).to_lower(),duration(ctx.secondCourse.targetSeconds)]+allowance(ctx.secondCourse.targetSeconds)
	if ctx.get("recook"):line+="\nA remake keeps the original target."
	return line+"\n"+WAIT_GUIDE+"\nFood loses quality under the lamp, even during that extra time."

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
	var grace_left:=grace_ms(goal)-over_ms
	if grace_left>0:return text+duration(ceili(grace_left/1000.))+" grace left"
	if grace_left==0:return text+"Grace ends now"
	return text+duration(ceili(-grace_left/1000.))+" late"

static func receipt(data: Dictionary) -> String:
	var notes:=PackedStringArray()
	var returned:=int(data.get("returnedPlates",0))
	var unavailable:=int(data.get("unavailablePlates",0))
	if returned:notes.append("%d plate%s sent back for a remake"%[returned,"" if returned==1 else "s"])
	if unavailable:notes.append("No replacement for %d plate%s"%[unavailable,"" if unavailable==1 else "s"])
	if data.get("lampLoss"):notes.append("Quality −%d under the lamp"%data.lampLoss)
	var timing:=PackedStringArray()
	if data.get("mealLateSeconds"):timing.append(duration(data.mealLateSeconds)+" past target")
	if data.get("mealWaitPenalty"):timing.append("Wait penalty −%d"%data.mealWaitPenalty)
	elif data.get("mealInGrace"):timing.append("No wait penalty")
	var food:="   ·   ".join(notes)
	if timing.is_empty():return food
	return food+("\n" if food else "")+"   ·   ".join(timing)
