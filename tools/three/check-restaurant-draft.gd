extends SceneTree
## Headless checks for the exact edit adapter used by the site editor.
const Draft=preload("res://scripts/restaurant_draft.gd")
var draft:=Draft.new()
var failures:=PackedStringArray()

func check(ok:bool,message:String) -> void:
	if not ok:failures.append(message)

func wall(x:int,y:int,edge:String,kind:="solid",style:="paint") -> Dictionary:
	return {"x":x,"y":y,"edge":edge,"openingType":kind,"wallStyleId":style,"rotation":Draft.EDGES.find(edge)*90}

func fixture() -> Dictionary:
	var cells:=[]
	for y in 7:
		for x in 8:
			cells.append({"x":x,"y":y,"surfaceId":"oak","walkable":true,
				"roomTag":"janitor" if x==7 and y==6 else "dining"})
	return {"width":8,"height":7,"draftVersion":"plan-7","treasuryCents":1800,"objectLimit":4,
		"entrance":{"x":.5,"y":.5,"edge":"north"},"cells":cells,"floorTypes":{"oak":"dining","tile":"kitchen"},
		"connections":[{"x":3,"y":1,"edge":"east","nx":4,"ny":1}],
		"walls":[wall(0,0,"north","door"),wall(3,1,"east","service-door"),wall(4,3,"west"),wall(7,5,"south")],
		"objects":[{"id":"saved","definitionId":"bench","width":2,"height":1,"x":1.,"y":3.,
			"rotation":0.,"rank":1,"wear":30,"state":"operational","costCents":1000}],
		"equipmentShop":{"monthlyCents":40,"offers":[
			{"offerId":"bench@1","definitionId":"bench","rank":1,"stock":null,"width":2,"height":1,"costCents":1000,"upkeepCents":40},
			{"offerId":"bench@8.4","definitionId":"bench","rank":8,"stock":1,"width":2,"height":2,"costCents":1500,"upkeepCents":60},
			{"offerId":"bench@10","definitionId":"bench","rank":10,"stock":1,"owned":1,"width":2,"height":1,"costCents":0}]}}

func floors() -> void:
	var area:={"area":{"x":5,"y":5,"width":3,"height":2},"surfaceId":"tile"}
	check(draft.quote("floor",area)=={"issue":"","cost":600} and not draft.can_undo(),"Quote mutated history")
	check(not draft.stage("floor",area) and draft.cost==600 and draft.plan.treasuryCents==1200,"Rectangle charge")
	check(draft.plan.cells[-1].roomTag=="janitor" and draft.plan.cells[-2].roomTag=="kitchen","Floor use tags")
	var delta:={"cells":[{"x":5,"y":5},{"x":6,"y":6},{"x":5,"y":5}],"surfaceId":"oak"}
	check(draft.quote("floor",delta).cost==-200,"Repaint credit")
	check(not draft.stage("floor",delta) and draft.payload().cells.size()==4 and draft.cost==400,"Sparse deduplication")
	check(draft.stage("floor",delta)!="" and draft.cost==400,"No-op changed state")
	draft.undo()
	check(draft.cost==600 and draft.can_redo(),"Undo floor")
	check(draft.stage("floor",{"surfaceId":"tile","cells":[{"x":0,"y":2},{"x":8,"y":2}]})!="" and draft.can_redo(),"Partial floor after rejection")
	draft.redo()
	check(not draft.stage("floor",area.merged({"surfaceId":"oak"},true)) and not draft.dirty() and draft.cost==0,"Reverting floors")
	draft.discard()

func walls() -> void:
	check(draft.stage("wall",wall(0,0,"north"))!="","Last entry")
	check(draft.stage("wall",wall(3,1,"east","erase"))!="","Connecting door")
	check(draft.stage("wall",wall(7,5,"south"))!="","Janitor boundary")
	var room:={"walls":[wall(7,5,"south","solid","brick"),wall(4,3,"west","solid","brick")]}
	check(not draft.stage("wall",room) and draft.cost==50 and draft.payload().walls.size()==1,"Paint around fixed cubicles")
	draft.undo()
	check(draft.stage("wall",wall(1,3,"east"))!="","Wall through a bench")
	check(draft.stage("wall",wall(2,3,"east","door"))!="","Door under a bench")
	check(not draft.stage("wall",wall(3,3,"east","erase")),"Erase from opposite side")
	var removed:Dictionary=draft.payload().walls[0]
	check(removed.x==4 and removed.edge=="west" and removed.openingType=="erase" and draft.cost==0 and draft.dirty(),"Erase payload")
	check(not draft.stage("wall",wall(3,3,"east")) and not draft.dirty(),"Restored original side")
	check(not draft.stage("wall",wall(1,4,"south").merged({"length":3})) and draft.cost==90,"Wall line")
	var changes:={"walls":[wall(1,5,"north","erase"),wall(2,4,"south","window","brick")]}
	check(draft.quote("wall",changes).cost==-10 and not draft.stage("wall",changes) and draft.cost==80,"Mixed wall edits")
	check(not draft.stage("wall",{"walls":[wall(0,0,"north"),wall(2,0,"north","door")]}) and draft.plan.entrance.x==2.5,"Relocated exterior door")
	draft.discard()

func furniture() -> void:
	var move:={"id":"saved","x":5,"y":3,"rotation":90}
	check(not draft.stage("move",move) and draft.cost==0 and draft.payload().objects[0].objectId=="saved","Move issued once")
	check(not draft.stage("move",{"id":"saved","x":1,"y":3,"rotation":0}) and not draft.dirty(),"Move reverted")
	var buy:={"definitionId":"bench","x":5,"y":3,"rotation":0,"rank":8,"offerId":"bench@8.4"}
	check(draft.stage("place",buy.merged({"offerId":"stale"},true))!="","Stale offer")
	check(draft.stage("place",buy.merged({"x":1},true))!="","Overlapping purchase")
	check(not draft.stage("place",buy) and draft.cost==1500,"Ranked purchase")
	var id:String=draft.plan.objects[-1].id
	check(draft.plan.equipmentShop.offers[1].stock==0 and draft.plan.equipmentShop.monthlyCents==100,"Projected stock")
	check(draft.stage("place",buy.merged({"y":1},true))!="" and draft.sale_value(id)==1500,"Sold-out offer")
	check(draft.stage("place",{"definitionId":"bench","x":5,"y":1,"rotation":0})!="" and draft.cost==1500,"Overdraft")
	check(not draft.stage("move",{"id":id,"x":5,"y":1,"rotation":90}),"Move purchased item")
	var body:=draft.payload()
	check(body.draftVersion=="plan-7" and body.objects==[buy.merged({"action":"place","y":1,"rotation":90},true)],"Collapsed purchase payload")
	check(not draft.stage("sell",{"id":id}) and not draft.dirty() and draft.plan.equipmentShop.offers[1].stock==1,"Cancelled purchase")
	draft.undo()
	check(draft.plan.objects[-1].id==id and draft.cost==1500,"Undo purchase cancellation")
	check(not draft.stage("sell",{"id":"saved"}) and draft.cost==1180 and not draft.can_redo(),"Sale credit and history branch")
	check(draft.payload().objects[1]=={"action":"sell","objectId":"saved"},"Sale payload")
	draft.discard()
	check(not draft.stage("place",buy.merged({"offerId":"bench@10","rank":10},true)) and draft.dirty() and draft.cost==0,"Reward purchase")
	check(draft.plan.equipmentShop.offers[2].owned==0,"Reward availability")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	var original:=fixture()
	draft.setup(original,{"bench":{"width":2,"height":1,"costCents":1000,"upkeepCents":40}},
		{"oak":{"costCents":80},"tile":{"costCents":100},"paint":{"costCents":30},"brick":{"costCents":50}})
	floors()
	walls()
	furniture()
	draft.discard()
	check(original==fixture() and draft.plan==original and not draft.can_undo() and not draft.can_redo(),"Discard or saved layout mutated")
	print("Restaurant draft, brush edits, stock and treasury ",failures)
	quit(int(not failures.is_empty()))
