extends Control

# The same tree builds a new hire and trains a veteran. The server validates
# ordered prerequisites and the complete spend in one transaction.
const BLUE=Color("114565")
const MID=Color("466d81")
const GREEN=Color("007e75")
const LIME=Color("beef69")
const WHITE=Color("fbfeff")
const PALE=Color("eaf6fa")
const TEAL=Color("bdeede")
const ORANGE=Color("ffe4a3")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
var ui
var profile: Dictionary
var roles: Array
var starter: bool
var roles_by_id: Dictionary={}
var skills: Dictionary={}
var learned: Array=[]
var choices: Array=[]
var strengths: Array=[]
var role_id: String="server"
var base: Control
var tip: Label
var cost: Label
var save: Button
var role_buttons: Dictionary={}
var nodes: Dictionary={}
var saving:=false

func setup(parent) -> void:
	ui=parent
	profile=ui.data.character
	starter=profile.training.starter
	roles=ui.data.content.roles
	for r in roles:
		roles_by_id[r.id]=r
		for skill in r.skills:skills[skill.id]=skill
	for pair in profile.unlockedSkills:learned.append(pair.skillId)
	if starter:preset()
	else:
		role_id=profile.activeRoleId if roles_by_id.has(profile.activeRoleId) else "server"
		for stat in profile.attributes:
			if stat.value>=75:strengths.append(stat.attributeId)
	redraw()

func preset() -> void:
	choices.clear()
	var role: Dictionary=roles_by_id[role_id]
	var weights: Dictionary=role.attributeWeights
	var keys:=weights.keys()
	keys.sort_custom(func(a,b):return weights[a]>weights[b])
	strengths=keys.slice(0,2)
	for i in [0,1,4,5,12]:choices.append(role.skills[i].id)

func remaining() -> int:
	var points:=int(profile.skillPoints)
	for key in choices:points-=int(skills[key].cost)
	return points

func title_for(id: String) -> String:
	return "Business" if id=="owner" else roles_by_id[id].label

func preview() -> String:
	var count: Dictionary={}
	var branches: Dictionary={}
	for key in learned+choices:
		var skill: Dictionary=skills[key]
		var id: String=skill.effect.roleId
		count[id]=count.get(id,0)+skill.cost
		if skill.branch!="fundamentals":
			var k:=id+"."+str(skill.branch)
			branches[k]=branches.get(k,0)+skill.cost
	if count.is_empty():return "Rookie"
	var leaders:=count.keys()
	leaders.sort_custom(func(a,b):return count[a]>count[b])
	var first: String=leaders[0]
	if leaders.size()>1 and count[first]==count[leaders[1]]:return "All-rounder"
	var best:=0
	var branch: String=""
	for b in roles_by_id[first].branches:
		var n:=int(branches.get(first+"."+b.id,0))
		if n>best:branch= "Drinks" if first=="server" and b.id=="timing" else b.label
		elif n==best:branch=""
		best=maxi(best,n)
	return title_for(first)+("  ·  "+branch if branch else "")

func redraw() -> void:
	if base:
		remove_child(base)
		base.queue_free()
	base=ui.panel(self,Rect2(82,54,1436,792),WHITE,47,true)
	base.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.label(base,Rect2(47,24,645,62),"2   /   Stats and skills" if starter else "Training",38,BLUE,880)
	ui.label(base,Rect2(48,87,1130,35),"Pick two strengths and spend five points. Your skills name your class. You can work any duty." if starter else "Your strongest tree names your class. Every 100 action XP earns another point. You can train all seven trees.",19,MID)
	ui.label(base,Rect2(695,35,650,50),preview(),26,GREEN,820,HORIZONTAL_ALIGNMENT_RIGHT)
	if starter:ui.button(base,Rect2(453,33,205,47),"Edit appearance",ui.game.show_creator,PALE,BLUE,16)
	var left=ui.panel(base,Rect2(40,145,355,534),PALE,32)
	ui.label(left,Rect2(23,13,306,47),"Strengths   %d / 2"%strengths.size() if starter else "Attributes",23,BLUE,830)
	for i in ui.data.content.attributes.size():
		var a: Dictionary=ui.data.content.attributes[i]
		var strong: bool=a.id in strengths
		var value:=75 if strong else 50
		if not starter:
			for stat in profile.attributes:
				if stat.attributeId==a.id:value=int(stat.value)
		var pill=ui.button(left,Rect2(19,68+i*55,317,46),"",toggle_stat.bind(a.id),TEAL if strong else WHITE,BLUE,17)
		ui.label(pill,Rect2(17,1,218,44),a.label,18,BLUE,700)
		ui.label(pill,Rect2(238,1,59,44),str(value),19,GREEN if strong else MID,800,HORIZONTAL_ALIGNMENT_RIGHT)
		pill.tooltip_text=a.description
	var right=ui.panel(base,Rect2(413,145,983,534),Color("f1f8fc"),32)
	ui.label(right,Rect2(21,10,390,48),"Skill trees",23,BLUE,810)
	cost=ui.label(right,Rect2(415,9,535,49),"%d starter points left"%remaining(),18,GREEN,790,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in roles.size():
		var key: String=roles[i].id
		var name_text:=title_for(key)
		if key=="host-busser":name_text="Host"
		role_buttons[key]=ui.button(right,Rect2(18+136*i,65,128,46),name_text,select_role.bind(key),LIME if key==role_id else WHITE,BLUE,16)
	var role: Dictionary=roles_by_id[role_id]
	var branch_list: Array=[{"id":"fundamentals","label":"Fundamentals"}]+role.branches
	nodes.clear()
	for i in branch_list.size():
		var branch: Dictionary=branch_list[i]
		var y:=131+i*64
		ui.label(right,Rect2(28,y,206,52),"Drinks" if role_id=="server" and branch.id=="timing" else branch.label,17,BLUE,750)
		var j:=0
		for skill in role.skills:
			if skill.branch!=branch.id:continue
			var key: String=skill.id
			var owned: bool=key in learned
			var draft: bool=key in choices
			var unlocked: bool=not skill.requires or skill.requires in learned+choices
			var color: Color=TEAL if owned else LIME if draft else WHITE if unlocked else Color("e0eaf0")
			var effect: String={"perception":"Focus","handoff":"Cover","cross-training":"Cover","speed":"Control","recovery":"Recover","safety":"Safety","stress":"Grace","capacity":"Risk","capstone":"Master"}[skill.effect.type]
			var b=ui.button(right,Rect2(229+j*91,y,81,50),"",toggle_skill.bind(key),color,BLUE,15)
			ui.label(b,Rect2(1,1,79,26),effect,14,BLUE if unlocked else MID,800,CENTER)
			ui.label(b,Rect2(1,24,79,21),"Learned" if owned else "%d pt"%skill.cost,13,GREEN if draft else MID,660,CENTER)
			b.mouse_entered.connect(explain.bind(key))
			b.focus_entered.connect(explain.bind(key))
			nodes[key]=b
			j+=1
		if not i:
			var weights:=[]
			for key in role.attributeWeights:
				if role.attributeWeights[key]>=.2:weights.append(str(key).capitalize())
			var fits=ui.label(right,Rect2(604,y-4,356,61),"Key stats   "+" · ".join(weights),15,GREEN,680)
			fits.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tip=ui.label(right,Rect2(29,388,922,67),"Select a skill from left to right. Click a green choice again to undo it. Switch trees to mix skills.",18,MID,620)
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var traits: Dictionary=profile.training.roles.filter(func(t):return t.id==role_id)[0]
	var invested:=int(traits.spent)
	for key in choices:
		if skills[key].effect.roleId==role_id:invested+=int(skills[key].cost)
	var mastery:=mini(16,mini(6,int(traits.level)-1)+mini(6,invested)+floori(invested/6.))
	ui.label(right,Rect2(29,456,603,50),"Level %d   ·   %d points invested   ·   %d mastery / 16"%[traits.level,invested,mastery],17,GREEN,770)
	if starter:ui.button(right,Rect2(661,461,295,47),"Use "+title_for(role_id)+" starter",use_preset,ORANGE,BLUE,17)
	ui.button(base,Rect2(42,702,348,60),"Clear choices",reset,PALE,BLUE,19)
	ui.label(base,Rect2(419,699,545,63),"Starting wallet    "+ui.money(profile.cashCents),18,MID)
	save=ui.button(base,Rect2(973,702,421,60),"Next   ›   Crew" if starter else "Save training",submit,LIME,BLUE,21)

func select_role(id: String) -> void:
	role_id=id
	redraw()

func use_preset() -> void:
	preset()
	redraw()

func reset() -> void:
	choices.clear()
	redraw()

func toggle_stat(key: String) -> void:
	if not starter:return
	if key in strengths:strengths.erase(key)
	else:
		if strengths.size()>=2:strengths.pop_front()
		strengths.append(key)
	redraw()

func explain(key: String) -> void:
	var skill: Dictionary=skills[key]
	tip.text=skill.label+"   ·   "+str(profile.training.effectText.get(skill.effect.type,""))+" for "+title_for(skill.effect.roleId)+"."
	if skill.requires and not skill.requires in choices+learned:tip.text+="   Requires "+skills[skill.requires].label+"."

func toggle_skill(key: String) -> void:
	explain(key)
	if key in learned:return
	if key in choices:
		choices.erase(key)
		for later in choices.duplicate():
			var required=skills[later].requires
			if required and not required in learned+choices:choices.erase(later)
	else:
		var skill: Dictionary=skills[key]
		if skill.requires and not skill.requires in learned+choices:return
		if skill.cost>remaining():
			tip.text+="   Free up points or earn more XP first."
			return
		choices.append(key)
	redraw()
	explain(key)

func submit() -> void:
	if saving:return
	if starter and (strengths.size()!=2 or remaining()!=0):
		tip.text="Choose two strengths and spend all five points, or use a starter."
		return
	if choices.is_empty():ui.dismiss();return
	saving=true
	ui.game.api.post_json("/v1/character/train",{"starter":starter,"points":profile.skillPoints,"skills":choices,"strengths":strengths},func(ok: bool,result: Dictionary,_status: int):
		saving=false
		if ok:ui.game.load_bootstrap()
		else:tip.text=result.error.message)
