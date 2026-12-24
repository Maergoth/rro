extends CanvasLayer
## Compact readout for play outside the service HUD. The ordinary snapshots
## own the values. Only a daily recovery boundary needs an extra read.
const UI=preload("res://scripts/atlas_ui.gd")
const PATH="/v1/character/vitals"
var game
var bar:Panel
var labels:Array[Label]=[]
var fills:Array[Panel]=[]
var delay:=0.
var retry:=0.
var last:={}
var refreshing:=false

func setup(host) -> void:
	game=host
	name="HealthStrip"
	layer=2
	bar=Panel.new()
	add_child(bar)
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("panel",UI.box(Color("082130ed"),Color("51727bbd"),12))
	bar.size=Vector2(298,32)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM,Control.PRESET_MODE_KEEP_SIZE)
	bar.position.y-=6.
	for i in 2:
		var x:=12+144*i
		var tint:=Color("ff7880") if i==0 else Color("60d5ff")
		var label:=UI.text(bar,Rect2(x,1,130,22),"",14,tint,760,HORIZONTAL_ALIGNMENT_CENTER)
		label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		labels.append(label)
		var track:=Panel.new()
		UI.place(bar,track,Rect2(x,23,130,4))
		track.mouse_filter=Control.MOUSE_FILTER_IGNORE
		track.add_theme_stylebox_override("panel",UI.box(Color("39505c"),Color.TRANSPARENT,2))
		var fill:=Panel.new()
		UI.place(track,fill,Rect2(0,0,130,4))
		fill.mouse_filter=Control.MOUSE_FILTER_IGNORE
		fill.add_theme_stylebox_override("panel",UI.box(tint,Color.TRANSPARENT,2))
		fills.append(fill)
	hide()

static func sync(host,result:Dictionary) -> void:
	var v:Dictionary=result.get("vitals",{})
	if not v or not host.get("bootstrap"):return
	var previous:Dictionary=host.bootstrap.get("vitals",{})
	if int(v.get("bodyAt",0))<int(previous.get("bodyAt",0)):return
	host.bootstrap.vitals=v

func _process(delta:float) -> void:
	delay-=delta
	if delay>0.:return
	delay=.15
	var state:Dictionary=game.bootstrap.get("vitals",{})
	var floor_view=game.current_floor
	var worker:bool=is_instance_valid(floor_view) and is_instance_valid(floor_view.floor_hud) and floor_view.floor_hud.is_visible_in_tree() and not floor_view.get_meta("overhead_grill",false) and not game.floor_dialog_open()
	visible=not worker and not state.is_empty() and not is_instance_valid(game.roster) and not is_instance_valid(game.title_screen)
	if not visible:return
	if last!=state:
		last=state
		for i in 2:
			var key:="physical" if i==0 else "mental"
			var cap:=float(state.get(key+"Max",100.))
			var value:=clampf(float(state.get(key,0.)),0.,cap)
			labels[i].text=key.capitalize()+"  %d / %d"%[ceili(value),roundi(cap)]
			fills[i].size.x=130.*value/maxf(cap,1.)
	var due:=int(state.get("recoveryAt",0))
	if due<=0 or refreshing or game.current_shift_id:return
	var now:=Time.get_unix_time_from_system()
	if now<maxf(due*.001,retry):return
	refreshing=true
	retry=now+60.
	game.api.request_json(PATH,HTTPClient.METHOD_GET,{},_read.bind(str(game.bootstrap.character.id)),true)

func _read(ok:bool,data:Dictionary,_status:int,id:String) -> void:
	refreshing=false
	if ok and game.bootstrap.get("character",{}).get("id")==id:sync(game,data)
