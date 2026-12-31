extends SubViewport
## Isolated, orthographic tabletop. Its floor projects 1:1 onto the 600x360
## input space. There is no second physics world ticking behind the phone.
const Models=preload("res://scripts/salt_crypt_models.gd")
const Rules=preload("res://scripts/salt_crypt.gd")
const S:float=Models.M
const SLOPE:=.848
const MOOD:=[Color("a3d5ff"),Color("b4f3c5"),Color("ffc9b0")]
const FIRE:=[Color("ffaf56"),Color("c4ff8a"),Color("ff662e")]
const SIZE:=[.89,.94,1.,1.31,1.54,1.,.92,.95]
var atelier:=Models.new()
var lens:=Camera3D.new()
var hall:=Node3D.new()
var party:=Node3D.new()
var enemy_models:Dictionary={}
var avatar:MeshInstance3D
var cask:MeshInstance3D
var landmark:MeshInstance3D
var spent:=false
var lantern:=OmniLight3D.new()
var torches:Array[OmniLight3D]=[]
var current_room:=-1
var sky:=Environment.new()

func _ready() -> void:
	world_3d=World3D.new()
	size=Vector2i(1200,720)
	gui_disable_input=true
	render_target_update_mode=UPDATE_DISABLED
	positional_shadow_atlas_size=1024
	sky.background_mode=Environment.BG_COLOR
	sky.background_color=Color("081321")
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_energy=.65
	sky.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	lens.environment=sky
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.size=600*S
	lens.far=80.
	lens.position=Vector3(0,SLOPE,sqrt(1.-SLOPE*SLOPE))*37.
	lens.rotation=Vector3(-asin(SLOPE),0,0)
	add_child(lens)
	lens.current=true
	# One shadowed key for the room. The local inlays and fire only add fill.
	var key:=SpotLight3D.new()
	key.position=Vector3(-6,19,5)
	key.spot_range=38.
	key.spot_angle=51
	key.spot_attenuation=.28
	key.light_color=Color("fff1da")
	key.light_energy=1.6
	key.shadow_enabled=true
	key.shadow_bias=.045
	key.shadow_normal_bias=.75
	add_child(key)
	key.look_at(Vector3.ZERO)
	for x in [-229,229]:
		for y in [-187,187]:
			var light:=OmniLight3D.new()
			light.position=Vector3(x,50,y)*S
			light.omni_range=6.
			light.omni_attenuation=.67
			light.light_energy=2.
			add_child(light)
			torches.append(light)
	lantern.omni_range=4.5
	lantern.omni_attenuation=.65
	add_child(lantern)
	_place(self,atelier.paving(),Vector3.ZERO)
	add_child(hall)
	add_child(party)

func _place(parent:Node,mesh:ArrayMesh,at:Vector3) -> MeshInstance3D:
	var item:=MeshInstance3D.new()
	item.mesh=mesh
	item.position=at
	parent.add_child(item)
	return item

func floor_point(p:Vector2) -> Vector3:
	return Vector3(p.x-300,0,(p.y-180)/SLOPE)*S

func _new_room(run) -> void:
	for group in [hall,party]:
		for old in group.get_children():
			group.remove_child(old)
			old.queue_free()
	enemy_models.clear()
	current_room=run.room_change
	var area:int=run.area()
	sky.ambient_light_color=MOOD[area]
	for light in torches:light.light_color=FIRE[area]
	var openings:=0
	var index:=0
	for step:int in Rules.DOORS:
		if run.connected(step):
			openings|=1<<index
			var outward:=Vector2(Rules.DOORS[step]-Rules.CENTER).normalized()
			var door:=_place(hall,atelier.doorway(),floor_point(Vector2(Rules.DOORS[step])+outward*18))
			door.rotation.y=outward.angle_to(Vector2.DOWN)
		index+=1
	_place(hall,atelier.border(area,openings),Vector3.ZERO)
	landmark=null
	spent=not run.event
	var kind:int=run.rooms[run.cell]
	if kind in [Rules.CHEST,Rules.TRADER,Rules.FORGE,Rules.SPRING,Rules.BOSS]:
		landmark=_place(hall,atelier.encounter(kind,spent),Vector3.ZERO)
	cask=null
	for b in run.blocks:
		var prop:=_place(hall,atelier.solid(b,area),floor_point(b.at))
		if b.powder:cask=prop
	avatar=_place(party,atelier.knight(run.archetype),floor_point(run.hero))
	for e in run.enemies:
		var foe:=_place(party,atelier.beast(e.kind),floor_point(e.at))
		foe.rotation.y=Vector2(e.at).direction_to(run.hero).angle_to(Vector2.DOWN)
		foe.scale=Vector3.ONE*SIZE[e.kind]
		enemy_models[e.id]=foe

func present(run,fraction:float) -> void:
	if current_room!=run.room_change:_new_room(run)
	if landmark:
		if spent==run.event:
			spent=not run.event
			landmark.mesh=atelier.encounter(run.rooms[run.cell],spent)
		landmark.visible=run.draft==Rules.MAP
	var t:float=run.ticks-1.+fraction
	var hero:=Vector2(run.previous).lerp(run.hero,fraction)
	var track:=Vector2(run.hero-run.previous)
	avatar.position=floor_point(hero)
	if track:
		avatar.rotation.y=track.angle_to(Vector2.DOWN)
		avatar.position.y=.07*absf(sin(t*.63))
	avatar.rotation.z=sin(t*.61)*.06 if track else 0.
	avatar.rotation.x=-.34 if run.hurt>14 else .19 if t-run.fired_at<2 else 0.
	lantern.position=avatar.position+Vector3(.38,1.83,.13)
	lantern.light_color=Color("ff6340") if run.hurt>14 else Color(Models.SPIRITS[run.archetype])
	lantern.light_energy=2.2+3.*maxf(0.,1.-(t-run.burst_at)/9.)
	for i in torches.size():torches[i].light_energy=2.65+sin(t*.51+i)*.27
	if cask and (run.blocks.is_empty() or not run.blocks.back().powder):cask.hide()
	if enemy_models.size()!=run.enemies.size():
		for id in enemy_models.keys():
			if run.enemies.any(func(e):return e.id==id):continue
			enemy_models[id].hide()
			enemy_models[id].queue_free()
			enemy_models.erase(id)
	for e in run.enemies:
		var foe:MeshInstance3D=enemy_models[e.id]
		var p:=Vector2(e.previous).lerp(e.at,fraction)
		var dir:=Vector2(e.aim if e.wind or e.dash else e.at)-p
		if dir.length_squared()<.01:dir=hero-p
		var wave:=sin(t*.55+e.id)
		foe.position=floor_point(p)
		if e.kind in [Rules.MOTH,Rules.MAGE]:foe.position.y=(6.+4.*wave)*S
		foe.rotation=Vector3(-.4 if t-e.hit<2 else .32 if e.wind else .02*wave,
			dir.angle_to(Vector2.DOWN),.55 if e.stun else wave*(.24 if e.kind==Rules.MOTH else .08))
	render_target_update_mode=UPDATE_ONCE
