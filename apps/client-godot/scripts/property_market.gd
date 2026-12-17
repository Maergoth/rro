extends VBoxContainer
## First choose where to compete, then compare generated parcels on that street.
signal purchase(payload: Dictionary)
const MINT=Color("80d5b5")
const PAPER=Color("f5edd8")
const GOLD=Color("ffc86c")
const GREY=Color("a2bdb7")
const AREAS=["City","Suburbs","Rural"]
const REASONS=["High foot traffic   ·   Costly, small sites","Easy access   ·   Moderate traffic","More land   ·   Lower draw, more clearing"]
var session: Dictionary
var current: Dictionary={}
var venues: Array=[]
var cards:=HBoxContainer.new()
var district:=HBoxContainer.new()
var region:=OptionButton.new()
const District=preload("res://scripts/district.gd")
const Town=preload("res://scripts/neighborhood.gd")
var site_button:=Button.new()
var site_index:=-1
var site_region: Dictionary={}
var http
var concept:=OptionButton.new()
var style:=OptionButton.new()
var title_field:=LineEdit.new()
var finance:=CheckButton.new()
var consent:=CheckBox.new()
var summary:=Label.new()
var buy:=Button.new()
var selected_area:=""
var footer:=VBoxContainer.new()
var prompt:=Label.new()
var refresh_in:=12.0
var checking:=false
var picker: Window

class SiteCard:
	extends Button
	var plot: Dictionary
	func _draw() -> void:
		var x:=size.x*.5
		var tone:=Color("ffc269") if button_pressed else Color("94d9bc")
		var bg:=StyleBoxFlat.new()
		bg.set_corner_radius_all(26)
		bg.bg_color=Color("163331") if button_pressed else Color("142729")
		bg.border_color=tone if button_pressed or is_hovered() else Color("37504f")
		bg.set_border_width_all(2)
		draw_style_box(bg,Rect2(Vector2.ZERO,size))
		print_line(plot.name,30,21,tone)
		print_line("%s    ·    %d × %d m    ·    %d m²"%[plot.structure,plot.width/2,plot.height/2,plot.width*plot.height/4],55,14,Color("c3ded3"))
		var unit:=minf((size.x-60.)/plot.width,(size.y-221.)/plot.height)
		var span:=Vector2(plot.width,plot.height)*unit
		var start:=Vector2(x-span.x*.5,65+(size.y-221-span.y)*.5)
		var land:=Rect2(start,span)
		draw_rect(land,Color("557956") if plot.area=="Rural" else Color("857860") if plot.area=="City" else Color("67816a"))
		for j in range(2,int(plot.width),2):
			draw_line(start+Vector2(j*unit,0),start+Vector2(j*unit,span.y),Color("efffda1a"))
		for j in range(2,int(plot.height),2):
			draw_line(start+Vector2(0,j*unit),start+Vector2(span.x,j*unit),Color("efffda1a"))
		if plot.building[0]>0:
			var building:=Rect2(start,Vector2(plot.building[0],plot.building[1])*unit)
			draw_rect(building,Color("eac28c") if plot.structure=="Furnished" else Color("a9aba2"))
			draw_rect(building,Color("ffe1b2"),false,1.5)
			if plot.structure=="Furnished":
				for i in 6:draw_circle(building.position+building.size*Vector2(.2+.29*(i%3),.28+.43*floori(i/3.)),3.,Color("986345"))
		for i in int(plot.marked):
			var spot:=Rect2(start+Vector2(i*8*unit,span.y-17.2*unit),Vector2(8,17.2)*unit)
			draw_rect(spot,Color("424d59"))
			draw_rect(spot,Color("faffed"),false,1.)
		for ob in plot.obstacles:
			var p:=start+Vector2(ob.x,ob.z)*2*unit
			var r:=maxf(2.8,ob.span*unit)
			if ob.kind=="Tree":
				draw_circle(p,r,Color("183b2b"))
				draw_circle(p-Vector2(.9,1.2),r*.7,Color("a8c35f"))
			elif ob.kind=="Rock":draw_circle(p,r,Color("bbb8b4"))
			else:draw_rect(Rect2(p-Vector2.ONE*r,Vector2.ONE*2*r),Color("e38359"))
		draw_rect(land,Color("cee2b9"),false,1.5)
		draw_line(land.end-Vector2(span.x,-4),land.end+Vector2(0,4),Color("809290"),4)
		var bottom:=size.y
		print_line("%d obstacles   ·   $%.2f to clear all"%[plot.obstacles.size(),plot.clearance/100.],bottom-127,14,Color("d9cdbd"))
		print_line("Curb appeal  %d / 10    Access  %d / 10"%[plot.form,plot.function],bottom-99,15,Color("e9f4eb"))
		print_line("Upkeep   $%d / month"%(plot.upkeepCents/100),bottom-72,15,Color("addacb"))
		print_line("$%.2f"%(plot.priceCents/100.),bottom-35,25,tone)
	func print_line(txt: String,y: float,pt: int,color: Color) -> void:
		draw_string(ThemeDB.fallback_font,Vector2(4,y),txt,HORIZONTAL_ALIGNMENT_CENTER,size.x-8,pt,color)

func prepare(bootstrap: Dictionary) -> void:
	session=bootstrap
	add_theme_constant_override("separation",9)
	prompt.text="Choose your surroundings and compare three plots. Use the map to pick a site for sale."
	prompt.add_theme_color_override("font_color",MINT)
	prompt.add_theme_font_size_override("font_size",17)
	add_child(prompt)
	add_child(district)
	var group:=ButtonGroup.new()
	for i in AREAS.size():
		var b:=Button.new()
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.custom_minimum_size=Vector2(272,59)
		b.toggle_mode=true
		b.button_group=group
		b.text=AREAS[i]+"\n"+REASONS[i]
		b.add_theme_font_size_override("font_size",15)
		b.pressed.connect(area.bind(AREAS[i]))
		district.add_child(b)
	cards.size_flags_vertical=Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation",12)
	add_child(cards)
	add_child(footer)
	footer.hide()
	var fields:=HBoxContainer.new()
	footer.add_child(fields)
	title_field.placeholder_text="Restaurant name"
	title_field.text="Olive & Oak"
	title_field.custom_minimum_size=Vector2(210,43)
	title_field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	fields.add_child(title_field)
	for choice in session.content.concepts:concept.add_item(choice)
	for choice in session.content.styles:style.add_item(choice)
	for setting in [concept,style]:
		setting.fit_to_longest_item=false
		setting.custom_minimum_size.x=140
		setting.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		fields.add_child(setting)
	for country in session.world.countries:
		for entry in country.regions:
			var count:=Town.listings(entry).size()
			if not count:continue
			region.add_item("%s   ·   %d for sale"%[Town.city(entry),count])
			region.set_item_metadata(region.item_count-1,entry.id)
			if entry.id==session.character.get("homeRegionId"):region.select(region.item_count-1)
	if not region.item_count:region.add_item("No listings");region.disabled=true;site_button.disabled=true
	fields.add_child(region)
	fields.add_child(site_button)
	site_button.custom_minimum_size.x=155
	site_button.pressed.connect(open_district)
	region.item_selected.connect(select_region)
	select_region(region.selected)
	finance.text="Finance 80%"
	finance.toggled.connect(func(_on):consent.button_pressed=false;quote())
	fields.add_child(finance)
	summary.add_theme_color_override("font_color",GOLD)
	summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	summary.custom_minimum_size.y=44
	footer.add_child(summary)
	var close:=HBoxContainer.new()
	footer.add_child(close)
	consent.text="I’ll own this restaurant and pay its property costs and debt."
	consent.toggled.connect(func(_on):quote())
	consent.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	close.add_child(consent)
	buy.text="Purchase and build"
	buy.custom_minimum_size=Vector2(255,46)
	buy.pressed.connect(submit)
	close.add_child(buy)
	title_field.text_changed.connect(func(_v):quote())

func select_region(index: int) -> void:
	if region.disabled:return
	for country in session.world.countries:
		for entry in country.regions:
			if entry.id==region.get_item_metadata(index):
				site_region=entry
				set_address(District.first_free(entry))

func choose_location(entry: Dictionary,cell: int) -> void:
	for i in region.item_count:
		if region.get_item_metadata(i)==entry.id:
			region.select(i)
			site_region=entry
			set_address(cell)
			if site_index>=0:
				var parcel:=Town.feature(entry.market.cells[cell],session.plots)
				if parcel:
					district.get_child(AREAS.find(parcel.area)).button_pressed=true
					area(parcel.area)
					var index:=venues.find_custom(func(item):return item.id==parcel.id)
					cards.get_child(index).button_pressed=true
					choose(venues[index])
			return

func _process(delta:float) -> void:
	if not http or not visible or checking or is_instance_valid(picker) or site_region.is_empty():return
	refresh_in-=delta
	if refresh_in>0:return
	checking=true
	refresh_in=12.0
	http.get_json("/v1/world",refresh_listings)

func refresh_listings(ok:bool,result:Dictionary,_code:int) -> void:
	checking=false
	if not ok or not is_inside_tree():return
	for country in result.countries:
		for entry in country.regions:
			for i in region.item_count:
				if region.get_item_metadata(i)==entry.id:
					region.set_item_text(i,"%s   ·   %d for sale"%[Town.city(entry),Town.listings(entry).size()])
			for prior_country in session.world.countries:
				for old in prior_country.regions:
					if old.id==entry.id:old.merge(entry,true)
			if site_region.id!=entry.id:continue
			site_region=entry
			if not District.is_listed(entry,site_index):set_address(-1)
			else:update_prompt()

func set_address(cell: int) -> void:
	site_index=cell if District.is_listed(site_region,cell) else -1
	site_button.text="Map   ·   "+District.address(cell) if site_index>=0 else "Pick a site"
	consent.button_pressed=false
	update_prompt()
	quote()

func update_prompt() -> void:
	if site_index<0:
		prompt.text="The listings have changed. Pick another gold address on the map."
		return
	var point: Dictionary=site_region.market.cells[site_index]
	prompt.text="%s   ·   %s     Lot score  %d / 100     ·     %s"%[Town.city(site_region),District.address(site_index),int(point.get("lotScore",0)),Town.next_sale(site_region)]
	prompt.mouse_filter=Control.MOUSE_FILTER_STOP
	prompt.tooltip_text=Town.LOT_HINT

func open_district() -> void:
	if site_region.is_empty():return
	var modal:=Window.new()
	picker=modal
	modal.title="Choose a district address"
	modal.exclusive=true
	modal.transient=true
	modal.content_scale_size=Vector2i(900,703)
	modal.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	modal.size=Vector2i(900,703)
	modal.close_requested.connect(func():
		if not District.is_listed(site_region,site_index):set_address(-1)
		modal.queue_free())
	add_child(modal)
	var board:=District.new()
	modal.add_child(board)
	board.size=Vector2(900,703)
	board.http=http
	# Changing the address keeps the selected parcel and its exact price.
	board.town.quotes=session.plots.map(func(_plot):return current) if current else session.plots
	board.update(site_region,site_index,[],true)
	board.selected.connect(func(cell: int):
		set_address(cell)
		modal.queue_free())
	modal.popup_centered_clamped(Vector2i(900,703),.94)

func area(key: String) -> void:
	selected_area=key
	for node in cards.get_children():
		cards.remove_child(node)
		node.queue_free()
	venues=session.plots.filter(func(row):return row.area==key)
	var group:=ButtonGroup.new()
	for row in venues:
		row.clearance=0
		for ob in row.obstacles:row.clearance+=ob.costCents
		var card:=SiteCard.new()
		card.plot=row
		card.custom_minimum_size=Vector2(274,332)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.toggle_mode=true
		card.button_group=group
		card.pressed.connect(choose.bind(row))
		card.resized.connect(card.queue_redraw)
		card.tooltip_text="Curb appeal draws guests. Better access improves arrivals and reduces wear."
		cards.add_child(card)
	footer.show()
	update_prompt()
	cards.get_child(0).button_pressed=true
	choose(venues[0])

func choose(row: Dictionary) -> void:
	current=row
	consent.button_pressed=false
	quote()

func quote() -> void:
	if current.is_empty():return
	var price:=int(current.priceCents)
	var down:=ceili(price/5.) if finance.button_pressed else price
	var wallet:=int(session.character.cashCents)
	summary.text="Shared cash $%.2f    ·    Due now $%.2f    ·    Owner debt $%.2f    ·    Opening treasury $8,000\n"%[wallet/100.,down/100.,(price-down)/100.]
	summary.text+="%.2f%% annual interest. Repay up to $250 each shift."%(session.career.aprBps/100.) if finance.button_pressed else "Clear obstacles individually as you build. The purchase price excludes clearing."
	buy.text="Purchase and build" if wallet>=down else "Insufficient shared cash"
	buy.disabled=not consent.button_pressed or wallet<down or region.disabled or not District.is_listed(site_region,site_index) or title_field.text.strip_edges().length()<3

func submit() -> void:
	if buy.disabled:return
	if not District.is_listed(site_region,site_index):
		set_address(-1)
		return
	buy.disabled=true
	purchase.emit({"name":title_field.text,"concept":concept.get_item_text(concept.selected),"style":style.get_item_text(style.selected),"regionId":region.get_item_metadata(region.selected),"site":site_index,"ownerOptIn":true,"plotId":current.id,"finance":finance.button_pressed})
