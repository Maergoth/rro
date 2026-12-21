extends Control
## The career screen and in-shift character sheet share this inspector and
## transaction path. Class buttons move the camera on one persistent canvas.
const UI=preload("res://scripts/atlas_ui.gd")
const Graph=preload("res://scripts/skill_graph.gd")
const SHELL:=Color("142e48")
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
const TINT:=Color("bdd2e3")
signal learned
signal settled
var graph:Graph
var roles:Dictionary={}
var groups:Dictionary={}
var titles:Dictionary={}
var list:OptionButton
var list_ids:Dictionary={}
var profile:Dictionary
var api
var tasks
var role:=""
var earned:=0
var pending:=false
var spend:Button
var heading:Label
var note:Label
var progress:Label
var rank:Label
var wallet:Label
var level:Label
var detail:RichTextLabel
var bonus:Button
var zoom_in:Button
var zoom_out:Button
var signature:Array=[]
var last_xp:=0
var last_level:=0

func setup(game,character:Dictionary,initial:String,in_shift:=false)->void:
	profile=character
	api=game.api
	if in_shift:tasks=game.current_task_panel
	for job in profile.training.roles:
		if job.id!="owner":titles[job.id]=job.label
	for group in profile.web:
		if group.role not in titles:continue
		if not groups.has(group.role):groups[group.role]=[]
		groups[group.role].append(group)
	graph=Graph.new()
	UI.place(self,graph,Rect2(0,62,839,518))
	graph.setup(groups,titles)
	graph.picked.connect(select)
	graph.focused.connect(jump)
	graph.zoomed.connect(_zoom_buttons)
	_controls()
	_inspector()
	refresh(profile.level,profile.xp)
	jump(initial if groups.has(initial) else groups.keys()[0])
	if not in_shift:graph.fit()

func _controls()->void:
	var step:=1294./groups.size()
	for key in groups:
		var button:=UI.button(self,Rect2(roles.size()*step,0,step-8.,53),"",jump.bind(key))
		var tint:Color=graph.zones[key].tint
		UI.mark(button,key,11,12,27,tint)
		UI.text(button,Rect2(44,0,step-58,46),titles[key],17,Color.WHITE,740)
		UI.block(button,Rect2(12,43,step-32,3),Color("35516a"))
		UI.block(button,Rect2(12,43,step-32,3),tint).name="Progress"
		roles[key]=button
	UI.block(self,Rect2(0,580,839,61),SHELL)
	zoom_out=UI.button(self,Rect2(11,590,43,41),"−",graph.magnify.bind(1./1.22),23)
	zoom_in=UI.button(self,Rect2(60,590,43,41),"+",graph.magnify.bind(1.22),23)
	UI.button(self,Rect2(112,590,105,41),"Full web",graph.fit,16)
	UI.button(self,Rect2(225,590,92,41),"Focus",func():graph.focus_skill(graph.selected),16)
	var tips:=UI.text(self,Rect2(320,589,505,44),"Drag to pan    ·    Scroll to zoom    ·    Select a skill for details",16,TINT,620,RIGHT)
	tips.mouse_filter=MOUSE_FILTER_STOP
	tips.tooltip_text="On the map use arrow keys to move, Enter to focus or Home to see the whole web."
	zoom_out.tooltip_text="Zoom out"
	zoom_in.tooltip_text="Zoom in"

func _zoom_buttons()->void:
	zoom_out.disabled=graph.zoom<=graph.min_zoom
	zoom_in.disabled=graph.zoom>=Graph.TOP_ZOOM

func _inspector()->void:
	var pane:=Panel.new()
	pane.add_theme_stylebox_override("panel",UI.box(SHELL,Color.TRANSPARENT,18))
	UI.place(self,pane,Rect2(853,62,433,579))
	level=UI.text(pane,Rect2(20,10,182,38),"",19,Color.WHITE,810)
	wallet=UI.text(pane,Rect2(200,10,213,38),"",18,UI.GOLD,810,RIGHT)
	wallet.mouse_filter=MOUSE_FILTER_STOP
	UI.block(pane,Rect2(20,56,393,1),Color("3c5871"))
	heading=UI.text(pane,Rect2(20,64,393,31),"",17,UI.MINT,740)
	# This is also the text index for finding skills without picking tiny dots.
	list=OptionButton.new()
	list.fit_to_longest_item=false
	list.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	list.add_theme_font_override("font",UI.font(790))
	list.add_theme_font_size_override("font_size",22)
	list.add_theme_color_override("font_color",Color.WHITE)
	list.get_popup().add_theme_font_override("font",UI.font(640))
	list.get_popup().add_theme_font_size_override("font_size",17)
	list.item_selected.connect(_index_pick)
	list.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	UI.skin(list,Color("214362"),Color("47718c"),Color("29516e"),10)
	UI.place(pane,list,Rect2(20,99,393,49))
	rank=UI.text(pane,Rect2(20,154,252,38),"",16,UI.GOLD,780)
	bonus=UI.button(pane,Rect2(276,156,137,36),"My bonuses",_toggle_bonus,15)
	bonus.toggle_mode=true
	detail=RichTextLabel.new()
	detail.add_theme_font_override("normal_font",UI.font(590))
	detail.add_theme_font_size_override("normal_font_size",17)
	detail.add_theme_color_override("default_color",Color("edf7fc"))
	detail.add_theme_constant_override("line_separation",3)
	UI.place(pane,detail,Rect2(20,205,393,157))
	UI.block(pane,Rect2(20,375,393,1),Color("3c5871"))
	progress=UI.text(pane,Rect2(20,382,393,64),"",16,TINT,630)
	note=UI.text(pane,Rect2(20,447,393,54),"",16,UI.MINT,680)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	spend=UI.button(pane,Rect2(20,507,393,53),"",_buy,19)
	UI.primary(spend)

func jump(id:String)->void:
	graph.focus_role(id)
	var pick:String=graph.zones[id].get("last","")
	if not pick:
		var ids:Array=graph.zones[id].ids
		pick=ids[0]
		for key in ids:
			if graph.perk_for(key).get("active",false):
				pick=key
				break
	select(pick)

func _index_pick(index:int)->void:
	var id:String=list.get_item_metadata(index)
	select(id)
	graph.focus_skill(id)

func _index_role()->void:
	for id in roles:
		var tint:Color=graph.zones[id].tint
		UI.skin(roles[id],SHELL.lerp(tint,.22) if id==role else SHELL,tint if id==role else SHELL,SHELL.lerp(tint,.3),11)
	list.clear()
	list_ids.clear()
	for group in groups[role]:
		list.add_separator(group.label)
		for perk in group.perks:
			list.add_item(perk.label)
			var i:=list.item_count-1
			list_ids[perk.id]=i
			list.set_item_metadata(i,perk.id)
			list.set_item_tooltip(i,perk.effect)

func select(id:String)->void:
	var star:Dictionary=graph.stars[id]
	graph.selected=id
	graph.queue_redraw()
	if role!=star.group.role:
		role=star.group.role
		_index_role()
	graph.zones[role].last=id
	list.select(list_ids[id])
	bonus.button_pressed=false
	if not pending:_note("Any job can fund this skill." if earned+profile.skillPoints>0 else "Earn a point in any job to learn another rank.")
	_show_skill()

func _toggle_bonus()->void:
	_show_skill()

func _show_skill()->void:
	var star:Dictionary=graph.stars[graph.selected]
	var perk:=graph.perk_for(graph.selected)
	var cap:int=perk.get("maxRank",3)
	heading.text="%s    /    %s"%[titles[role],star.group.label]
	heading.add_theme_color_override("font_color",star.tint)
	list.tooltip_text=perk.label+"   ·   Browse all "+titles[role]+" skills"
	var kind:=str(star.tier).capitalize()
	if perk.has("tier"):kind+=" passive"
	rank.text="%s    ·    Rank %d / %d"%[kind,perk.level,cap]
	detail.clear()
	bonus.text="Skill details" if bonus.button_pressed else "My bonuses"
	if bonus.button_pressed:
		_bonuses()
	else:
		detail.add_text(perk.effect)
		if perk.get("currentEffect"):_line("Current rank   "+str(perk.currentEffect))
		if perk.get("active",false) and not "per shift" in perk.effect:_line("Each rank adds one use per shift.")
		var tasks_for_xp:=PackedStringArray()
		for action in star.group.actions:
			if action:tasks_for_xp.append(action)
		if tasks_for_xp.size():_line("Class XP   ·   "+", ".join(tasks_for_xp))
	detail.scroll_to_line(0)
	progress.text="%s   ·   %d / 100 class XP\n%d / 1,000 personal XP   ·   1 point at each goal"%[titles[role],int(star.group.xp)%100,last_xp%1000]
	var maxed:bool=perk.level>=cap
	spend.disabled=pending or maxed or earned+profile.skillPoints<=0 or bonus.button_pressed
	if pending:spend.text="Learning…"
	elif maxed:spend.text="Fully learned"
	elif bonus.button_pressed:spend.text="Review skill details to learn"
	else:spend.text="Learn rank %d    ·    1 point"%[perk.level+1]

func _line(value:String)->void:
	detail.push_color(TINT)
	detail.add_text("\n\n"+value)
	detail.pop()

func _bonuses()->void:
	var effects:Dictionary=profile.get("webEffects",{})
	var rows:=PackedStringArray()
	for key in ["stamina","intellect","dexterity","charisma","physical","mental","speed","tips","discount"]:
		var amount:float=effects.get(key,0)
		if amount==0:continue
		var title:String={"speed":"Movement speed","physical":"Physical health","mental":"Mental health","discount":"Shop discount"}.get(key,key.capitalize())
		var units:="%" if key in ["speed","tips","discount"] else ""
		rows.append("%s   %s%s%s"%[title,"+" if amount>0 else "",str(snappedf(amount,.1)),units])
	if effects.get("zen"):rows.append("Zen   ·   Immune to physical and mental damage")
	detail.add_text("Shared passive bonuses\n")
	detail.add_text("\n".join(rows) if rows else "No bonuses yet. Look for the dot, diamond and sunburst skills. Their effects carry over between jobs.")

func _note(message:String,failed:=false)->void:
	note.text=message
	note.add_theme_color_override("font_color",Color("ffad9f") if failed else UI.MINT)

# Called by the in-shift sheet. Compare the seven class records, never hash
# hundreds of descriptions or rebuild UI on every snapshot.
func refresh(current_level:int,xp:int)->void:
	last_xp=maxi(xp,profile.xp)
	last_level=maxi(current_level,profile.level)
	var state:=[last_level,last_xp,profile.skillPoints,profile.level]
	for key in groups:
		var group:Dictionary=groups[key][0]
		state.append(group.xp)
		state.append(group.points)
	if state==signature:return
	signature=state
	earned=0
	for key in groups:
		var group:Dictionary=groups[key][0]
		earned+=int(group.points)
		var tab:Button=roles[key]
		var bar:ColorRect=tab.get_node("Progress")
		bar.size.x=(tab.size.x-24.)*(int(group.xp)%100)*.01
		tab.tooltip_text="Center on %s   ·   %d total XP   ·   %d unspent points"%[titles[key],group.xp,group.points]
	level.text="Level %d / %d"%[last_level,profile.get("levelCap",0)]
	var points:int=earned+int(profile.skillPoints)
	wallet.text="1 point available" if points==1 else "%d points available"%points
	wallet.tooltip_text="%d from jobs   ·   %d from personal XP\nEvery rank adds one character level."%[earned,profile.skillPoints]
	if graph.selected:
		graph.queue_redraw()
		_show_skill()

func _buy()->void:
	if pending or spend.disabled:return
	var star:Dictionary=graph.stars[graph.selected]
	var perk:=graph.perk_for(graph.selected)
	pending=true
	_note("Learning "+str(perk.label)+"…")
	_show_skill()
	var order:={"node":star.group.key,"perk":perk.id,"level":perk.level,"useGeneral":earned==0}
	api.post_json("/v1/character/specialize",order,_settle.bind(profile,tasks,_learned.bind(perk.label,int(perk.level)+1)))

# The receipt belongs to the character that spent the point. It must survive
# Escape or a changed selection without applying to another character or
# undoing newer class XP acknowledged while the request was in flight.
static func _settle(ok:bool,data:Dictionary,_code:int,character:Dictionary,panel,callback:Callable)->void:
	if ok and data.level>=character.level:
		var updates:={}
		for group in data.web:updates[group.key]=group
		for group in character.web:
			if not updates.has(group.key):continue
			var next:Dictionary=updates[group.key]
			if group.xp>next.xp:
				next.points+=group.rank-next.rank
				next.xp=group.xp
				next.rank=group.rank
			group.merge(next,true)
		for field in ["level","levelCap","training","skillPoints","webEffects","attributes"]:
			if data.has(field):character[field]=data[field]
		if is_instance_valid(panel):
			panel.bar_skills=preload("res://scripts/bar_tickets.gd").skills(character)
			for job in character.training.roles:panel.cover_costs[job.id]=job.cover
			panel.last_detail=""
	if callback.is_valid():callback.call(ok,data)

func _learned(ok:bool,data:Dictionary,title:String,new_rank:int)->void:
	pending=false
	if ok:
		refresh(profile.level,last_xp)
		_note("%s   ·   Rank %d learned"%[title,new_rank])
		learned.emit()
	else:_note(data.get("error",{}).get("message","Could not learn that rank. Try again."),true)
	_show_skill()
	settled.emit()
