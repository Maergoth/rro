extends "check-office-sections.gd"
## Exercise the actual browser and confirmation controls against the same
## office fixture used by section editing, without making external purchases.

func person(id:String,rarity:String,fee:int) -> Dictionary:
	return {"id":id,"name":"Maya Nakamura","rarity":rarity,"feeCents":fee,
		"level":4,"stamina":7,"charisma":8,"intelligence":9,"dexterity":10}

func job(role:String,i:int) -> Dictionary:
	return {"roleId":role,"slotIndex":i,"available":true,"revision":"","employee":null}

func button(id:String) -> Button:
	return pc.body.find_child(id,true,false)

func has_label(line:String) -> bool:
	return pc.body.find_children("*","Label",true,false).any(func(l):return line in l.text)

func labels_fit() -> void:
	for label:Label in pc.body.find_children("*","Label",true,false):
		var width:=label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		assert(width<=label.size.x+1,"Hiring label clipped: "+label.text)

func run() -> void:
	create_timer(14.).timeout.connect(quit.bind(1))
	root.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.bootstrap.ownedRestaurants=[{"id":"house","treasuryCents":0}]
	Office.open(desk)
	pc=desk.menu_window
	desk.respond.call(true,data,200)
	assert(not pc.frame.has_node("PageHiring"))
	data.summary.treasuryCents=200000
	data.npcStaff={"enabled":false,"locked":true}
	var first:=person("first","epic",180000).merged({"symbol":"wave"})
	var next:=person("second","epic",180000).merged({"symbol":"wave"})
	next.name="Hugo Smith"
	var legend:=person("third","legendary",420000).merged({"legend":"grace"})
	legend.name="Hana Dubois"
	data.hiring={"inShift":true,"canEdit":true,"slots":[job("server",0),job("host-busser",1)],
		"candidates":[first,next,legend]}
	data=JSON.parse_string(JSON.stringify(data))
	await refresh(data)
	await click(pc.frame.get_node("PageHiring").get_global_rect().get_center())
	assert(pc.page=="Hiring" and button("SignContract").text.contains("Hire"))
	assert(has_label("NPC staff is off") and has_label("Wave") and has_label("+2 dexterity"))
	labels_fit()
	await click(button("Offer_third").get_global_rect().get_center())
	assert(button("SignContract").disabled and pc.status.text.contains("treasury"))
	assert(has_label("Grace under pressure") and has_label("+4 charisma"))
	assert(has_label("extra point from failure penalties"))
	labels_fit()
	var count:=desk.sent.size()
	await click(button("Seat_host-busser_1").get_global_rect().get_center())
	await click(button("SignContract").get_global_rect().get_center())
	assert(button("SignContract").text.contains("Confirm") and pc.pending)
	pc.close()
	assert(not pc.pending and not button("SignContract").text.contains("Confirm"))
	button("SignContract").pressed.emit()
	button("SignContract").pressed.emit()
	button("SignContract").pressed.emit()
	assert(pc.busy and desk.sent.size()==count+1)
	assert(desk.sent.back()=={"restaurantId":"house","action":"hireEmployee","roleId":"host-busser",
		"slotIndex":1,"revision":"","candidateId":"first","feeCents":180000})
	data=data.duplicate(true)
	data.hiring.slots[1].merge({"employee":data.hiring.candidates.pop_front(),"revision":"contract","thisShift":null},true)
	data.summary.treasuryCents=20000
	desk.respond.call(true,data,200)
	assert(pc.status.text.contains("next shift") and desk.bootstrap.ownedRestaurants[0].treasuryCents==20000)
	assert(has_label("Relief staff") and button("SignContract").text.contains("Dismiss"))
	button("Offer_second").pressed.emit()
	assert(button("SignContract").text.contains("Replace") and button("SignContract").disabled)
	labels_fit()
	button("Seat_server_0").pressed.emit()
	assert(has_label("Match available"))
	button("Seat_host-busser_1").pressed.emit()
	button("SignContract").pressed.emit()
	button("SignContract").pressed.emit()
	assert(desk.sent.back()=={"restaurantId":"house","action":"dismissEmployee","roleId":"host-busser",
		"slotIndex":1,"revision":"contract"})
	desk.respond.call(false,{"error":{"message":"Contract changed."}},409)
	assert(pc.busy and desk.sent.back().action=="view")
	data=data.duplicate(true)
	data.hiring.canEdit=false
	data.owner=false
	data.permissions=[]
	desk.respond.call(true,data,200)
	assert(not pc.pending and pc.status.text.contains("changed") and button("SignContract").disabled)
	button("Offer_second").pressed.emit()
	assert(button("SignContract").disabled and pc.status.text.contains("Purchasing"))
	await refresh({"unlocked":false,"configured":true,"owner":false,"name":"House"})
	assert(not pc.frame.has_node("PageHiring") and not button("SignContract"))
	pc.close()
	desk.queue_free()
	for n in 3:await process_frame
	print("PASS office hiring, stats, fees, cancellation, stale contracts and permissions")
	quit()
