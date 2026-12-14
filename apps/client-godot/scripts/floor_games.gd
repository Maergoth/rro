extends Control
## Front of house, dispatch and business activities share a physical worktop.
## Send only the chosen objects. The shift server resolves the result.
signal played(inputs: Array)
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("103e5d")
const GREEN=Color("007d7f")
const MID=Color("496c80")
const PALE=Color("e3f2f6")
const WHITE=Color("fbfeff")
const GOLD=Color("ffcd75")
const PEACH=Color("ffe6ce")
const MINT=Color("d3f5df")
const RED=Color("bb533a")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const STAFF=["server","cook","dishwasher","host-busser","manager","chef"]
const NAMES=["Server","Cook","Dishwasher","Host / Busser","Manager","Chef"]
const RESET=["Cup","Plate","Napkin","Saucer","Glass"]
const FOODS=["Garden salad","Tomato soup","Grilled toast"]
var buttons: Array[Button]=[]
var instruction: String
var trial: Dictionary
var inputs: Array=[]
var done:=false
var demand: Label
var round_id:=0
var spin:=0
var cards: Array=[]
var hint: Label
var conversation
var guest_style: Dictionary={}

func setup(challenge: Dictionary,phase: int) -> void:
	trial=challenge
	round_id=phase
	if trial.has("conversation"):
		conversation=preload("res://scripts/order_pad.gd").new()
		UI.place(self,conversation,Rect2(0,0,960,460))
		conversation.played.connect(func(values: Array):
			if done:return
			done=true
			inputs=values
			played.emit(values))
		conversation.setup(trial.conversation,guest_style)
		instruction=conversation.instruction
		return
	spin=int(trial.seed)+int(trial.variant)*7+phase
	match trial.kind:
		"dispatch":dispatch()
		"reset":reset_table()
		"seat":seat()
		"staff":staff()
		"order":order()
		"invoice":invoice()
		"budget":budget()

func box(parent: Control,bounds: Rect2,tint: Color,radius:=22) -> Panel:
	var plate:=Panel.new()
	plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel",UI.box(tint,Color.TRANSPARENT,radius))
	UI.place(parent,plate,bounds)
	return plate

func label(parent: Control,rect: Rect2,value: String,pt:=20,color:=INK,weight:=740) -> Label:
	return UI.text(parent,rect,value,pt,color,weight,CENTER)

func choice(index: int,rect: Rect2,fill:=PALE) -> Button:
	var b:=UI.button(self,rect,"",pick.bind(index))
	UI.skin(b,fill,Color.TRANSPARENT,Color("c8f4dc"),24)
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,GREEN,24,3))
	buttons.append(b)
	return b

func pick(index: int) -> void:
	if done or index in inputs:return
	get_tree().call_group("rro_audio","play_effect",{"seat":"door","reset":"ceramic","dispatch":"page","budget":"credit"}.get(trial.kind,"paper"))
	inputs.append(index)
	var b:=buttons[index]
	b.disabled=true
	b.add_theme_stylebox_override("disabled",UI.box(MINT,GREEN,24,2))
	var check:=box(b,Rect2(b.size.x-43,9,35,35),GREEN,18)
	label(check,Rect2(0,0,35,35),str(inputs.size()),18,WHITE)
	if trial.kind in ["dispatch","reset"]:
		if trial.kind=="reset":
			b.create_tween().tween_property(b,"modulate:a",.18,.18)
			for i in inputs.size():cards[i].modulate.a=.35
		if inputs.size()<trial.sequence.size():
			hint.text="%d of %d selected"%[inputs.size(),trial.sequence.size()]
			return
	done=true
	played.emit(inputs.duplicate())

func offset(i: int) -> int:
	return posmod(i-int(trial.target),3)

func banner(icon: String,caption: String,body: String) -> void:
	var sheet:=box(self,Rect2(12,7,936,109),INK,28)
	var medallion:=box(sheet,Rect2(22,18,73,73),GOLD,38)
	UI.mark(medallion,icon,13,13,47,INK)
	UI.text(sheet,Rect2(117,11,790,35),caption,17,GOLD,770)
	demand=UI.text(sheet,Rect2(117,45,804,51),body,25,WHITE,770)

func station(i: int,name_text: String,sub: String,tint: Color) -> Button:
	var b:=choice(i,Rect2(12+316*i,140,302,286),tint)
	label(b,Rect2(4,190,294,42),name_text,23)
	label(b,Rect2(4,234,294,32),sub,17,MID,640)
	return b

func seat() -> void:
	instruction="Seat the whole party at the smallest table that fits."
	var count:=2+spin%4
	var guests:=box(self,Rect2(12,7,936,109),INK)
	UI.text(guests,Rect2(28,13,400,34),"WALK-IN   /   PARTY OF "+str(count),18,GOLD,790)
	UI.text(guests,Rect2(28,47,450,44),"“One table together, please.”",23,WHITE,650)
	for i in count:
		UI.mark(guests,"player",877-64*(count-i),24,57,[WHITE,GOLD,Color("93ebdf")][i%3])
	for i in 3:
		var n: int=count+[0,-1,1+spin%2][offset(i)]
		var b:=station(i,"Table "+str(3*round_id+i+1),str(n)+" seats",[PEACH,PALE,MINT][i])
		var center:=Vector2(151,103)
		var chairs:=Control.new()
		chairs.mouse_filter=Control.MOUSE_FILTER_IGNORE
		UI.place(b,chairs,Rect2(0,0,302,190))
		chairs.draw.connect(func():
			for j in n:
				var p: Vector2=center+Vector2.from_angle(j*TAU/n-PI*.5)*74.
				chairs.draw_circle(p,17,INK)
				chairs.draw_circle(p-Vector2(0,2),13,Color("c58652"))
			chairs.draw_circle(center+Vector2(0,5),60,INK)
			chairs.draw_circle(center,59,Color("ab6436"))
			chairs.draw_circle(center,55,Color("efb17b"))
			for j in n:
				var p: Vector2=center+Vector2.from_angle(j*TAU/n-PI*.5)*36.
				chairs.draw_circle(p,12,WHITE)
				chairs.draw_circle(p,8,Color("d5e2e4"))
			chairs.draw_circle(center,9,GREEN)
			chairs.draw_circle(center-Vector2(1,3),6,Color("94be4a")))

func staff() -> void:
	instruction="Choose the role best suited to each job. This is a drill."
	var events:=["Four drinks are ready for table 6.","Two grill orders need cooking.","The clean plate rack is empty.","A party of five is waiting at the door.","A refund needs a manager’s approval.","The pass needs a final tasting."]
	var need:=spin%STAFF.size()
	banner("chat","LINEUP DRILL   /   "+["DINING ROOM","KITCHEN","SERVICE"][round_id],events[need])
	for i in 3:
		var j: int=(need+[0,1+spin%2,3+spin%3][offset(i)])%STAFF.size()
		var b:=station(i,NAMES[j],"Choose role",[MINT,PEACH,PALE][i])
		box(b,Rect2(82,29,138,138),WHITE,70)
		UI.mark(b,STAFF[j],103,50,96,INK)
		box(b,Rect2(104,155,94,13),GREEN,7)

func order() -> void:
	if trial.get("recipe"):
		order_from_menu(trial.recipe)
		return
	instruction="Listen to the guest and match their request to a dish."
	var requests:=["Something cold and leafy, no bread.","Something warm I can eat with a spoon.","I’d like something crisp from the toaster."]
	var need:=spin%3
	banner("guest","TABLE "+str(1+spin%12)+"    /    SEAT "+str(round_id+1),"“"+requests[need]+"”")
	for i in 3:
		var j: int=(need+offset(i)*(1+spin%2))%3
		var b:=station(i,FOODS[j],"Send order",PALE)
		tableware(b,Vector2(151,102),j+5)

func order_from_menu(recipe: Dictionary) -> void:
	const Art=preload("res://scripts/menu_editor.gd")
	const Side=preload("res://scripts/side_plate.gd")
	var part: String=recipe.get("orderPart",["main","side","drink"][round_id])
	var drinks:=part=="drink"
	var sides:=part=="side"
	var names: Array=recipe.get("options",[])
	var art_ids: Array=recipe.get("optionIds",[])
	# Old stored orders from before per-ticket menu options.
	if names.is_empty():
		names=["Orange fizz","Berry cooler","Lime soda","Plain soda","Sunset cocktail"] if drinks else ["Tomato","Herb butter","Caramelized onion"] if sides else ["House burger","Butter-basted steak","Onion steak duo"]
		art_ids=["orange","berry","lime","soda","sunset"] if drinks else ["house","special","tasting"]
	var sides_menu: bool=sides and art_ids[0] in ["fries","salad","potatoes","vegetables"]
	var request: String="I’d like the "+str(recipe.get("name",recipe.cut)).to_lower()+"."
	instruction="Pick the main course the guest requested."
	if sides:
		request="Could I have the "+str(recipe.side).to_lower()+", please?"
		instruction="Pick the side the guest requested." if sides_menu else "Confirm the topping."
	elif drinks:
		request="Could I have a "+str(recipe.drink).to_lower()+", please?"
		instruction="Take the drink order so the bar can start mixing."
	banner("guest","GUEST ORDER    /    "+part.to_upper(),"“"+request+"”")
	var count:=names.size()
	var width:=minf(302.,(936.-(count-1)*12.)/count)
	var span:=width+12.
	for i in count:
		var id: String=art_ids[i]
		var center:=480.+(i-.5*(count-1))*span
		var tile:=choice(i,Rect2(center-width*.5,140,width,286),PALE)
		var title:=label(tile,Rect2(8,181,width-16,56),names[i],19 if count>3 else 22)
		title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		var clue: String={"house":"Burger","special":"Herb butter","tasting":"Caramelized onion"}.get(id,"")
		if drinks:clue={"orange":"Citrus","berry":"Berries","lime":"Lime","soda":"Sparkling","sunset":"Cocktail"}.get(id,"")
		if sides:clue="Side" if sides_menu else "Topping"
		label(tile,Rect2(5,238,width-10,32),clue,16,MID,640)
		var art
		if drinks:
			art=Art.Glass.new()
			art.drink=id
			UI.place(tile,art,Rect2(width*.5-68,27,80,80))
			art.scale=Vector2(1.7,1.7)
		elif sides_menu:
			art=Side.new()
			art.dish=id
			UI.place(tile,art,Rect2(width*.5-78,20,157,157))
		else:
			art=Art.Plate.new()
			art.dish=id
			art.side_only=sides
			art.paired=id=="tasting" and recipe.get("courses",1)==2
			UI.place(tile,art,Rect2(width*.5-78,20,100,100))
			art.scale=Vector2(1.57,1.57)
		art.mouse_filter=Control.MOUSE_FILTER_IGNORE

func tableware(parent: Control,p: Vector2,kind: int) -> void:
	var art:=Control.new()
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(parent,art,Rect2(Vector2.ZERO,parent.size))
	art.draw.connect(draw_ware.bind(art,p,kind))

func draw_ware(art: Control,p: Vector2,kind: int) -> void:
	art.draw_circle(p+Vector2(3,6),72,Color("10406423"))
	if kind==2:
		art.draw_rect(Rect2(p.x-50,p.y-60,100,120),Color("ef7355"))
		art.draw_colored_polygon(PackedVector2Array([p+Vector2(-50,-60),p+Vector2(50,60),p+Vector2(-50,60)]),Color("ffad72"))
		for d in [24,36]:art.draw_line(p+Vector2(-50,d),p+Vector2(50,d),WHITE,5)
		return
	var radius:=71 if kind>=5 or kind==1 else 58
	art.draw_circle(p,radius,INK)
	art.draw_circle(p,radius-3,WHITE)
	art.draw_circle(p,radius-14,Color("c6e4eb"))
	art.draw_circle(p,radius-19,WHITE)
	match kind:
		0,4:
			if kind==0:art.draw_arc(p+Vector2(42,0),15,-1.8,1.8,18,WHITE,10,true)
			art.draw_circle(p,39,Color("9ebcca"))
			art.draw_circle(p,36,WHITE)
			art.draw_circle(p,30,Color("87412d") if kind==0 else Color("6ec5ea"))
			art.draw_arc(p,21,3.3,5.1,16,WHITE,4,true)
		5:
			for i in 15:
				art.draw_circle(p+Vector2.from_angle(i*2.4)*(15+i*1.9),16,[Color("569f4f"),Color("98c744"),Color("508441")][i%3])
			for i in 4:art.draw_circle(p+Vector2.from_angle(i*1.6)*32.,9,Color("e84f36"))
		6:
			art.draw_circle(p,53,Color("ee693f"))
			art.draw_arc(p,27,-1.4,3.2,42,Color("ffe1a1"),6,true)
			art.draw_circle(p,9,Color("70a344"))
		7:
			art.draw_rect(Rect2(p.x-41,p.y-35,82,78),Color("a55023"))
			art.draw_rect(Rect2(p.x-34,p.y-29,68,64),Color("e4a24c"))
			for i in 3:art.draw_line(p+Vector2(-27,-12+i*17),p+Vector2(23,-22+i*17),Color("b4632f"),6,true)
			art.draw_rect(Rect2(p.x-8,p.y-9,24,18),Color("ffec95"))

func reset_table() -> void:
	instruction="Clear the table in the order shown on the bus tub."
	var rail:=box(self,Rect2(13,9,934,89),INK)
	UI.text(rail,Rect2(20,0,152,89),"BUS TUB   ›",18,GOLD,820)
	for i in trial.sequence.size():
		var tile:=box(rail,Rect2(157+151*i,20,141,49),WHITE,24)
		label(tile,Rect2(0,0,141,49),str(i+1)+"  "+RESET[int(trial.sequence[i])],17)
		cards.append(tile)
	box(self,Rect2(12,124,936,243),Color("cc8854"),35)
	for i in 5:
		var b:=choice(i,Rect2(27+183*i,144,175,200),Color("f7c995"))
		tableware(b,Vector2(87,85),i)
		label(b,Rect2(0,157,175,36),RESET[i],17)
	hint=label(self,Rect2(15,388,930,46),"Tap the first item to clear it.",19,GREEN)

func dispatch() -> void:
	instruction="Send help to the three most urgent stations, shortest time left first."
	var rail:=box(self,Rect2(13,12,934,82),INK)
	label(rail,Rect2(0,0,934,82),"Dispatch order     1     ›     2     ›     3",24,WHITE)
	for i in 5:
		var priority: int=trial.sequence.find(float(i))
		if priority<0:priority=trial.sequence.find(i)
		var secs:=5+spin%6+priority*12 if priority>=0 else 48+i*5
		var j: int=(i+spin)%STAFF.size()
		var b:=choice(i,Rect2(12+189*i,118,178,251),PALE)
		box(b,Rect2(41,26,96,96),WHITE,48)
		UI.mark(b,STAFF[j],55,40,68,INK)
		label(b,Rect2(0,128,178,42),NAMES[j],18)
		label(b,Rect2(0,169,178,52),str(secs)+" sec",25,RED if secs<20 else GREEN)
	hint=label(self,Rect2(15,388,930,46),"Choose three stations.",19,GREEN)

func invoice() -> void:
	instruction="Check the supplier’s delivery. Choose the receipt with the correct total."
	var units:=2+spin%5
	var rate:=3+(spin>>4)%8
	var goods: String=["Coffee","Milk","Citrus"][round_id]
	banner("manager","DELIVERY   /   "+goods.to_upper(),"%d cases at $%d each. Which receipt is right?"%[units,rate])
	for i in units:
		var x:=480-49*units+98*i
		var crate:=box(self,Rect2(x,137,85,75),Color("e7ae6a"),9)
		box(crate,Rect2(4,14,77,7),Color("a86a40"),3)
		box(crate,Rect2(4,55,77,7),Color("a86a40"),3)
		label(crate,Rect2(0,18,85,38),"$"+str(rate),19)
	for i in 3:
		var total: int=units*rate+[0,rate,-1-spin%3][offset(i)]
		var b:=choice(i,Rect2(28+i*308,240,288,203),PALE)
		var slip:=box(b,Rect2(30,12,228,178),WHITE,7)
		label(slip,Rect2(0,9,228,38),goods+"   /   "+str(901+i),18,MID)
		label(slip,Rect2(0,51,228,55),"$"+str(total)+".00",29,GREEN)
		for n in 22:
			UI.block(slip,Rect2(34+n*7,120,2+((n+i)%4),34),INK)

func budget() -> void:
	instruction="Pick the biggest upgrade you can afford while keeping payroll covered."
	var reserve:=50*(3+spin%5)
	var goal:=50*(4+(spin>>3)%8)
	var wallet:=goal+reserve+(spin%3)*10
	banner("owner","CASH ON HAND   /   $"+str(wallet),"Keep $%d for payroll. Maximize new seats."%reserve)
	for i in 3:
		var level: int=[0,1,-1][offset(i)]
		var seats:=6+2*level
		var b:=station(i,"$"+str(goal+50*level),"Add %d seats"%seats,PALE)
		for j in seats:
			var x:=151-seats*14+56*(j%4)
			var y:=40+floori(j/4.)*73
			box(b,Rect2(x,y,42,48),INK,9)
			box(b,Rect2(x+3,y+3,36,25),Color("eda965"),6)
			box(b,Rect2(x+2,y+30,38,14),Color("c47549"),5)
			for dx in [4,31]:box(b,Rect2(x+dx,y+45,6,12),INK,2)
