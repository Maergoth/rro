extends Control
## The visitor's own glass. Only accepted sips change the contents.
const MAIN_ONLY:=1<<18
const DURATION:=1.52
var guest
var state:Dictionary={}
var hand:=MeshInstance3D.new()
var sleeve:=MeshInstance3D.new()
var elapsed:=-1.
var pending_until:=0
var frozen_until:=0
var scalded:=false
var side:=1.
var frost:=0.

func setup(guest_view) -> void:
	guest=guest_view
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for part in [hand,sleeve]:
		part.material_override=preload("res://scripts/service_props.gd").hand_material()
		part.layers=MAIN_ONLY
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.hide()
		guest.setting.add_child(part)
	refresh(guest.room.snapshot)

func refresh(snapshot:Dictionary) -> void:
	var visit=snapshot.get("visit")
	var next:Dictionary=visit.sip if visit and visit.get("sip") and guest.seated else {}
	var same:bool=not next.is_empty() and next.partyId==state.get("partyId") and next.drinkIndex==state.get("drinkIndex")
	var now:=Time.get_ticks_msec()
	var burn:=int(next.get("burnUntil",0))
	scalded=burn>int(next.get("freezeUntil",0))
	frozen_until=now+maxi(0,maxi(burn,int(next.get("freezeUntil",0)))-int(snapshot.get("serverTime",0)))
	if not same:
		pending_until=0
		_lower()
	elif next.sips>state.sips:
		pending_until=0
		if guest.glass.visible and guest.handoff.is_empty():
			_lower()
			guest.glass.rest=guest.glass.transform
			side=signf(guest.glass.position.x)
			if side==0.:side=1.
			var sound=get_tree().get_first_node_in_group("rro_audio")
			if sound:sound.play_effect("ice_drop" if next.get("ice",false) else "glass")
			_make_hand()
			elapsed=0.
	state=next
	if elapsed>=0.:_pose()
	if state.is_empty():
		frost=0.
		queue_redraw()
	set_process(elapsed>=0. or frozen_until>now or frost>0.)

func hover(pixel:Vector2) -> bool:
	if state.is_empty() or state.sips>=6 or elapsed>=0. or not guest.seated or guest.handoff:return false
	if Time.get_ticks_msec()<maxi(pending_until,frozen_until):return false
	var cup:MeshInstance3D=guest.glass
	if not cup.is_visible_in_tree() or not cup.mesh:return false
	var lens:Camera3D=guest.view.lens
	var at:Vector2=pixel*Vector2(guest.view.viewport_3d.size)/guest.view.size.max(Vector2.ONE)
	var origin:=lens.project_ray_origin(at)
	var beyond:=origin+lens.project_ray_normal(at)*1.5
	return cup.get_aabb().grow(.004).intersects_segment(cup.to_local(origin),cup.to_local(beyond))!=null

func click(pixel:Vector2) -> Dictionary:
	if not hover(pixel):return {}
	pending_until=Time.get_ticks_msec()+1800
	return {"partyId":state.partyId,"drinkIndex":state.drinkIndex,"sips":state.sips}

func _lower() -> void:
	if elapsed<0.:return
	if guest.handoff.get("item")!=guest.glass:
		guest.glass.set_down()
	else:
		# A new glass is already on the way. Keep its delivery position.
		guest.glass.basis=guest.glass.rest.basis
		if guest.glass.condiments:guest.glass.condiments.transform=Transform3D.IDENTITY
		guest.glass.lifted=false
	hand.hide()
	sleeve.hide()
	elapsed=-1.

func _make_hand() -> void:
	var art=guest.view.serving_trays
	var appearance=guest.view.appearance
	var look:Dictionary=appearance.account(guest.room.local_actor)
	var skin:=Color(appearance.SKIN[look.tone])
	var cloth:=Color(look.primary if look.apron==2 else look.secondary)
	var key:="sip-sleeve-"+cloth.to_html(false)
	if not art.meshes.has(key):
		art._start()
		art._part("bowl",Vector3.ZERO,Vector3(.05,.5,.05),cloth.to_html(false))
		art._part("disk",Vector3.UP*.47,Vector3(.043,.038,.043),cloth.darkened(.12).to_html(false))
		art._finish(key)
	sleeve.mesh=art.meshes[key]
	var shape:Dictionary=guest.glass.vessel
	var radius:=.011 if shape.stem else .024 if shape.warm or shape.beer or shape.mule else float(shape.w)
	var dye:=skin.to_html(false)
	key="sip-grip-%s-%d"%[dye,roundi(radius*1000.)]
	if not art.meshes.has(key):
		art._start()
		var shadow:=skin.darkened(.09).to_html(false)
		art._part("ball",Vector3(.018,0,-.008),Vector3(.023,.042,.039),dye)
		art._part("ball",Vector3(.039,-.012,-.046),Vector3(.032,.03,.046),dye,Vector3(0,-.5,0))
		# Three short sections per finger curl around the actual vessel.
		for finger in 4:
			var y:=.025-finger*.016
			for joint in 3:
				var angle:=.37+.53*joint-.04*finger
				var point:=Vector3((radius+.007)*cos(angle)-radius,y,(radius+.007)*sin(angle))
				art._part("ball",point,Vector3(.009,.009,.009+.15*radius),dye if joint!=2 else shadow,Vector3(0,-angle,0))
		art._part("ball",Vector3(.004,.018,-radius),Vector3(.029,.013,.012),shadow,Vector3(0,-.57,-.24))
		art._part("ball",Vector3(-.024,.025,-radius-.009),Vector3(.022,.011,.011),dye,Vector3(0,.1,-.21))
		art._part("ball",Vector3(-.034,.026,-radius-.019),Vector3(.008,.006,.002),skin.lerp(Color("ffe3cf"),.4).to_html(false))
		art._finish(key)
	hand.mesh=art.meshes[key]

func _pose() -> void:
	var cup=guest.glass
	var lens:Transform3D=guest.setting.global_transform.affine_inverse()*guest.view.lens.global_transform
	var reach:=smoothstep(0.,.23,elapsed)*(1.-smoothstep(1.29,DURATION,elapsed))
	var lift:=smoothstep(.23,.66,elapsed)*(1.-smoothstep(.87,1.29,elapsed))
	var palm:Vector3=cup.raise_to(Transform3D.IDENTITY,lens*Vector3(0.,-.059,-.124),lift)
	palm.x=cup.position.x+side*(palm.x-cup.position.x)
	var elbow:=lens*Vector3(-side*.28,-.34,.024)
	hand.transform=Transform3D(cup.basis*Basis.from_scale(Vector3(side,1.,1.)),elbow.lerp(palm,reach))
	var wrist:=hand.transform*Vector3(.051,-.018,-.073)
	var along:=wrist-elbow
	var axis:=along.normalized()
	var right:=axis.cross(Vector3.UP).normalized()
	sleeve.transform=Transform3D(Basis(right,along,right.cross(axis)),(wrist+elbow)*.5)
	hand.visible=reach>.03
	sleeve.visible=hand.visible

func _process(delta:float) -> void:
	if elapsed>=0.:
		if elapsed<1.29 and elapsed+delta>=1.29:get_tree().call_group("rro_audio","play_effect","glass")
		elapsed+=delta
		if elapsed>=DURATION:_lower()
		else:_pose()
	var left:=float(frozen_until-Time.get_ticks_msec())*.001
	var strength:=smoothstep(0.,1.8,left)
	if strength!=frost:
		frost=move_toward(frost,strength,delta*4.)
		queue_redraw()
	set_process(elapsed>=0. or frost>0. or left>0.)

func _draw() -> void:
	if frost<=0.:return
	# Thin, irregular ice along the edges leaves the table and menu readable.
	var rim:=Color(.68,.92,1.,.54*frost)
	var clear:=Color(.36,.79,1.,0.)
	if scalded:
		rim=Color(1.,.27,.075,.51*frost)
		clear=Color(1.,.59,.18,0.)
		var font:=preload("res://scripts/atlas_ui.gd").font(730)
		var text:="Burnt mouth"
		var pos:=Vector2((size.x-font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x)*.5,size.y*.83)
		draw_string_outline(font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,19,5,Color(.21,.06,.04,frost))
		draw_string(font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,19,Color(1.,.86,.61,frost))
	var corners:=[Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]
	for edge in 4:
		var a:Vector2=corners[edge]
		var b:Vector2=corners[(edge+1)%4]
		var inset:=.19*frost
		draw_polygon(PackedVector2Array([a,b,b.lerp(size*.5,inset),a.lerp(size*.5,inset)]),PackedColorArray([rim,rim,clear,clear]))
		if scalded:continue
		var tangent:=(b-a).normalized()
		var inward:=Vector2(-tangent.y,tangent.x)
		for i in 27:
			var base:=a.lerp(b,(i+.5)/27.)
			var length:=size.y*(.012+.019*(1.+sin(i*83.+edge*5.)))*frost
			var end:=base+(inward+tangent*.39)*length
			draw_line(base,end,rim,1.6,true)
			for k in [-1.,1.]:
				draw_line(base.lerp(end,.48),base.lerp(end,.76)+tangent*k*length*.21,rim,1.,true)
