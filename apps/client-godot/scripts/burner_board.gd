extends Control
## Shared equipment occupancy is public. Food readiness stays with each cook.
const UI=preload("res://scripts/atlas_ui.gd")
const PAGE_SIZE:=6
var heading: Label
var page_button: Button
var labels: Array[Label]=[]
var kitchen: Dictionary={}
var worker:=""
var by_ticket: Dictionary={}
var by_slot: Dictionary={}
var total_slots:=0
var page:=0

func _ready() -> void:
	custom_minimum_size=Vector2(312,84)
	UI.mark(self,"cook",1,2,19,UI.MINT)
	heading=UI.text(self,Rect2(27,0,265,24),"",15,UI.PAPER,750)
	page_button=UI.button(self,Rect2(240,0,82,24),"",next_page,13)
	UI.skin(page_button,UI.TILE,Color("519b99"),Color("25475d"),12)
	page_button.tooltip_text="Show the next six burners"
	for i in PAGE_SIZE:
		var label:=UI.text(self,Rect2(),"",14,UI.PAPER,660,HORIZONTAL_ALIGNMENT_CENTER)
		label.mouse_filter=MOUSE_FILTER_PASS
		labels.append(label)
	resized.connect(arrange)
	arrange()
	hide()

func arrange() -> void:
	page_button.position.x=size.x-82
	heading.size.x=size.x-(116 if page_button.visible else 30)
	var width:=floorf((size.x+4)/3)
	for i in labels.size():
		labels[i].position=Vector2((i%3)*width,28+28*floori(i/3.))
		labels[i].size=Vector2(width-4,24)

func refresh(state: Dictionary,worker_id: String) -> void:
	if state==kitchen and worker==worker_id:return
	kitchen=state
	worker=worker_id
	by_slot.clear()
	by_ticket.clear()
	total_slots=int(kitchen.get("capacity",0))
	for pan in kitchen.get("burners",[]):
		by_ticket[pan.taskId]=pan
		by_slot[int(pan.slot)]=pan
		total_slots=maxi(total_slots,int(pan.slot))
	if page*PAGE_SIZE>=total_slots:page=0
	show_slots()

func next_page() -> void:
	page+=1
	if page*PAGE_SIZE>=total_slots:page=0
	show_slots()

func show_slots() -> void:
	var capacity:=int(kitchen.get("capacity",0))
	var available:=int(kitchen.get("available",0))
	var occupied:=int(kitchen.get("occupied",0))
	var broken:=int(kitchen.get("disabled",0))
	heading.text="Shared burners    ·    %d of %d in use"%[occupied,capacity]
	if occupied>capacity:heading.text="Shared burners    ·    %d in use    ·    Full"%occupied
	if not capacity:heading.text="No heat    ·    Repair or install a range"
	heading.add_theme_color_override("font_color",UI.PAPER if available else UI.GOLD)
	tooltip_text="The crew shares all working burners. A ticket takes a burner when its pan starts."
	if broken:tooltip_text+="\n%d out of service."%broken
	custom_minimum_size.y=24 if total_slots==0 else 54 if total_slots<=3 else 82
	page_button.visible=total_slots>PAGE_SIZE
	var first:=1+page*PAGE_SIZE
	page_button.text="%d–%d   ›"%[first,mini(first+PAGE_SIZE-1,total_slots)]
	for i in PAGE_SIZE:
		var slot:=first+i
		var chip:=labels[i]
		chip.visible=slot<=total_slots
		if not chip.visible:continue
		var pan: Dictionary=by_slot.get(slot,{})
		var mine: bool=pan.get("workerId")==worker
		var worker_name: String=pan.get("workerName","")
		var occupied_before:=by_slot.keys().filter(func(n):return n<slot).size()
		var nameplate:="Free" if slot-occupied_before<=available else "Offline"
		var tint: Color=UI.DIM
		var shade: Color=UI.TILE
		if pan:
			nameplate="You" if mine else worker_name
			tint=UI.MINT if mine else UI.GOLD
			shade=Color("15524f") if mine else Color("503e2e")
		chip.text="%d   ·   %s"%[slot,nameplate]
		chip.tooltip_text=worker_name+"   /   "+pan.label if pan else "Burner %d   ·   %s"%[slot,nameplate]
		chip.add_theme_color_override("font_color",tint)
		chip.add_theme_stylebox_override("normal",UI.box(shade,Color.TRANSPARENT,10))
	arrange()
