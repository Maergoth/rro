extends Button
## The picker and the shift plan both show the last confirmed house policy.
signal saved(settings: Dictionary)
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("114565")
var game
var house:=""
var policy: Dictionary={}
var allowed:=false
var pending:=false

func _ready() -> void:
	name="NPCStaff"
	add_theme_font_size_override("font_size",16)
	for key in ["font_color","font_hover_color","font_pressed_color","font_disabled_color","font_focus_color"]:
		add_theme_color_override(key,INK)
	pressed.connect(_save)

func configure(host,id: String,settings: Dictionary,can_manage: bool) -> void:
	if pending or (game==host and house==id and policy==settings and allowed==can_manage):return
	game=host
	house=id
	allowed=can_manage
	policy=settings
	_draw_state()

func _draw_state() -> void:
	var enabled: bool=policy.get("enabled",true)
	disabled=pending or not allowed or policy.get("locked",true)
	text="Saving…" if pending else "NPC staff unavailable" if policy.is_empty() else "NPC staff   ·   On" if enabled else "NPC staff   ·   Off"
	var fill:=Color("bdeede") if enabled else Color("ffe4a3")
	UI.skin(self,fill,Color.TRANSPARENT,fill.lightened(.2),18)
	tooltip_text="NPCs help at uncovered stations." if enabled else "Players handle all stations."
	tooltip_text+=" The owner can change this before service. This choice carries over to future shifts."

func _save() -> void:
	if disabled or pending:return
	pending=true
	_draw_state()
	game.api.put_json("/v1/restaurants/%s/npc-staff"%house,{"enabled":not policy.enabled},func(ok: bool,data: Dictionary,_status: int):
		pending=false
		if ok:policy=data
		_draw_state()
		if ok:saved.emit(policy))
