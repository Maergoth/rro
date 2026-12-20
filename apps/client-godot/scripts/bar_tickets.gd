extends SubViewport
## A single atlas per room feeds every receipt and order screen. Draw it
## only when the visible tickets or urgency change. Bar work remains the
## only path to claim an order, and the pickup rail stays independent.
const UI=preload("res://scripts/atlas_ui.gd")
const SLOT:=Vector3(.499,1.101,.353)
const SCREEN:=Vector3(-.638,1.512,-.302)
const TILT:=-.21
const SIZE:=Vector2(.549,.305)
const CASE:=AABB(SLOT+Vector3(-.099,-.161,-.093),Vector3(.198,.168,.22))
const SLIP:=AABB(SLOT+Vector3(-.068,0,-.056),Vector3(.136,.184,.062))
const PANEL:=AABB(Vector3(-.294,-.17,-.064),Vector3(.588,.34,.069))
const LCD:=Color("081f2b")
const INK:=Color("28242a")
const PAPER:=Color("fff5df")
const MINT:=Color("7cf6c9")
const GOLD:=Color("ffc168")
const DIM:=Color("a2cdd5")
const ALERT:=Color("ff8775")
const SPLIT:=576./832.
var canvas:=Control.new()
var bold:=UI.font(850)
var face:=UI.font(665)
var paper:=StandardMaterial3D.new()
var display:=StandardMaterial3D.new()
var shift_id:=""
var last_time:=-1
var known:={}
var rows:=[]
var count:=-1
var feed:Tween
var training:={}

# Same split as drinkBonus. Only learned bartender passives disclose a
# deadline, even on an upgraded screen or when covering another role.
static func skills(character:Dictionary) -> Dictionary:
	for role in character.get("training",{}).get("roles",[]):
		if role.id=="bartender":return role.get("bar",{})
	return {}

static func can_time(skills:Dictionary,drink:Dictionary) -> bool:
	if not skills:return false
	var order=drink.get("context",drink)
	if not order is Dictionary:return false
	var recipe=order.get("recipe",order.get("servingDetails",order))
	if not recipe is Dictionary:return false
	var frozen:bool
	if typeof(recipe.get("blendMs")) in [TYPE_INT,TYPE_FLOAT]:frozen=recipe.blendMs>0
	elif recipe.get("frozen") is bool:frozen=recipe.frozen
	elif recipe.get("temperature") in ["frozen","cold","hot"]:frozen=recipe.temperature=="frozen"
	else:return false
	return int(skills.get("onTimeBlend" if frozen else "quick",0))>0

static func timing(skills:Dictionary,ticket:Dictionary,now:int) -> Array:
	if ticket.get("claimedByCharacterId"):return ["Mixing",DIM]
	if not ticket.has("dueAt") or not can_time(skills,ticket):return ["Queued",MINT]
	var left:=ceili((float(ticket.dueAt)-now)*.001)
	var clock:="%d:%02d"%[floori(absi(left)/60.),absi(left)%60]
	return [("−" if left<0 else "")+clock,ALERT if left<=0 else GOLD if left<=45 else MINT]

static func note(recipe:Dictionary,with_garnish:=true) -> String:
	var notes:=PackedStringArray()
	if recipe.get("blendMs"):notes.append("Frozen")
	elif recipe.get("temperature"):notes.append(str(recipe.temperature).capitalize())
	for modifier in recipe.get("modifiers",[]):notes.append(str(modifier).replace("-"," ").capitalize())
	if with_garnish and recipe.get("garnish") and recipe.garnish not in notes:notes.append(recipe.garnish)
	return " / ".join(notes)

static func available(obj:Dictionary,layout:Dictionary) -> bool:
	if obj.get("state","operational") not in ["operational","placed","worn"] or obj.get("wear",0)>=100:return false
	var access:Dictionary=layout.get("interactionPoints",{})
	return not access.has(obj.id) or (not access[obj.id].is_empty() and not access.get(obj.id+":pickup",[]).is_empty())

# The display extends above the well's default hit box. Keep the gap beside
# it open to aim through. The receipt collider disappears with the paper.
static func targets(model:Node3D) -> Dictionary:
	var bounds:={"Ticket printer":model.transform*CASE}
	if model.get_node("Receipt").visible:bounds["Bar tickets"]=model.transform*SLIP
	if model.has_node("OrderDisplay"):
		bounds["Drink orders"]=model.transform*model.get_node("OrderDisplay").transform*PANEL
	return bounds

static func strip() -> ArrayMesh:
	# A curling thermal slip. Its reverse is blank when seen from pickup.
	var page:=SurfaceTool.new()
	page.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 8:
		for back in [false,true]:
			for corner in [0,2,3,0,3,1]:
				var t:float=(row+(corner>>1))*.125
				var right:bool=bool(corner&1)!=back
				var point:=Vector3(.065 if right else -.065,t*.178,-.051*t*t)
				page.set_normal(Vector3(0,.57*t,1).normalized()*(-1. if back else 1.))
				page.set_uv(Vector2(.023,.03) if back else Vector2(1. if right else 0.,1.-t))
				page.add_vertex(point)
	page.index()
	return page.commit()

func _ready() -> void:
	name="BarTickets"
	size=Vector2i(832,320)
	disable_3d=true
	gui_disable_input=true
	render_target_update_mode=UPDATE_DISABLED
	add_child(canvas)
	canvas.size=size
	canvas.draw.connect(_render)
	for surface in [display,paper]:
		surface.albedo_texture=get_texture()
		surface.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
		surface.texture_repeat=false
		surface.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	display.uv1_scale=Vector3(SPLIT,1,1)
	paper.uv1_offset=Vector3(SPLIT,0,0)
	paper.uv1_scale=Vector3(1.-SPLIT,1,1)
	paper.albedo_color=Color("eadeca")

func silence() -> void:
	last_time=-1

func _entry(ticket:Dictionary,now:int,stock:Dictionary) -> Dictionary:
	var recipe:Dictionary=ticket.get("recipe",{})
	var status:=timing(training,ticket,now)
	if not ticket.get("claimedByCharacterId"):
		for part in recipe.get("ingredients",[]):
			var item:Dictionary=stock.get(part.id,{})
			if item and item.available<part.ml:
				status=["Load",GOLD] if item.reserve else ["En route",DIM] if item.get("incoming") else ["Out",ALERT]
				break
	return {"table":str(ticket.tableLabel),"seat":int(ticket.seat),"label":str(ticket.label),
		"note":note(recipe),"status":status}

func _queue(tickets:Array,shift:String,now:int,inventory:Array,ready:Array=[]) -> bool:
	if shift_id!=shift:
		known.clear()
		shift_id=shift
		silence()
	var live:bool=last_time>=0 and now>=last_time and now-last_time<5000
	last_time=now
	var fresh:bool=false
	var next:=[]
	var stock:={}
	if tickets:
		for item in inventory:stock[item.id]=item
	# Server snapshots are ordered by due time. A claim, release or dropped
	# tray can return the same glass. Only a new glass starts the motor.
	for ticket in tickets:
		if not known.has(ticket.id):
			known[ticket.id]=true
			fresh=live
		if next.size()<4:next.append(_entry(ticket,now,stock))
	# Paper goes with the sale. Clear one line on pickup and retain any
	# remaining glasses until the runner actually takes them from the rail.
	for glass in ready:
		if next.size()>=4:break
		next.append({"table":str(glass.get("tableLabel","")),"seat":int(glass.get("seat",1)),
			"label":str(glass.get("label","Drink")),"note":"","status":["Ready  %d"%int(glass.slot),MINT]})
	if count!=tickets.size()+ready.size() or rows!=next:
		rows=next
		count=tickets.size()+ready.size()
		canvas.queue_redraw()
		render_target_update_mode=UPDATE_ONCE
	return fresh

func sync(view,data:Dictionary,stations:Dictionary) -> void:
	var shift:Dictionary=data.get("shift",{})
	var now:=int(data.get("serverTime",0))
	var bar:Dictionary=data.get("bar",{})
	var live:bool=bar.has("tickets") and not data.has("visit") and shift.get("state","open")=="open"
	if live and shift.get("id","")==shift_id and now<last_time:return
	# A reconnect or a view that lost access must not replay the queue or
	# leave the last employee's order details on an unattended screen.
	if not live:silence()
	var fresh:bool=live and _queue(bar.tickets,str(shift.get("id","")),now,bar.get("inventory",[]),bar.get("ready",[]))
	var layout:Dictionary=data.layout
	var objects:Array=layout.objects
	var receipts:=[]
	var closest:=Vector3.INF
	var distance:=110.
	for id in stations:
		var model:Node3D=view.placed[id]
		var index:=int(model.get_meta("layout_index",-1))
		if index<0 or index>=objects.size() or objects[index].id!=id:
			index=objects.find_custom(func(obj):return obj.id==id)
			model.set_meta("layout_index",index)
		var powered:bool=live and index>=0 and available(objects[index],layout)
		var slip:MeshInstance3D=model.get_node("Receipt")
		var monitor:=model.get_node_or_null("OrderDisplay") as MeshInstance3D
		if monitor:
			monitor.visible=powered
			if powered and not monitor.material_override:monitor.material_override=display
		if not slip.visible and powered and count>0:slip.scale=Vector3.ONE
		slip.visible=powered and count>0
		if not slip.visible:continue
		if not slip.material_override:slip.material_override=paper
		receipts.append(slip)
		if fresh:
			var at:=model.transform*SLOT
			var d:float=view.lens.position.distance_squared_to(at)
			if d<distance:
				distance=d
				closest=at
	if not live:
		rows.clear()
		count=-1
	if (not receipts or fresh) and feed and feed.is_valid():
		feed.kill()
		_advance(1.,receipts)
	if not closest.is_finite():return
	# Coalesce a whole POS send and all mirrors of it into one local sound.
	var sound:=get_tree().get_first_node_in_group("rro_audio")
	if sound and sound.has_method("spatial"):sound.spatial("bar_print",view.room,closest,.57)
	_advance(.018,receipts)
	feed=create_tween()
	feed.tween_method(_advance.bind(receipts),.018,.59,.18)
	feed.tween_interval(.036)
	feed.tween_method(_advance.bind(receipts),.59,1.,.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _advance(amount:float,receipts:Array) -> void:
	paper.uv1_scale.y=amount
	for slip in receipts:
		if is_instance_valid(slip):slip.scale=Vector3(1.,amount,amount)

func _text(value:String,x:int,y:int,width:int,point:int,tint:Color,heavy:=false,center:=false) -> void:
	var font:=bold if heavy else face
	var span:=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,point).x
	if span>width:point=maxi(9,floori(point*width/span))
	canvas.draw_string(font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT,width,point,tint)

func _render() -> void:
	canvas.draw_rect(Rect2(0,0,576,320),LCD)
	canvas.draw_rect(Rect2(0,0,576,60),Color("144252"))
	canvas.draw_circle(Vector2(28,30),7,MINT)
	_text("BAR  /  OPEN",47,40,300,27,PAPER,true)
	_text(str(count)+" drinks" if count!=1 else "1 drink",417,40,137,27,MINT,true,true)
	canvas.draw_rect(Rect2(576,0,256,320),PAPER)
	if not rows:
		canvas.draw_arc(Vector2(289,151),29,0,TAU,32,MINT,4,true)
		canvas.draw_polyline(PackedVector2Array([Vector2(274,151),Vector2(286,163),Vector2(305,140)]),MINT,5,true)
		_text("No drinks due",18,231,540,30,DIM,false,true)
		return
	for i in rows.size():
		var row:Dictionary=rows[i]
		var y:=60+i*65
		if i%2:canvas.draw_rect(Rect2(0,y,576,65),Color("102d3c"))
		var color:Color=row.status[1]
		canvas.draw_rect(Rect2(0,y+4,6,56),color)
		_text(row.table,21,y+31,83,27,PAPER,true)
		_text("Seat %d"%row.seat,21,y+53,84,18,DIM)
		_text(row.label,113,y+(31 if row.note else 42),304,28,PAPER,true)
		if row.note:_text(row.note,113,y+54,300,19,DIM)
		_text(row.status[0],434,y+41,119,23,color,true,true)
	# Thermal paper stays focused on the first order, with a count for
	# every subsequent one accessible through this same input target.
	var first:Dictionary=rows[0]
	_text("B A R",591,45,226,30,INK,true,true)
	for y in [62,207]:
		for i in 16:canvas.draw_rect(Rect2(593+14*i,y,10,2),INK)
	_text("%s  /  Seat %d"%[first.table,first.seat],591,106,226,31,INK,true,true)
	_text(first.label,591,147,226,26,INK,true,true)
	_text(first.note,591,185,226,21,INK,false,true)
	_text("DRINK ORDER",591,249,226,23,INK,true,true)
	_text("1 of %d"%count,591,286,226,21,INK,false,true)
