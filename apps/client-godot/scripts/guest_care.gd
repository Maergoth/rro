extends Control
## A manager can preview multiple offers. Only a confirmed offer spends money.
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("103e5d")
const SEA=Color("007c84")
const MID=Color("45657b")
const PALE=Color("e4f4f7")
const MINT=Color("adf1cc")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
var game
var card: Panel
var title: Label
var info: Label
var explanation: Label
var pages: Label
var forward: Button
var options: Dictionary={}
var confirm: Button
var current: Dictionary={}
var selected: Dictionary={}
var version:=""
var command:=""
var notice:=""

func setup(host) -> void:
	game=host
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.block(self,Rect2(0,0,1600,900),Color("082a49af"))
	card=Panel.new()
	card.add_theme_stylebox_override("panel",UI.box(Color("fcfeff"),Color.TRANSPARENT,42))
	UI.place(self,card,Rect2(344,154,912,592))
	UI.mark(card,"manager",40,36,54,SEA)
	UI.text(card,Rect2(112,30,430,60),"Guest care",38,INK,860,HORIZONTAL_ALIGNMENT_LEFT,true)
	var back:=UI.button(card,Rect2(690,35,180,54),"Back to floor",close,18)
	UI.skin(back,INK,INK,Color("276485"),27)
	title=UI.text(card,Rect2(47,107,627,53),"",26,INK,820)
	info=UI.text(card,Rect2(48,161,801,42),"",19,MID,600)
	pages=UI.text(card,Rect2(611,108,100,48),"",18,SEA,770,CENTER)
	forward=UI.button(card,Rect2(717,107,153,49),"Next table",next,17)
	UI.skin(forward,SEA,SEA,Color("0b959c"),23)
	explanation=UI.text(card,Rect2(47,401,811,72),"",19,SEA,740)
	explanation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	confirm=UI.button(card,Rect2(47,491,819,61),"Select an offer",send,21)
	UI.skin(confirm,SEA,SEA,Color("078b95"),30)
	game.send_movement(Vector2.ZERO)
	game.current_floor.set_process(false)
	refresh()

func affected() -> Array:
	return game.latest_snapshot.parties.filter(func(p):return p.get("recovery",{}).get("eligible",false))

func next() -> void:
	if command!="":return
	notice=""
	var list:=affected()
	if list.is_empty():close();return
	var index:=list.find_custom(func(p):return p.id==current.get("id"))
	current=list[(index+1)%list.size()]
	refresh()

func refresh() -> void:
	if command!="":return
	var list:=affected()
	if list.is_empty():close();return
	var index:=list.find_custom(func(p):return p.id==current.get("id"))
	current=list[maxi(index,0)]
	pages.text="%d of %d"%[maxi(index,0)+1,list.size()]
	forward.visible=list.size()>1
	pages.visible=forward.visible
	var rec: Dictionary=current.recovery
	var key:=str(current.id,rec)
	if key==version:return
	version=key
	for opt in options.values():
		opt.hide()
		opt.queue_free()
	options.clear()
	selected={}
	confirm.disabled=true
	confirm.text="Choose an offer"
	title.text="%s    /    %d guests    ·    %s −%d"%[current.tableLabel,current.size,str(rec.dimension).capitalize(),rec.loss]
	info.text="One offer before departure. You can restore up to half the loss."
	if rec.has("complaint"):info.text="“%s”    ·    One offer can restore up to half the loss."%rec.complaint
	var best:=0
	for offer in rec.options:
		var x:=46+options.size()*279
		var b:=UI.button(card,Rect2(x,224,263,157),"",preview.bind(offer),18)
		options[offer.id]=b
		UI.skin(b,PALE,PALE,Color("caefea"),26)
		var value:=("Free" if offer.costCents==0 else "$%.0f from house"%(offer.costCents/100.))
		var gain:="Restore %d"%offer.offset
		if offer.offset<=best:
			gain="No extra benefit"
			b.disabled=true
		elif not offer.affordable:
			gain="Insufficient funds"
			b.disabled=true
		best=maxi(best,int(offer.offset))
		UI.text(b,Rect2(6,18,251,42),offer.label,20,INK,820,CENTER)
		UI.text(b,Rect2(6,62,251,37),value,18,MID,650,CENTER)
		UI.text(b,Rect2(6,100,251,38),gain,18,SEA if not b.disabled else MID,760,CENTER)
	explanation.text=notice if not notice.is_empty() else "Choose a response to preview its effect. The original mistake stays on the review."

func preview(offer: Dictionary) -> void:
	if command!="":return
	notice=""
	selected=offer
	for key in options:
		var fill:=MINT if key==offer.id else PALE
		UI.skin(options[key],fill,SEA if key==offer.id else PALE,Color("caefea"),26)
	explanation.text="%s    ·    %s loss falls from %d to %d. You can still change your choice."%[current.tableLabel,str(current.recovery.dimension).capitalize(),current.recovery.loss,current.recovery.loss-offer.offset]
	confirm.disabled=false
	confirm.text="Confirm apology" if not offer.costCents else "Confirm    ·    Spend $%.2f from restaurant funds"%(offer.costCents/100.)

func send() -> void:
	if selected.is_empty() or command!="":return
	confirm.disabled=true
	confirm.text="Sending offer…"
	command=game.realtime.send_command("manager.recover",game.current_shift_id,{
		"partyId":current.id,"choice":selected.id,
		"preview":{"dimension":current.recovery.dimension,"offset":selected.offset,"costCents":selected.costCents}})

func reject_offer(message: String) -> void:
	command=""
	notice=message
	version=""
	refresh()

func close() -> void:
	if is_instance_valid(game.current_floor):game.current_floor.set_process(true)
	game.care_window=null
	hide()
	queue_free()
