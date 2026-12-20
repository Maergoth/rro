extends Label
## The clock starts when the first finished plate leaves the grill.
## Unfinished pans keep their private timing and sensing rules.
const UI=preload("res://scripts/atlas_ui.gd")
const Recipe=preload("res://scripts/recipe_target.gd")
const SideBatches=preload("res://scripts/side_batches.gd")
var rows: Array=[]
var clock_offset:=0
var next_update:=0

func _ready() -> void:
	hide()
	set_process(false)
	mouse_filter=MOUSE_FILTER_PASS
	clip_text=true
	custom_minimum_size=Vector2(310,46)
	vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size",14)
	add_theme_color_override("font_color",UI.MINT)
	add_theme_stylebox_override("normal",UI.box(Color("163d51"),Color("328f92"),12,1))

## The snapshot keeps plate details for the worker's carried tray. The rail
## only shows food still at the pass, with the same side check as the picker.
static func at_pass(snapshot:Dictionary) -> Array:
	var entries:Array=snapshot.get("pass",[])
	if entries.is_empty():return []
	var tasks:={}
	for task in snapshot.get("tasks",[]):
		if task.get("activityId")=="chef-plate-inspection" or task.get("challengeKind")=="tray":
			tasks[task.id]=task
	var stock:Array=snapshot.get("kitchen",{}).get("sideOrders",[])
	var result:=[]
	for row in entries:
		if not row.get("readyCount",0):continue
		var task:Dictionary=tasks.get(row.get("taskId",""),{})
		if task.get("challengeKind")=="tray" and int(task.get("phaseIndex",0))>0:continue
		if row.stage=="plating":
			var missing:=SideBatches.missing(task.get("context",{}).get("sideOrders",[]),stock)
			if missing:
				result.append(row.merged({"missingSides":missing}))
				continue
		result.append(row)
	return result

static func waiting(entries:Array) -> Array:
	# Cold assembly jobs can exist before a single plate has been made.
	# Those belong in the work menu, never in the count under the lamp.
	return entries.filter(func(row):return row.readyCount>0)

static func age(row: Dictionary,now: int) -> String:
	if row.get("oldestReadyAt")==null:return "—"
	var seconds:=floori(maxi(0,now-int(row.oldestReadyAt))/1000.)
	return "%ds"%seconds if seconds<60 else "%dm %02ds"%[floori(seconds/60.),seconds%60]

static func action(row: Dictionary) -> String:
	if row.stage=="ready":return "Pick up"
	if row.get("missingSides"):return "Waiting for sides"
	if row.stage=="plating":return "Plate now"
	var missing: Array=row.get("missing",[])
	return "Need plate %d"%int(missing[0]) if missing.size()==1 else "Cooking"

static func lamp_loss(plate: Dictionary,now: int) -> int:
	if plate.get("readyAt")==null or not plate.has("lamp"):return 0
	var curve: Dictionary=plate.lamp
	var elapsed:=maxi(0,now-int(plate.readyAt)-int(curve.graceMs))
	return mini(int(curve.maxLoss),floori(float(elapsed)*int(curve.maxLoss)/int(curve.fadeMs)))

static func condition(row: Dictionary,now: int) -> String:
	var total:=0
	for plate in row.plates:total+=lamp_loss(plate,now)
	# Average the plates actually under the lamp. Once all are in, this
	# matches the delivery result. Hover for each plate's individual loss.
	var average:=roundi(float(total)/maxi(1,int(row.readyCount)))
	return "Browning" if average>=5 else "Cooling" if average else "Hot"

static func table_name(row: Dictionary) -> String:
	return str(row.table)+(" · Remake" if row.get("recook",false) else "")

static func detail(row: Dictionary,now: int) -> String:
	var lines:=PackedStringArray(["%s · %s · %d/%d cooked · %s under lamp"%[table_name(row),action(row),row.readyCount,row.quantity,age(row,now)]])
	for side in row.get("missingSides",[]):lines.append("    "+side)
	if row.get("menuId")=="tasting":
		var dish:=str(row.get("name","Grilled tomato" if Recipe.is_tomato(row) else "Onion steak"))
		if row.get("courses")==2:dish+=" · Course %d"%row.course
		lines.append("    "+dish)
	for plate in row.plates:
		if not plate.ready:continue
		var loss:=lamp_loss(plate,now)
		lines.append("    Plate %d · %s"%[plate.number,"Browning" if loss>=5 else "Cooling" if loss else "Hot"])
	return "\n".join(lines)

static func oldest_first(a: Dictionary,b: Dictionary) -> bool:
	if a.get("oldestReadyAt")==null:return false
	return b.get("oldestReadyAt")==null or a.oldestReadyAt<b.oldestReadyAt

func refresh(entries: Array,now: int) -> void:
	rows=waiting(entries)
	visible=not rows.is_empty()
	set_process(visible)
	if not visible:return
	rows.sort_custom(oldest_first)
	clock_offset=now-Time.get_ticks_msec()
	_refresh_time(now)

func _process(_delta: float) -> void:
	var now:=clock_offset+Time.get_ticks_msec()
	if now>=next_update:_refresh_time(now)

func _refresh_time(now: int) -> void:
	next_update=now+250
	var first: Dictionary=rows[0]
	var count:=0
	var notes:=PackedStringArray(["Food loses quality under the lamp. Guests may send it back."])
	for row in rows:
		count+=int(row.readyCount)
		notes.append(detail(row,now))
	text="Pass · %d waiting · Oldest %s\n%s %d/%d · %s · %s"%[count,age(first,now),table_name(first),first.readyCount,first.quantity,action(first),condition(first,now)]
	tooltip_text="\n".join(notes)
