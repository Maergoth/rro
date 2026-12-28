extends Control
## Homes share the account wallet. Residents share the bonuses at their chosen home.
const UI=preload("res://scripts/atlas_ui.gd")
const Art=preload("res://scripts/housing_art.gd")
const Parcels=preload("res://scripts/parcel_picker.gd")
const Realty=preload("res://scripts/street_realty.gd")
const Builder=preload("res://scripts/home_builder.gd")
const Finance=preload("res://scripts/home_finance.gd")
const Visits=preload("res://scripts/home_visits.gd")
const Backdrop=preload("res://scripts/career_sky.gd")
const PATH:="/v1/housing"
const WHITE=Color("fbfeff")
const INK=Color("103957")
const SEA=Color("007c80")
const MID=Color("466d81")
const PALE=Color("eaf6fa")
const MINT=Color("d7f7ee")
const LIME=Color("beef69")
const GOLD=Color("ffe3a1")
const CORAL=Color("ad402c")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT=HORIZONTAL_ALIGNMENT_RIGHT

signal closed(refresh:bool)
signal route_requested(place:Dictionary,region:String)
signal tour_requested(data:Dictionary)
var ui
var game
var region_id:String
var state:Dictionary={}
var selected:=""
var tab:="market"
var page:Control
var details:Panel
var prompt:Control
var status:Label
var controls:Dictionary={}
var rows:Dictionary={}
var parcel:Dictionary={}
var quoted:Array=[]
var picker:Parcels
var comparison_list:ScrollContainer
var builder
var arriving_street
var frontage
var busy:=false
var changed:=false
var previous:Dictionary={}
var loading:=false
var area:=""
var address:=""
var visits:Visits
var returning_to_visits:=false
var arrived_from_street:=false
var spawning_at_bed:=false
var show_directory:=false
var remote_shop:=false
var street_offer:Dictionary={}
var unit_floor:=0
const PROPERTY_TYPES:={"all":"All","studio":"Flats","house":"Houses","plot":"Land"}
var property_filter:="all"

func setup(host,region:String,crossing:Dictionary={}) -> void:
	ui=host
	game=ui.game
	region_id=region
	var sky:=Backdrop.new()
	sky.soft=true
	UI.place(self,sky,Rect2(0,0,1600,900))
	controls.back=UI.back_button(self,Rect2(40,32,136,56),back)
	status=ui.label(self,Rect2(45,823,1510,67),"",18,INK,750,CENTER)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	game.status_label=status
	if crossing:
		arrived_from_street=true
		arriving_street=crossing.street
		joined(true,crossing.session,200,false,crossing.session.ownerId,crossing.view)
		return
	refresh()

func back() -> void:
	if busy:return
	if is_instance_valid(picker):
		picker.back()
	elif is_instance_valid(visits):
		visits.back()
	elif is_instance_valid(builder):
		builder.back()
	elif is_instance_valid(prompt):
		prompt.hide()
		prompt.queue_free()
		prompt=null
		page.show()
		controls.back.grab_focus()
	elif not loading and tab!="market":
		show_page("market")
	elif not loading and previous:
		return_to_listing()
	else:
		if changed:
			busy=true
			controls.back.disabled=true
			page.hide()
			status.text="Updating your career…"
		closed.emit(changed)

func new_page() -> void:
	if is_instance_valid(page):
		page.hide()
		page.queue_free()
	page=Control.new()
	page.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(self,page,Rect2(0,0,1600,900))
	controls={"back":controls.back}
	rows.clear()

func refresh(message:="") -> void:
	parcel={}
	quoted=[]
	new_page()
	loading=true
	status.text="Loading homes…"
	game.api.get_json(query(),loaded.bind(message))

func query() -> String:
	var url:=PATH+"?regionId="+region_id.uri_encode()
	if street_offer:return url+"&lot=%d&shape=%s"%[street_offer.lot,street_offer.shape]
	return url+"&city=true"

func city_market() -> bool:
	return street_offer.is_empty()

func listing_key(entry:Dictionary) -> String:
	if state.has("cityListings") and not entry.has("listingId"):return entry.parcel.id
	return entry.id

func comparisons() -> Array:
	if state.has("cityListings"):
		var choices:Array=state.cityListings.duplicate()
		if state.home and state.home.tenure!="family" and state.home.regionId==region_id:
			choices.push_front(state.home)
		if property_filter!="all":
			choices=choices.filter(func(p):return property_kind(p)==property_filter)
		return choices
	return quoted if quoted else state.listings

static func property_kind(listing:Dictionary) -> String:
	var id:String=listing.get("listingId",listing.get("id",""))
	if id in ["studio","loft"]:return "studio"
	return "plot" if id=="plot" else "house"

func choose_type(next:String) -> void:
	if loading or busy or next==property_filter:return
	property_filter=next
	selected=""
	show_page("market")

func loaded(ok:bool,result:Dictionary,_code:int,message:String) -> void:
	if not is_inside_tree() or busy:return
	loading=false
	if not ok or not result.get("listings"):
		if is_instance_valid(arriving_street):arriving_street.queue_free()
		status.text=result.get("error",{}).get("message","No homes are available here right now.")
		controls.retry=ui.button(page,Rect2(665,423,270,64),"Retry",refresh,LIME)
		return
	var prior=game.bootstrap.get("housing")
	if result.has("wardrobe") and game.bootstrap.character.has("styleShop"):
		game.bootstrap.character.styleShop.wardrobe=result.wardrobe
	changed=changed or result.cashCents!=game.bootstrap.character.cashCents or (result.home==null)!=(prior==null)
	if result.home and prior:
		changed=changed or result.home.regionId!=prior.regionId or result.home.name!=prior.name or result.home.tenure!=prior.tenure
	state=result
	parcel={}
	quoted=[]
	area=state.get("area","suburb")
	if street_offer:
		if not state.get("streetParcel"):
			status.text="This district needs a newer server to show street listings."
			return
		parcel=state.streetParcel
		if street_offer.get("revision") and street_offer.revision!=parcel.get("revision"):
			status.text="This street has changed. Check the sale sign for the latest listing."
			return
		selected=parcel.get("sharedModel",street_offer.listingId)
		unit_floor=0
		if parcel.get("availableUnits",[]):
			unit_floor=int(parcel.availableUnits.front())
			for floor_number in parcel.availableUnits:
				if int(floor_number)==int(street_offer.get("apartmentFloor",0)):unit_floor=int(floor_number)
	if address:
		var owner_id:=address
		address=""
		enter(false,owner_id)
		return
	if previous and not state.home:
		return_to_listing()
		return
	show_page(tab)
	status.text=message if message else str(state.get("notice",""))
	if show_directory:
		show_directory=false
		open_visits()

func cash(cents:float) -> String:
	return ui.money(cents).trim_suffix(".00")

func line(parent:Control,area:Rect2,caption:String,pt:=18,color:=MID) -> Label:
	var label:Label=ui.label(parent,area,caption,pt,color,610)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return label

func show_page(section:String) -> void:
	new_page()
	tab=section
	status.text=""
	var title:String="For sale" if street_offer else "Homes in "+state.listings[0].regionName
	if tab=="storage":title="Furniture storage"
	if tab=="activity":title="Housing activity"
	ui.label(page,Rect2(198,22,486,74),title,32,WHITE,880)
	var funds:Panel=ui.panel(page,Rect2(1234,28,326,64),INK,32)
	ui.label(funds,Rect2(21,6,113,52),"Shared cash",17,Color("b5e5ed"),710)
	ui.label(funds,Rect2(125,6,178,52),cash(state.cashCents),22,WHITE,830,RIGHT)
	if tab=="market":
		var invites:int=game.bootstrap.get("homeInvites",0)
		if not remote_shop:controls.visits=ui.button(page,Rect2(690,32,151,56),"      Visits"+("  %d"%invites if invites else ""),open_visits,GOLD if invites else WHITE,INK,18,"crew")
		controls.storage=ui.button(page,Rect2(855,32,194,56),"      Storage   %d"%state.inventory.size(),show_page.bind("storage"),WHITE,INK,18,"bag")
		controls.activity=ui.button(page,Rect2(1064,32,152,56),"      Activity",show_page.bind("activity"),WHITE,INK,18,"clock")
		comparison()
	else:ledger()

func comparison() -> void:
	var pad:Panel=ui.panel(page,Rect2(39,115,810,704),WHITE,38,true)
	ui.label(pad,Rect2(30,12,746,62),parcel.address if street_offer else "Compare homes",25,INK,860)
	controls.types={}
	var start:=245
	for id in ([] if street_offer else PROPERTY_TYPES.keys()):
		var width:=92 if id=="house" else 75
		var button:Button=ui.button(pad,Rect2(start,19,width,47),PROPERTY_TYPES[id],choose_type.bind(id),INK if property_filter==id else PALE,WHITE if property_filter==id else MID,17)
		controls.types[id]=button
		start+=7+width
	if not street_offer and state.home and state.home.tenure!="family":
		controls.mine=ui.button(pad,Rect2(595,19,187,47),"      My home",my_home,MINT,SEA,18,"home")
		controls.mine.tooltip_text=state.home.name+"   ·   "+state.home.get("address",state.home.regionName)
		if selected.is_empty() and state.home.regionId==region_id:selected=state.home.listingId
	elif not street_offer and state.get("familyRate"):
		controls.family=ui.button(pad,Rect2(595,19,187,47),"Live with family",review.bind("family",state.listings[0]),MINT,SEA,18)
	if street_offer:
		ui.label(pad,Rect2(28,75,748,56),"%s    ·    %.2f acres    ·    %s"%[parcel.name,parcel.acres,street_offer.title],19,SEA,780)
	elif state.has("cityListings"):
		ui.label(pad,Rect2(28,75,748,56),"Nearest available addresses by size    ·    See all listings in Maps",17,SEA,780)
	elif state.get("parcelSizes",[]):
		var title:="Change lot    ·    "+Parcels.caption(parcel) if parcel else "Choose a vacant lot & size    ·    Standard lot prices shown"
		controls.parcel=ui.button(pad,Rect2(22,80,766,50),title,open_lots,MINT if parcel else GOLD,INK,18)
	for col in [["Home",37,208],["Rent / week",357,118],["Buy",478,143],["Bonus slots",629,118]]:
		ui.label(pad,Rect2(col[1],138,col[2],30),col[0],16,MID,730,HORIZONTAL_ALIGNMENT_LEFT if col[0]=="Home" else CENTER)
	comparison_list=ScrollContainer.new()
	comparison_list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	comparison_list.follow_focus=true
	UI.place(pad,comparison_list,Rect2(22,177,781,503))
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",8)
	comparison_list.add_child(stack)
	var choices:=comparisons()
	if not choices:
		ui.label(pad,Rect2(30,234,746,64),"No matching addresses available in this region.",20,MID,700,CENTER)
		return
	for entry in choices:
		var listing:Dictionary=state.home if is_home(entry) else entry
		var row:Button=ui.button(stack,Rect2(),"",select.bind(listing),PALE,INK,17,"",20)
		row.custom_minimum_size=Vector2(758,88)
		rows[listing_key(listing)]=row
		Art.place(row,Rect2(4,5,115,78),art_listing(listing))
		ui.label(row,Rect2(122,9,211,36),listing.name,20,INK,850)
		var detail:="%d × %d tiles"%[listing.width,listing.height]
		if is_home(listing):detail+="   ·   "+("Owned" if state.home.tenure=="own" else "Renting")
		elif state.has("cityListings"):detail=listing.parcel.name
		elif listing.id=="plot":detail+="   ·   Land"
		elif listing.get("floorCount",1)>1:detail+="   ·   %d floors"%listing.floorCount
		ui.label(row,Rect2(122,44,220,32),detail,16,SEA,730)
		ui.label(row,Rect2(335,0,118,88),cash(listing.rentCents) if listing.rentCents else "Buy only",18,MID,690,CENTER)
		ui.label(row,Rect2(456,0,143,88),cash(listing.priceCents),19,INK,800,CENTER)
		ui.label(row,Rect2(607,0,118,88),"%d / type"%listing.bonusSlots,17,SEA,790,CENTER)
		UI.mark(row,"check",726,32,24,SEA)
	if selected not in rows:selected=listing_key(choices[0])
	comparison_selection()
	comparison_list.ensure_control_visible.call_deferred(rows[selected])

func open_lots() -> void:
	if busy or loading or street_offer or is_instance_valid(picker):return
	page.hide()
	controls.back.hide()
	status.hide()
	picker=Parcels.new()
	UI.place(self,picker,Rect2(0,0,1600,900))
	picker.closed.connect(lot_chosen)
	picker.setup(game.api,region_id,state.listings[0].regionName,area,state.parcelSizes,selected,"market",parcel)

func lot_chosen(next:Dictionary,_listings:Array) -> void:
	var columns:=int(picker.data.cols) if next else 0
	picker=null
	page.show()
	status.show()
	controls.back.show()
	controls.parcel.grab_focus()
	if not next:return
	var place:=Realty.pin(next,selected,columns)
	if remote_shop:
		route_requested.emit(place,region_id)
	else:
		game.phone_services.plan(place,region_id)
		game.step_outside("",region_id)

func my_home() -> void:
	var reset:=not parcel.is_empty() or property_filter!="all"
	property_filter="all"
	parcel={}
	quoted=[]
	if state.home.regionId!=region_id or state.home.get("area","suburb")!=area:
		previous={"regionId":region_id,"listing":selected,"area":area}
		selected=state.home.listingId
		region_id=state.home.regionId
		area=state.home.get("area","suburb")
		refresh()
	else:
		selected=state.home.listingId
		if reset:show_page("market")
		else:comparison_selection()

func return_to_listing() -> void:
	region_id=previous.regionId
	area=previous.area
	selected=previous.listing
	previous={}
	refresh()

func comparison_selection() -> void:
	for listing in comparisons():
		if listing_key(listing)==selected:select(state.home if is_home(listing) else listing)

func is_home(listing:Dictionary) -> bool:
	if state.has("cityListings"):return listing.has("listingId")
	return not parcel and state.home and state.home.listingId==listing.id and state.home.regionId==listing.regionId and state.home.get("area","suburb")==area

func art_listing(listing:Dictionary) -> Dictionary:
	if not street_offer or not parcel.get("tower"):return listing
	return listing.merged({"parcel":parcel},true)

func select(listing:Dictionary) -> void:
	selected=listing_key(listing)
	for key in rows:
		var on:bool=key==selected
		UI.skin(rows[key],MINT if on else PALE,SEA if on else Color.TRANSPARENT,Color("c5f0ed"),20)
		rows[key].get_child(-1).visible=on
	if is_instance_valid(details):
		details.hide()
		details.queue_free()
	for key in ["rent","buy","loan","pay-off","sell","leave","build","visit","manage","tour","route","unit","previous_unit"]:controls.erase(key)
	details=ui.panel(page,Rect2(872,115,689,704),WHITE,38,true)
	var active:=is_home(listing)
	if controls.has("mine"):controls.mine.visible=not active
	var scene:Panel=ui.panel(details,Rect2(22,21,645,218),MINT if active else PALE,27)
	Art.place(scene,Rect2(347,12,286,194),art_listing(listing))
	var badge:String=listing.regionName.to_upper()
	if active:badge="YOUR RENTAL" if state.home.tenure=="rent" else "YOUR HOME"
	if active and state.home.has("apartmentFloor"):badge+="   ·   UNIT %d01"%(int(state.home.apartmentFloor)+1)
	ui.label(scene,Rect2(23,17,335,31),badge,15,SEA,880)
	ui.label(scene,Rect2(22,47,329,50),listing.name,30,INK,860)
	var description:String=listing.description
	if active and state.home.get("address",""):description=state.home.address+"\n"+listing.regionName
	elif street_offer and parcel.get("address"):
		description=parcel.address+"\n"+parcel.get("name",listing.regionName)
	elif state.has("cityListings"):
		description=listing.address+"\n"+listing.parcel.name
		if listing.parcel.get("availableUnits"):description+="  ·  %d units open"%listing.parcel.availableUnits.size()
	line(scene,Rect2(24,95,318,109),description,17)
	var land:Dictionary=listing.get("parcel",parcel)
	if not land and state.get("parcelSizes",[]):land=state.parcelSizes[0]
	var stats:=[["Building","%d × %d tiles"%[listing.width,listing.height]],["Furniture limit","%d pieces"%listing.objectLimit],["Land","%.2f acres"%land.acres] if land else ["Bonus slots","%d per type"%listing.bonusSlots]]
	if listing.get("floorCount",1)>1:stats[0][0]="Building   ·   %d floors"%listing.floorCount
	for i in stats.size():
		ui.label(details,Rect2(31+i*211,254,203,27),stats[i][0],16,MID,690,CENTER)
		ui.label(details,Rect2(31+i*211,281,203,38),stats[i][1],22,INK,820,CENTER)
		if i>0:UI.block(details,Rect2(25+i*211,259,2,51),PALE)
	UI.block(details,Rect2(36,329,617,2),PALE)
	if active:residence()
	else:terms(listing)

func current_unit() -> int:
	return unit_floor if street_offer and selected in ["studio","loft"] else 0

func step_unit(direction:int) -> void:
	if busy or loading or is_instance_valid(prompt) or not current_unit():return
	var available:=PackedInt32Array(parcel.availableUnits)
	var index:=posmod(available.find(unit_floor)+direction,available.size())
	unit_floor=available[index]
	controls.unit.text="Unit %d01   ·   %d / %d available    ›"%[unit_floor+1,index+1,available.size()]

func terms(listing:Dictionary) -> void:
	if current_unit() and parcel.availableUnits.size()>1:
		controls.previous_unit=ui.button(details,Rect2(39,341,52,45),"‹",step_unit.bind(-1),MINT,INK,22)
		controls.previous_unit.tooltip_text="Previous available apartment"
		controls.unit=ui.button(details,Rect2(98,341,321,45),"",step_unit.bind(1),MINT,INK,17)
		controls.unit.tooltip_text="Next available apartment"
		step_unit(0)
	else:
		ui.label(details,Rect2(39,342,373,41),"Unit %d01"%(current_unit()+1) if current_unit() else "Living here",24,INK,830)
	if street_offer and listing.id!="plot":
		controls.tour=ui.button(details,Rect2(453,341,201,45),"      Tour home",tour,PALE,SEA,17,"play")
		controls.tour.tooltip_text="Walk in through the front door, then return to this sign to buy or rent."
	var info:="Renters can place rugs and furniture. Owners can edit walls, floors and switches."
	if not listing.rentCents:info="Empty lot. Lay floors ($1–$5 per tile) and draw walls in Build."
	if state.get("construction",{}).has("stairsCents"):
		var lead:="Renters can place rugs and furniture." if listing.rentCents else "Empty lot. Flooring costs $1–$5 per tile."
		info="%s Owners can build up to %d floors. Stairs cost %s per flight."%[lead,state.construction.maxFloors,cash(state.construction.stairsCents)]
	if property_kind(listing)=="studio":
		info="Take the shared stairs to your flat. Furnish it as a renter or edit the interior as an owner."
	line(details,Rect2(39,381,608,60),info)
	if state.home and state.home.tenure!="family":
		var change:="Sell your home for "+cash(state.home.saleCents)+" after any loan payoff" if state.home.tenure=="own" else "End your lease"
		line(details,Rect2(39,441,397,88),change+" when you move. Belongings that don’t fit stay in storage.",16,SEA)
		if not street_offer:controls.manage=ui.button(details,Rect2(442,457,213,48),"Current home",my_home,PALE,INK,17)
	else:
		line(details,Rect2(39,441,608,76),"Placed furniture improves your stats at work. Sell later for 90% of the purchase price, less any remaining loan.",17,SEA)
	if not street_offer:
		line(details,Rect2(39,530,608,78),"Walk up to the For Sale sign at the address to review terms and move in.",18,SEA)
		if state.has("cityListings"):
			controls.route=ui.button(details,Rect2(33,619,622,58),"Route to sale sign",city_route.bind(listing),LIME,INK,19)
		elif state.get("parcelSizes",[]):
			controls.route=ui.button(details,Rect2(33,619,622,58),"Find an address on the map",open_lots,LIME,INK,19)
		return
	var financed:bool=listing.has("terms")
	var count:=1+int(financed)+int(bool(listing.rentCents))
	var w:=floori(636./count)-12
	var x:=33
	if listing.rentCents:
		offer("rent",listing,x,w,int(listing.rentCents))
		x+=w+12
	offer("buy",listing,x,w,int(listing.priceCents))
	if financed:offer("loan",listing,x+w+12,w,int(listing.terms.downCents))

func offer(action:String,listing:Dictionary,x:int,width:int,price:int) -> void:
	var rental:=action=="rent"
	var title:="Rent" if rental else "Loan" if action=="loan" else "Cash"
	var note:=cash(price)+(" per week" if rental else " now")
	if action=="loan":note=cash(price)+" down\n"+cash(listing.terms.paymentCents)+" / mo"
	var credit:int=state.home.saleCents if state.home and state.home.tenure=="own" else 0
	var shortfall:=price-int(state.cashCents)-credit
	if shortfall>0:note="You need %s more."%cash(shortfall)
	var label:=line(details,Rect2(x+5,533,width-10,71),note,17,CORAL if shortfall>0 else MID)
	label.horizontal_alignment=CENTER
	var button:Button=ui.button(details,Rect2(x,619,width,58),title,review.bind(action,listing),GOLD if rental else LIME,INK,19)
	if shortfall>0:
		UI.skin(button,PALE,Color.TRANSPARENT,PALE,28)
		button.disabled=true
		button.add_theme_color_override("font_disabled_color",MID)
		button.mouse_default_cursor_shape=CURSOR_ARROW
	controls[action]=button

func residence() -> void:
	var home:Dictionary=state.home
	var rental:bool=home.tenure=="rent"
	var count:=Builder.Draft.pieces(Builder.Draft.split(home.layout)).size()
	ui.label(details,Rect2(36,341,385,40),"Furniture bonuses",23,INK,840)
	ui.label(details,Rect2(407,341,247,40),"%d placed   ·   %d stored"%[count,state.inventory.size()],17,MID,710,RIGHT)
	var names:=PackedStringArray()
	for stat in state.bonuses:
		if state.bonuses[stat]>0:names.append("+%s %s"%[snappedf(float(state.bonuses[stat]),.001),stat.capitalize()])
	var bonuses:="     ".join(names) if names else "Place furniture to improve your stats at work."
	line(details,Rect2(37,379,615,57),bonuses,18,SEA)
	var residents:int=state.get("residents",1)
	var note:="Sleep in a bed to set your spawn. Key holders who sleep here share the furniture bonuses."
	if residents>1:note="Each of %d residents gets the share shown above, even when the others are offline."%residents
	if state.get("livesElsewhere",false):note="You live elsewhere. Sleep here to move back and use this home’s bonuses."
	line(details,Rect2(37,435,615,59),note,17)
	if home.get("cityLot"):
		controls.route=ui.button(details,Rect2(33,503,623,60),"Route to my home",city_route.bind(home),LIME,INK,19)
	elif not remote_shop:
		controls.visit=ui.button(details,Rect2(33,503,176,60),"Visit home",choose_route.bind(home,game.bootstrap.character.id,enter.bind(false)),PALE,INK,19)
		controls.build=ui.button(details,Rect2(222,503,434,60),"Furniture, rugs & garden" if rental else "Build home & garden",enter.bind(true),LIME,INK,19)
		if not rental and home.get("floorCount",1)<state.get("construction",{}).get("maxFloors",1):
			controls.build.tooltip_text="Open Build → Walls & doors to add a flight of stairs."
	if rental:
		var next:="Next rent   %s   ·   %s at midnight (New York)"%[cash(home.rentCents),date(home.nextRentAt)]
		ui.label(details,Rect2(37,573,613,41),next,17,CORAL if home.rentCents>state.cashCents else MID,710)
		controls.leave=ui.button(details,Rect2(33,622,153,53),"Move out",review.bind("move-out",home),PALE,CORAL,17)
		controls.buy=ui.button(details,Rect2(196,622,230,53),"Buy for "+cash(home.priceCents),review.bind("buy",home),GOLD,INK,17)
		if home.has("terms"):
			controls.loan=ui.button(details,Rect2(436,622,220,53),"Loan · "+cash(home.terms.downCents)+" down",review.bind("loan",home),LIME,INK,16)
			controls.loan.disabled=home.terms.downCents>state.cashCents
		if home.priceCents>state.cashCents:
			controls.buy.disabled=true
			controls.buy.add_theme_color_override("font_disabled_color",INK)
			controls.buy.tooltip_text="You need %s more."%cash(home.priceCents-state.cashCents)
	elif home.get("loan"):
		var loan:Dictionary=home.loan
		ui.label(details,Rect2(37,573,615,41),"%s on %s   ·   %d payments left   ·   Final %s"%[cash(loan.dueCents),date(loan.nextAt),loan.monthsLeft,cash(loan.finalCents)],16,CORAL if loan.dueCents>state.cashCents else MID,710)
		controls["pay-off"]=ui.button(details,Rect2(33,622,302,53),"Pay off "+cash(loan.balanceCents),review.bind("pay-off",home),GOLD,INK,17)
		controls["pay-off"].disabled=loan.balanceCents>state.cashCents
		controls.sell=ui.button(details,Rect2(349,622,307,53),"Sell for "+cash(home.saleCents),review.bind("sell",home),PALE,CORAL,17)
	else:
		line(details,Rect2(38,592,302,77),"Owned outright\nNo weekly rent.",18)
		controls.sell=ui.button(details,Rect2(309,605,347,58),"Sell for "+cash(home.saleCents),review.bind("sell",home),PALE,CORAL,18)

func date(ms:float) -> String:
	var day:=Time.get_date_dict_from_unix_time(floori(ms/1000.))
	return "%s %d, %d"%[ui.MONTHS[day.month-1],day.day,day.year]

func tour() -> void:
	if not street_offer or busy or loading or selected=="plot":return
	new_page()
	loading=true
	status.text="Preparing the front door…"
	var floor_query:="&apartmentFloor=%d"%current_unit() if current_unit() else ""
	game.api.get_json(query()+"&preview="+selected.uri_encode()+floor_query,tour_loaded)

func tour_loaded(ok:bool,result:Dictionary,_code:int) -> void:
	if not is_inside_tree() or busy:return
	loading=false
	if not ok or not result.get("preview") or not result.get("home") or result.home.listingId!=selected or not result.get("tourSite") or not tour_requested.has_connections():
		show_page("market")
		status.text=result.get("error",{}).get("message","This tour is unavailable right now.")
		return
	tour_requested.emit(result)

func open_directory() -> void:
	if loading:show_directory=true
	else:open_visits()

func open_visits() -> void:
	if busy or loading or is_instance_valid(visits):return
	if is_instance_valid(builder):
		builder.unlock()
		builder.hide()
	else:
		page.hide()
		controls.back.hide()
		status.hide()
	visits=Visits.new()
	visits.family=state.home!=null and state.home.tenure=="family"
	UI.place(self,visits,Rect2(0,0,1600,900))
	visits.join.connect(visit_friend)
	visits.closed.connect(close_visits)
	visits.setup(ui,state.home!=null,is_instance_valid(builder))

func close_visits() -> void:
	visits.hide()
	visits.queue_free()
	visits=null
	game.status_label=status
	if is_instance_valid(builder):
		builder.show()
		return
	controls.back.show()
	status.show()
	show_page("market")

func visit_friend(owner_id:String) -> void:
	for home in visits.contacts.homes:
		if home.ownerId==owner_id:
			choose_route(home,owner_id,enter_friend.bind(owner_id))
			return

func choose_route(home:Dictionary,owner_id:String,direct:Callable) -> void:
	if home.get("cityLot"):
		city_route(home)
		return
	var car=game.get("car_context")
	if game.get("current_home_id")==owner_id:
		direct.call()
	elif car and car.originId==home.get("siteId"):
		game.leave_vehicle()
	elif game.has_method("choose_trip") and home.get("siteId"):
		game.choose_trip({"kind":"home","regionId":home.regionId,"name":home.name,"id":home.siteId,"ownerId":owner_id},direct)
	else:direct.call()

func city_route(listing:Dictionary) -> void:
	var place:Dictionary=listing.parcel
	var target:={"id":place.id,"lot":place.lot,"name":"Sale sign","address":place.address,"x":place.sign[0],"z":place.sign[1],"revision":place.revision}
	if remote_shop:route_requested.emit(target,listing.regionId)
	else:game.open_city(listing.regionId,{"lot":int(place.lot)})

func enter_friend(owner_id:String) -> void:
	close_visits()
	returning_to_visits=true
	enter(false,owner_id)

func enter_address(owner_id:String) -> void:
	arrived_from_street=true
	if loading:address=owner_id
	else:enter(false,owner_id)

func enter(editing:bool,owner_id:="") -> void:
	if busy or is_instance_valid(builder):return
	if not Builder.Room.available():
		if is_instance_valid(arriving_street):arriving_street.queue_free()
		show_page("market")
		status.text="The 3D home files are missing. Repair the installation before entering."
		return
	page.hide()
	if owner_id.is_empty():owner_id=game.bootstrap.character.id
	busy=true
	status.text="Opening the door…"
	var request:={"action":"enter","ownerId":owner_id}
	var spawn:Dictionary=game.bootstrap.get("returnLocation",{})
	spawning_at_bed=arrived_from_street and not is_instance_valid(arriving_street) and spawn.get("bed",false) and spawn.get("ownerId")==owner_id
	if spawning_at_bed:request.siteId=spawn.siteId
	if is_instance_valid(arriving_street):
		var key:Vector2i=arriving_street.entering_door
		if key.x>=0:request.door=[key.x,key.y]
	game.api.post_json(Visits.PATH,request,joined.bind(editing,owner_id))

func joined(ok:bool,payload:Dictionary,_code:int,editing:bool,owner_id:String,prepared=null) -> void:
	if not is_inside_tree():return
	busy=false
	if spawning_at_bed:
		spawning_at_bed=false
		game.bootstrap.erase("returnLocation")
		if not ok and _code in [403,404,409]:
			# A key can be withdrawn or the house sold during sign-in.
			enter(false)
			return
	if not ok:
		if is_instance_valid(arriving_street):arriving_street.queue_free()
		returning_to_visits=false
		arrived_from_street=false
		show_page("market")
		status.text=payload.get("error",{}).get("message","The home is unavailable.")
		return
	payload.ownerId=owner_id
	if game.has_method("enter_residence"):
		game.current_home_id=owner_id
		game.car_context={}
	if owner_id==game.bootstrap.character.id:
		# The server can have created a family home for an older character.
		state=payload.data
		game.bootstrap.housing=state.home
	open_room(editing,payload.data,payload,prepared)

func open_room(editing:bool,data:Dictionary,session:Dictionary,prepared=null) -> void:
	status.hide()
	controls.back.hide()
	builder=Builder.new(prepared)
	UI.place(self,builder,Rect2(0,0,1600,900))
	builder.closed.connect(returned.bind(session.get("access","owner")!="owner"))
	builder.manage_visits.connect(open_visits)
	builder.setup(game,data,editing,false,session)
	if builder.view.live_address:
		frontage=preload("res://scripts/home_frontage.gd").new()
		builder.add_child(frontage)
		builder.exterior_updated.connect(frontage.update_exterior)
		frontage.setup(builder,arriving_street)
		arriving_street=null

func returned(latest:Dictionary,guest:bool) -> void:
	var street:bool=builder.to_street
	var owner_id:String=builder.owner_id
	var message:String=builder.end_message
	var outside=frontage.depart() if street and is_instance_valid(frontage) else null
	var exit_door:={}
	if street and not outside and builder.view.exit_door.x>=0:
		# A quick walk-out can beat the window preview's first download.
		exit_door={"site":latest.home.get("siteId",""),"key":builder.view.exit_door,
			"yaw":builder.view.yaw,"pitch":builder.view.pitch}
	frontage=null
	builder=null
	if is_instance_valid(visits):close_visits()
	if street:
		if outside:game.exit_home_to_street(owner_id,latest.home.regionId,latest.home.siteId,outside)
		elif exit_door:game.exit_home_to_street(owner_id,latest.home.regionId,exit_door.site,null,exit_door)
		else:game.exit_home_to_street(owner_id,latest.home.regionId,latest.home.get("siteId",""))
		return
	controls.back.show()
	status.show()
	game.status_label=status
	if not guest:
		changed=changed or latest.version!=state.version or latest.cashCents!=state.cashCents
		state=latest
	if arrived_from_street and not message:
		closed.emit(changed)
		return
	arrived_from_street=false
	if returning_to_visits and not message:
		returning_to_visits=false
		open_visits()
		return
	returning_to_visits=false
	if message:
		refresh(message)
		return
	show_page("market")
	status.text=state.get("notice","")

func ledger() -> void:
	var storage:=tab=="storage"
	var pad:Panel=ui.panel(page,Rect2(190,115,1220,704),WHITE,38,true)
	var list:ScrollContainer=ScrollContainer.new()
	list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus=true
	UI.place(pad,list,Rect2(27,113,1166,559))
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",8)
	list.add_child(stack)
	var heading:="Recent transactions"
	var subtitle:="The last 12 home and furniture transactions, with dates in UTC."
	if storage:
		var placed:=Builder.Draft.pieces(Builder.Draft.split(state.home.layout)).size() if state.home and state.home.tenure!="family" else 0
		heading="%d stored    ·    %d placed    ·    %d total limit"%[state.inventory.size(),placed,state.storageLimit]
		subtitle="Place pieces to activate bonuses. Included furnishings stay with the home. Personal purchases resell for half price."
		var copies:={}
		for item in state.inventory:
			if not copies.has(item.definitionId):copies[item.definitionId]=[]
			copies[item.definitionId].append(item.id)
		for item in state.furniture:
			if not copies.has(item.id):continue
			var row:=ledger_row(stack)
			var grade=preload("res://scripts/work_gear.gd")
			ui.label(row,Rect2(23,3,350,38),item.name,20,INK,810)
			ui.label(row,Rect2(23,37,350,26),grade.grade(item),16,grade.tint(item),780)
			ui.label(row,Rect2(384,0,245,70),"+%s %s"%[item.bonus,item.stat.capitalize()] if item.bonus else "Decorative",18,SEA,730)
			ui.label(row,Rect2(633,0,189,70),"%d stored"%copies[item.id].size(),18,MID,700,RIGHT)
			var personal:Array=copies[item.id].filter(func(id):return not id.begins_with("deed-"))
			if item.get("rewardOnly",false) or not personal:
				ui.label(row,Rect2(856,0,274,70),"Shift reward" if personal else "Included with home",18,MID,780,RIGHT)
				continue
			var sell:Button=ui.button(row,Rect2(856,10,274,50),"Sell one   ·   "+cash(floori(item.priceCents*.5)),review.bind("sell-item",item,personal[0]),WHITE,CORAL)
			controls[item.id]=sell
	else:
		for event in state.get("history",[]):
			var row:=ledger_row(stack)
			ui.label(row,Rect2(24,0,195,70),date(event.at),18,MID,690)
			line(row,Rect2(230,0,653,70),event.description,19,INK)
			var delta:int=event.amountCents
			ui.label(row,Rect2(895,0,221,70),("+" if delta>0 else "")+cash(delta),20,SEA if delta>=0 else CORAL,780,RIGHT)
	ui.label(pad,Rect2(40,16,1128,50),heading,28,INK,840)
	ui.label(pad,Rect2(40,65,1128,36),subtitle,18,MID,620)
	if not stack.get_child_count():
		ui.mark(pad,566,263,88,"bag" if storage else "clock",PALE,SEA)
		ui.label(pad,Rect2(50,366,1120,56),"No furniture in storage" if storage else "No housing transactions yet",26,INK,800,CENTER)

func ledger_row(stack:VBoxContainer) -> Panel:
	var row:Panel=ui.panel(stack,Rect2(0,0,1145,70),PALE,20)
	row.custom_minimum_size=Vector2(1145,70)
	return row

func review(action:String,item:Dictionary,item_id:="") -> void:
	if busy or is_instance_valid(prompt):return
	var payload:={"action":action,"version":state.version,"regionId":region_id,"area":area}
	if action in ["rent","buy","loan"]:
		var tenant:bool=action!="rent" and is_home(item) and state.home.tenure=="rent"
		if not tenant and (not street_offer or not parcel or parcel.lot!=street_offer.lot or parcel.shape!=street_offer.shape):return
		var choice:Dictionary=state.home.parcel if tenant else parcel
		payload.parcel={"lot":choice.lot,"shape":choice.shape}
		if choice.has("revision"):payload.parcel.revision=choice.revision
		if tenant and choice.has("revision") and state.home.get("apartmentFloor"):payload.apartmentFloor=state.home.apartmentFloor
		if not tenant and current_unit():payload.apartmentFloor=current_unit()
	var amount:=0
	var note:=""
	var title:=""
	var confirm:=""
	match action:
		"family":
			payload.area="suburb"
			title="Move in with family?"
			confirm="Move in"
			note="Your parents have a furnished house. You’ll contribute %d%% of your shift income while living there. Personal furniture stays in storage. Find their address in Maps."%state.familyRate
		"rent":
			payload.listingId=item.id
			title="Rent "+item.name+"?"
			confirm="Start lease"
			amount=-int(item.rentCents)
			note="Pay the first week now. Rent renews every 7 days at midnight in New York. If shared cash falls short, the lease ends and your furniture goes into storage."
		"buy","loan":
			payload.action="buy"
			payload.listingId=item.id
			title="Buy "+item.name+"?"
			confirm="Buy home"
			amount=-int(item.priceCents)
			note="Pay once and customize the floor plan. If you sell later, you’ll receive 90% of the purchase price."
			if action=="loan":
				title="Finance "+item.name+"?"
				confirm="Accept fixed loan"
				amount=-int(item.terms.downCents)
				Finance.apply(payload,item)
				note=Finance.schedule(item.terms)
			if is_home(item):note+=" Your lease ends immediately. You keep the current layout and furniture."
		"pay-off":
			title="Pay off your home loan?"
			amount=-int(item.loan.balanceCents)
			confirm="Pay off loan"
			note="Pay the entire remaining balance, including the fixed surcharge. This ends all scheduled payments."
		"move-out","sell":
			title="Move out of "+item.name+"?" if action=="move-out" else "Sell "+item.name+"?"
			confirm="End lease" if action=="move-out" else "Sell home"
			amount=int(item.saleCents)
			note="Your layout will be lost. All furniture goes into storage and its bonuses stop until placed again."
			if item.get("cityLot"):note="Your layout and keys will be lost. The original furnishings stay at this address. Personal furniture goes into storage."
			if item.get("loan"):note+=" Proceeds shown include a deduction of "+cash(item.loan.balanceCents)+" to clear your loan."
			if action=="move-out":note+=" Rent already paid won’t be refunded."
		"sell-item":
			payload.itemId=item_id
			title="Sell "+item.name+"?"
			confirm="Sell one"
			amount=floori(item.priceCents*.5)
			note="Remove one piece from storage and get back half its purchase price. To replace it later, you’ll need to buy another."
	if action in ["rent","buy","loan"] and state.home and not is_home(item):
		if state.home.tenure=="family":note+=" Your contribution to your parents ends when you move."
		else:
			payload.move=true
			amount+=int(state.home.saleCents)
			note+="\n"+("Sell your current home for "+cash(state.home.saleCents)+" net." if state.home.tenure=="own" else "Your current lease ends without a refund.")
			note+=" Old layout and keys are lost. Original furnishings stay there and personal pieces go to storage." if state.home.get("cityLot") else " Old layout and keys are lost. Pieces move with you or go into storage."
	if int(state.cashCents)+amount<0:return
	payload.expectedCents=amount
	page.hide()
	status.text=""
	prompt=ui.panel(self,Rect2(408,83,784,732),WHITE,42,true)
	ui.label(prompt,Rect2(46,31,692,57),title,34,INK,860)
	var subtitle:String=item.regionName+"   ·   Your work region stays the same." if action!="sell-item" else "Furniture storage"
	if payload.has("parcel"):subtitle=item.regionName+"   ·   "+Parcels.caption(state.home.parcel if is_home(item) else parcel)
	if payload.has("apartmentFloor"):subtitle="Unit %d01   ·   %s"%[int(payload.apartmentFloor)+1,state.home.address if is_home(item) else parcel.address]
	ui.label(prompt,Rect2(48,90,688,33),subtitle,18,SEA,740)
	line(prompt,Rect2(48,130,688,270),note,18)
	var bill:Panel=ui.panel(prompt,Rect2(38,424,708,185),PALE,26)
	var entries:=[["Shared cash",cash(state.cashCents)],["Due now" if amount<0 else "Cash back",cash(absi(amount))],["Balance after",cash(state.cashCents+amount)]]
	for i in 3:
		var y:=12+52*i
		var fg:=SEA if i==2 else INK
		ui.label(bill,Rect2(28,y,347,52),entries[i][0],20,fg,740)
		ui.label(bill,Rect2(388,y,291,52),entries[i][1],22,fg,810,RIGHT)
	controls.cancel=ui.button(prompt,Rect2(40,635,271,62),"Cancel",back,PALE,INK,20)
	controls.confirm=ui.button(prompt,Rect2(332,635,412,62),confirm,submit.bind(payload),LIME if amount<0 else GOLD,INK,20)
	controls.cancel.grab_focus()

func submit(payload:Dictionary) -> void:
	if busy or not is_instance_valid(prompt):return
	busy=true
	controls.confirm.text="Saving…"
	for key in ["back","confirm","cancel"]:controls[key].disabled=true
	game.api.post_json(PATH,payload,submitted)

func submitted(ok:bool,result:Dictionary,code:int) -> void:
	if not is_inside_tree():return
	# A timeout can also mean the purchase completed. Never replay the charge.
	busy=false
	changed=true
	controls.back.disabled=false
	back()
	if ok and street_offer:
		if result.has("wardrobe") and game.bootstrap.character.has("styleShop"):
			game.bootstrap.character.styleShop.wardrobe=result.wardrobe
		busy=true
		page.hide()
		controls.back.disabled=true
		status.text="Updating your address…"
		closed.emit(true)
	elif ok and city_market():refresh(result.get("notice",""))
	elif ok:loaded(true,result,code,"")
	else:refresh(result.get("error",{}).get("message","Couldn’t confirm the change. Check Activity."))
