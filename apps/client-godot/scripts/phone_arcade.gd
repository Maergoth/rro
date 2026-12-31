extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Device-local play, authenticated start and finish. Changing phone pages
## abandons an unfinished run. Late replies never overwrite the new page.
const UI=preload("res://scripts/atlas_ui.gd")
const Rules=preload("res://scripts/phone_run.gd")
const Art=preload("res://scripts/phone_arcade_art.gd")
const Classics=preload("res://scripts/phone_classics.gd")
const CryptUI=preload("res://scripts/salt_crypt_ui.gd")
const INK:=Color("112f3a")
const SEA:=Color("006657")
const GOLD:=Color("ffd589")
const MINT:=Color("c3efde")
const TAN:=Color("eee6d1")
const TAGS:=["Fly the skyline","Chain falling glass","Aim and ricochet","Raid the vault"]
const GUIDES:=[
	"Tap to climb.\nThread the gates.\nShift for 2× speed.\n\n40 gates per level",
	"Match 4 or more.\nOnly clears score.\nTriples at Lv 3.\n\n6 drops per level",
	"Clear all orange.\nTeal adds points.\nCatch for a retry.\n\n+4 on level up"]
const HINTS:=[
	"Tap the sky or press Space to lift. Hold Shift to fly twice as fast.",
	"Use Left and Right to move, Up to turn and Space to drop.",
	"Move the pointer or use Left and Right to aim. Click or press Space to launch.",
	"Click or use WASD to move. Bolts auto-fire. Dodge red marks. Space triggers your power and nearby kegs."]
var host
var run
var field:Control
var mode:=0
var phase:="menu"
var ticket:=""
var version:=0
var timer:=0.
var waiting:Array[int]=[]
var keys:={}
var stats:Label
var score:Label
var special:Button
var aim_left:Button
var aim_right:Button
var controls:Control
var overlay:Control
var focused:=true
var perks:Dictionary={}
var crypt:CryptUI

func setup(device) -> void:
	host=device
	position=Vector2(45,122)
	size=Vector2(890,565)
	host.notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_menu()

func _active() -> bool:
	return _current() and host.phone.is_visible_in_tree() and not is_instance_valid(host.game.get("game_menu"))

func _current() -> bool:
	return is_instance_valid(host) and not host.is_queued_for_deletion() and get_parent()==host.page and is_visible_in_tree()

func _reset(next:String,notice:String) -> void:
	if crypt:
		crypt=null
		size=Vector2(890,565)
		if host.apps.has_method("reflow"):host.apps.reflow()
	version+=1
	set_process(false)
	set_process_input(false)
	phase=next
	waiting.clear()
	keys.clear()
	timer=0.
	for node in get_children():
		remove_child(node)
		node.queue_free()
	host.notice.text=notice
	host.phone.refresh()

func _button(parent:Control,at:Rect2,text:String,fn:Callable,accent:=false,pt:=19) -> Button:
	var b:Button=host.action(parent,at,text,fn,accent,pt)
	b.focus_mode=Control.FOCUS_NONE
	return b

func _menu() -> void:
	_reset("menu","Serverwide best scores   ·   Pick a new perk each level. Runs last up to 4 minutes.")
	run=null
	ticket=""
	for i in 4:
		var x:=i%2*454
		var y:=floori(i*.5)*249
		UI.block(self,Rect2(x,y,436,232),TAN)
		var preview:=Art.new()
		preview.run=Rules.create(i,98371)
		UI.place(self,preview,Rect2(x+13,y+13,216,130))
		UI.text(self,Rect2(x+245,y+27,184,46),Rules.TITLES[i],28,INK,840,HORIZONTAL_ALIGNMENT_LEFT,true)
		UI.text(self,Rect2(x+245,y+76,186,55),TAGS[i],18,SEA,700).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		_button(self,Rect2(x+13,y+159,202,58),"Play",_request.bind(i,"start"),true,22)
		_button(self,Rect2(x+227,y+159,196,58),"Leaderboard",_request.bind(i,"board"))
	_button(self,Rect2(0,504,196,55),"Classics",_classics)
	UI.text(self,Rect2(215,504,669,55),"Local games   ·   Match pairs, Lights out and Quick serve",19,SEA,680)

func _classics() -> void:
	hide()
	var classic:=Classics.new()
	host.page.add_child(classic)
	classic.setup(host)
	_button(classic,Rect2(0,-64,224,50),"‹ Ranked games",host.apps.open.bind("games"))
	if host.apps.has_method("reflow"):host.apps.reflow()

func _request(game:int,op:String) -> void:
	var payload:={"character":host.game.bootstrap.character.id,"action":"arcade-"+op,"game":Rules.IDS[game]}
	if op=="finish":
		payload.merge({"ticket":ticket,"ticks":run.ticks,"tape":run.tape})
	else:
		run=null
		ticket=""
	mode=game
	_reset("loading","Checking your score…" if op=="finish" else "Connecting to the arcade…")
	var token:=version
	UI.text(self,Rect2(0,178,890,72),Rules.TITLES[mode],36,INK,810,HORIZONTAL_ALIGNMENT_CENTER,true)
	UI.text(self,Rect2(0,250,890,70),host.notice.text,24,SEA,690,HORIZONTAL_ALIGNMENT_CENTER)
	_button(self,Rect2(325,380,240,54),"Back to games",_menu)
	host.game.api.request_json("/v1/character/phone",HTTPClient.METHOD_POST,payload,func(ok:bool,data:Dictionary,code:int):
		if token!=version or not _current():return
		if not ok:
			_error(op,data.get("error",{}).get("message","Connection failed."),code)
		elif op=="start":
			ticket=data.ticket
			_play(Rules.create(mode,int(data.seed)))
		else:_board(data),true)

func _error(op:String,message:String,code:int) -> void:
	_reset("error",message)
	var caption:="Score pending   ·   %d pts"%run.points if op=="finish" else "Arcade unavailable"
	var retry:=op!="finish" or code==0 or code==429 or code>=500
	if not retry:caption="Score unsaved   ·   %d pts"%run.points
	UI.text(self,Rect2(0,146,890,72),caption,34,INK,800,HORIZONTAL_ALIGNMENT_CENTER)
	_button(self,Rect2(192,280,238,62),"Back to games",_menu)
	_button(self,Rect2(456,280,238,62),"Retry" if retry else "New run",_request.bind(mode,op if retry else "start"),true)

func _board(data:Dictionary) -> void:
	_reset("board","Serverwide top 7   ·   Only your highest score counts. Earlier scores win ties.")
	UI.text(self,Rect2(0,0,350,55),Rules.TITLES[mode],32,INK,820,HORIZONTAL_ALIGNMENT_LEFT,true)
	_button(self,Rect2(470,0,196,55),"‹ Games",_menu)
	_button(self,Rect2(680,0,210,55),"Play again" if run else "Play",_request.bind(mode,"start"),true,20)
	UI.block(self,Rect2(0,75,890,66),INK)
	var result:="Leaderboard"
	if data.has("result"):
		var outcome:String=["Crash","Kiln full","Out of pearls","Fallen"][mode] if run.ended else "Saved"
		if run.ticks==Rules.LIMIT:outcome="Time up"
		result="%s   ·   %d pts"%[outcome,int(data.result)]
	UI.text(self,Rect2(20,76,396,64),result,24,GOLD,760)
	UI.text(self,Rect2(418,76,451,64),"Your best   %d pts"%int(data.best),24,MINT,760,HORIZONTAL_ALIGNMENT_RIGHT)
	if data.rows.is_empty():
		UI.text(self,Rect2(0,235,890,75),"No scores yet. Be the first to score!",25,SEA,770,HORIZONTAL_ALIGNMENT_CENTER)
	for i in data.rows.size():
		var row:Dictionary=data.rows[i]
		var y:int=153+58*i
		UI.block(self,Rect2(0,y,890,53),MINT if row.mine else TAN)
		UI.text(self,Rect2(13,y,61,53),"#%d"%(i+1),21,SEA,800)
		UI.text(self,Rect2(89,y,555,53),row.name+("   (you)" if row.mine else ""),22,INK,720)
		UI.text(self,Rect2(645,y,225,53),"%d pts"%int(row.points),22,INK,780,HORIZONTAL_ALIGNMENT_RIGHT)

func _play(model) -> void:
	_reset("ready",Bindings.hint(HINTS[mode])+"\nPause to save early. Leaving the arcade discards an unfinished run.")
	run=model
	perks.clear()
	UI.text(self,Rect2(0,0,213,50),Rules.TITLES[mode],30,INK,820,HORIZONTAL_ALIGNMENT_LEFT,true)
	score=UI.text(self,Rect2(217,0,433,50),"",21,SEA,770,HORIZONTAL_ALIGNMENT_RIGHT)
	_button(self,Rect2(676,0,214,50),"Pause",_pause)
	field=Art.new()
	field.run=run
	UI.place(self,field,Rect2(0,63,660,396))
	field.mouse_filter=MOUSE_FILTER_STOP
	field.mouse_default_cursor_shape=CURSOR_CROSS
	field.gui_input.connect(_pointer)
	var dashboard:=UI.block(self,Rect2(676,63,214,396),TAN)
	stats=UI.text(self,Rect2(685,67,196,152),"",22,SEA,790,HORIZONTAL_ALIGNMENT_CENTER)
	if mode!=3:
		UI.block(self,Rect2(696,218,174,2),INK)
		UI.text(self,Rect2(685,222,196,231),GUIDES[mode],19,INK,680,HORIZONTAL_ALIGNMENT_CENTER)
	controls=Control.new()
	UI.place(self,controls,Rect2(0,479,890,72))
	match mode:
		0:_button(controls,Rect2(0,0,890,72),"Lift   ·   Space",_command.bind(1),true,24)
		1:
			for i in 4:_button(controls,Rect2(i*225,0,215,72),["Left","Right","Turn","Drop"][i],_command.bind(i+1),i==3,22)
		2:
			aim_left=_button(controls,Rect2(0,0,212,72),"Aim left",_aim.bind(-1))
			special=_button(controls,Rect2(226,0,438,72),"Launch",_launch,true,22)
			aim_right=_button(controls,Rect2(678,0,212,72),"Aim right",_aim.bind(1))
		3:
			crypt=CryptUI.new()
			crypt.setup(self,dashboard)
	set_process_input(true)
	_refresh()
	if crypt and run.draft==run.CLASS:crypt.prompt()

func _refresh() -> void:
	var seconds:=ceili((Rules.LIMIT-run.ticks)*Rules.STEP)
	var timer_text:="Ready" if phase=="ready" else "%d:%02d"%[floori(seconds/60.),seconds%60]
	score.text="%s    ·    Lv %d    ·    %d pts"%[timer_text,run.level,run.points]
	match mode:
		0:stats.text="%d / 40 gates%s\n%d shields\n%d pts per gate"%[run.gates%40,"   ×2" if run.boost else "",run.shield,60+run.bonus]
		1:stats.text="%d drops\n%d pts per tile\n+%d per clear"%[run.placed,20+run.bonus,run.chain]
		2:
			stats.text="%d pearls\n%d / %d orange\n%d-hit chain"%[run.balls,run.cleared,run.target(),run.streak]
			special.disabled=run.age>0
			special.text="In flight" if run.age else "Launch   ·   Space"
			aim_left.disabled=run.age>0 or field.aim==1
			aim_right.disabled=run.age>0 or field.aim==29
		3:
			crypt.refresh()
			if phase in ["ready","playing"] and run.draft<0:field.crypt.present(field.fraction)
	field.queue_redraw()
	host.phone.refresh()

func _pointer(event:InputEvent) -> void:
	if not phase in ["ready","playing"] or not event is InputEventMouse:return
	var p:Vector2=event.position/field.size*Art.FIELD
	if mode==2 and not run.age:
		# Match the first arc to the cursor’s height using the same gravity as the shot.
		var fly:=1
		var h:=30
		while h<p.y and fly<60:
			fly+=1
			h+=mini(15,4+floori(fly/3.))
		var aim:=clampi(roundi((p.x-300)/float(fly))+15,1,29)
		if field.aim!=aim:
			field.aim=aim
			_refresh()
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		match mode:
			0:_command(1)
			1:_command(1 if p.x<188 else 2 if p.x>412 else 3)
			2:_launch()
			3:
				if run.draft==run.MAP:
					for step:int in run.DOORS:
						if run.can_exit(step) and p.distance_to(run.DOORS[step])<=38:
							crypt._route(step)
							return
					if run.allows(1) and p.distance_to(run.CENTER)<=49:
						_command(1)
						return
				_command(_destination(p))

func _destination(p:Vector2) -> int:
	return 2+clampi(int(p.x),0,599)+600*clampi(int(p.y),0,359)

func _launch() -> void:
	_command(field.aim)

func _aim(by:int) -> void:
	if run.age:return
	field.aim=clampi(field.aim+by,1,29)
	_refresh()

func _command(action:int) -> void:
	if not phase in ["ready","playing"] or not focused or not _active():return
	if mode==2 and (run.age or waiting):return
	if mode==3 and not run.allows(action):return
	if phase=="ready":
		phase="playing"
		set_process(true)
	if waiting.size()<4:waiting.append(action)

func _input(event:InputEvent) -> void:
	if not event is InputEventKey or not _active() or not focused:return
	var k:int=Bindings.code(event)
	if not event.pressed:
		keys.erase(k)
		return
	if event.echo and (mode!=1 or not k in [KEY_LEFT,KEY_RIGHT]):return
	if crypt and crypt.key(k):
		get_viewport().set_input_as_handled()
		return
	if phase=="draft" and k in [KEY_1,KEY_2,KEY_3]:_select(k-KEY_1)
	elif k==KEY_ENTER:
		if phase=="paused":_resume()
		elif phase in ["ready","playing"]:_pause()
	elif phase in ["ready","playing"]:
		match mode:
			0:
				if k==KEY_SHIFT:keys[k]=true
				elif k in [KEY_SPACE,KEY_UP]:_command(1)
			1:
				if k in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_SPACE]:
					_command({KEY_LEFT:1,KEY_RIGHT:2,KEY_UP:3,KEY_DOWN:4,KEY_SPACE:4}[k])
			2:
				if k==KEY_LEFT:_aim(-1)
				if k==KEY_RIGHT:_aim(1)
				if k==KEY_SPACE:_launch()
			3:
				if k==KEY_SPACE:_command(1)
				if k in [KEY_W,KEY_A,KEY_S,KEY_D]:
					keys[k]=true
					if phase=="ready":_command(_walk())
	get_viewport().set_input_as_handled()

func _walk() -> int:
	var d:=Vector2(int(keys.has(KEY_D))-int(keys.has(KEY_A)),int(keys.has(KEY_S))-int(keys.has(KEY_W)))
	return _destination(Vector2(run.hero)+d*run.speed()) if d else 0

func _process(dt:float) -> void:
	if phase!="playing":return
	if not _current():
		set_process(false)
		return
	if not _active() or not focused:
		_pause()
		return
	timer+=minf(dt,.15)
	var changed:=false
	while timer>=Rules.STEP:
		timer-=Rules.STEP
		var action:int=waiting.pop_front() if waiting else _walk() if mode==3 else 0
		if mode==0 and run.boost!=keys.has(KEY_SHIFT):action|=4
		if mode==3 and not run.allows(action):action=0
		var points:int=run.points
		var room:int=run.room_change if mode==3 else 0
		run.tick(action)
		if mode==3 and room!=run.room_change:
			waiting.clear()
			keys.clear()
			host.game.sound.play_effect("tap")
		if run.ended:
			_finish()
			return
		if run.draft>=0:
			_draft()
			return
		if (mode==0 and run.grace==run.protection) or (mode==3 and run.hurt==18):host.game.sound.play_effect("miss")
		elif points!=run.points:host.game.sound.play_effect("glass" if mode==1 else "tap")
		elif mode==0 and action&1:host.game.sound.play_effect("wind")
		elif action and mode==1:host.game.sound.play_effect("tap")
		elif action and mode==2:host.game.sound.play_effect("splash")
		elif action==1 and mode==3:host.game.sound.play_effect("sweep")
		# Glass only moves on gravity, a command or a short clear animation.
		if mode!=1 or action or not run.fall or run.ticks<=run.lit_until+1 or run.ticks%20==1:changed=true
	if mode in [0,2,3]:
		# Present at display cadence. Replay continues using integer 50 ms steps.
		field.fraction=clampf(timer/Rules.STEP,0.,1.)
	if changed:_refresh()
	elif mode in [0,2,3]:
		if mode==3:field.crypt.present(field.fraction)
		field.queue_redraw()
		host.phone.refresh()

func _cover(state:String,title:String,notice:String) -> void:
	phase=state
	set_process(false)
	waiting.clear()
	keys.clear()
	timer=0.
	controls.hide()
	overlay=Control.new()
	UI.place(self,overlay,Rect2(0,0,890,565))
	UI.block(overlay,Rect2(0,0,890,565),Color("081b2be8"))
	UI.text(overlay,Rect2(10,66,870,80),title,36,GOLD,820,HORIZONTAL_ALIGNMENT_CENTER,true)
	host.notice.text=notice
	_refresh()

func _draft() -> void:
	if crypt:
		crypt.prompt()
		return
	_cover("draft","Level %d   ·   Choose a perk"%run.level,"Pick 1, 2 or 3. Your perks last for this run.")
	host.game.sound.play_effect("complete")
	for i in 3:
		var choice:=_button(overlay,Rect2(125,167+i*94,640,74),"%d     %s"%[i+1,run.perk_name(i)],_select.bind(i),true,24)
		if mode in [0,1]:
			var grade:Array=preload("res://scripts/work_gear.gd").GRADES[run.RARITIES[run.options[i]]]
			choice.text="%d     %s    ·    %s"%[i+1,grade[0],run.perk_name(i)]
			UI.skin(choice,grade[1].darkened(.42),grade[2],grade[1],14)
			for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:choice.add_theme_color_override(key,grade[2])

func _select(index:int) -> void:
	if phase!="draft":return
	var perk:String=run.perk_name(index)
	perks[perk]=int(perks.get(perk,0))+1
	run.tick(index+1)
	if run.ended:_finish()
	else:
		_resume()
		host.notice.text=perk+"   ·   "+Bindings.hint(HINTS[mode])

func _pause() -> void:
	if not phase in ["ready","playing"]:return
	_cover("paused","Paused   ·   %d pts"%run.points,"Resume with Enter. Changing apps or closing the phone abandons the run.")
	_button(overlay,Rect2(240,172,410,70),"Resume",_resume,true,22)
	_button(overlay,Rect2(240,262,410,70),"Finish and save",_finish,false,22).disabled=run.ticks<=(1 if crypt else 0)
	_button(overlay,Rect2(240,352,410,70),"Abandon run",_menu,false,22)
	var chosen:=PackedStringArray()
	for perk in perks:chosen.append(str(perk)+(" ×%d"%perks[perk] if perks[perk]>1 else ""))
	var summary:="   ·   ".join(chosen) if chosen else "Earn perks by reaching the next level."
	if crypt:summary=crypt.field_guide()
	UI.text(overlay,Rect2(34,442,822,95),summary,20,MINT,730,HORIZONTAL_ALIGNMENT_CENTER).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _resume() -> void:
	if not phase in ["paused","draft"]:return
	overlay.hide()
	overlay.queue_free()
	controls.show()
	host.notice.text=Bindings.hint(HINTS[mode])
	phase="playing" if run.ticks>(1 if crypt else 0) else "ready"
	set_process(phase=="playing")
	_refresh()

func _finish() -> void:
	host.game.sound.play_effect("complete")
	_request(mode,"finish")

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused=false
		if phase=="playing" and _current():_pause()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:focused=true
