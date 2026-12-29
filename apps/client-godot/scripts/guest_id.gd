extends Panel
## One guest and the document in their hand. Only the shift can adjudicate.
signal decision(fields:Dictionary)
signal returned
const UI=preload("res://scripts/atlas_ui.gd")
const Portrait=preload("res://scripts/career_portrait.gd")
const Appearance=preload("res://runtime3d/appearance.gd")
const Reaction=preload("res://scripts/guest_reaction.gd")
const Bindings=preload("res://scripts/control_bindings.gd")
const Clearance=preload("res://scripts/shift_clearance.gd")
const INK:=Color("173745")
const SEA:=Color("006960")
const RED:=Color("a13636")
const FRAME:=Vector2(802,470)
var party:=""
var card:Dictionary={}
var pending:=false
var host
var desk:Control
var accept:Button
var refuse:Button
var message:Label
var command:=""
var back:Button
var choices:Array[Button]=[]
var seat_buttons:Dictionary={}

func _ready() -> void:
	add_theme_stylebox_override("panel",UI.box(Color("061722ac"),Color.TRANSPARENT,0))
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index=80
	resized.connect(_fit)

func _fit() -> void:
	if not is_instance_valid(desk):return
	var band:=Clearance.band(self,host)
	var k:=minf(1.26,minf((size.x-24)/FRAME.x,(band.y-band.x-24)/FRAME.y))
	desk.scale=Vector2.ONE*maxf(.1,k)
	desk.position=((Vector2(size.x,band.x+band.y)-FRAME*desk.scale)*.5).round()

func _input(event:InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey:return
	# Don't let Esc release the whole party, or hand notes and tablet keys
	# to an editor behind the ID. Only a deliberate press on a choice acts.
	var code:=Bindings.code(event)
	if code not in [KEY_ESCAPE,KEY_N,KEY_P,KEY_E,KEY_TAB,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo or pending:return
	if code==KEY_ESCAPE:
		_return()
		return
	if code in [KEY_N,KEY_P] or choices.is_empty():return
	var index:=choices.find(get_viewport().gui_get_focus_owner())
	if code in [KEY_E,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		if index<0:choices.front().grab_focus()
		else:choices[index].pressed.emit()
		return
	var step:=-1 if code in [KEY_LEFT,KEY_UP] or (code==KEY_TAB and event.shift_pressed) else 1
	if code in [KEY_UP,KEY_DOWN] and card.is_empty():step*=4
	choices[0 if index<0 else posmod(index+step,choices.size())].grab_focus()

func _start() -> void:
	choices.clear()
	seat_buttons.clear()
	if is_instance_valid(desk):
		remove_child(desk)
		desk.queue_free()
	desk=Panel.new()
	desk.add_theme_stylebox_override("panel",UI.box(Color("102a38"),Color("43616b"),24,2))
	UI.place(self,desk,Rect2(Vector2.ZERO,FRAME))
	_fit()
	pending=false
	back=UI.button(desk,Rect2(662,14,121,40),"Hand back",_return,16)
	UI.skin(back,Color("1f4153"),UI.MINT,SEA)

func _portrait(parent:Control,rect:Rect2,key:String,style:Dictionary,photo:bool) -> void:
	var face:=Portrait.new()
	face.name="Photo" if photo else "Guest"
	face.set_meta("identity",key)
	UI.place(parent,face,rect)
	face.setup_look(style)
	face.set_process(false)
	var lens:=face.surface.get_camera_3d()
	lens.size=.87 if photo else .99
	lens.position.y=1.84
	face.actor.rotation.y=0. if photo else .13
	face.actor.pose(0,0.)
	# Freeze both prints. A resize or a new document refreshes these views.
	face.surface.render_target_update_mode=SubViewport.UPDATE_ONCE

func inspect(game,info:Dictionary,result:Dictionary={}) -> void:
	if card==info and is_instance_valid(message):
		# A mistaken answer leaves the same document in hand.
		pending=false
		for b in choices:b.disabled=false
		message.text=result.get("message","Compare the face, date of birth and expiration.")
		message.add_theme_color_override("font_color",UI.GOLD)
		return
	host=game
	card=info
	party=info.partyId
	_start()
	var index:=int(card.seat)-1
	var key:=party+"/"+str(index)
	var look:=Reaction.guest_style(host,party,index+1) if host else {}
	if look.is_empty():look=Appearance.visitor(key,index)
	var photo_key:String=card.photoKey
	var photo_index:=int(photo_key.get_file())
	var player:=Reaction.seated_player(host.latest_snapshot,party,photo_index+1) if host else {}
	var photo:=look if photo_key==key else Appearance.account(player) if player else Appearance.visitor(photo_key,photo_index)
	var printed:String=player.get("name",Appearance.visitor_name(photo_key))
	UI.text(desk,Rect2(24,12,210,44),"Seat %d"%(index+1),24,UI.PAPER,760,0,true)
	UI.text(desk,Rect2(235,12,425,44),"Today   "+_date(card.today)+"      •      Ages 21+",18,UI.MINT,680)
	var surround:=Panel.new()
	surround.add_theme_stylebox_override("panel",UI.box(Color("28555c"),Color.TRANSPARENT,14))
	UI.place(desk,surround,Rect2(21,69,221,267))
	_portrait(surround,Rect2(0,0,221,267),key,look,false)
	var paper:=Panel.new()
	paper.name="Credential"
	paper.add_theme_stylebox_override("panel",UI.box(Color("fff1d0"),Color("ffdc91"),17,2))
	UI.place(desk,paper,Rect2(256,69,525,267))
	UI.text(paper,Rect2(19,6,340,44),printed,25,SEA,820,0,true)
	UI.text(paper,Rect2(366,9,140,40),"PHOTO ID",16,SEA,850,HORIZONTAL_ALIGNMENT_RIGHT,false,2)
	UI.block(paper,Rect2(0,53,525,5),SEA)
	UI.block(paper,Rect2(19,73,148,175),Color("a3c9c5"))
	_portrait(paper,Rect2(19,73,148,175),photo_key,photo,true)
	for i in 2:
		var y:=70+66*i
		UI.text(paper,Rect2(188,y,296,21),"DATE OF BIRTH" if i==0 else "EXPIRES",13,SEA,810,0,false,2)
		UI.text(paper,Rect2(188,y+19,304,40),_date(card.born if i==0 else card.expires),27,INK,760)
	UI.block(paper,Rect2(188,207,310,1),Color("c5c6a9"))
	UI.text(paper,Rect2(188,214,310,32),"No.  "+str(card.number),16,INK,700,0,false,2)
	message=UI.text(desk,Rect2(20,342,762,46),result.get("message","Compare the face, date of birth and expiration."),18,UI.GOLD if result else UI.PAPER,630,HORIZONTAL_ALIGNMENT_CENTER)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	refuse=UI.button(desk,Rect2(21,392,371,58),"Refuse ID",_decide.bind("refuse"),20)
	accept=UI.button(desk,Rect2(408,392,373,58),"Accept ID",_decide.bind("accept"),20)
	UI.skin(refuse,RED,UI.PAPER,RED.lightened(.14),13)
	UI.skin(accept,SEA,UI.PAPER,SEA.lightened(.14),13)
	choices.assign([refuse,accept,back])

static func _date(iso:String) -> String:
	var months:=["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
	return "%s %d, %s"%[months[int(iso.substr(5,2))-1],int(iso.substr(8,2)),iso.left(4)]

func _decide(action:String) -> void:
	if pending or card.is_empty():return
	pending=true
	for b in choices:b.disabled=true
	message.text="Checking…"
	decision.emit({"idNumber":card.number,"idDecision":action,"seat":int(card.seat)})

func _return() -> void:
	if not pending:returned.emit()

func _connect_guest(game,id:String) -> void:
	host=game
	party=id
	_start()
	decision.connect(_send)
	host.realtime.command_acknowledged.connect(_ack)
	host.realtime.command_rejected.connect(_error)

# Dropping an open cocktail identifies the guest directly. Keep the glass
# with the server while the guest fetches a card, including on refusal.
func at_seat(game,id:String,seat:int) -> void:
	_connect_guest(game,id)
	UI.text(desk,Rect2(26,181,750,82),"Asking Seat %d for ID…"%seat,26,UI.PAPER,760,HORIZONTAL_ALIGNMENT_CENTER,true)
	choices.append(back)
	_send({"seat":seat})

# A subsequent round is ordered at the POS, but guests present cards at their seats.
func seats(game,id:String,available:Array) -> void:
	_connect_guest(game,id)
	UI.text(desk,Rect2(26,14,603,44),"Ask a guest for ID",26,UI.PAPER,760,0,true)
	var scroll:=ScrollContainer.new()
	UI.place(desk,scroll,Rect2(20,78,760,360))
	var grid:=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",12)
	scroll.add_child(grid)
	for n in available:
		var b:=UI.button(grid,Rect2(),"Seat %d"%n,_send.bind({"seat":n}),20)
		b.custom_minimum_size=Vector2(174,64)
		choices.append(b)
		seat_buttons[n]=b
	choices.append(back)

func refresh_seats(available:Array) -> void:
	if not available or (card and not available.has(int(card.seat))):
		returned.emit()
		return
	# Keep the remaining buttons still if a colleague checked a different seat.
	for seat in seat_buttons:
		var b:Button=seat_buttons[seat]
		if not available.has(seat) and not b.disabled:
			b.disabled=true
			b.text="Seat %d   ✓"%seat
			choices.erase(b)

func _send(fields:Dictionary) -> void:
	if command:return
	pending=true
	for b in choices:b.disabled=true
	fields.partyId=party
	command=host.realtime.send_command("bar.id",host.current_shift_id,fields)

func _ack(id:String,reply:Dictionary) -> void:
	if not command or command!=id or not visible:return
	command=""
	if reply.has("idCard"):
		inspect(host,reply.idCard,reply.get("idResult",{}))
		return
	host.show_status(reply.get("idResult",{}).get("message",reply.get("message","ID checked.")))
	returned.emit()

func _error(id:String,reason:String) -> void:
	if command and id==command and visible:
		host.show_status(reason)
		returned.emit()
