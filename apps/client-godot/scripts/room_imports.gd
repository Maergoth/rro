extends RefCounted
## Short lookahead for a street approach. Workers see one public catalog
## filename each, never the layout, template cache, renderer or scene.
const Hitches=preload("res://scripts/frame_hitches.gd")
const Surfaces=preload("res://scripts/surface_queue.gd")
var floors:=Surfaces.new()
const AHEAD:=3
var pending:Dictionary={}
var paths:=PackedStringArray()
var fixtures:Dictionary={}
var cursor:=0
var hits:=0
var foreground:=false

const ArtImport=preload("res://runtime3d/look_render.gd").ArtImport
class Source extends ArtImport:
	var task:=-1

	func ready() -> bool:
		if task<0:return true
		if not WorkerThreadPool.is_task_completed(task):return false
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		if not loader:decode()
		return true

	# A superseded room can disappear immediately. Join just this private
	# import once it finishes, retaining no scene references in the meantime.
	static func retire(source:Source) -> void:
		preload("res://scripts/worker_retirement.gd").submit(source,source.task)
		source.task=-1

func prepare(view,objects:Array,walk_up:=false) -> void:
	foreground=walk_up
	var unique:={}
	for index in objects.size():
		var obj:Dictionary=objects[index]
		var id:String=obj.definitionId
		if id in view.CLEANING_GEAR or id in view.parlor_art.SIZES or id in ["bar-well","bain-marie","pos-terminal"]:continue
		var key:String=view.ids.get(id,"")
		if obj.get("variant")=="alternate":key+="-alt"
		if not key or view.library.templates.has(key) or unique.has(key):continue
		var entry:Dictionary=view.library.index.get(key,{})
		if not entry or entry.get("counter",false) or entry.has("top_radius"):continue
		if not str(entry.file).ends_with(".bin") or not key.begins_with("F"):continue
		fixtures[index]=view.library.base_path+str(entry.file)
		paths.append(fixtures[index])
		unique[key]=true
	_start()

func prepare_floors(view,cells:Array) -> void:
	var styles:={}
	for cell:Dictionary in cells:styles[cell.surfaceId]=true
	var relief=view.library.relief
	floors.start(relief,Surfaces.pages(view.finishes,relief.level,styles))

func _start() -> void:
	# A walk-up must clear the next appliance before publication. Keep one
	# such job in flight. Larger background rooms retain their lookahead.
	var limit:=1 if foreground else AHEAD
	while pending.size()<limit and cursor<paths.size():
		var path:=paths[cursor]
		cursor+=1
		var source:=Source.new(path)
		pending[path]=source
		source.task=WorkerThreadPool.add_task(source.parse,foreground,"Room fixture")

# Incremental room builders may pause before placing a fixture. Join only
# finished tasks and charge a main-thread decode (dummy driver) to this
# slice before attempting to create the scene in the next one.
func ready(path:String,until:int) -> bool:
	var source:Source=pending.get(path)
	return not source or source.task<0 or (source.ready() and Time.get_ticks_usec()<until)

func take(path:String) -> Node3D:
	var source:Source=pending.get(path)
	if not source:return null
	pending.erase(path)
	_start()
	if not source.ready():
		# An immediate walk-in must not wait for the worker queue.
		Source.retire(source)
		return null
	if not source.state:return null
	var start:=Time.get_ticks_usec()
	var scene:=source.loader.generate_scene(source.state) as Node3D
	if scene:hits+=1
	Hitches.record(&"fixture_generate",start)
	return scene

func cancel() -> void:
	floors.cancel()
	for source:Source in pending.values():Source.retire(source)
	pending.clear()
	paths.clear()
	fixtures.clear()
	cursor=0
	foreground=false
