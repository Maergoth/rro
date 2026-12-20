extends Control
## Short solo rounds stay on the device. Leaving a page cancels the round.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("112f3a")
const GOLD:=Color("ffcd81")
const SEA:=Color("006657")
const LABELS:=["Match pairs","Lights out","Quick serve"]
var host
var board:Control
var status:Label
var deck:Array=[]
var buttons:Array[Button]=[]
var moves:=0
var mode:=0
var selected:=-1
var solved:=0
var pause:=0
var deadline:=0
var last_clock:=-1
var over:=false
var rng:=RandomNumberGenerator.new()

func setup(device) -> void:
	host=device
	position=Vector2(45,122)
	size=Vector2(890,565)
	for i in LABELS.size():
		host.action(self,Rect2(i*230,0,216,50),LABELS[i],start.bind(i))
	host.action(self,Rect2(715,0,166,50),"Play again",func():start(mode),true)
	status=UI.text(self,Rect2(4,60,880,54),"",22,INK,770,HORIZONTAL_ALIGNMENT_CENTER)
	start(0)

func start(id:int) -> void:
	if board:board.queue_free()
	board=Control.new()
	UI.place(self,board,Rect2(78,126,734,425))
	mode=id
	buttons.clear()
	deck.clear()
	moves=0
	solved=0
	selected=-1
	over=false
	deadline=0
	pause=0
	last_clock=-1
	for i in 16:
		var b:Button=host.action(board,Rect2(i%4*184,floori(i/4.)*106,170,94),"",tap.bind(i),true,25)
		buttons.append(b)
		deck.append(int(i/2.) if mode==0 else 0)
	match mode:
		0:
			deck.shuffle()
			host.notice.text="Turn over two cards at a time. Find all eight pairs in as few moves as possible."
		1:
			while not deck.has(1):
				for n in 9:_toggle(rng.randi_range(0,15))
			host.notice.text="Switch off every light. Each tap also flips its neighbors above, below and to either side."
		2:
			_target()
			host.notice.text="Tap the highlighted tables. Your first tap starts a 20-second round. A miss costs a point."
	_draw_board()

func _toggle(i:int) -> void:
	for j in 16:
		if absi(j%4-i%4)+absi(floori(j/4.)-floori(i/4.))<=1:deck[j]=1-deck[j]

func _target() -> void:
	selected=(maxi(0,selected)+rng.randi_range(1,15))%16

func tap(i:int) -> void:
	if pause or over or not is_visible_in_tree():return
	match mode:
		0:
			if selected==i or deck[i]<0:return
			buttons[i].text=["Espresso","Mint","Cherry","Mango","Mocha","Lime","Vanilla","Honey"][deck[i]]
			if selected<0:selected=i
			else:
				moves+=1
				if deck[i]==deck[selected]:
					deck[i]=-1
					deck[selected]=-1
					solved+=1
					selected=-1
					over=solved==8
				else:pause=Time.get_ticks_msec()+730
		1:
			_toggle(i)
			moves+=1
			over=not deck.has(1)
		2:
			var now:=Time.get_ticks_msec()
			if not deadline:deadline=now+20000
			if deadline<=now:return
			if selected==i:
				solved+=1
				_target()
			else:solved=maxi(0,solved-1)
	host.game.sound.play_effect("complete" if over else "tap")
	_draw_board()

func _process(_dt:float) -> void:
	if over or not is_visible_in_tree():return
	var now:=Time.get_ticks_msec()
	if pause and pause<=now:
		selected=-1
		pause=0
		_draw_board()
	if deadline:
		var seconds:=maxi(0,ceili((deadline-now)*.001))
		if seconds==last_clock:return
		last_clock=seconds
		over=seconds==0
		if over:host.game.sound.play_effect("complete")
		_draw_board()

func _draw_board() -> void:
	for i in 16:
		var b:=buttons[i]
		var lit:=false
		match mode:
			0:
				if deck[i]<0:b.text="✓"
				elif selected!=i and not pause:b.text="?"
				lit=b.text!="?"
			1:
				lit=deck[i]>0
				b.text="ON" if lit else "·"
			2:
				lit=i==selected and not over
				b.text="Serve  T%d"%(i+1) if lit else "T%d"%(i+1)
		var fill:=GOLD if lit else SEA
		UI.skin(b,fill,Color.TRANSPARENT,fill.lightened(.1),18)
		for color in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(color,INK if lit else Color.WHITE)
	match mode:
		0:status.text="%d / 8 pairs    ·    %d moves"%[solved,moves]
		1:status.text="%d lights left    ·    %d moves"%[deck.count(1),moves]
		2:status.text="%d served    ·    %d seconds"%[solved,20 if not deadline else maxi(0,ceili((deadline-Time.get_ticks_msec())*.001))]
	if over:status.text="Round complete    ·    "+status.text
	host.phone.refresh()
