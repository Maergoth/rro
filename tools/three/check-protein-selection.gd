extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var drawer:=preload("res://scripts/protein_drawer.gd").new()
	root.add_child(drawer)
	var sliced:={"protein":"tuna","thickness":0,"portions":1,"handCut":false}
	var prepared:={"protein":"tuna","thickness":0,"portions":2,"handCut":true}
	var meal:={"id":"house","protein":"tuna","proteinLabel":"Tuna","portion":{"doneness":"Medium"}}
	drawer.refresh([sliced],"t1",meal,false)
	assert(not drawer.picked and not drawer.available())
	assert(drawer.prepared.tuna[0].disabled and not drawer.bins.tuna[0].disabled)
	drawer.bins.tuna[0].pressed.emit()
	assert(drawer.picked and drawer.available() and not drawer.hand_cut)
	drawer.refresh([prepared,sliced],"t2",meal,false)
	assert(not drawer.available() and not drawer.picked)
	assert(drawer.bins.tuna[0].get_node("Count").text=="1" and drawer.prepared.tuna[0].get_node("Count").text=="2")
	drawer.prepared.tuna[0].pressed.emit()
	assert(drawer.picked and drawer.hand_cut and drawer.chosen==0 and drawer.available())
	drawer.refresh([sliced],"t2",meal,false)
	assert(not drawer.picked and not drawer.available())
	drawer.refresh([sliced,prepared],"t2",meal,false)
	assert(not drawer.picked and not drawer.available())
	drawer.refresh([sliced,prepared],"t2",meal,true)
	drawer.pick(false,0)
	assert(not drawer.picked)
	drawer.refresh([sliced],"t2",{"id":"special","action":"baste"},false)
	assert(not drawer.protein and drawer.available())
	var state:={"target":14,"sold":3,"remaining":11,"ready":6,"inbound":3,"needed":2}
	var goal=preload("res://scripts/prep_target.gd")
	assert(goal.details(state).contains("Prep 2 more") and goal.details(state).contains("3 extra"))
	state.ready=11
	state.needed=0
	assert(goal.status(state)=="3 extra")
	state.inbound=0
	assert(goal.status(state)=="Target met")
	print("Verified tuna source selection, single portions, restocks, later steps and prep targets.")
	quit()
