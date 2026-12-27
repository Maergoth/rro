extends RefCounted
## One serialized background transfer at a time. Scope and floor are only
## used to derive a filename. Files contain a content fingerprint, occupied
## tile flags and the compressed R8 base layer, never nodes or player data.
const ROOT:="user://fixed-shadows-v1/"
const MAX_PIXELS:=16*1024*1024
const MAX_FILE:=2*1024*1024
const MAX_FILES:=32
const MAX_JOBS:=3
const DIGEST:=32
const HEADER:=DIGEST+8
static var queue:Array=[]
static var home_prefix:="?"
var path:String
var task:=-1
var ready:=false
var prune:=false
var retain:=""
var signature:=PackedByteArray()
var pixels:=PackedByteArray()
var hits:=PackedByteArray()

func available() -> bool:
	# A synchronous room build can finish in the same frame as its
	# prefetch. Poll completion without waiting for a deferred callback.
	if retain and retain!=home_prefix:return false
	return ready or (task>=0 and WorkerThreadPool.is_task_completed(task))

static func digest(bytes:PackedByteArray) -> PackedByteArray:
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish()

static func _folder() -> String:
	return ProjectSettings.globalize_path(ROOT+"tests/" if DisplayServer.get_name()=="headless" else ROOT)

static func _prefix(building:String) -> String:
	return "h"+building.sha256_text().left(24) if building.begins_with("home/") else ""

static func authorize(bootstrap:Dictionary) -> void:
	var player=bootstrap.get("character")
	var home=bootstrap.get("housing")
	var owner:=str(player.get("id","")) if player is Dictionary else ""
	var site:=str(home.get("siteId","")) if home is Dictionary else ""
	allow_home("home/"+owner+"/"+site if owner and site else "")

static func allow_home(building:String) -> void:
	var prefix:=_prefix(building)
	if home_prefix==prefix:return
	home_prefix=prefix
	# A change of character or property invalidates every old private
	# floor. Drop pending private IO. Purge only our own tagged files
	# after any in-flight write has finished, before new reads.
	for i in range(queue.size()-1,0,-1):
		if queue[i].prune or queue[i].retain:queue.remove_at(i)
	if queue.size()>=MAX_JOBS:queue.pop_back()
	var job=new()
	job.prune=true
	job.path=_folder()
	job.retain=prefix
	queue.append(job)
	if queue.size()==1:job._start()

func request(building:String,floor_number:int,key:=PackedByteArray(),image:=PackedByteArray(),flags:=PackedByteArray()) -> void:
	if building.is_empty():return
	retain=_prefix(building)
	if retain and retain!=home_prefix:return
	var id:=(building+"/"+str(floor_number)).sha256_text()
	path=_folder().path_join((retain+id.left(40) if retain else id)+".r8")
	if key:
		if image.is_empty() or image.size()>MAX_PIXELS:return
		# A newer edit supersedes pending writes to this floor. Never touch
		# the active job's buffers, which are private to the worker.
		for i in range(queue.size()-1,0,-1):
			if queue[i].path==path and queue[i].signature:queue.remove_at(i)
	if queue.size()>=MAX_JOBS:return
	signature=key
	pixels=image
	hits=flags
	queue.append(self)
	if queue.size()==1:_start()

func _start() -> void:
	task=WorkerThreadPool.add_task(_work,false,"Fixed shadow masks")

func _work() -> void:
	if prune:
		if DirAccess.dir_exists_absolute(path):
			for name in DirAccess.get_files_at(path):
				if _private(name) and (not retain or not name.begins_with(retain)):
					DirAccess.remove_absolute(path.path_join(name))
	elif signature:_write()
	else:_read()
	_complete.call_deferred()

static func _private(name:String) -> bool:
	return name.length()==68 and name.begins_with("h") and name.ends_with(".r8") and name.substr(1,64).is_valid_hex_number()

func _complete() -> void:
	WorkerThreadPool.wait_for_task_completion(task)
	task=-1
	ready=true
	queue.pop_front()
	if queue:queue.front()._start()

func _read() -> void:
	if not FileAccess.file_exists(path):return
	var f:=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()<=HEADER+DIGEST or f.get_length()>MAX_FILE:return
	var checksum:=f.get_buffer(DIGEST)
	var data:=f.get_buffer(f.get_length()-DIGEST)
	if data.size()<=HEADER or digest(data)!=checksum:return
	var size:=data.decode_u32(DIGEST)
	var count:=data.decode_u32(DIGEST+4)
	if size<=0 or size>MAX_PIXELS or count<=0 or count>size or HEADER+count>=data.size():return
	var raw:=data.slice(HEADER+count).decompress(size,FileAccess.COMPRESSION_FASTLZ)
	if raw.size()!=size:return
	pixels=raw
	hits=data.slice(HEADER,HEADER+count)
	signature=data.slice(0,DIGEST)

func _write() -> void:
	var data:=signature.duplicate()
	data.resize(HEADER)
	data.encode_u32(DIGEST,pixels.size())
	data.encode_u32(DIGEST+4,hits.size())
	data.append_array(hits)
	data.append_array(pixels.compress(FileAccess.COMPRESSION_FASTLZ))
	if data.size()+DIGEST>MAX_FILE or data.size()<=HEADER+hits.size():return
	var folder:=path.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:return
	var temp:=path+"."+str(OS.get_process_id())+".tmp"
	var f:=FileAccess.open(temp,FileAccess.WRITE)
	if not f:return
	f.store_buffer(digest(data))
	f.store_buffer(data)
	var complete:=f.get_error()==OK and f.get_position()==DIGEST+data.size()
	f.close()
	if not complete or DirAccess.rename_absolute(temp,path)!=OK:
		DirAccess.remove_absolute(temp)
		return
	var files:=[]
	for name in DirAccess.get_files_at(folder):
		if not _private(name) and not (name.length()==67 and name.ends_with(".r8") and name.get_basename().is_valid_hex_number()):continue
		var item:=folder.path_join(name)
		if item!=path:files.append([FileAccess.get_modified_time(item),item])
	if files.size()>=MAX_FILES:
		files.sort_custom(func(a,b):return a[0]<b[0])
		for i in files.size()-MAX_FILES+1:DirAccess.remove_absolute(files[i][1])
