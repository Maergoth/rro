extends Control

const UI=preload("res://scripts/atlas_ui.gd")
const SkillWeb=preload("res://scripts/skill_web.gd")
var ui
var web:=SkillWeb.new()

func setup(parent)->void:
	ui=parent
	var base:Panel=ui.panel(self,Rect2(56,43,1488,812),Color("fbfeff"),46,true)
	base.mouse_filter=MOUSE_FILTER_STOP
	UI.back_button(base,Rect2(37,24,120,53),go_back)
	ui.label(base,Rect2(180,21,240,58),"Skill web",37,Color("114565"),900)
	ui.label(base,Rect2(422,23,1025,58),"Every rank adds a level. Choose any skill or jump to a job to explore its part of the web.",19,Color("466d81"),660)
	UI.place(base,web,Rect2(37,87,1286,641))
	web.scale=Vector2.ONE*1.1
	web.setup(ui.game,ui.data.character,ui.data.character.get("activeRoleId","server"))

func go_back()->void:
	if web.pending:
		if not web.settled.is_connected(go_back):web.settled.connect(go_back,CONNECT_ONE_SHOT)
		return
	ui.game.load_bootstrap()
