extends RefCounted
## Approach work shared by furnished homes and street restaurants. Workers
## own only compressed bytes and private pixels. Bind a texture on the
## main thread only if this room is still wanted at the current quality.
const Relief=preload("res://runtime3d/surface_relief.gd")
const Retirement=preload("res://scripts/worker_retirement.gd")
const Hitches=preload("res://scripts/frame_hitches.gd")

class Page:
	var name:String
	var task:int
	var image:Image

	func decode(path:String) -> void:
		var decoded:=Image.new()
		if FileAccess.file_exists(path) and decoded.load_webp_from_buffer(FileAccess.get_file_as_bytes(path))==OK:
			decoded.generate_mipmaps()
			image=decoded

var waiting:Array[String]=[]
var reading:Array[Page]=[]
var urgent:=false

static func pages(finishes,level:int,ids_used:Dictionary) -> Dictionary:
	var names:={}
	for id:String in ids_used:
		var source:=id
		var style:Array=finishes.STYLES.get(id,finishes.SHELL.get(id,[]))
		if style:
			source=style[0]
			if level>0:names[finishes._detail(id)]=true
			if level>=2 and style[1] in finishes.JOINTS:names["joint-"+style[1]]=true
		var key:="wall-"+source+"-"
		if level>0 and Relief.WALL.has(key):names[Relief.WALL[key][0]]=true
		if not Relief.FLOOR.has(source):continue
		if level>0:names[Relief.FLOOR[source][0]]=true
		if level>1:names[source]=true
		if source in ["oak-plank","walnut-plank","slate-tile"]:names[source+"-color"]=true
	return names

func start(relief:Relief,names:Dictionary,foreground:=false) -> void:
	urgent=foreground
	waiting.assign(names.keys())
	_launch(relief)

func _launch(relief:Relief) -> void:
	while waiting and reading.size()<2:
		var page:=Page.new()
		page.name=waiting.pop_front()
		var path:=relief.root+"relief-"+page.name+".bin"
		if Relief._shared.has(path) and Relief._shared[path].get_ref():
			# Retain it even if the other room retires before this one opens.
			relief.load_map(page.name)
			continue
		page.task=WorkerThreadPool.add_task(page.decode.bind(path),urgent,"Room surface")
		reading.append(page)

func advance(relief:Relief,until:int) -> bool:
	while reading:
		var page:Page=reading.front()
		if not WorkerThreadPool.is_task_completed(page.task):return false
		WorkerThreadPool.wait_for_task_completion(page.task)
		reading.pop_front()
		if page.image and (relief.level>0 or page.name.ends_with("-color")):
			var started:=Time.get_ticks_usec()
			relief.load_map(page.name,page.image)
			Hitches.record(&"room_texture_upload",started)
		_launch(relief)
		if Time.get_ticks_usec()>=until:return false
	return true

func cancel() -> void:
	for page in reading:Retirement.submit(page,page.task)
	reading.clear()
	waiting.clear()
