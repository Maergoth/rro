extends Control
## A separate portrait camera preserves the world camera, its zoom and the
## player's activity. The departing guest may disappear while the shot runs.
const Portrait=preload("res://scripts/career_portrait.gd")
const LENGTH:=1.14
var diner:=Portrait.new()
var face: ShaderMaterial
var elapsed:=0.
var identity: String

static func seated_player(snapshot:Dictionary,party:String,seat:int) -> Dictionary:
	for table in snapshot.get("parties",[]):
		if table.id!=party:continue
		var id=table.get("guestCharacterId") if seat==1 else null
		for place in table.get("guestSeats",[]):
			if place.seat==seat:id=place.characterId
		if id:
			for player in snapshot.get("presences",[]):
				if player.characterId==id:return player
		break
	return {}

static func guest_style(game,party: String,seat: int) -> Dictionary:
	if not is_instance_valid(game.current_floor):return {}
	var iso=game.current_floor.get("iso")
	if not is_instance_valid(iso):return {}
	var person: Dictionary=iso.diners.guests.get(party+"/"+str(seat-1),{})
	if person:return person.style
	var player:=seated_player(game.latest_snapshot,party,seat)
	return iso.appearance.account(player) if player else {}

func present(game,incident: Dictionary) -> void:
	name="GuestReaction"
	z_index=100
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	identity=incident.partyId+"/"+str(int(incident.seat)-1)
	var iso=game.current_floor.iso
	var style:=guest_style(game,incident.partyId,int(incident.seat))
	var activity=game.activity_window
	if is_instance_valid(activity) and activity.last_seen.get("partyId")==incident.partyId:
		if not style and is_instance_valid(activity.workspace) and activity.workspace.get("guest_style"):
			style=activity.workspace.guest_style
		var trial: Dictionary=activity.last_seen.get("challenge",{})
		var guests: Array=trial.get("conversation",{}).get("diners",trial.get("recipe",{}).get("serving",{}).get("seats",[]))
		for guest in guests:
			if guest.seat==incident.seat:style=style.merged({"primary":str(guest.color).trim_prefix("#")},true)
	_backdrop(iso)
	add_child(diner)
	diner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	diner.size=Vector2(1000,900)
	diner.position=(size-diner.size)*.5
	diner.setup({"creator":style,"accessories":["earring-pair"] if style.get("earrings") else []})
	diner.set_process(false)
	for paint in diner.renderer.contours:
		if paint.get_shader_parameter("portrait"):
			face=paint
			break
	_pose()

func _backdrop(iso) -> void:
	# A soft version of the actual restaurant behind the close-up. Never
	# capture a visible order, a UI overlay or a player's notepad.
	var back:=ColorRect.new()
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.color=Color("15293a")
	if not is_instance_valid(iso) or not iso.texture:return
	var center:=Vector2(.5,.5)
	var guest: Dictionary=iso.diners.guests.get(identity,{})
	if is_instance_valid(guest.get("actor")):
		center=(iso.project_to_floor(guest.actor.position+Vector3.UP)/iso.size.max(Vector2.ONE)).clamp(Vector2(.28,.28),Vector2(.72,.72))
	var blur:=SubViewport.new()
	blur.size=Vector2i(112,64)
	blur.render_target_update_mode=SubViewport.UPDATE_ONCE
	blur.gui_disable_input=true
	add_child(blur)
	var source:=TextureRect.new()
	blur.add_child(source)
	source.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	source.texture=iso.texture
	source.size=Vector2(blur.size)*2.
	source.position=Vector2(blur.size)*.5-source.size*center
	var bokeh:=ShaderMaterial.new()
	bokeh.shader=Shader.new()
	bokeh.shader.code="""
shader_type canvas_item;
void fragment(){
	vec3 light=vec3(0.);
	for(int y=-3;y<=3;y++){
		for(int x=-3;x<=3;x++){
			light+=texture(TEXTURE,UV+vec2(float(x),float(y))*vec2(.004,.007)).rgb;
		}
	}
	float edge=smoothstep(.2,.68,length(SCREEN_UV-.5));
	COLOR=vec4((light/49.)*(1.-edge*.5),1.);
}"""
	source.material=bokeh
	var soft:=TextureRect.new()
	add_child(soft)
	soft.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	soft.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	soft.texture=blur.get_texture()
	soft.modulate=Color("ffeddaad")
	soft.mouse_filter=MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	elapsed+=delta
	if elapsed>=LENGTH:
		queue_free()
		return
	_pose()

func _pose() -> void:
	var push:=smoothstep(0.,.30,elapsed)
	var frown:=smoothstep(.04,.27,elapsed)
	var shake:=sin((elapsed-.20)*15.)*smoothstep(.14,.34,elapsed)*(1.-smoothstep(.72,1.1,elapsed))
	var lens:=diner.surface.get_camera_3d()
	lens.size=lerpf(.89,.69,push)
	lens.position.y=1.856
	diner.actor.pose(0,elapsed,1.,-.35*push)
	diner.actor.rotation.y=.16
	diner.actor.orient("Head",Basis(Vector3.UP,-.17+.21*shake)*Basis(Vector3.RIGHT,.054*frown)*Basis(Vector3.BACK,-.065*frown))
	if face:face.set_shader_parameter("displeasure",frown)
	modulate.a=smoothstep(0.,.08,elapsed)*(1.-smoothstep(LENGTH-.17,LENGTH,elapsed))
