extends Control
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("0b3038")
const CREAM:=Color("fff5dc")
const GOLD:=Color("ffcb76")
var sound
var mute: Button
var rows: Dictionary={}
var done: Button
signal dismissed

func _ready() -> void:
	add_to_group("rro_mixer")
	sound=get_tree().get_first_node_in_group("rro_audio")
	UI.block(self,Rect2(0,0,1600,900),Color("03191fbd"))
	var panel:=Panel.new()
	UI.place(self,panel,Rect2(478,189,644,522))
	panel.add_theme_stylebox_override("panel",UI.box(INK,Color("548185"),38,2))
	UI.text(panel,Rect2(48,28,400,76),"Sound",48,CREAM,770,HORIZONTAL_ALIGNMENT_LEFT,true)
	mute=UI.button(panel,Rect2(395,40,203,52),"",toggle,19)
	UI.skin(mute,Color("214a50"),Color("548185"),Color("38656c"),26)
	refresh()
	for key in ["music","effects"]:
		var y:=120 if key=="music" else 242
		UI.text(panel,Rect2(48,y,400,40),"Music" if key=="music" else "Sound effects",22,CREAM,690)
		var percent:=UI.text(panel,Rect2(449,y,149,40),"",21,GOLD,760,HORIZONTAL_ALIGNMENT_RIGHT)
		var slider:=HSlider.new()
		UI.place(panel,slider,Rect2(50,y+45,545,44))
		slider.min_value=0
		slider.max_value=100
		slider.step=1
		slider.value=sound.settings[key]
		percent.text=str(int(slider.value))+"%"
		var colors:={"slider":Color("27505a"),"grabber_area":GOLD,"grabber_area_highlight":CREAM}
		for part in colors:
			var track:=UI.box(colors[part],Color.TRANSPARENT,6)
			track.content_margin_top=5
			track.content_margin_bottom=5
			slider.add_theme_stylebox_override(part,track)
		slider.value_changed.connect(adjust.bind(key,percent))
		if key=="effects":slider.drag_ended.connect(func(_changed: bool):sound.play_effect("glass"))
		rows[key]=slider
	UI.text(panel,Rect2(48,341,550,58),"F8 toggles all game audio. Settings save on this PC.",17,Color("abcecb"),550)
	var sample:=UI.button(panel,Rect2(48,414,248,62),"Test sound",sound.play_effect.bind("door"),20)
	UI.skin(sample,Color("123e46"),Color("548185"),Color("24555d"),31)
	done=UI.button(panel,Rect2(318,414,278,62),"Done",dismissed.emit,21)
	UI.primary(done)
	done.grab_focus()

func refresh() -> void:
	mute.text="Unmute all" if sound.settings.muted else "Mute all"

func toggle() -> void:
	sound.set_mix("muted",not sound.settings.muted)
	refresh()

func adjust(value: float,key: String,percent: Label) -> void:
	sound.set_mix(key,int(value))
	percent.text=str(int(value))+"%"
