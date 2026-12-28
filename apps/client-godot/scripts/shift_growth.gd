extends HBoxContainer
## The current class and the next closest class rank share one compact strip.
const UI=preload("res://scripts/atlas_ui.gd")
const MINT:=Color("9de8ce")
const GOLD:=Color("ffd080")
var tracks:Array[ProgressBar]=[]
var captions:Array[Label]=[]
var bonus:Label
var second:=-1

static func flexible(points:int)->String:
	return "1 flexible point" if points==1 else "%d flexible points"%points

static func apply_receipt(character:Dictionary,receipt:Dictionary) -> void:
	var role:=str(receipt.get("role",str(receipt.get("node","")).get_slice("/",0)))
	for skill in character.get("web",[]):
		if skill.role!=role or receipt.xp<=skill.xp:continue
		# A purchase may have arrived while the acknowledgement was in flight.
		var spent:=maxi(int(skill.rank-skill.points),int(receipt.rank-receipt.points))
		skill.xp=receipt.xp
		skill.rank=receipt.rank
		skill.points=receipt.rank-spent

func _init() -> void:
	name="Growth"
	add_theme_constant_override("separation",8)
	for i in 2:
		var meter:=ProgressBar.new()
		meter.custom_minimum_size=Vector2(122,26)
		meter.size_flags_vertical=SIZE_SHRINK_CENTER
		meter.show_percentage=false
		meter.add_theme_stylebox_override("background",UI.box(Color("133448"),Color("335666"),8))
		meter.add_theme_stylebox_override("fill",UI.box(Color("17706d") if i==0 else Color("2c6082"),Color.TRANSPARENT,8))
		add_child(meter)
		tracks.append(meter)
		var caption:=UI.text(meter,Rect2(3,0,116,26),"",13,Color.WHITE,760,HORIZONTAL_ALIGNMENT_CENTER,true)
		caption.mouse_filter=MOUSE_FILTER_IGNORE
		captions.append(caption)
	bonus=UI.text(self,Rect2(),"",14,GOLD,770,HORIZONTAL_ALIGNMENT_CENTER)
	bonus.clip_text=false
	bonus.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	bonus.mouse_filter=MOUSE_FILTER_STOP

func update(game,now:int) -> void:
	var slice:=floori(now/1000.)
	if second==slice:return
	second=slice
	var classes:={}
	for branch in game.bootstrap.get("character",{}).get("web",[]):
		if not classes.has(branch.role):classes[branch.role]=branch
	var web:=classes.values()
	var role:String=game.current_role_id
	web.sort_custom(func(a,b):
		if a.role!=b.role and (a.role==role or b.role==role):return a.role==role
		var da:=int(a.xp)%100
		var db:=int(b.xp)%100
		if da!=db:return da>db
		return a.key<b.key)
	for i in 2:
		tracks[i].visible=web.size()>i
		if web.size()<=i:continue
		var n:Dictionary=web[i]
		tracks[i].value=int(n.xp)%100
		var title:String=n.role.capitalize()
		captions[i].text=title
		tracks[i].tooltip_text="%s   ·   Rank %d\n%d / 100 XP   ·   %d banked\n%d lifetime XP"%[title,n.rank,tracks[i].value,n.points,n.xp]
	var state:Dictionary=game.latest_snapshot
	var sources:=PackedStringArray()
	var percent:=0
	if not state.shift.get("closedTraining"):
		percent=10
		sources.append("+10% for tasks in your current role")
	for entry in [["Car",game.car_xp],["Dining",state.get("diningBonus")]]:
		if not entry[1]:continue
		var minutes:=ceili((int(entry[1].until)-now)/60000.)
		if minutes<=0:continue
		percent+=int(entry[1].percent)
		sources.append("%s  +%d%%   ·   %d min left"%[entry[0],entry[1].percent,minutes])
	var bank:=int(state.get("restedXp",0))
	if bank>0:sources.append("Rested  +100%% on tickets   ·   %d XP left"%bank)
	bonus.text=("+%d%% XP"%percent if percent else "XP")+(" ●" if bank else "")
	bonus.tooltip_text="Character XP   ·   Bonuses add together on base XP\n"+"\n".join(sources) if sources else "No active XP bonus"
