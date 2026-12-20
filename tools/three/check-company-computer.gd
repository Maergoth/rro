extends "check-office-sections.gd"
## Offline office API, real company computer and controls. No running server required.

func monthly() -> HSlider:
	return pc.body.get_node("Budget/Monthly")

func save() -> Button:
	return pc.body.get_node("SaveAdvertising")

func due() -> String:
	return pc.body.get_node("DueNow").text

func run() -> void:
	create_timer(12.).timeout.connect(quit.bind(1))
	root.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.bootstrap.ownedRestaurants=[{"id":"house","treasuryCents":0}]
	Office.open(desk)
	pc=desk.menu_window
	desk.respond.call(true,data,200)
	assert(not pc.frame.has_node("PageAdvertising"))
	data.wages={"canEdit":true,"locked":false,"minCents":1000,"maxCents":3000,
		"rates":{"host-busser":1500,"server":1500,"cook":2000,"dishwasher":1500,"manager":2500,"chef":2300}}
	data.advertising={"monthlyCents":0,"activeCents":0,"maximumCents":150000,"stepCents":5000,
		"boostPercent":0,"canEdit":true,"revision":"one","remainingFraction":.25,
		"renewAt":1798761600000,"paused":false}
	data.summary.treasuryCents=50000
	data=JSON.parse_string(JSON.stringify(data))
	await refresh(data)
	assert(pc.frame.get_node("PageAccess").get_rect().end.y<693)
	await click(pc.frame.get_node("PageCrew").get_global_rect().get_center())
	var wage:=pc.body.get_node("Rateserver") as HSlider
	assert(wage.value==1500 and wage.step==1 and wage.editable)
	wage.value=1850
	assert(pc.body.find_children("*","Label",true,false).any(func(row):return row.text=="$18.50 / hr"))
	await click(pc.frame.get_node("PageAdvertising").get_global_rect().get_center())
	assert(pc.page=="Advertising" and pc.body.find_children("*","HSlider",true,false).size()==1)
	assert(monthly().editable and monthly().value==0 and monthly().step==5000 and monthly().max_value==150000)
	assert(save().disabled and due()=="$0")
	var count:=desk.sent.size()
	var badge:=pc.body.find_child("CustomerDraw",true,false) as Label
	var last:=badge.text
	for step in range(1,31):
		monthly().value=step*5000
		assert(last!=badge.text)
		last=badge.text
	assert(badge.text=="+30.0% customer draw" and due()=="$375")
	assert(pc.body.find_children("*","Label",true,false).any(func(row):return row.text.contains("2027-01-01 UTC")))
	assert(desk.sent.size()==count and not save().disabled)
	await click(save().get_global_rect().get_center())
	assert(save().text.contains("Confirm") and save().text.contains("$375"))
	monthly().value=50000
	assert(due()=="$125" and badge.text=="+20.0% customer draw" and not pc.pending)
	save().pressed.emit()
	pc.close()
	assert(not pc.pending and save().text=="Save budget" and desk.sent.size()==count)
	save().pressed.emit()
	save().pressed.emit()
	save().pressed.emit()
	assert(desk.sent.size()==count+1 and pc.busy and not monthly().editable)
	assert(desk.sent.back()=={"restaurantId":"house","action":"setAdvertising","monthlyCents":50000,"revision":"one"})
	data=data.duplicate(true)
	data.advertising.merge({"activeCents":50000,"monthlyCents":50000,"revision":"two","boostPercent":20.},true)
	data.summary.treasuryCents=37500
	desk.respond.call(true,data,200)
	assert(not pc.busy and monthly().value==50000 and save().disabled and desk.bootstrap.ownedRestaurants[0].treasuryCents==37500)
	monthly().value=0
	assert(due()=="$0" and pc.body.get_node("NextRenewal").text=="Off")
	save().pressed.emit()
	assert(pc.busy and desk.sent.back().monthlyCents==0)
	desk.respond.call(false,{"error":{"message":"Budget changed."}},409)
	assert(pc.busy and desk.sent.back().action=="view")
	data=data.duplicate(true)
	data.owner=false
	data.permissions=["purchasing"]
	data.summary.treasuryCents=2000
	data.advertising.merge({"activeCents":5000,"monthlyCents":5000,"revision":"three","boostPercent":3.6,"remainingFraction":1./3.},true)
	desk.respond.call(true,data,200)
	assert(monthly().editable and pc.status.text.contains("Review") and not pc.pending)
	monthly().value=150000
	assert(save().disabled and pc.status.text.contains("treasury"))
	monthly().value=10000
	assert(due()=="$16.66" and not save().disabled)
	save().pressed.emit()
	save().pressed.emit()
	desk.respond.call(false,{},503)
	assert(monthly().editable and monthly().value==10000 and not pc.pending and not save().disabled)
	assert(pc.status.text.contains("Try again"))
	save().pressed.emit()
	save().pressed.emit()
	assert(desk.sent.back().revision=="three")
	desk.respond.call(false,{"error":{"message":"Insufficient treasury funds."}},409)
	assert(pc.busy and desk.sent.back().action=="view")
	desk.respond.call(true,data,200)
	assert(not pc.busy and monthly().editable and pc.status.text.contains("Insufficient") and not pc.pending)
	data=data.duplicate(true)
	data.advertising.merge({"paused":true,"activeCents":0,"boostPercent":0,"remainingFraction":.000001},true)
	await refresh(data)
	assert(save().text=="Resume advertising" and not save().disabled and due()=="$0.01")
	save().pressed.emit()
	assert(pc.pending and not pc.busy)
	save().pressed.emit()
	assert(desk.sent.back().monthlyCents==5000)
	data=data.duplicate(true)
	data.advertising.merge({"paused":false,"activeCents":5000,"boostPercent":3.6},true)
	desk.respond.call(true,data,200)
	assert(save().disabled and due()=="$0")
	data=data.duplicate(true)
	data.permissions=[]
	data.advertising.canEdit=false
	await refresh(data)
	assert(not monthly().editable and not save().visible and pc.status.text.contains("View only"))
	count=desk.sent.size()
	save().pressed.emit()
	assert(desk.sent.size()==count)
	data=data.duplicate(true)
	data.erase("advertising")
	await refresh(data)
	assert(pc.page=="Overview" and not pc.frame.has_node("PageAdvertising"))
	pc.close()
	print("PASS advertising slider, estimates, confirmation, stale plans, treasury, paused renewal and staff access")
	quit()
