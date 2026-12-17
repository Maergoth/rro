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
	for i in hp.size():hp[i]=315+int(dots[i])%186
	sink.setup({"kind":"scrub","sequence":dots,"variant":0,"target":dots[0],"tolerance":0,
		"scrubRadius":32,"stains":{"pan":true,"hp":hp,"power":65,"scour":195,"machine":65}},0)
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(path.replace("wash-surface","wash-pan"))==OK)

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
	assert(sink._rinse_status()=="Rewash")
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
	receipts.clear()
	sink.setup({"kind":"scrub","sequence":[92320],"variant":0,"target":92320,"tolerance":0,
		"scrubRadius":32,"stains":{"pan":true,"hp":[500],"power":65,"scour":195,"machine":65}},0)
	assert(sink.pan_wash and sink.instruction.contains("right") and sink.hp_start==500)
	click(1,true,A)
	assert(sink.hp[A]==435)
	move(B)
	click(2,true,B)
	move(A)
	assert(sink.scour and sink.hp[A]==240)
	assert(sink._rinse_status()=="Scour")
	move(B)
	move(A)
	assert(sink.hp[A]==45 and not receipts)
	assert(sink._rinse_status()=="Release to rinse")
	click(1,false,A)
	click(2,false,A)
	assert(receipts.size()==1 and not sink.remaining and sink.hp_left==0)
	assert(sink._rinse_status()=="Clean")
	assert(receipts[0].any(func(n):return n & (1<<19)))
	for item in [["broom",46,"Sweep"],["vacuum",55,"Vacuum"],["",32,"Wipe"]]:
		sink.setup({"kind":"scrub","sequence":[92320,92480],"variant":0,"target":92320,"tolerance":0,
			"scrubRadius":item[1],"surface":"floor","surfaceName":"Tile","floorTool":item[0]},0)
		assert(sink.floor_tool==item[0] and sink.instruction.begins_with(item[2]))
		click(1,true,A)
		await process_frame
		assert(sink.remaining==[C] and not sink.stain_data)
		move(C)
		click(1,false,C)
		assert(not sink.remaining)
	if DisplayServer.get_name()!="headless":await preview()
	print("PASS continuous plate and rack wash, mixed pads, partial and empty receipts, machine rinse and five passes")
	quit()
