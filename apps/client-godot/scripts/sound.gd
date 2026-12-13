extends Node
## One local mix per game window. Neither UI sounds nor music wait for the host.
const FILE := "user://sound.cfg"
const ROOT := "res://assets/sound/"
const MUSIC := ["awning","blueprint","service"]
const EFFECTS := ["tap","back","page","select","credit","complete","miss","door","alert","rank",
	"chop","build","ceramic","glass","step","paper","sponge","splash","sizzle","pour","wrench","bin"]
const LEVEL := {"tap":.32,"step":.38,"alert":.68,"back":.58,"select":.57,"page":.58,"sizzle":.88}
var settings := {"music":43,"effects":72,"muted":false}
var library := {}
var decks: Array[AudioStreamPlayer]=[]
var voices: Array[AudioStreamPlayer]=[]
var last_fx := {}
var active := 0
var voice := 0
var current := ""
var mix := 0.
var gain := 0.
var steps := 0.
var last_warning := ""
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	add_to_group("rro_audio")
	load_settings()
	for key in MUSIC+EFFECTS:
		var stream:=AudioStreamOggVorbis.load_from_file(ROOT+key+".ogg")
		if not stream:
			push_warning("Missing sound "+key)
			continue
		stream.loop=key in MUSIC
		library[key]=stream
	for i in 14:
		var track:=AudioStreamPlayer.new()
		track.volume_db=-80
		add_child(track)
		if i<2:decks.append(track)
		else:voices.append(track)
	get_tree().node_added.connect(watch)

func load_settings() -> void:
	var cfg:=ConfigFile.new()
	if cfg.load(FILE)!=OK:return
	for key in ["music","effects"]:
		settings[key]=clampi(int(cfg.get_value("mix",key,settings[key])),0,100)
	settings.muted=bool(cfg.get_value("mix","muted",false))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F8:
		set_mix("muted",not settings.muted)
		get_tree().call_group("rro_mixer","refresh")
		get_viewport().set_input_as_handled()

func save_settings() -> void:
	var cfg:=ConfigFile.new()
	for key in settings:cfg.set_value("mix",key,settings[key])
	if cfg.save(FILE)!=OK:push_warning("Unable to save audio settings.")

func set_mix(key: String,value: Variant) -> void:
	settings[key]=bool(value) if key=="muted" else clampi(int(value),0,100)
	for player in voices:
		if player.playing:player.volume_db=level("effects",player.get_meta("amount",1.))
	save_settings()

func level(key: String,amount: float) -> float:
	if settings.muted:return -80.
	return linear_to_db(maxf(.0001,float(settings[key])*.01*amount))

func music(key: String) -> void:
	if key==current or not library.has(key):return
	current=key
	active=1-active
	decks[active].stream=library[key]
	decks[active].volume_db=-80
	decks[active].play()
	mix=0.
	last_warning=""

func _process(delta: float) -> void:
	if current.is_empty():return
	mix=minf(mix+delta*1.16,1.)
	var busy:=is_instance_valid(get_parent().activity_window)
	gain=move_toward(gain,.245 if busy else .47,delta*1.1)
	decks[active].volume_db=level("music",gain*mix)
	var old:=decks[1-active]
	if old.playing:
		old.volume_db=level("music",gain*(1.-mix))
		if mix>=1.:old.stop()

func play_effect(key: String) -> void:
	if settings.muted or not settings.effects or not library.has(key):return
	var now:=Time.get_ticks_msec()
	# A creator choice can also call celebrate() on release. Keep one click.
	if key=="select" and now-last_fx.get("tap",-1000)<150:return
	var interval:=265 if key=="step" else 600 if key=="alert" else 50 if key in ["tap","chop","sponge","ceramic"] else 115
	if now-last_fx.get(key,-1000)<interval:return
	last_fx[key]=now
	var player:=voices[voice]
	voice=(voice+1)%voices.size()
	player.stream=library[key]
	player.pitch_scale=rng.randf_range(.942,1.05) if key in ["step","chop","sponge","ceramic","paper","wrench","bin","build","splash","glass"] else 1.
	var amount: float=LEVEL.get(key,1.)*.47
	player.set_meta("amount",amount)
	player.volume_db=level("effects",amount)
	player.play()

func end_pour() -> void:
	for player in voices:
		if player.playing and player.stream==library.get("pour"):player.stop()

func footsteps(distance: float) -> void:
	if distance<=0 or distance>1:return
	steps+=distance
	if steps>.98:
		steps=0.
		play_effect("step")

func warnings(snapshot: Dictionary,id: String) -> void:
	var names:=PackedStringArray()
	for task in snapshot.get("tasks",[]):
		if task.get("claimedByCharacterId")==id and task.get("context",{}).get("panCue"):
			names.append(str(task.id))
	var warning:=",".join(names)
	if warning!="" and warning!=last_warning:play_effect("alert")
	last_warning=warning

func watch(node: Node) -> void:
	if node is BaseButton and get_parent().is_ancestor_of(node):
		node.button_down.connect(button.bind(node))

func button(control: BaseButton) -> void:
	if control.disabled:return
	var parent:=control.get_parent()
	while parent and parent!=get_parent():
		if parent.has_signal("played"):return
		parent=parent.get_parent()
	var caption: String=control.text.strip_edges().to_lower() if control is Button else ""
	if caption.begins_with("back") or caption.begins_with("cancel") or caption.begins_with("return"):play_effect("back")
	elif caption.begins_with("next") or caption.begins_with("play"):play_effect("page")
	else:play_effect("tap")
