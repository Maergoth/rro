extends RefCounted
## Compare the two visible floor states. A first snapshot or a reconnect
## establishes the room without playing every earlier arrival at once.
var prior:Dictionary={}
var shift:=""
var mixer:Node
const Audio=preload("res://scripts/sound.gd")

func door_open(view,point:Vector3) -> void:
	if not is_instance_valid(mixer):mixer=view.get_tree().get_first_node_in_group("rro_audio")
	if is_instance_valid(mixer) and mixer.has_method("spatial"):
		_play(view,"panel_slide",point+Vector3.UP*1.1,.25)

func _play(view,key:String,at:Vector3,amount:=.32) -> void:
	if not at.is_finite() or view.lens.position.distance_squared_to(at)>110.:return
	mixer.spatial(key,view.room,at,amount)

func _at(view,id:String) -> Vector3:
	var object:=view.placed.get(id) as Node3D
	return object.position+Vector3.UP*.84 if is_instance_valid(object) else Vector3.INF

func sync(view,data:Dictionary,worker:String) -> void:
	if not is_instance_valid(mixer):
		mixer=view.get_tree().get_first_node_in_group("rro_audio")
		if not is_instance_valid(mixer) or not mixer.has_method("spatial"):return
	var id:=str(data.get("shift",{}).get("id",""))
	if not id:return
	var now:=int(data.get("serverTime",0))
	var live:=id==shift and now>=int(prior.get("time",0)) and now-int(prior.get("time",0))<5000
	var next:={"time":now}
	var stations:={}
	for obj in data.layout.get("objects",[]):
		stations[obj.definitionId]=obj.id
	for hit in data.layout.get("impacts",[]):
		var key:="hit/"+str(hit.id)
		next[key]=hit.until
		if not live or hit.id==worker or prior.get(key)==hit.until:continue
		var at:=Vector3.INF
		if view.actors.has(hit.id):at=view.actors[hit.id].goal
		if hit.has("x") and hit.has("y"):
			var rise:=float(hit.get("elevation",at.y if at.is_finite() else 0.))
			at=Vector3(hit.x*.5,rise,hit.y*.5)
		_play(view,Audio.impact_sound(hit),at+Vector3.UP*.45,.44)
		var drop:=Audio.drop_sound(hit)
		if drop:_play(view,drop,at+Vector3.UP*.1,.32)
	var entry:Dictionary=data.layout.get("entrance",{})
	for party in data.get("parties",[]):
		var key:="guest/"+str(party.id)
		var before:Dictionary=prior.get(key,{})
		var plates:=int(party.get("platesOnTable",0))
		var drinks:=str(party.get("servedDrinkId",""))
		var waiting:bool=party.get("state")=="waiting"
		next[key]={"plates":plates,"drinks":drinks,"waiting":waiting}
		if not live:continue
		if before.is_empty():
			if entry.has("x") and entry.has("y"):
				_play(view,"door_leaf",Vector3(entry.x*.5,1.,entry.y*.5),.37)
			continue
		var table:=_at(view,str(party.get("tableObjectId","")))
		if before.waiting and not waiting:_play(view,"chair",table,.25)
		if party.get("guestCharacterId")==worker:continue
		if drinks and drinks!=before.drinks:_play(view,"glass",table,.29)
		if plates>int(before.plates):_play(view,"ceramic",table,.3)
	for slot in data.get("dutySlots",[]):
		if not slot.get("npc") or not slot.npc.get("tray"):continue
		var tray:Dictionary=slot.npc.tray
		var key:="tray/"+str(tray.id)
		next[key]=true
		if not live or prior.has(key):continue
		var drink:bool=tray.ctx.get("drinkOnly",false)
		var source:=_at(view,stations.get("service-station" if drink else "pass",""))
		_play(view,"glass_load" if drink else "plate_load",source,.28)
	for task in data.get("tasks",[]):
		if task.get("activityId")=="cook-heat-control" and task.get("partyId"):
			var slip:="print/"+str(task.id)
			next[slip]=true
			if live and not prior.has(slip):_play(view,"ticket_print",_at(view,stations.get("pass","")),.3)
			continue
		if task.get("activityId")!="server-delivery-seat-match" or task.get("state")!="claimed":continue
		if task.get("context",{}).get("drinkOnly") or int(task.get("phaseIndex",0))<1:continue
		var key:="tray/"+str(task.id)
		next[key]=true
		if live and not prior.has(key):
			if task.get("claimedByCharacterId")==worker:mixer.play_effect("plate_load")
			else:_play(view,"plate_load",_at(view,stations.get("pass","")),.28)
	for row in data.get("pass",[]):
		if row.get("stage")!="ready":continue
		var key:="pass/"+str(row.taskId)
		next[key]=true
		if live and not prior.has(key):_play(view,"plate_load",_at(view,stations.get("pass","")),.26)
	for pan in data.get("kitchen",{}).get("burners",[]):
		if not pan.get("taskId"):continue
		var key:="heat/"+str(pan.taskId)
		next[key]=true
		if live and not prior.has(key):_play(view,"sizzle",_at(view,stations.get("range","")),.28)
	prior=next
	shift=id
