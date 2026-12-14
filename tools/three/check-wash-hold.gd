extends SceneTree

const Wash=preload("res://scripts/wash_station.gd")
var sink:=Wash.new()
var buttons:=0
var receipts:=[]
const A:=Vector2(160,180)
const B:=Vector2(240,180)
const C:=Vector2(320,180)

func _initialize() -> void:
	run.call_deferred()

func click(index:int,down:bool,p:Vector2) -> void:
	var mask:=1<<(index-1)
	buttons=buttons|mask if down else buttons&~mask
	var e:=InputEventMouseButton.new()
	e.button_index=index
	e.button_mask=buttons
	e.position=Wash.ORIGIN+p
	e.pressed=down
	root.push_input(e,true)

func move(p:Vector2) -> void:
	var e:=InputEventMouseMotion.new()
	e.button_mask=buttons
	e.position=Wash.ORIGIN+p
	root.push_input(e,true)

func board(values:Array,rack:=false) -> void:
	var challenge:={"kind":"scrub","sequence":[92320,92400,92480],"variant":0,"target":92320,
		"tolerance":0,"scrubRadius":32,"stains":{"hp":values,"power":100,"scour":200,"machine":65}}
	if rack:challenge.washLoad=[0,1,2]
	sink.setup(challenge,0)
	receipts.clear()

func preview() -> void:
	var dots:=[]
	var hp:=[]
	for i in 6:
		var center:=Vector2(230,220)+Vector2.from_angle(i*TAU/5.)*(106. if i<5 else 0.)
		for j in 22:
			var spot:=(center+Vector2.from_angle(j*2.4)*sqrt(j)*7).round()
			dots.append(int(spot.x)+512*int(spot.y))
			hp.append([62,102,155,201,416,93][i])
	sink.setup({"kind":"scrub","sequence":dots,"variant":0,"target":dots[0],"tolerance":0,
		"scrubRadius":32,"stains":{"hp":hp,"power":100,"scour":200,"machine":65}},0)
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://../../run/models/wash-surface.png")
	assert(root.get_texture().get_image().save_png(path)==OK)

func run() -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(960,460)
	root.add_child(sink)
	sink.played.connect(func(trace):receipts.append(trace))
	board([165,345,65])
	await process_frame
	click(1,true,A)
	for j in 5:move(A)
	assert(sink.hp[A]==65)
	click(2,true,A)
	assert(sink.scour and sink.hp[A]==65)
	move(B)
	assert(sink.hp[B]==145)
	click(2,false,B)
	assert(not sink.scour and not receipts and sink.hp[B]==145)
	move(C)
	click(1,false,C)
	assert(receipts.size()==1 and sink.remaining==[B] and sink.hp[B]==80)
	assert(receipts[0][0]&0x40000 and receipts[0].any(func(code):return code&0x80000))
	board([0,480,0],true)
	click(1,true,B)
	for j in 4:
		move(A)
		move(B)
	assert(not sink.remaining and not receipts)
	click(1,false,B)
	assert(receipts.size()==1 and receipts[0].size()==9)
	board([0,0,110],true)
	click(2,true,A)
	click(2,false,A)
	assert(receipts==[[]] and sink.hp[C]==45)
	board([90,300,10])
	click(2,true,B)
	click(1,true,B)
	assert(not sink.scour)
	click(1,false,B)
	assert(sink.scour and not receipts)
	move(A)
	move(C)
	click(2,false,C)
	assert(receipts.size()==1 and not sink.remaining)
	board([70,75,65])
	click(1,true,A)
	move(Vector2(-30,180))
	click(1,false,Vector2(-30,180))
	assert(receipts.size()==1 and sink.remaining==[B])
	board([150,0,0])
	sink.stain_data.erase("machine")
	click(1,true,A)
	click(1,false,A)
	assert(not receipts and sink.remaining==[A])
	click(1,true,A)
	click(1,false,A)
	assert(receipts.size()==1 and not sink.remaining)
	if DisplayServer.get_name()!="headless":await preview()
	print("PASS continuous plate and rack wash, mixed pads, partial and empty receipts, machine rinse and five passes")
	quit()
