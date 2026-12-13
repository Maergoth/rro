extends RefCounted
## The whole crew shares one delivery target per course. No heat duration,
## guest standards, or hidden ticket clock can be inferred from a target.

static func card(dish: Dictionary) -> String:
	if not dish.get("targetSeconds"):return ""
	if dish.get("secondCourse",{}).get("targetSeconds"):
		return "1st course %ds   ·   2nd %ds"%[dish.targetSeconds,dish.secondCourse.targetSeconds]
	return "Serve in %ds"%dish.targetSeconds

static func hint(ctx: Dictionary) -> String:
	if not ctx.get("targetSeconds"):return ""
	var start:="the first course arrives" if ctx.get("course",1)==2 else "the order reaches the kitchen"
	var line:="Serve within %d seconds after %s."%[ctx.targetSeconds,start]
	if ctx.get("secondCourse",{}).get("targetSeconds"):
		line+="\nThen serve the %s within %d seconds."%[str(ctx.secondCourse.label).to_lower(),ctx.secondCourse.targetSeconds]
	if ctx.get("recook"):line+="\nA remake keeps the original target."
	return line+"\nLonger waits hurt the guest’s review. Food loses quality under the lamp."

static func live(ctx: Dictionary,now_ms: int) -> String:
	if not ctx.get("targetSeconds"):return ""
	var goal:=int(ctx.targetSeconds)
	var text:="Table target %ds"%goal
	# Preserve the private kitchen reading. Do not reconstruct an exact
	# timer out of the target and a hidden order time.
	if not now_ms or not ctx.get("orderedAt") or ctx.has("kitchenSense"):return text
	var left:=ceili((int(ctx.orderedAt)+goal*1000-now_ms)/1000.)
	return text+("   ·   %ds left"%left if left>0 else "   ·   %ds late"%-left if left<0 else "   ·   Due now")

static func receipt(data: Dictionary) -> String:
	var notes:=PackedStringArray()
	var returned:=int(data.get("returnedPlates",0))
	var unavailable:=int(data.get("unavailablePlates",0))
	if returned:notes.append("Guest sent %d plate%s back for a remake"%[returned,"" if returned==1 else "s"])
	if unavailable:notes.append("No replacement for %d plate%s"%[unavailable,"" if unavailable==1 else "s"])
	if data.get("lampLoss"):notes.append("Quality −%d under the lamp"%data.lampLoss)
	if data.get("mealLateSeconds"):notes.append("%ds past target"%data.mealLateSeconds)
	return "   ·   ".join(notes)
