extends RefCounted
## Shared quantities include all dishes that use this stock.
static func surplus(plan:Dictionary) -> int:
	return maxi(0,int(plan.get("ready",0))+int(plan.get("inbound",0))-int(plan.get("remaining",0)))

static func status(plan:Dictionary) -> String:
	var extra:=surplus(plan)
	if extra:return "%d extra"%extra
	if int(plan.needed)>0:return "Prep %d more"%plan.needed
	return "Target met"

static func details(plan:Dictionary) -> String:
	if plan.is_empty():return ""
	var counts:="Daily target %d   ·   %d sold   ·   %d ready"%[plan.target,plan.sold,plan.ready]
	if plan.get("inbound",0):counts+="   ·   %d due"%plan.inbound
	counts+="   ·   "+status(plan)
	var excess:=5-int(plan.needed)
	if excess>0:counts+="   ·   A full batch adds %d extra"%excess
	return counts

static func update(label:Label,plan:Dictionary) -> void:
	label.text="Target %d   ·   %s"%[plan.target,status(plan)] if plan else ""
	label.add_theme_color_override("font_color",Color("a33a24") if surplus(plan)>0 else Color("00716e"))
