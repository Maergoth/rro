extends Control
## The character's web is also updated by live action acknowledgements.
## Never request or display private order data on a progress screen.
const UI=preload("res://scripts/atlas_ui.gd")
const Gear=preload("res://scripts/work_gear.gd")
const Growth=preload("res://scripts/shift_growth.gd")
const Scores=preload("res://scripts/work_scores.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const MID:=Color("45657b")
const ICE:=Color("e4f4f7")
const MINT:=Color("dbf7eb")
const PAPER:=Color("fcfeff")
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
var host
var profession:Control
var performance:Control
var chosen_role:=""
var roles:Dictionary={}
var trees:Dictionary={}
var records:Dictionary={}
var heading:Label
var skill:Label
var skills:ScrollContainer
var current_tree:Dictionary={}
var activity:Label
var assessments
var summary:Label
var details:Label
var bonus:Label
var promotion:Dictionary={}
var cards:ScrollContainer
var last_status:=0
var last_tree:=0
var note:Label
var pending:=false

func setup(sheet) -> void:
	host=sheet
	profession=Control.new()
	performance=Control.new()
	for page in [profession,performance]:
		UI.place(self,page,Rect2(0,0,1286,641))
		page.hide()
	var job=host.game.bootstrap.get("employment")
	if job and job.get("promotion") and job.restaurantId==host.game.latest_snapshot.shift.restaurantId:promotion=job.promotion
	_build_roles()
	_build_results()
	hide()

func open(page:String) -> void:
	profession.visible=page=="Profession"
	performance.visible=page=="Performance"
	if profession.visible:_role(chosen_role if chosen_role else host.role_id)
	if performance.visible and promotion:host.game.api.get_json("/v1/character/employment",_job)
	last_status=0
	refresh(host.game.latest_snapshot)

func _job(ok:bool,data:Dictionary,_code:int) -> void:
	if not ok or is_queued_for_deletion():return
	var job=data.get("employment")
	if job and job.restaurantId==host.game.latest_snapshot.shift.restaurantId and job.get("promotion"):
		promotion=job.promotion
	else:promotion={}
	last_status=0

func _button_skin(b:Button,active:bool) -> void:
	UI.skin(b,MINT if active else ICE,SEA if active else ICE,Color("c8efe9"),22)
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,22,2))

func _build_roles() -> void:
	var duties:Array=host.profile.training.roles.filter(func(entry):return entry.id!="owner")
	var step:=floorf(1296.0/maxi(duties.size(),1))
	for role in duties:
		var b:=UI.button(profession,Rect2(step*roles.size(),0,step-10,49),role.label,_role.bind(role.id),18)
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(state,INK)
		roles[role.id]=b
		if role.id==host.game.current_role_id:b.tooltip_text="Your current job"
	heading=UI.text(profession,Rect2(6,60,589,42),"",23,INK,820)
	var pane:Panel=host._panel(profession,Rect2(624,69,662,566),Color("eef7f8"),27)
	skill=UI.text(pane,Rect2(25,13,616,47),"",24,INK,840)
	activity=UI.text(pane,Rect2(25,65,612,67),"",16,MID,650)
	activity.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	skills=ScrollContainer.new()
	UI.place(pane,skills,Rect2(19,144,633,399))
	skills.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	skills.add_child(Control.new())
	note=UI.text(profession,Rect2(8,543,596,89),"",17,MID,660)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _role(id:String) -> void:
	chosen_role=id if roles.has(id) else roles.keys()[0]
	for key in roles:_button_skin(roles[key],key==chosen_role)
	for b in trees.values():
		b.hide()
		b.queue_free()
	trees.clear()
	records.clear()
	for node in host.profile.web:
		if node.role!=chosen_role:continue
		var button:=UI.button(profession,Rect2(0,113+107*trees.size(),601,96),"",_choose.bind(node.key))
		trees[node.key]=button
		records[node.key]=node
		UI.text(button,Rect2(20,7,360,37),node.label,20,INK,820)
		UI.text(button,Rect2(370,7,208,37),"",17,SEA,800,RIGHT).name="XP"
		UI.text(button,Rect2(20,43,558,27),"",16,MID,640).name="Points"
		var rail:Panel=host._panel(button,Rect2(21,77,557,7),Color("c4dce3"),4)
		rail.name="Rail"
		rail.mouse_filter=MOUSE_FILTER_IGNORE
		var fill:Panel=host._panel(rail,Rect2(0,0,557,7),SEA,4)
		fill.name="Progress"
		fill.mouse_filter=MOUSE_FILTER_IGNORE
	if trees.is_empty():return
	_progress()
	_choose(current_tree.key if current_tree and trees.has(current_tree.key) else trees.keys()[0])

func _progress() -> void:
	var total:=0
	for key in records:
		var node:Dictionary=records[key]
		var b:Button=trees[key]
		var amount:=int(node.xp)%100
		var invested:=0
		for perk in node.perks:invested+=int(perk.level)
		total+=invested
		b.get_node("XP").text="%d / 100 XP"%amount
		b.get_node("Points").text="%d skill point%s invested    ·    %d available    ·    %d total XP"%[invested,"" if invested==1 else "s",node.points,node.xp]
		b.get_node("Rail/Progress").size.x=557*amount/100.
		b.get_node("Rail/Progress").visible=amount>0
	heading.text="%s    ·    %d skill point%s invested"%[Gear.role(chosen_role),total,"" if total==1 else "s"]
	note.text="Level %d / %d   ·   %s   ·   %d / 1,000 personal XP\nEach rank adds one level. Earn a point for this tree at 100 tree XP or for any tree at 1,000 personal XP."%[host.account_level,host.profile.get("levelCap",0),Growth.flexible(host.profile.get("skillPoints",0)),host.account_xp%1000]
	last_tree=_tree_state()

func _tree_state()->int:
	return hash([records,host.profile.get("skillPoints",0),host.account_level,host.account_xp])

func _choose(key:String) -> void:
	current_tree=records[key]
	for id in trees:_button_skin(trees[id],id==key)
	skill.text=current_tree.label+"   ·   "+str(current_tree.statId).capitalize()
	var tasks:=PackedStringArray()
	for a in current_tree.actions:
		if a:tasks.append(a)
	activity.text=(tasks[0]+" for "+("10 XP." if key=="bartender/stock" else "20 XP.")) if chosen_role=="bartender" and tasks.size()==1 else "Earn XP from "+", ".join(tasks)+"."
	activity.mouse_filter=MOUSE_FILTER_STOP
	activity.tooltip_text=activity.text
	var list:Control=skills.get_child(0)
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var y:=0
	for perk in current_tree.perks:
		var tile:Panel=host._panel(list,Rect2(0,y,606,98),MINT if perk.level>0 else PAPER,18)
		UI.text(tile,Rect2(14,5,407,31),perk.label,18,INK,790)
		var status:="Rank %d / 3"%perk.level if perk.level else ("Untrained" if perk.available else "Locked")
		if perk.available and perk.level<3 and (current_tree.points>0 or host.profile.get("skillPoints",0)>0):
			var currency:="tree" if current_tree.points>0 else "flex"
			var buy:=UI.button(tile,Rect2(402,4,192,34),"Rank %d   ·   1 %s point"%[perk.level+1,currency],_buy.bind(key,perk,current_tree.points<1),15)
			UI.skin(buy,SEA,SEA,INK,12)
			for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:buy.add_theme_color_override(state,PAPER)
			buy.tooltip_text=perk.effect
		else:UI.text(tile,Rect2(422,5,165,31),status,16,SEA if perk.level>0 else MID,750,RIGHT)
		var text:=str(perk.get("currentEffect",perk.effect)) if perk.available else "Learn "+str(perk.requires)+" first."
		var label:=UI.text(tile,Rect2(14,36,572,55),text,16,MID,640)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		tile.tooltip_text=str(perk.effect)
		y+=105
	list.custom_minimum_size=Vector2(606,y)
	skills.scroll_vertical=0

func _buy(key:String,perk:Dictionary,flex:bool) -> void:
	if pending:return
	pending=true
	note.text="Learning "+str(perk.label)+"…"
	var order:={"node":key,"perk":perk.id,"level":perk.level,"useGeneral":flex}
	host.game.api.post_json("/v1/character/specialize",order,_settle.bind(host.profile,host.game.current_task_panel,_learned.bind(perk)))

# Apply the receipt to the original character even if Escape closed the panel.
# A late response must never change a different character or a newer rank.
static func _settle(ok:bool,data:Dictionary,_code:int,profile:Dictionary,tasks,callback:Callable)->void:
	if ok and data.get("level",profile.level)>=profile.level:
		var updates:={}
		for node in data.web:updates[node.key]=node
		for node in profile.web:
			if not updates.has(node.key):continue
			var next:Dictionary=updates[node.key]
			if node.xp>next.xp:
				next.points+=node.rank-next.rank
				next.xp=node.xp
				next.rank=node.rank
			node.merge(next,true)
		profile.skillPoints=data.skillPoints
		profile.level=data.get("level",profile.level)
		profile.training=data.training
		if is_instance_valid(tasks):
			tasks.bar_skills=preload("res://scripts/bar_tickets.gd").skills(profile)
			for role in data.training.roles:tasks.cover_costs[role.id]=role.cover
			tasks.last_detail=""
	if callback.is_valid():callback.call(ok,data)

func _learned(ok:bool,data:Dictionary,perk:Dictionary)->void:
	pending=false
	if not ok:
		note.text=data.get("error",{}).get("message","Could not save that rank. Try again.")
		return
	host.account_level=host.profile.level
	host._role_text()
	_redraw()
	note.text="%s   ·   Rank %d learned\nLevel %d / %d   ·   %s available"%[perk.label,perk.level+1,host.account_level,host.profile.get("levelCap",0),Growth.flexible(host.profile.skillPoints)]

func _redraw() -> void:
	_progress()
	if current_tree and records.has(current_tree.key):
		var y:=skills.scroll_vertical
		_choose(current_tree.key)
		skills.scroll_vertical=y

func _build_results() -> void:
	var right:Panel=host._panel(performance,Rect2(631,0,655,641),INK,27)
	UI.text(right,Rect2(25,14,565,45),"Recent work",24,PAPER,820)
	assessments=Scores.new()
	UI.place(right,assessments,Rect2(26,68,607,549))
	var panel:Panel=host._panel(performance,Rect2(0,0,611,279),MINT,26)
	UI.text(panel,Rect2(21,16,568,37),"End-of-shift offers",23,INK,840)
	summary=UI.text(panel,Rect2(21,60,570,44),"",22,SEA,820)
	details=UI.text(panel,Rect2(21,107,570,151),"",17,MID,650)
	details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	details.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	cards=ScrollContainer.new()
	UI.place(performance,cards,Rect2(0,293,615,348))
	cards.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	cards.add_child(Control.new())

func _results(state:Dictionary) -> void:
	var rewards:Dictionary=state.get("rewardProgress",{})
	var scorecard:Dictionary=state.get("scorecard",{})
	assessments.refresh(scorecard)
	var timing:Dictionary=state.get("shift",{})
	var cleaning:Dictionary=state.get("cleanup",{})
	var left:=ceili((int(host.game.car_xp.get("until",0))-int(state.get("serverTime",0)))/60000.)
	var token:=hash([rewards,scorecard.get("count"),timing.get("state"),state.get("restedXp"),promotion,cleaning.get("dishes"),cleaning.get("trash"),cleaning.get("maintenance"),cleaning.get("spills"),cleaning.get("overtimeCents"),left if left>0 else 0,host.account_xp])
	if token==last_status:return
	last_status=token
	if rewards:
		summary.text="%d full hour%s on duty"%[rewards.hours,"" if rewards.hours==1 else "s"]
		var source:="Your work this shift determines which offers you get."
		if rewards.basis=="tips":
			source="Tips $%.2f   ·   %d tables\nAfter the first hour, average tips per hour count."%[rewards.tipCents/100.,rewards.tables]
		details.text=source+"\nComplete a task for a discount. Each full hour adds one offer."
	else:
		summary.text="Service has not started"
		details.text="Complete live work to earn a shop discount. Each hour on duty adds a purchase opportunity."
	var list:Control=cards.get_child(0)
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var growth:="Matching your job earns 10% extra character XP."
	if state.get("restedXp",0)>0:growth+="\n%d rested XP remaining"%state.restedXp
	if left>0:growth+="\nCar   +%d%% character XP for %d min"%[host.game.car_xp.percent,left]
	_summary_card(list,"Character growth    ·    +%d XP"%maxi(0,host.account_xp-host.game.shift_start_xp),growth)
	_summary_card(list,"Dining out","Pay for a main at another restaurant outside your household’s businesses and jobs. Earn +5% character XP for an hour, +10% at $25 or +15% at $40. The best meal stacks with work and travel.")
	_summary_card(list,"Daily restaurant bonus","A completed check qualifies the house for $100 per open hour up to $1,000. Local ratings set the final pool at 75–100%. At midnight your share follows hours worked alongside people and NPCs.")
	for item in host.profile.get("dailyBonuses",[]):
		_summary_card(list,"%s   ·   %s"%[item.date,item.name if item.name else "Former workplace"],"Local rank %d of %d   ·   $%.2f pool\n%.1f of %.1f staff hours   ·   $%.2f earned\n$%.2f after household contributions"%[item.place,item.venues,item.pool/100.,item.minutes/60.,item.total_minutes/60.,item.gross/100.,(item.gross-item.contribution)/100.])
	if promotion:
		var row:="Promotion earned. You can now choose another job."
		if not promotion.unlocked:
			row="%d / %d job XP\nAverage %d%% or better on your last 10 tasks in this job."%[promotion.xp,promotion.requiredXp,promotion.requiredQuality]
		_summary_card(list,"Promotion",row)
	var remaining:=PackedStringArray()
	for key in ["dishes","spills","trash","maintenance"]:
		if cleaning.get(key,0)>0:remaining.append("%s %d"%[key.capitalize() if key!="maintenance" else "Repairs",cleaning[key]])
	var closing:bool=timing.get("state")=="closing"
	if closing or remaining:
		var chores:="    ·    ".join(remaining) if remaining else "All clear"
		if closing:chores+="\nLabor $%.2f/min    ·    Extra so far $%.2f"%[cleaning.get("perMinuteCents",0)/100.,cleaning.get("overtimeCents",0)/100.]
		_summary_card(list,"Shared cleanup",chores)

func _summary_card(list:Control,title:String,text:String) -> void:
	var y:=list.get_child_count()*162
	var panel:Panel=host._panel(list,Rect2(0,y,594,153),ICE,23)
	UI.text(panel,Rect2(19,8,550,35),title,20,INK,790)
	var copy:=UI.text(panel,Rect2(19,45,551,99),text,17,MID,650)
	copy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	copy.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	list.custom_minimum_size=Vector2(594,y+156)

func refresh(state:Dictionary) -> void:
	if profession.visible and not pending and _tree_state()!=last_tree:_redraw()
	if performance.visible:_results(state)
