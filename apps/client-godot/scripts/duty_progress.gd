extends Control
## The character's web is also updated by live action acknowledgements.
## Never request or display private order data on a progress screen.
const UI=preload("res://scripts/atlas_ui.gd")
const SkillWeb=preload("res://scripts/skill_web.gd")
const Scores=preload("res://scripts/work_scores.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const MID:=Color("45657b")
const ICE:=Color("e4f4f7")
const MINT:=Color("dbf7eb")
const PAPER:=Color("fcfeff")
var host
var profession:=SkillWeb.new()
var performance:Control
var assessments
var summary:Label
var details:Label
var bonus:Label
var promotion:Dictionary={}
var cards:ScrollContainer
var last_status:=0
var pending:bool:
	get:return profession.pending

func setup(sheet) -> void:
	host=sheet
	performance=Control.new()
	for page in [profession,performance]:
		UI.place(self,page,Rect2(0,0,1286,641))
		page.hide()
	hide()
	if not host.on_duty:return
	var job=host.game.bootstrap.get("employment")
	if job and job.get("promotion") and job.restaurantId==host.game.latest_snapshot.shift.restaurantId:promotion=job.promotion
	_build_results()

func open(page:String) -> void:
	profession.visible=page=="Profession"
	performance.visible=page=="Performance"
	if profession.visible and not profession.profile:
		profession.setup(host.game,host.profile,host.role_id,host.on_duty)
		profession.learned.connect(_learned)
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

func _learned()->void:
	host.account_level=host.profile.level
	host._role_text()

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
	if profession.visible:profession.refresh(host.account_level,host.account_xp)
	if performance.visible:_results(state)
