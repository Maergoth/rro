extends Control
## Choose a first address from the same listings shown in Homes.
## A viewing starts at the sign. Money changes hands only on site.
const UI=preload("res://scripts/atlas_ui.gd")
const Art=preload("res://scripts/housing_art.gd")
const Globe=preload("res://scripts/world_globe.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c80")
const MID:=Color("466d81")
const PAPER:=Color("fbfeff")
const ICE:=Color("e6f3f7")
const MINT:=Color("d7f7ee")
const LIME:=Color("beef69")
const CORAL:=Color("a23e25")
const PAGE_SIZE:=16
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
const MODES:={
	"family":["Live with parents","cottage","Share a furnished home. Your parents handle the decorating."],
	"rent":["Rent","loft","Furnish a rental and pay by the week."],
	"buy":["Buy","estate","Own your home and change the floor plan."],
	"build":["Build","plot","Buy a lot and pay for construction as you build."]
}
const COUNTRIES:={"us":"USA","ca":"Canada","mx":"Mexico","gb":"UK","fr":"France","jp":"Japan"}

var game
var cash:int
var request:=0
var stack:VBoxContainer
var scroll:ScrollContainer
var family_rate:String
var mode:=""
var country:Dictionary
var region:Dictionary
var selected:Dictionary
var globe:Globe
var page:Control
var details:Panel
var flags:Dictionary
var controls:Dictionary
var rows:Dictionary
var listings:Array=[]
var filtered:Array=[]
var page_start:=0
var busy:=false

func setup(host) -> void:
	game=host
	cash=game.character_draft.wallet.cashCents
	var options:Dictionary=game.bootstrap.housingOptions
	family_rate="%d%% of shift income"%options.incomePercent
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# Keep the view through the windshield live behind the road atlas.
	UI.block(self,Rect2(0,0,1600,900),Color("071c2a94"))
	var funds:=panel(self,Rect2(1224,34,315,65),INK,33)
	UI.text(funds,Rect2(0,0,315,65),UI.money(cash)+"   available",22,PAPER,760,CENTER)
	show_options()

func panel(parent:Control,bounds:Rect2,fill:Color,radius:=30) -> Panel:
	var box:=Panel.new()
	box.mouse_filter=MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel",UI.box(fill,Color.TRANSPARENT,radius))
	UI.place(parent,box,bounds)
	return box

func button(parent:Control,bounds:Rect2,caption:String,action:Callable,fill:=ICE,pt:=18) -> Button:
	var b:=UI.button(parent,bounds,caption,action,pt)
	UI.skin(b,fill,Color.TRANSPARENT,fill.lerp(Color("8be1d8"),.38),23)
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,23,3))
	b.add_theme_stylebox_override("disabled",UI.box(ICE,Color.TRANSPARENT,23))
	b.add_theme_color_override("font_disabled_color",MID)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,INK)
	return b

func new_page(title:String) -> void:
	if is_instance_valid(page):
		page.hide()
		page.queue_free()
	page=Control.new()
	page.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(self,page,Rect2(0,0,1600,900))
	controls.clear()
	flags.clear()
	rows.clear()
	var caption:="Back" if mode else "Step out"
	controls.back=UI.back_button(page,Rect2(61,39,182,54),back,caption)
	UI.text(page,Rect2(270,21,929,86),title,48,PAPER,810,HORIZONTAL_ALIGNMENT_LEFT,true)

func back() -> void:
	if busy:return
	request+=1
	if mode:show_options()
	else:game.car_picker.step_out()

func matches(item:Dictionary,action:String) -> bool:
	match action:
		"family":return item.id=="house"
		"rent":return item.id!="plot" and item.rentCents>0
		"buy":return item.id!="plot" and item.priceCents>0
		"build":return item.id=="plot" and item.priceCents>0
	return false

func show_options() -> void:
	var previous:=mode
	mode=""
	new_page("Choose your first home")
	var index:=0
	for action in MODES:
		var spec:Array=MODES[action]
		var rate:String={"family":family_rate,"rent":"Weekly payments","buy":"Cash or financing","build":"Vacant land"}[action]
		var card:=button(page,Rect2(60+751*(index%2),152+360*floori(index/2.),729,331),"",open_map.bind(action),PAPER)
		controls[action]=card
		var tint:Color=[MINT,Color("dbeeff"),Color("ffebce"),Color("e9e3fb")][index]
		panel(card,Rect2(22,24,249,283),tint,23)
		Art.place(card,Rect2(23,80,246,167),{"id":spec[1]})
		UI.text(card,Rect2(300,38,400,52),spec[0],31,INK,870)
		UI.text(card,Rect2(301,93,401,44),rate,22,SEA,810)
		var info:=UI.text(card,Rect2(301,149,384,83),spec[2],20,MID,580)
		info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		info.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		UI.text(card,Rect2(301,241,313,51),"Choose an address" if action=="family" else "View on map",20,INK,790)
		UI.mark(card,"right",653,253,28,SEA)
		index+=1
	controls[previous if previous else "family"].grab_focus()

func open_map(action:String) -> void:
	if busy:return
	mode=action
	selected={}
	new_page({"family":"Your parents’ home","rent":"Homes for rent","buy":"Homes for sale","build":"Vacant land"}[mode])
	var countries:Array=game.bootstrap.world.countries.filter(func(entry):return not entry.regions.is_empty())
	if countries.is_empty():
		UI.text(page,Rect2(100,350,1400,84),"No homes available",30,PAPER,800,CENTER)
		return
	globe=Globe.new()
	globe.set_countries(countries)
	globe.country_selected.connect(show_country)
	globe.region_selected.connect(show_region)
	UI.place(page,globe,Rect2(0,103,824,664))
	var strip:=panel(page,Rect2(44,776,742,76),PAPER,38)
	var x:=10
	var first:Dictionary
	for id in Globe.ORDER:
		for entry in countries:
			if entry.id!=id or entry.regions.is_empty():continue
			if first.is_empty() or entry.regions.any(func(r):return r.id==region.get("id")):first=entry
			var w:=102 if id in ["us","gb"] else 124
			var flag:=button(strip,Rect2(x,10,w,56),"",show_country.bind(entry),PAPER)
			UI.flag(flag,id,13,18)
			UI.text(flag,Rect2(50,0,w-53,56),COUNTRIES[id],16,INK,740)
			flags[id]=flag
			x+=w+3
	show_country(first)

func show_country(entry:Dictionary) -> void:
	if busy:return
	country=entry
	for id in flags:
		UI.skin(flags[id],MINT if id==country.id else PAPER,Color.TRANSPARENT,ICE,23)
	var initial:Dictionary=country.regions[0]
	for candidate in country.regions:
		if candidate.id==region.get("id"):initial=candidate
	globe.show_country(country.id,initial.id)
	show_region(initial)

func show_region(entry:Dictionary) -> void:
	if busy:return
	region=entry
	globe.region_id=entry.id
	globe.queue_redraw()
	rebuild()

func rebuild() -> void:
	if is_instance_valid(details):
		details.hide()
		details.queue_free()
	details=panel(page,Rect2(826,127,711,727),PAPER,37)
	UI.flag(details,country.id,34,33,41)
	UI.text(details,Rect2(91,16,580,58),country.name,29,INK,820)
	var width:float=655./country.regions.size()
	controls.regions={}
	for i in country.regions.size():
		var choice:Dictionary=country.regions[i]
		var tab:=button(details,Rect2(32+i*width,80,width-8,48),choice.name,show_region.bind(choice),LIME if choice.id==region.id else ICE,17)
		controls.regions[choice.id]=tab
	rows.clear()
	selected={}
	listings.clear()
	filtered.clear()
	var search:=LineEdit.new()
	search.placeholder_text="Street, home type or floor count"
	search.clear_button_enabled=true
	search.editable=false
	search.add_theme_font_override("font",UI.font(610))
	search.add_theme_font_size_override("font_size",17)
	search.add_theme_color_override("font_color",INK)
	search.add_theme_color_override("font_placeholder_color",MID)
	search.add_theme_color_override("caret_color",INK)
	search.add_theme_color_override("clear_button_color",MID)
	search.add_theme_color_override("clear_button_color_pressed",SEA)
	var field:=UI.box(ICE,Color.TRANSPARENT,16)
	field.content_margin_left=15
	field.content_margin_right=12
	for style in ["normal","read_only"]:search.add_theme_stylebox_override(style,field)
	search.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,16,2))
	UI.place(details,search,Rect2(29,135,403,43))
	search.text_changed.connect(search_listings)
	controls.search=search
	controls.earlier=button(details,Rect2(444,135,47,43),"‹",change_page.bind(-1),ICE,24)
	controls.earlier.tooltip_text="Previous addresses"
	controls.count=UI.text(details,Rect2(492,135,142,43),"",16,MID,740,CENTER)
	controls.later=button(details,Rect2(635,135,47,43),"›",change_page.bind(1),ICE,24)
	controls.later.tooltip_text="More addresses"
	for arrow:Button in [controls.earlier,controls.later]:
		arrow.add_theme_color_override("font_disabled_color",Color("a6bbc6"))
		arrow.disabled=true
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	UI.place(details,scroll,Rect2(29,183,653,378))
	stack=VBoxContainer.new()
	stack.add_theme_constant_override("separation",6)
	scroll.add_child(stack)
	controls.confirm=button(details,Rect2(29,634,653,66),"Finding addresses…",confirm,LIME,21)
	controls.confirm.disabled=true
	controls.status=UI.text(details,Rect2(31,564,649,65),"",18,MID,660,CENTER)
	controls.status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	request+=1
	game.api.get_json("/v1/housing?regionId="+region.id.uri_encode()+"&city=true&starting=true",received.bind(request))

func received(ok:bool,data:Dictionary,_status:int,serial:int) -> void:
	if serial!=request or not is_inside_tree() or is_queued_for_deletion():return
	if not ok:
		failed(data.get("error",{}).get("message","Couldn’t load addresses."))
		return
	for offer:Dictionary in data.get("cityListings",[]):
		if matches(offer,mode):listings.append(offer)
	if not listings:
		failed("No matching addresses here. Try another region.")
		return
	controls.search.editable=true
	search_listings("")

static func floors(item:Dictionary) -> String:
	var count:=int(item.get("stories",0))
	return "%d floors"%count if count>1 else "1 floor" if count==1 else ""

# A dense region may have hundreds of addresses. Search all of them
# locally, with illustrations and buttons only for the current page.
func search_listings(input:String) -> void:
	if busy:return
	var term:=input.strip_edges()
	filtered.clear()
	for item:Dictionary in listings:
		var line:String=item.address+" "+item.name+" "+item.parcel.name+" "+floors(item)
		if not term or line.findn(term)>=0:filtered.append(item)
	page_start=0
	change_page(0)

func change_page(step:int) -> void:
	if busy:return
	page_start=clampi(page_start+step*PAGE_SIZE,0,maxi(0,filtered.size()-1))
	var end:=mini(page_start+PAGE_SIZE,filtered.size())
	for child in stack.get_children():
		stack.remove_child(child)
		child.queue_free()
	rows.clear()
	selected={}
	scroll.scroll_vertical=0
	for i in range(page_start,end):add_listing(filtered[i])
	controls.count.text="%d–%d of %d"%[page_start+1,end,filtered.size()] if end else "No matches"
	if filtered.size()==1:controls.count.text="1 match"
	controls.earlier.disabled=page_start==0
	controls.later.disabled=end==filtered.size()
	controls.confirm.disabled=true
	controls.confirm.text="Select an address"
	controls.status.text="Start at the family home you choose." if mode=="family" else "Visit an address for free before signing."
	if not filtered:controls.status.text="Try a different address or clear the search."
	controls.status.tooltip_text=""

func add_listing(item:Dictionary) -> void:
	var site:Dictionary=item.parcel
	var row:=button(stack,Rect2(),"",select.bind(item),ICE)
	row.custom_minimum_size=Vector2(631,70)
	row.tooltip_text=item.address
	Art.place(row,Rect2(4,4,93,62),item)
	var title:=UI.text(row,Rect2(107,3,307,34),item.address,19,INK,780)
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var size_note:String=site.name
	if item.id=="studio":
		size_note=floors(item)+"   ·   Shared stairs" if item.get("stories") else "Shared stairs"
	var desc:String="Family home" if mode=="family" else item.name
	if item.id=="house" and item.get("stories"):desc+="   ·   "+floors(item)
	UI.text(row,Rect2(107,35,496,28),desc+"   ·   "+size_note,16,MID,630)
	var price:=family_rate if mode=="family" else UI.money(item.rentCents)+" / week" if mode=="rent" else UI.money(item.priceCents)
	UI.text(row,Rect2(410,3,205,34),price,18,SEA,790,RIGHT)
	rows[site.id]=row

func select(item:Dictionary) -> void:
	if busy:return
	var previous:String=selected.parcel.id if selected else ""
	selected=item
	for id in [previous,item.parcel.id]:
		if not rows.has(id):continue
		var active:bool=id==item.parcel.id
		UI.skin(rows[id],MINT if active else ICE,SEA if active else Color.TRANSPARENT,Color("caedea"),18)
		rows[id].add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,18,3))
	controls.confirm.disabled=false
	controls.confirm.text="Move in" if mode=="family" else "Visit this address"
	if mode=="family":controls.status.text="No upfront cost. Move out whenever you’re ready."
	elif mode=="rent":controls.status.text="Rent starts when you sign the lease. You can look around for free."
	else:controls.status.text="Financing from "+UI.money(item.terms.downCents)+" down. Visiting is free."
	controls.status.text=item.address+"\n"+controls.status.text
	controls.status.tooltip_text=controls.status.text

func confirm() -> void:
	if busy or controls.confirm.disabled:return
	if not selected:
		rebuild()
		return
	var site:Dictionary=selected.parcel
	busy=true
	controls.search.editable=false
	controls.earlier.disabled=true
	controls.later.disabled=true
	controls.confirm.disabled=true
	controls.status.text="Moving in…" if mode=="family" else "Checking the address…"
	game.car_picker.move_in({"action":"family" if mode=="family" else "visit","regionId":region.id,"area":selected.area,
		"parcel":{"lot":site.lot,"id":site.id,"shape":site.shape,"revision":site.revision}})

func failed(message:String) -> void:
	busy=false
	selected={}
	for row:Button in rows.values():row.disabled=true
	controls.confirm.disabled=false
	controls.confirm.text="Refresh addresses"
	controls.status.add_theme_color_override("font_color",CORAL)
	controls.status.text=message
