extends Node3D
## Only staff near a player need a rig. Outfits use the street's shared
## asset queue and are released together with the rest of the block.
const Clerk=preload("res://runtime3d/wardrobe.gd")
const Clothes=preload("res://scripts/guest_meshes.gd").OutfitImport
const Appearance=preload("res://runtime3d/appearance.gd")
const Scale=preload("res://scripts/world_scale.gd")
var street
var actor:Clerk
var outfit:Clothes
var parts:PackedStringArray
var look:Dictionary
var tick:=0.
var clock:=0.
var greeting:=2.
var approaching:=false

func staff(at:Vector3,key:String,seed_value:int,shirt:String,trim:String) -> void:
	position=at
	look=Appearance.visitor(key,seed_value%31)
	look.merge({"primary":shirt,"secondary":trim,"casual":false,"tray":false,"towel":false,"apron":0},true)
	parts=Clerk.outfit(look)

func _process(dt:float) -> void:
	if not street or street.frozen or not street.is_visible_in_tree():return
	var player:Vector2=street.position_2d
	var dist:=player.distance_squared_to(Vector2(position.x,position.z))
	if dist>42.*42.:
		if actor:actor.hide()
		return
	if not actor:
		if street.driver:return
		outfit=Clothes.new(parts)
		outfit.prefetch(street.vehicle_renderer)
		actor=Clerk.new()
		actor.hide()
		add_child(actor)
	if outfit:
		if not outfit.advance(street.vehicle_renderer):return
		if not street.activity.stage_body(actor,parts):return
		actor.style(look)
		actor.scale=Vector3.ONE*Scale.ACTOR
		actor.rotation.y=PI
		actor.pose(0,0.)
		street.activity.tint_new_meshes()
		if street.near_relay(Vector2(position.x,position.z)):
			preload("res://scripts/relay_pedestrian.gd").dress(actor,look,true,street.sunlight,true)
		outfit=null
	actor.show()
	if dist>18.*18.:return
	tick+=dt
	if tick<.083:return
	clock+=tick
	greeting+=tick
	tick=0.
	var here:bool=dist<4.*4. and not street.driving
	if here and not approaching:greeting=0.
	approaching=here
	actor.pose(0,0.,1.,sin(clock*2.15))
	if greeting<1.5:actor.react("nod",greeting)
	elif here:actor.orient("Head",Basis(Vector3.UP,clampf((position.x-player.x)*.3,-.48,.48)))
