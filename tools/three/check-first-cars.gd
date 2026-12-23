extends "check-commute-street.gd"
## Exercise the actual lot controls without charging anyone. The roster
## integration check additionally runs them against the live HTTP server.
const Picker=preload("res://scripts/starting_car.gd")
const Draft=preload("res://scripts/character_draft.gd")
const Lot=preload("res://scripts/dealer_lot.gd")
var bootstrap:Dictionary
var api
var character_draft:Draft
var calls:Array=[]
var reply:Callable
var picker:Picker
var home_picker:Control
var shop:={"id":"car-shop","kind":"dealer","name":"Car shop","accessible":true,
	"x":220,"z":250,"facing":-1,"mine":false}

func post_json(path:String,body:Dictionary,done:Callable) -> void:
	if path=="/v1/commute":
		var data:=fixture(15.)
		data.places=[shop]
		data.origin=shop
		data.vehicle="" if bootstrap.character.startingCar.pending else "bike"
		for chunk in data.chunks:
			chunk.buildings=chunk.buildings.filter(func(item):return not (item.x in [210,230] and item.z in [250,270]))
		done.call(true,data,200)
		return
	calls.append(body)
	reply=done

func choose_starting_home() -> void:
	home_picker=Control.new()
	picker.add_child(home_picker)

func pick(cash:int,choices:Array) -> void:
	var fee:=100000 if cash==17_999 else 0
	bootstrap={"character":{"name":"Sam","appearance":{},"draftRevision":"sample","cashCents":cash+fee,"creationFeeCents":fee,
		"startingCar":{"pending":not choices.is_empty(),"choices":choices}},"inventory":{"cashCents":cash+fee}}
	character_draft=Draft.new(self)
	picker=Picker.new()
	root.add_child(picker)
	picker.setup(self)
	var timeout:=Time.get_ticks_msec()+5000
	while not picker.street:
		if Time.get_ticks_msec()>=timeout:
			push_error("Motor Row did not finish loading")
			quit(1)
			return
		await process_frame
	picker.street.set_process(false)
	picker.street.build_more(60)
	var d=picker.street.dealer
	check(d.ledger.cash==cash,"Reserve any unpaid creation fee once")
	var until:=Time.get_ticks_msec()+3500
	while d.lot().built.size()<12 and Time.get_ticks_msec()<until:
		d.stream()
		await process_frame
	check(d.lot().built.size()==12,"Load all models")

func run() -> void:
	api=self
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var payload:=JSON.new()
	if payload.parse(OS.get_environment("RRO_FIRST_CARS"))!=OK or not payload.data is Array or payload.data.size()!=6:
		push_error("Run node tools/three/check-commute-live.mjs to generate six real first-car offers.")
		quit(1)
		return
	var choices:Array=payload.data
	for cash in [40_000,17_999,3_999,0]:
		calls.clear()
		await pick(cash,choices if cash else [])
		if not picker.street:return
		var b=picker.street
		var d=b.dealer
		check(not d.menu_open() and b.walkable(b.position_2d),"Start on foot")
		if cash:
			await shot("first-arrival")
			for i in 6:
				check(d.offer(i).key==choices[i].sku and d.offer(i).priceCents==choices[i].priceCents,"Display offer "+str(i))
			press(b,KEY_TAB)
			check(d.sheet and not d.sheet.inspecting and not calls,"Directory, no garage calls")
			await shot("first-directory")
			d.sheet.buttons.bay0.pressed.emit()
			d.sheet.buttons.locate.pressed.emit()
			check(d.target==0,"Guide to first bay")
			var pt:Vector2=d.entrance+Lot.location(0)
			b.position_2d=pt-Vector2(3.7,0.)
			d.face(pt,-.16)
			press(b,KEY_E)
			check(d.sheet.inspecting and not d.sheet.buttons.buy.disabled,"Inspect payment options at any balance")
			check(not d.sheet.buttons.has("trim2"),"Only the held offer can be bought")
			await shot("first-inspect")
			d.sheet.buttons.seat.pressed.emit()
			check(d.seated and not home_picker,"Preview does not open the map")
			press(b,KEY_ESCAPE)
			check(b.exit_motion!=null and not b.veil.visible,"Walk out of the display car")
			if b.arrival:b.arrival.custom_step(2.)
			d.sheet.buttons.buy.pressed.emit()
			check(not d.sheet.loan and d.sheet.buttons.confirm.disabled==(cash<40_000),"Cash is default")
			check(not d.sheet.buttons.has("trade"),"A first car has no trade")
			d.sheet.buttons.loan.pressed.emit()
			check(d.sheet.buttons.confirm.disabled==(cash<4_000),"Validate down payment")
			if cash==40_000:
				d.sheet.buttons.cash.pressed.emit()
				d.sheet.buttons.confirm.pressed.emit()
				check(calls.size()==1 and calls[0].sku==choices[0].sku and calls[0].financing=="cash","Cash purchase")
				reply.call(false,{"error":{"message":"Balance changed"}},409)
				check(not d.sheet.confirming and d.error=="Balance changed" and b.bicycle,"Failure preserves the bike")
				d.sheet.buttons.buy.pressed.emit()
				d.sheet.buttons.confirm.pressed.emit()
			elif cash==17_999:
				await shot("first-loan")
				d.sheet.buttons.confirm.pressed.emit()
				check(calls.size()==1 and calls[0].financing=="loan" and calls[0].sku==choices[0].sku,"Loan purchase")
				check(calls[0].priceCents==40_000 and calls[0].monthlyCents==choices[0].monthlyCents,"Original quote")
				check(calls[0].enterWorld and calls[0].revision=="sample" and not calls[0].has("tradeSku"),"Starter revision")
			else:
				d.sheet.buttons.cancel.pressed.emit()
				check(not d.sheet.loan and not calls,"Cancel clears financing")
				press(b,KEY_ESCAPE)
				press(b,KEY_B)
				await shot("first-bike")
				b.focused=true
				press(b,KEY_ESCAPE)
				check(not calls,"Cancel bike")
				if not d.sheet.buttons.has("bike"):
					print("Unexpected menu ",d.sheet.inspecting," ",d.sheet.bike_choice," ",d.sheet.buttons.keys()," ",d.pending)
					quit(1)
					return
				d.sheet.buttons.bike.pressed.emit()
				d.sheet.buttons.take.pressed.emit()
				check(calls.size()==1 and calls[0].bike and not calls[0].has("financing"),"Free bike")
			var left:int=cash-(40_000 if cash==40_000 else 4_000 if cash==17_999 else 0)
			reply.call(true,bootstrap.character.merged({"startingCar":{"pending":false,"choices":[]},"movingIn":true,"cashCents":left,"creationFeeCents":0},true),200)
			check(not d.menu_open() and not d.offers and b.bicycle==(cash<4_000),"Collected first vehicle")
			if not b.bicycle:check(b.exterior_model.get_meta("paint_seed",0)==choices[0].paintSeed,"First car keeps the quoted color")
			check(character_draft.wallet.cashCents==left and bootstrap.inventory.cashCents==left,"Carry housing balance")
		b.position_2d=b.exit_point()
		b.nearest()
		press(b,KEY_E)
		await finish_boarding(b)
		check(b.choosing and b.driving and home_picker!=null,"Atlas only on boarding")
		picker.step_out()
		check(not b.choosing and not b.driving and b.walkable(b.position_2d),"Step out")
		picker.free()
		await process_frame
	print("First dealership errors ",errors)
	quit(1 if errors else 0)
