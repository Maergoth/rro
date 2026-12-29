extends RefCounted
## The bank uses the same tap geometry and surface library as home sinks.
const Stand=preload("res://scripts/washstand.gd")
const Stock=preload("res://scripts/restroom_stock.gd")
var cabinet:Stock
var taps:Array[Node3D]=[]
var pumps:Array[Node3D]=[]
var liquids:Array[Node3D]=[]
var towels:Array[Node3D]=[]
var rolls:Array[Node3D]=[]
var splashes:Array[Node3D]=[]
var remaining:Dictionary={}
const TILE=Color("d8e9ea")
const INK=Color("193b52")
const TEAL=Color("207b7a")
const BRASS=Color("e4af60")
const FOAM=Color("e9f6f5")
var door:Node3D
var soap:Node3D
var paper:Node3D
var indicator:Node3D
var empty:Node3D
var reserve:Node3D
var opening:=0.
var hold:=0.
var cubicles:Array[Node3D]=[]
var dispensers:Array[Node3D]=[]

# These are the same freestanding parts at every address. Share only
# their geometry. Each room binds its own surface pages and controls its
# own rolls, tap, mirror, refill signs and quantities.
func reuse_fittings(previous) -> void:
	if not previous.cabinet:return
	cabinet=Stock.new()
	cabinet.meshes=previous.cabinet.meshes.duplicate()

static func block(parent:Node3D,p:Vector3,span:Vector3,tint:Color) -> void:
	var box:=BoxMesh.new()
	box.size=span
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.roughness=.76
	box.material=mat
	var part:=MeshInstance3D.new()
	parent.add_child(part)
	part.mesh=box
	part.position=p

static func sign_at(parent:Node3D,p:Vector3,word:String,tint:Color,span:float) -> void:
	block(parent,p,Vector3(.04,.204,span),tint)
	for side in [-1,1]:
		var nameplate:=Label3D.new()
		parent.add_child(nameplate)
		nameplate.text=word
		nameplate.rotation.y=side*PI*.5
		nameplate.position=p+Vector3(side*.026,0,0)
		nameplate.modulate=FOAM
		nameplate.font_size=64
		nameplate.outline_size=0
		nameplate.pixel_size=.0022
		nameplate.double_sided=false

func place(view,layout:Dictionary) -> void:
	taps.clear()
	pumps.clear()
	liquids.clear()
	towels.clear()
	rolls.clear()
	splashes.clear()
	remaining={}
	cubicles.clear()
	dispensers.clear()
	door=null
	opening=0.
	hold=0.
	if not layout.get("restroom"):return
	var area:Dictionary=layout.restroom
	var shell:=Node3D.new()
	shell.name="Restroom"
	view.dressing.add_child(shell)
	shell.position=Vector3(area.x,0,area.y)*.5
	# Shallow supply cupboard backing; leave its working face and floor
	# available for the carried mop and bucket.
	var hook:=Vector3(layout.janitorDock.x,0,layout.janitorDock.y)*.5-shell.position
	block(shell,hook+Vector3(-.413,.59,0),Vector3(.08,1.18,.94),TEAL)
	block(shell,hook+Vector3(-.39,1.18,0),Vector3(.145,.045,.97),BRASS)
	block(shell,hook+Vector3(-.35,.08,0),Vector3(.18,.16,.92),INK)
	sign_at(shell,hook+Vector3(-.357,.99,0),"SUPPLIES",INK,.84)
	if area.get("stalls"):
		_commercial(view,shell,area)
	else:
		_single(view,shell)
	sign_at(shell,Vector3(-.065,2.466,1.),"WC",TEAL,.44)
	# Two sliding panels fit the opening without swinging into the aisle
	# or obstructing the narrow space between a worker and the sink.
	door=Node3D.new()
	door.name="SlidingDoor"
	shell.add_child(door)
	door.position=Vector3(0,0,1.)
	for direction in [-1,1]:
		var panel:=Node3D.new()
		door.add_child(panel)
		panel.position.z=direction*.295
		block(panel,Vector3(0,1.086,0),Vector3(.045,2.17,.59),TEAL)
		for side in [-1,1]:
			block(panel,Vector3(.026*side,1.08,0),Vector3(.012,1.95,.49),Color("326061"))
			block(panel,Vector3(.038*side,1.02,-.193*direction),Vector3(.018,.31,.033),BRASS)
			block(panel,Vector3(.033*side,.148,0),Vector3(.009,.154,.48),INK)
			block(panel,Vector3(.034*side,1.74,0),Vector3(.009,.022,.48),BRASS)
	indicator=Node3D.new()
	empty=Node3D.new()
	shell.add_child(indicator)
	shell.add_child(empty)
	sign_at(indicator,Vector3(-.102,1.58,1.785),"REFILL",Color("bb7016"),.44)
	sign_at(empty,Vector3(1.33,1.05,1.74),"NO SOAP",Color("aa4434"),.66)
	if cubicles:
		empty.rotation.y=PI*.5
		empty.position=Vector3(-1.24,0,1.94)
	indicator.visible=false
	empty.visible=false

func _single(view,shell:Node3D) -> void:
	_basin(view,shell)
	var wc:Node3D=view.mounted_art(shell,"toilet-11",Vector3(1.54,.016,.493))
	wc.name="Toilet"
	wc.rotation.y=-PI*.5
	_roll(shell,Vector3(1.304,.744,.107),0.)

func _roll(parent:Node3D,center:Vector3,turn:float) -> void:
	var holder:=cabinet.piece(parent,"Holder",center)
	holder.rotation.y=turn
	paper=cabinet.piece(holder,"Roll",Vector3.ZERO)
	dispensers.append(paper)
	rolls.append(paper)

func _basin(view,bank:Node3D) -> void:
	# Behind the plumbing, a tile splashback supports the mirror. The
	# narrow trim keeps the back low and the front fully open in cutaway.
	block(bank,Vector3(1.927,.958,1.49),Vector3(.049,1.88,.94),TILE)
	block(bank,Vector3(1.927,1.903,1.49),Vector3(.072,.03,.96),TEAL)
	if not cabinet:cabinet=Stock.new()
	cabinet.refresh_surfaces(view.library.relief)
	var sink:=MeshInstance3D.new()
	bank.add_child(sink)
	sink.name="HandSink"
	sink.mesh=cabinet.millwork()
	sink.material_override=cabinet.paint
	sink.position=Vector3(1.636,0.,1.49)
	sink.rotation.y=-PI*.5
	var water:=Node3D.new()
	water.name="Faucet"
	sink.add_child(water)
	Stand.Water.mount(water,false)
	water.hide()
	taps.append(water)
	var mirror:=Node3D.new()
	sink.add_child(mirror)
	mirror.position=Stand.MOUNT
	# A shielded vanity strip under the trim lights the user's face.
	block(bank,Vector3(1.824,1.851,1.49),Vector3(.19,.044,.636),INK)
	block(bank,Vector3(1.755,1.829,1.49),Vector3(.057,.025,.574),BRASS)
	var glass:=BoxMesh.new()
	glass.size=Vector3(.05,.017,.563)
	var lamp:=MeshInstance3D.new()
	lamp.mesh=glass
	lamp.position=Vector3(1.751,1.812,1.49)
	lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bank.add_child(lamp)
	view.mirrors.mount(mirror,lamp)
	var pump:=cabinet.piece(sink,"Pump",Vector3(.346,.874,-.099))
	pumps.append(pump)
	soap=cabinet.piece(pump,"Liquid",Vector3(0,.019,.044))
	liquids.append(soap)
	dispensers.append(pump)
	var tray:=cabinet.piece(sink,"TowelTray",Vector3(-.338,.874,-.044))
	reserve=cabinet.piece(tray,"Towels",Vector3(0,.012,0))
	towels.append(reserve)
	splashes.append(cabinet.piece(sink,"Splashes",Vector3(0,.874,.215)))
	splashes[-1].hide()

func _commercial(view,shell:Node3D,area:Dictionary) -> void:
	for point in area.sinks:
		var bank:=Node3D.new()
		shell.add_child(bank)
		bank.rotation.y=PI*.5
		bank.position=Vector3((point.x-area.x)*.5-1.49,0.,2.)
		_basin(view,bank)
	for spot in area.stalls:
		var booth:=Node3D.new()
		shell.add_child(booth)
		booth.position.x=(spot.x-area.x)*.5
		cubicles.append(booth)
		var wc:Node3D=view.mounted_art(booth,"toilet-11",Vector3(0,.016,.435))
		wc.name="Toilet"
		_roll(booth,Vector3(-.385,.744,.616),PI*.5)
		block(booth,Vector3(-.5,1.083,.525),Vector3(.046,1.91,1.014),TILE)
		block(booth,Vector3(-.5,1.06,1.016),Vector3(.08,2.12,.082),INK)
		block(booth,Vector3(0,2.053,1.02),Vector3(1.,.058,.082),TEAL)
		var panel:=Node3D.new()
		panel.name="Panel"
		booth.add_child(panel)
		panel.position=Vector3(-.45,1.07,1.017)
		block(panel,Vector3(.45,0.,0.),Vector3(.9,1.868,.043),TEAL)
		block(panel,Vector3(.45,0.,.023),Vector3(.78,1.75,.016),Color("326061"))
		block(panel,Vector3(.805,.05,.047),Vector3(.032,.234,.044),BRASS)
		panel.scale.x=.07
	block(shell,Vector3(area.width*.5-.077,1.06,1.016),Vector3(.08,2.12,.082),INK)

func _close_stalls(view,delta:float) -> void:
	var used:=0
	var local:Vector3=view.lens.global_position-door.global_position
	if view.eye_view and local.z<0. and local.z>=-1. and local.x>=0. and local.x<6.:
		used|=1<<floori(local.x)
	for g in view.diners.guests.values():
		if not g.get("trip") or not is_instance_valid(g.actor):continue
		var pos:Vector3=g.actor.global_position-door.global_position
		if pos.z<-.09 and pos.z>=-1. and pos.x>=0. and pos.x<6.:used|=1<<floori(pos.x)
	for booth in cubicles:
		var panel:=booth.get_node("Panel") as Node3D
		var occupied:=bool(used & (1<<floori(booth.position.x)))
		panel.scale.x=move_toward(panel.scale.x,1. if occupied else .07,5.*delta)

func restock_state(data:Dictionary) -> void:
	if not is_instance_valid(door):return
	for tap in taps:tap.hide()
	for worker in data.get("presences",[]):
		if int(worker.get("washingUntil",0))<=int(data.get("serverTime",0)):continue
		var at:=Vector3(worker.x*.5,0.,worker.y*.5)
		var reach:=1.25
		var sink:Node3D
		for tap in taps:
			var distance:=tap.global_position.distance_squared_to(at)
			if distance<reach:
				reach=distance
				sink=tap
		if sink:sink.show()
	var sanitation:Dictionary=data.get("sanitation",{})
	var levels:Dictionary=sanitation.get("restroom",{})
	if not levels:levels=_legacy(sanitation)
	if remaining==levels:return
	remaining=levels.duplicate()
	var capacity:=maxf(1.,levels.get("capacity",24))
	var fill:=clampf(levels.get("soap",capacity)/capacity,0.,1.)
	var stack:=clampf(levels.get("towels",capacity)/capacity,0.,1.)
	var roll:=clampf(levels.get("paper",capacity)/capacity,0.,1.)
	var loss:=clampf(1.-float(levels.get("cleanliness",100))*.01,0.,1.)
	indicator.visible=minf(fill,minf(stack,roll))<=.25
	empty.visible=fill<=0.
	for liquid in liquids:
		liquid.visible=fill>0.
		liquid.scale.y=maxf(.001,fill)
	for bundle in towels:
		bundle.visible=stack>0.
		bundle.scale.y=maxf(.001,stack)
	# Sheet count is proportional to annular area. Keep the holder, its
	# cardboard core and the refillable pump visible even at zero.
	var radius:=sqrt(lerpf(pow(.017/.059,2.),1.,roll))
	for sheet in rolls:
		sheet.visible=roll>0.
		sheet.scale=Vector3(1.,radius,radius)
	for stain in splashes:
		stain.visible=loss>0.
		var area:=lerpf(.12,1.,sqrt(loss))
		stain.scale=Vector3(area,1.,area)

func _legacy(sanitation:Dictionary) -> Dictionary:
	# Existing saves and practice can still provide a combined warning.
	for station in sanitation.get("stations",[]):
		if station.key=="restroom-supplies":
			var level:=0 if station.loss>=4 else 6
			return {"soap":level,"paper":level,"towels":0}
	return {"capacity":24}

# A crossing takes priority over privacy. An occupant at either fixture
# takes priority over someone walking past the door in the aisle.
enum Zone { CLEAR, APPROACH, OCCUPIED, CROSSING }

static func _zone(offset:Vector3) -> int:
	if absf(offset.z)<.69:
		if offset.x>=-.15 and offset.x<=.5:return Zone.CROSSING
		if offset.x> -1.18 and offset.x<0.:return Zone.APPROACH
	if offset.x>0. and offset.x<2. and absf(offset.z)<1.:return Zone.OCCUPIED
	return Zone.CLEAR

func animate(view,delta:float) -> void:
	if not is_instance_valid(door):return
	if cubicles:_close_stalls(view,delta)
	var origin:=door.global_position
	var zone:int=_zone(view.lens.global_position-origin) if view.eye_view else Zone.CLEAR
	if zone!=Zone.CROSSING:
		for person in view.actors.values()+view.coworkers.crew.values()+view.diners.guests.values():
			if not is_instance_valid(person.actor) or not person.actor.visible:continue
			zone=maxi(zone,_zone(person.actor.global_position-origin))
			if zone==Zone.CROSSING:break
	if cubicles and zone==Zone.OCCUPIED:zone=Zone.CLEAR
	if zone==Zone.OCCUPIED:hold=0.
	elif zone==Zone.CLEAR:hold=maxf(0.,hold-delta)
	else:hold=.55
	var next:=move_toward(opening,1. if hold>0. else 0.,delta*(4.8 if hold>0. else 2.4))
	if next==opening:return
	if opening==0. and next>0.:view.foley.door_open(view,door.global_position)
	opening=next
	var distance:=.295+.584*smoothstep(0.,1.,opening)
	door.get_child(0).position.z=-distance
	door.get_child(1).position.z=distance
