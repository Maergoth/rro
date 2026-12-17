extends Panel
## Nearby staff speak once, without opening a dialog or taking input.
const UI=preload("res://scripts/atlas_ui.gd")
var speaker:Label
var words:Label
var pending:Dictionary={}
var left:=0.
var played:=""
var voice:AudioStreamPlayer3D
var handoffs:=preload("res://scripts/greeting_handoffs.gd").new()

func _ready() -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	hide()
	add_theme_stylebox_override("panel",UI.box(Color("0a2432ec"),Color("628b8f99"),14))
	speaker=UI.text(self,Rect2(),"",15,Color("ffda93"),780,HORIZONTAL_ALIGNMENT_CENTER)
	words=UI.text(self,Rect2(),"",18,UI.PAPER,600,HORIZONTAL_ALIGNMENT_CENTER)
	words.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	words.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	get_parent().resized.connect(_layout)

func _layout() -> void:
	var area:Vector2=get_parent().size
	var width:=minf(640.,area.x-40.)
	speaker.position=Vector2(12,5)
	speaker.size=Vector2(width-24.,26)
	words.position=Vector2(14,30)
	words.size=Vector2(width-28.,32.)
	words.size.y=words.get_line_count()*words.get_line_height()+8.
	size=Vector2(width,words.size.y+41.)
	position=Vector2((area.x-width)*.5,area.y-size.y-90.).round()

func _end() -> void:
	hide()
	if pending.has("partyId"):handoffs.pending.erase(pending.partyId)
	pending={}
	if is_instance_valid(voice):voice.queue_free()
	voice=null

func reset() -> void:
	handoffs.clear()
	_end()

func sync(s:Dictionary,player:="") -> void:
	handoffs.sync(s,player)
	if pending.has("partyId") and handoffs.pending.has(pending.partyId):return
	var cue:Dictionary=s.get("crewRequest",{})
	if not cue and handoffs.pending:cue=handoffs.pending.values().front()
	if not cue:
		if pending:_end()
		return
	var time:=clampf((int(cue.until)-int(s.serverTime))*.001,0.,7.)
	if pending.get("id")==cue.id:
		left=minf(left,time)
		return
	_end()
	if cue.id==played:return
	left=minf(time,5.) if cue.has("partyId") else time
	pending=cue
	speaker.text=cue.speaker
	words.text=cue.text
	_layout()

func update(hud,blocked:bool,delta:float) -> void:
	# A direct handoff can reach the server across the room. Queue it behind
	# open dialogs and nearby speech, without playing a voice through walls.
	if pending.has("partyId"):
		if blocked:
			if visible:_end()
			return
		left-=delta
		if left<=0.:
			_end()
			return
		modulate.a=smoothstep(0.,.4,left)
		show()
		return
	left-=delta
	if left<=0.:
		_end()
		return
	var view=hud.room.iso
	var worker:Dictionary=view.coworkers.crew.get(pending.slotId,{})
	if blocked or not worker or worker.get("intent")!="coach" or worker.get("partner")!=hud.room.local_id:
		if visible:_end()
		return
	var at:Vector3=worker.actor.position
	if worker.weight>.2 or not hud._reachable(Vector2(at.x,at.z)*2.,3.75):
		if visible:_end()
		return
	if not visible:
		if left<2.:return
		played=pending.id
		modulate.a=0.
		show()
		_play_voice(view,worker)
	modulate.a=minf(move_toward(modulate.a,1.,delta*6.),smoothstep(0.,.4,left))

func _play_voice(view,worker:Dictionary) -> void:
	# Use the room's existing nonverbal voices. The speaker is attached
	# to the employee so turning your head reveals their direction.
	var chatter=view.chatter
	if not chatter.loaded:chatter._load_bank()
	if chatter.clips and is_instance_valid(chatter.mixer):
		var gain:=float(chatter.mixer.level("effects",1.))
		if gain>-79.:
			voice=AudioStreamPlayer3D.new()
			worker.actor.add_child(voice)
			voice.position.y=1.57
			voice.stream=chatter.clips[absi(played.hash())%chatter.clips.size()]
			voice.volume_db=gain-3.
			voice.max_distance=3.5
			voice.panning_strength=1.25
			voice.play()
