extends RefCounted
## A join can reveal a full dining room in one packet. Keep positions, orders,
## departures and existing rigs synchronous. Only missing NPCs use the frame
## budget. Every snapshot replaces the requests, including during a reconnect.
const Jobs=preload("res://scripts/frame_jobs.gd")
const Outfit=preload("res://scripts/guest_meshes.gd").OutfitImport
var pending:Dictionary={}
var guests:Array=[]
var workers:Array=[]
var uniform:Outfit
var base:Outfit
var preparing:=[]
var fitting
var pieces:PackedStringArray
var fitted_parts:=0
var paints:=[]
var staff_turn:=false
var frame:=-1

func begin(stream:bool) -> Callable:
	pending={}
	guests.clear()
	workers.clear()
	return request if stream else Callable()

func request(identity:String,role_or_seat:Variant) -> bool:
	var line:=workers if role_or_seat is String else guests
	line.append([identity,role_or_seat])
	return false

func refresh(data:Dictionary) -> void:
	if guests or workers:pending=data
	if not guests or workers:base=null
	if uniform and (not workers or preparing!=workers[0]):
		if is_instance_valid(fitting):fitting.free()
		paints.clear()
		fitting=null
		uniform=null
		preparing=[]

func _guest(view,until:int) -> bool:
	var row:Array=guests[0]
	var look:Dictionary=view.appearance.visitor(row[0],row[1])
	var rig=view.actors.get(view.mirrors.viewer_id,{}).get("actor")
	# On the street there is no local diner. Bind each shared skin to a
	# compatible resident skeleton instead of uploading a whole outfit in
	# the arrival frame. Let the first uniform finish if there is no rig yet.
	if not rig:
		for roster:Dictionary in [view.coworkers.crew,view.actors,view.diners.guests]:
			for id in roster:
				rig=roster[id].actor
				break
			if rig:break
		if not rig and workers:return false
	# A public roster can contain only diners. Use the blank skeleton
	# just for binding and free it immediately, even on an interrupted fit.
	var neutral:Node3D
	if not rig and view.diners.outfits.preparation:
		if not base:
			base=Outfit.new(PackedStringArray())
			base.prefetch(view.renderer)
		if not base.advance(view.renderer):return false
		base=null
		var template:PackedScene=view.renderer.wardrobe_templates.get(view.wardrobe.PATH%"person")
		if template:
			neutral=template.instantiate()
			rig={"rig":neutral.find_children("*","Skeleton3D",true,false).front()}
	var fitted:bool=view.diners.outfits.fit_slice(view,rig,view.wardrobe.outfit(look),until)
	if neutral:neutral.free()
	if not fitted:return false
	guests.pop_front()
	view.diners.sync(view,pending,Callable(),row[0])
	return true

func _worker(view,until:int) -> void:
	if not uniform:
		preparing=workers[0]
		var look:Dictionary=view.appearance.employee(preparing[0],preparing[1])
		pieces=view.wardrobe.outfit(look)
		fitted_parts=0
		uniform=Outfit.new(pieces)
		uniform.prefetch(view.renderer)
	if not uniform.advance(view.renderer):return
	var start:=Time.get_ticks_usec()
	_fit_worker(view,until)
	# Keep overrides alive while unbound panels are waiting for the rig,
	# including through interrupted cleanup in the headless renderer.
	if fitting:paints.append_array(view.renderer.contours)
	else:paints.clear()
	view.renderer.contours.clear()
	preload("res://scripts/frame_hitches.gd").record(&"crew_spawn",start)

func _fit_worker(view,until:int) -> void:
	# Templates share geometry. Each employee still has to attach clothes
	# to a private skeleton. Keep it hidden until the whole uniform fits.
	if not fitting:
		fitting=view.wardrobe.new()
		fitting.hide()
		view.room.add_child(fitting)
		fitting.setup(view.renderer.load_art)
		if until and Time.get_ticks_usec()>=until:return
	while fitted_parts<pieces.size():
		var id:=pieces[fitted_parts]
		if id!="person":fitting.cache_part(id)
		fitted_parts+=1
		if until and Time.get_ticks_usec()>=until:return
	workers.pop_front()
	view.coworkers.sync(view,pending,Callable(),preparing[0],fitting)
	if not fitting.visible:fitting.free()
	fitting=null
	if view.equipment.mop_worker:view.equipment.sync(view,pending,view.mirrors.viewer_id)
	uniform=null
	preparing=[]

func advance(view) -> void:
	if not pending or frame==Engine.get_process_frames():return
	var start:=Jobs.start(&"service_arrivals")
	if not start:return
	frame=Engine.get_process_frames()
	var until:=start+Jobs.slice_us(2400)
	if view.diners.outfits.prepare_pages(until):advance_one(view,until)
	Jobs.finish(&"service_arrivals",start)

# The street observer shares its allowance with arriving player rigs.
func advance_one(view,until:int) -> void:
	# Give guests a turn between uniform pieces. If a guest's tailoring
	# is still on the worker, service can use the slice immediately.
	if guests and (not workers or not staff_turn) and _guest(view,until):
		staff_turn=true
	elif workers and (not guests or staff_turn or Time.get_ticks_usec()<until):
		_worker(view,until)
		staff_turn=false
	if not guests and not workers:pending={}
