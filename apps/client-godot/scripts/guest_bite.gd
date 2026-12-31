extends Control
## A place setting owns its portion material. Other copies of this recipe
## on the pass, in the room or in a tray keep their own serving size.
const SPOONS=["tomato-soup","gazpacho","leek-soup","chowder","onion-soup","chicken-noodle","rice-pudding","mousse","spinach-dip","hummus","creme-brulee","cobbler"]
var guest
var state:Dictionary={}
var portion:=ShaderMaterial.new()
var cooldown:=0
var pending:=0
var elapsed:=-1.
var utensil:MeshInstance3D
var morsel:MeshInstance3D
var sleeve:MeshInstance3D
var spoon:=false
var dish:Dictionary={}
const DURATION:=1.64
const UI=preload("res://scripts/atlas_ui.gd")

func setup(owner_view) -> void:
	guest=owner_view
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	portion.shader=preload("res://scripts/dining_portion.gdshader")
	preload("res://scripts/meal_finish.gd").bind(portion)
	guest.plate.material_override=portion
	set_process(false)
	refresh(guest.room.snapshot)

func refresh(snapshot:Dictionary) -> void:
	var visit=snapshot.get("visit")
	var next:Dictionary=visit.plate if visit and visit.get("plate") and guest.seated else {}
	var same:bool=next and next.partyId==state.get("partyId") and next.plateIndex==state.get("plateIndex")
	var more:bool=same and next.bites>state.bites
	state=next
	if not same:
		finish()
		pending=0
	if not state:return
	cooldown=Time.get_ticks_msec()+maxi(0,int(state.nextBiteAt)-int(snapshot.serverTime))
	dish=visit.lines[int(state.plateIndex)]
	spoon=dish.id in SPOONS
	portion.set_shader_parameter("soup",spoon)
	if more:
		pending=0
		if guest.handoff.is_empty() and guest.plate.visible and cooldown>Time.get_ticks_msec():
			var sound=get_tree().get_first_node_in_group("rro_audio")
			if sound:sound.play_effect("cutlery")
			make_utensil()
			elapsed=0.
	if elapsed<0.:portion.set_shader_parameter("eaten",float(state.bites)/state.portions)
	set_process(elapsed>=0. or cooldown>Time.get_ticks_msec())

func pointed(pixel:Vector2) -> bool:
	if not state or guest.handoff or not guest.seated or not guest.plate.is_visible_in_tree():return false
	var lens:Camera3D=guest.view.lens
	var pos:Vector2=pixel*Vector2(guest.view.viewport_3d.size)/guest.view.size.max(Vector2.ONE)
	var origin:=lens.project_ray_origin(pos)
	var end:=origin+lens.project_ray_normal(pos)*1.6
	var plate:MeshInstance3D=guest.plate
	var hit=plate.get_aabb().grow(.008).intersects_segment(plate.to_local(origin),plate.to_local(end))
	return hit!=null and Vector2(hit.x,hit.z).length()<.157

func hover(pixel:Vector2) -> bool:
	return state and state.bites<state.portions and Time.get_ticks_msec()>=maxi(cooldown,pending) and elapsed<0. and pointed(pixel)

func click(pixel:Vector2) -> Dictionary:
	if not hover(pixel):return {}
	pending=Time.get_ticks_msec()+1800
	return {"partyId":state.partyId,"plateIndex":state.plateIndex,"bites":state.bites}

func make_utensil() -> void:
	if not is_instance_valid(utensil):
		utensil=MeshInstance3D.new()
		morsel=MeshInstance3D.new()
		sleeve=MeshInstance3D.new()
		for part in [utensil,morsel,sleeve]:
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.layers=1<<18
			if part!=morsel:part.material_override=preload("res://scripts/service_props.gd").hand_material()
			part.hide()
			guest.setting.add_child(part)
	var art=guest.view.serving_trays
	var appearance=guest.view.appearance
	var look:Dictionary=appearance.account(guest.room.local_actor)
	var skin:=Color(appearance.SKIN[look.tone])
	var fabric:=Color(look.primary if look.apron==2 else look.secondary)
	var key:="dining-hand-%s-%s"%[skin.to_html(false),spoon]
	if not art.meshes.has(key):
		art._start()
		art._part("ball",Vector3(.006,0,-.134),Vector3(.037,.03,.055),skin.to_html(false))
		for i in 4:
			art._part("ball",Vector3(-.012,-.012,-.096-i*.015),Vector3(.026,.015,.009),skin.darkened(.08).to_html(false),Vector3(0,.22,-.32))
		art._part("ball",Vector3(-.015,.004,-.093),Vector3(.014,.014,.036),skin.to_html(false),Vector3(.1,-.28,0))
		art._part("box",Vector3(0,.006,-.084),Vector3(.005,.0025,.08),"a7bec7")
		if spoon:
			art._part("ball",Vector3(0,.008,.009),Vector3(.019,.005,.027),"c7d6dc")
		else:
			art._part("box",Vector3(0,.006,-.005),Vector3(.013,.002,.006),"93aab6")
			for i in 4:art._part("box",Vector3((i-1.5)*.007,.008,.015),Vector3(.00155,.0016,.017),"edeadf",Vector3(-.098,0,0))
		art._finish(key)
	utensil.mesh=art.meshes[key]
	key="fork-sleeve/"+fabric.to_html(false)
	if not art.meshes.has(key):
		art._start()
		art._part("bowl",Vector3.ZERO,Vector3(.049,.5,.049),fabric.to_html(false))
		art._part("disk",Vector3.UP*.462,Vector3(.045,.038,.045),fabric.darkened(.16).to_html(false))
		art._finish(key)
	sleeve.mesh=art.meshes[key]
	var shade:="dca052" if spoon else "7ea453" if dish.id in ["tomato","garden","cobb","greek","wedge"] else "bf704a" if dish.course=="main" else "ebbf81"
	key="morsel/"+shade
	if not art.meshes.has(key):
		art._start(true)
		art.food_part=true
		art._part("ball",Vector3(0,.016,.012),Vector3(.016,.011,.014),shade)
		art._part("ball",Vector3(-.008,.024,.009),Vector3(.008,.005,.007),"f5db9b")
		art._finish(key)
	morsel.mesh=art.meshes[key]

func finish() -> void:
	if is_instance_valid(utensil):
		for part in [utensil,morsel,sleeve]:part.hide()
	elapsed=-1.
	queue_redraw()

func _process(delta:float) -> void:
	if elapsed>=0.:
		elapsed+=delta
		var grip:=smoothstep(.0,.34,elapsed)*(1.-smoothstep(1.2,DURATION,elapsed))
		var lift:=smoothstep(.38,.96,elapsed)*(1.-smoothstep(1.11,1.54,elapsed))
		var eye:Transform3D=guest.setting.global_transform.affine_inverse()*guest.view.lens.global_transform
		var elbow:=eye*Vector3(.33,-.38,.027)
		var eaten:float=float(state.bites)/state.portions
		var base:Vector3=guest.plate.position+Vector3(0,.091 if spoon else .059,-.086+eaten*.148)
		var tip:=elbow.lerp(base,grip).lerp(eye*Vector3(.018,-.048,-.107),lift)
		var basis:=Basis.from_euler(Vector3(.22-lift*.17,.66,.19))
		utensil.transform=Transform3D(basis,tip)
		morsel.transform=utensil.transform
		var arm:=utensil.transform*Vector3(.01,0,-.159)-elbow
		var across:=arm.cross(Vector3.UP).normalized()
		sleeve.transform=Transform3D(Basis(across,arm,across.cross(arm.normalized())),elbow+arm*.5)
		utensil.visible=grip>.06
		sleeve.visible=utensil.visible
		morsel.visible=elapsed>=.38 and elapsed<.99
		if elapsed>=.38 and elapsed-delta<.38:
			portion.set_shader_parameter("eaten",eaten)
			get_tree().call_group("rro_audio","play_effect","ceramic")
		if elapsed>=DURATION:finish()
	queue_redraw()
	set_process(elapsed>=0. or cooldown>Time.get_ticks_msec())

func _draw() -> void:
	if not state or not guest.seated or guest.room.visits_blocked:return
	var left:=clampf(float(cooldown-Time.get_ticks_msec())/2800.,0.,1.)
	if left<=0.:return
	var p:=Vector2(size.x-48.,size.y-51.)
	draw_circle(p,17.,Color("161412d9"))
	draw_arc(p,13.,-PI*.5,TAU*(1.-left)-PI*.5,38,Color("ffe1a5"),2.6,true)
	draw_string(UI.font(730),p+Vector2(-4.5,5.),str(int(state.portions-state.bites)),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("fff4dc"))
