extends RefCounted
## Workers see only catalog filenames or fixed bar dimensions and private
## primitive arrays, never the layout, template cache, renderer or scene.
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
var counters:CounterTask

class CounterTask:
	var task:=-1
	var builder:=preload("res://scripts/bar_seating.gd").new()
	var well:=preload("res://scripts/bar_well.gd").new()
	var parts:={}
	var well_output:={}
	var entries:={}
	var output:={}

	func bake() -> void:
		for key:String in entries:
			output[key]=builder.bake(entries[key])
		for key:String in parts:
			well_output[key]=well.bake_part(key)

func counters_ready(view) -> bool:
	if not counters:return true
	if not WorkerThreadPool.is_task_completed(counters.task):return false
	WorkerThreadPool.wait_for_task_completion(counters.task)
	view.bar_seating.geometry.merge(counters.output)
	view.bar_art.prepared_parts.merge(counters.well_output)
	counters=null
	return true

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
		if id=="bar-well":
			for part:String in view.bar_art.missing_parts(int(obj.get("rank",1))):
				if not counters:counters=CounterTask.new()
				counters.parts[part]=null
			continue
		if id in view.CLEANING_GEAR or id in view.parlor_art.SIZES or id in ["bain-marie","pos-terminal"]:continue
		var key:String=view.ids.get(id,"")
		if obj.get("variant")=="alternate":key+="-alt"
		if not key or view.library.templates.has(key) or unique.has(key):continue
		var entry:Dictionary=view.library.index.get(key,{})
		if entry.get("counter",false) and id in view.bar_seating.SIZES:
			if view.bar_seating.meshes.has(key) or view.bar_seating.geometry.has(key):continue
			if not counters:counters=CounterTask.new()
			counters.entries[key]=entry.duplicate(true)
			unique[key]=true
			continue
		if not entry or entry.get("counter",false) or entry.has("top_radius"):continue
		if not str(entry.file).ends_with(".bin") or not key.begins_with("F"):continue
		fixtures[index]=view.library.base_path+str(entry.file)
		paths.append(fixtures[index])
		unique[key]=true
	if counters:
		if counters.entries:counters.builder.prepare_shapes()
		if counters.parts:
			for shape in ["box","disk","button"]:counters.well._prepare_shape(shape)
		counters.task=WorkerThreadPool.add_task(counters.bake,false,"Bar seating")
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
	if counters:
		preload("res://scripts/worker_retirement.gd").submit(counters,counters.task)
		counters=null
	floors.cancel()
	for source:Source in pending.values():Source.retire(source)
	pending.clear()
	paths.clear()
	fixtures.clear()
	cursor=0
	foreground=false
