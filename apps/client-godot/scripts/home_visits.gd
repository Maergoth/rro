extends Control
## The same keyring can be opened from the housing market and from inside
## a home. A friend code identifies a character. It is never a house key.
signal join(owner_id:String)
signal closed
const UI=preload("res://scripts/atlas_ui.gd")
const Backdrop=preload("res://scripts/career_sky.gd")
const PATH:="/v1/housing/visits"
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
var ui
var has_home:=false
var family:=false
var in_room:=false
var contacts:={}
var controls:={}
var status:Label
var body:Control
var friends:ScrollContainer
var busy:=false
var scroll_top:=0
var code_input:LineEdit
var message:=""

func setup(host,resident:bool,managing:=false) -> void:
	ui=host
	has_home=resident
	in_room=managing
	var sky:=Backdrop.new()
	sky.soft=true
	UI.place(self,sky,Rect2(0,0,1600,900))
	controls.back=UI.back_button(self,Rect2(40,32,136,56),back)
	ui.label(self,Rect2(205,22,645,74),"Access" if in_room else "Home visits",38,WHITE,880)
	controls.refresh=ui.button(self,Rect2(790,32,164,56),"Refresh",refresh,WHITE,SEA,18)
	status=ui.label(self,Rect2(40,818,1520,73),"",19,INK,740,CENTER)
	ui.game.status_label=status
	refresh()

func back() -> void:
	if not busy:closed.emit()

func refresh() -> void:
	if busy:return
	busy=true
	status.text="Checking invitations…"
	ui.game.api.get_json(PATH,loaded)

func change(payload:Dictionary,confirmation:String) -> void:
	if busy:return
	busy=true
	message=confirmation
	status.text="Saving…"
	ui.game.api.post_json(PATH,payload,loaded)

func loaded(ok:bool,result:Dictionary,_code:int) -> void:
	if not is_inside_tree() or is_queued_for_deletion():return
	busy=false
	if not ok:
		status.text=result.get("error",{}).get("message","Couldn’t load visits. Try Refresh.")
		message=""
		return
	contacts=result
	if result.has("wardrobe") and ui.game.bootstrap.get("character",{}).has("styleShop"):
		ui.game.bootstrap.character.styleShop.wardrobe=result.wardrobe
	status.text=message
	message=""
	ui.game.bootstrap.homeInvites=contacts.homes.filter(func(h):return h.access=="invite").size()
	rebuild()

func rebuild() -> void:
	if is_instance_valid(friends):scroll_top=friends.scroll_vertical
	if is_instance_valid(body):
		body.hide()
		body.queue_free()
	controls={"back":controls.back,"refresh":controls.refresh,"friends":{},"homes":{}}
	body=Control.new()
	body.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(self,body,Rect2(0,0,1600,900))
	var code:Panel=ui.panel(body,Rect2(976,26,585,66),INK,33)
	ui.label(code,Rect2(22,6,184,54),"Your friend code",18,Color("b5e5ed"),710)
	ui.label(code,Rect2(196,6,215,54),contacts.code,23,WHITE,850,CENTER)
	controls.copy=ui.button(code,Rect2(431,9,143,48),"Copy",copy,MINT,SEA,18)
	show_homes()
	show_friends()

func copy() -> void:
	DisplayServer.clipboard_set(contacts.code)
	status.text="Friend code copied."

func list_in(parent:Control,area:Rect2) -> ScrollContainer:
	var list:=ScrollContainer.new()
	list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus=true
	UI.place(parent,list,area)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",9)
	list.add_child(stack)
	return list

func row(list:ScrollContainer,w:int,h:int,fill:Color) -> Panel:
	var card:Panel=ui.panel(list.get_child(0),Rect2(0,0,w,h),fill,20)
	card.custom_minimum_size=Vector2(w,h)
	return card

func empty(parent:Control,top:int,width:int,title:String,caption:String,mark:String) -> void:
	ui.mark(parent,width*.5-43,top,86,mark,PALE,SEA)
	ui.label(parent,Rect2(15,top+96,width-30,52),title,25,INK,820,CENTER)
	var note:Label=ui.label(parent,Rect2(54,top+146,width-108,92),caption,18,MID,620,CENTER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func show_homes() -> void:
	var pad:Panel=ui.panel(body,Rect2(39,115,598,704),WHITE,38,true)
	if in_room:
		ui.label(pad,Rect2(32,18,536,54),"In your home",30,INK,850)
		ui.label(pad,Rect2(32,80,536,36),"Revoking access ends a visit immediately.",18,MID,650)
		var here:Array=contacts.friends.filter(func(person):return person.here)
		if not here:
			empty(pad,232,598,"No visitors yet","Invite a friend with their code or choose a teammate from your list.","crew")
			return
		var present:=list_in(pad,Rect2(24,135,554,541))
		for person in here:
			var card:=row(present,528,86,MINT)
			ui.mark(card,16,17,52,"player",WHITE,SEA)
			ui.label(card,Rect2(84,7,416,40),person.name,21,INK,820)
			ui.label(card,Rect2(84,43,416,33),"Can rearrange furniture" if person.canMove else "Visit only",17,SEA,680)
		return
	ui.label(pad,Rect2(32,18,536,54),"Invitations & keys",30,INK,850)
	ui.label(pad,Rect2(32,80,536,36),"Sleep in a home with a key to move in.",18,MID,650)
	if not contacts.homes:
		empty(pad,232,598,"No invitations yet","Share your friend code with your host, then refresh to see their invitation.","home")
		return
	var list:=list_in(pad,Rect2(24,135,554,541))
	for home in contacts.homes:
		var guest:bool=home.access=="invite"
		var resident:bool=home.get("resident",false)
		var card:=row(list,528,172,PALE)
		ui.label(card,Rect2(20,8,484,34),home.ownerName+"   ·   "+home.name,21,INK,830)
		ui.label(card,Rect2(20,42,484,30),home.regionName+"   ·   "+("Living here" if resident else "One visit" if guest else "House key"),17,MID,670)
		ui.label(card,Rect2(20,70,484,30),"Can rearrange furniture" if home.canMove else "Furniture stays in place",16,SEA,720)
		var visit:Button=ui.button(card,Rect2(19,108,136 if resident else 241,47),"Visit",enter.bind(home.ownerId),LIME,INK,18)
		var drop:Button=ui.button(card,Rect2(335 if resident else 275,108,172 if resident else 232,47),"Decline" if guest else "Return key",change.bind(
			{"action":"decline","ownerId":home.ownerId},"Invitation declined." if guest else "Key returned."),WHITE,CORAL,17)
		controls.homes[home.ownerId]={"visit":visit,"decline":drop}
		if resident:
			var leave:Button=ui.button(card,Rect2(166,108,158,47),"Move out",change.bind(
				{"action":"clear-spawn","ownerId":home.ownerId},"Moved out. You still have a key."),WHITE,INK,17)
			leave.tooltip_text="Clear this spawn point and stop sharing furniture bonuses. Keep your key."
			controls.homes[home.ownerId].move_out=leave

func enter(owner_id:String) -> void:
	if not busy:join.emit(owner_id)

func show_friends() -> void:
	var pad:Panel=ui.panel(body,Rect2(660,115,901,704),WHITE,38,true)
	ui.label(pad,Rect2(31,17,820,55),"Your guest list",30,INK,850)
	if not has_home:
		empty(pad,223,901,"Start hosting","Buy or rent a home to invite friends and give out keys.","home")
		return
	ui.label(pad,Rect2(32,75,851,39),"Invites last 30 minutes. Key holders can sleep here to move in and share bonuses.",18,MID,650)
	code_input=LineEdit.new()
	code_input.max_length=24
	code_input.placeholder_text="Enter a friend code"
	code_input.add_theme_font_override("font",UI.font(710))
	code_input.add_theme_font_size_override("font_size",19)
	code_input.add_theme_color_override("font_color",INK)
	code_input.add_theme_color_override("font_placeholder_color",MID)
	code_input.add_theme_color_override("caret_color",INK)
	for mode in ["normal","focus"]:
		var style:=UI.box(PALE,SEA if mode=="focus" else Color.TRANSPARENT,22,2)
		style.content_margin_left=20
		code_input.add_theme_stylebox_override(mode,style)
	UI.place(pad,code_input,Rect2(29,132,438,56))
	controls.invite=ui.button(pad,Rect2(482,132,183,56),"Invite",by_code.bind("invite"),LIME,INK,18)
	controls.key=ui.button(pad,Rect2(680,132,190,56),"Give key",by_code.bind("key"),GOLD,INK,18)
	ui.label(pad,Rect2(34,209,824,35),"Friends & crew",22,INK,820)
	ui.label(pad,Rect2(34,247,839,33),"Guests can visit the family home but can’t move furniture." if family else "Moving furniture never includes buying, storing or changing the floor plan.",17,MID,630)
	if not contacts.friends:
		empty(pad,344,901,"Add your first visitor","Friends you’ve invited will appear here. Everyone starts with visit-only access.","crew")
		return
	friends=list_in(pad,Rect2(24,298,861,380))
	for person in contacts.friends:access_row(person)
	friends.set_deferred("scroll_vertical",scroll_top)

func by_code(access:String) -> void:
	var code:=code_input.text.strip_edges().to_upper()
	if code.is_empty():
		status.text="Enter the friend code shown on their Visits screen."
		code_input.grab_focus()
		return
	change({"action":"grant","code":code,"access":access,"canMove":false},"Invitation sent." if access=="invite" else "Key issued.")

func access_row(person:Dictionary) -> void:
	var active:bool=person.access!="none"
	var held:bool=person.access=="key"
	var card:=row(friends,835,86,MINT if active else PALE)
	var name_label:Label=ui.label(card,Rect2(18,7,244,41),person.name,19,INK,840)
	name_label.tooltip_text=person.name
	var state:="Roommate" if person.get("resident",false) else "Key holder" if held else "Invited" if active else "No access"
	if person.here:state+="   ·   Here now"
	ui.label(card,Rect2(18,44,251,31),state,16,SEA if active else MID,720)
	var buttons:={}
	if not active:
		buttons.invite=ui.button(card,Rect2(510,20,140,46),"Invite",grant.bind(person,"invite",false),WHITE,SEA,17)
		buttons.key=ui.button(card,Rect2(664,20,154,46),"Give key",grant.bind(person,"key",false),GOLD,INK,17)
	else:
		if not held:
			buttons.key=ui.button(card,Rect2(270,20,139,46),"Give key",grant.bind(person,"key",person.canMove),GOLD,INK,17)
		if not family:
			buttons.move=ui.button(card,Rect2(423,20,232,46),("✓  " if person.canMove else "○  ")+"Move furniture",
				grant.bind(person,person.access,not person.canMove),INK if person.canMove else WHITE,WHITE if person.canMove else SEA,16)
		buttons.revoke=ui.button(card,Rect2(668,20,149,46),"Revoke",grant.bind(person,"none",false),WHITE,CORAL,17)
	controls.friends[person.id]=buttons

func grant(person:Dictionary,access:String,can_move:bool) -> void:
	var note:String=person.name+(" can move furniture." if can_move else " can visit.")
	if access=="none":note="Access revoked for "+person.name+"."
	change({"action":"grant","friendId":person.id,"access":access,"canMove":can_move},note)
