extends "res://scripts/kitchen_games.gd"
## A stationary sample of the focused cut at the requested heat. It redraws
## only when the ticket changes, independently of the live pan's timer.
signal side_ready
const MINT:=Color("9aead4")
const GOLD:=Color("ffd280")
var side_button:Button
var side_due:=-1
var side_seconds:=0
var side_label:=""
var sides:Array[Dictionary]=[]
var studio:=preload("res://scripts/grill_studio.gd").new()
var grill_art:=preload("res://scripts/world_grill.gd").new()
var sample:=MeshInstance3D.new()
var finish_key:=[]

func _ready() -> void:
	hide()
	set_process(false)
	set_process_input(false)
	studio.setup(Vector2i(256,256),.30,Vector3.ZERO,false)
	add_child(studio)
	studio.add_child(sample)
	side_button=UI.button(self,Rect2(14,0,220,48),"Start side",func():pan_action.emit("side"),17)
	UI.skin(side_button,SEA,MINT,Color("118d94"),21)
	side_button.add_theme_color_override("font_disabled_color",MINT)
	side_button.hide()

func present(challenge:Dictionary,server_now:int=0) -> void:
	_game=challenge
	var meal:Dictionary=challenge.recipe
	technique=meal.get("action","grill")
	crosshatch=challenge.get("crosshatch",false)
	flip_required=challenge.get("flipRequired",false)
	temperature_target=int(challenge.get("targetTempF",0))
	var cut:=grill_art.describe(meal,float(challenge.get("target",0))/BROWNING_UNITS)
	var marks:=grill_marks()
	if finish_key!=[cut,marks]:
		finish_key=[cut,marks]
		sample.mesh=grill_art.finished_mesh(cut,marks)
		sample.rotation.y=-PI*.5 if marks=="crosshatch" else 0.
		studio.render_target_update_mode=SubViewport.UPDATE_ONCE
	sides.clear()
	var hot:Dictionary=meal.get("sideCooking",{}) if server_now else {}
	side_seconds=int(hot.get("seconds",0))
	side_label=hot.get("label","")
	side_due=-1
	set_process(false)
	for key in ["side","secondSide"]:
		var label:String=meal.get(key,"")
		if not label:continue
		var art:Dictionary=meal.get(key+"Art",{})
		var picture=Dish.MenuArtwork.texture(art.id,art.get("modifiers",[]),"","side") if art else null
		sides.append({"name":label,"picture":picture,"hot":side_seconds>0 and (label==side_label or (art and art.id==hot.id))})
	if side_label and not sides.any(func(s):return s.hot):sides.append({"name":side_label,"hot":true,"picture":null})
	var footer:=344.+sides.size()*74.+(37. if sides else 0.)
	side_button.visible=side_seconds>0
	side_button.position.y=footer+6.
	size.y=footer+(70. if side_seconds else 12.)
	if side_seconds:
		side_button.disabled=false
		side_button.text="Start side   ·   %ds"%side_seconds
		side_button.tooltip_text="Cook "+side_label+" while the main is on the heat."
		if hot.get("startedAt"):start_side(int(hot.startedAt),side_seconds,server_now)
	show()
	queue_redraw()

func start_side(started:int,seconds:int,server_now:int) -> void:
	side_due=Time.get_ticks_msec()+clampi(started+seconds*1000-server_now,0,seconds*1000)
	side_button.disabled=true
	set_process(true)
	_process(0.)

func needs_side() -> bool:
	return side_seconds>0 and (side_due<0 or Time.get_ticks_msec()<side_due)

func _process(_delta:float) -> void:
	var remaining:=ceili((side_due-Time.get_ticks_msec())*.001)
	side_button.text="Cooking   ·   %ds"%remaining if remaining>0 else "Side ready"
	if remaining<=0:
		set_process(false)
		side_ready.emit()

func _draw() -> void:
	if not _game:return
	_box(Rect2(Vector2.ZERO,size),Color("0e2d42f5"),22,Color("467083"),2)
	_text(Rect2(5,12,238,38),"Target finish",22,PAPER)
	_plate(Vector2(124,151),94)
	draw_texture_rect(studio.get_texture(),Rect2(30,57,188,188),false)
	var pattern:String={"crosshatch":"Crosshatch","parallel":"Parallel grill marks","none":"No grill marks"}[grill_marks()]
	if _game.recipe.get("action")=="baste":pattern="Golden butter"
	_text(Rect2(6,253,236,30),pattern,18,GOLD)
	var finish: String=_game.recipe.get("portion",{}).get("doneness","")
	if temperature_target:finish+=("   ·   " if finish else "")+"%d°F"%temperature_target
	_text(Rect2(6,282,236,27),finish,17,PAPER)
	var hint:="Flip once" if flip_required else "No flip needed"
	if crosshatch:hint="Quarter turn and one flip"
	if _game.recipe.get("action")=="baste":hint="Baste with three sweeps"
	_text(Rect2(6,309,236,27),hint,15,MINT)
	if not sides:return
	_line(Vector2(20,347),Vector2(228,347),Color("467083"),1.)
	_text(Rect2(0,354,248,27),"On the side",17,MINT)
	for i in sides.size():
		var item:Dictionary=sides[i]
		var y:=382.+74*i
		var left:=91. if item.picture else 12.
		if item.picture:draw_texture_rect(item.picture,Rect2(9,y+4,80,64),false)
		var caption:String=item.name
		var pt:=17
		while pt>12 and _bold.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>238.-left:pt-=1
		_text(Rect2(left,y+(9 if item.hot else 21),238.-left,30),caption,pt,PAPER)
		if item.hot:_text(Rect2(left,y+36,238.-left,23),"Cook this side",14,GOLD)
