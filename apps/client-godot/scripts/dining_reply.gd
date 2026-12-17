extends "res://scripts/crew_caption.gd"
## Only a present waiter asks for the next choice. A server-confirmed
## receipt carries that same worker's identity after they leave the table.
const PROMPTS:={
	"drink":"Welcome! What can I get you to drink?",
	"starter":"Would you like to start with anything?",
	"main":"What would you like for your main course?",
	"dessert":"Can I tempt you with dessert?",
	"refill":"What can I bring you to drink?",
	"check":"Shall I bring the check?"
}
var last_turn:=""

func _ready() -> void:
	super._ready()
	add_theme_stylebox_override("panel",UI.box(Color("1c1916c9"),Color.TRANSPARENT,12))

func _say(view,waiter:Dictionary,message:String,key:String) -> void:
	if key==played:return
	_end()
	played=key
	speaker.text=waiter.get("serverName","Server")
	words.text=message
	left=clampf(message.length()*.06,3.5,6.)
	modulate.a=1.
	_layout()
	show()
	var worker:Dictionary=view.coworkers.crew.get(waiter.get("serverSlotId",""),
		view.actors.get(waiter.get("serverCharacterId",""),{}))
	if is_instance_valid(worker.get("actor")):_play_voice(view,worker)

func listen(view,visit:Dictionary,now:int) -> void:
	var key:="%s/%d"%[visit.partyId,visit.revision]
	if visit.get("takingOrder",false) and visit.stage in PROMPTS:
		if last_turn!=key:_say(view,visit,PROMPTS[visit.stage],key)
	elif visit.stage=="settling" and visit.get("serverPresent",false):
		_say(view,visit,"Of course. I’ll bring your check.",key)
	elif visit.stage=="waiting" and visit.lines and last_turn and key!=last_turn:
		var line:Dictionary=visit.lines.back()
		if line.has("waiter") and not line.delivered and not line.get("refunded") and now-line.orderedAt<6000:
			var phrase:String=line.label
			if line.temperatureLabel and line.course!="drink":phrase+=", "+str(line.temperatureLabel)
			if line.modifierLabels:phrase+=", "+", ".join(line.modifierLabels)
			if line.sideLabel:phrase+=" with "+str(line.sideLabel)
			if line.sideModifierLabels:phrase+=", "+", ".join(line.sideModifierLabels)
			_say(view,line.waiter,phrase+". I’ll get that for you.",key)
	elif not visit.get("takingOrder",false) and visit.stage in PROMPTS:
		if played==key:
			_end()
			played=""
			last_turn=""
		return
	last_turn=key

func _process(delta:float) -> void:
	if not visible:return
	left-=delta
	modulate.a=smoothstep(0.,.4,left)
	if left<=0.:_end()
