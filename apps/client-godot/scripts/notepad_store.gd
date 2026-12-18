extends Node
## Volatile drafts and serialized server writes. No note data is written to disk.
var game
var states:Dictionary={}
const PATH:="/v1/character/notepad"

func setup(owner) -> void:
	game=owner

func _state(id:String) -> Dictionary:
	if not states.has(id):
		states[id]={"data":{},"dirty":false,"sending":false,"generation":0,"legacy":[],"waiting":[],"error":""}
	return states[id]

func _current(id:String) -> bool:
	return is_instance_valid(game) and is_instance_valid(game.api) and not game.api.session_token.is_empty() and str(game.bootstrap.get("character",{}).get("id",""))==id

func open(id:String,done:Callable) -> void:
	var state:=_state(id)
	if state.sending:
		state.waiting.append(done)
		return
	if state.dirty:
		if done.is_valid():done.call(true,state.data.duplicate(true),state.error)
		return
	game.api.request_json(PATH,HTTPClient.METHOD_GET,{},func(ok:bool,data:Dictionary,_code:int):
		if not done.is_valid():return
		if not ok or data.get("characterId")!=id or not _current(id):
			done.call(false,{},"Could not load notes")
			return
		state.data=data.duplicate(true)
		done.call(true,data,""),true)

func submit(id:String,data:Dictionary,legacy:String="") -> void:
	var state:=_state(id)
	if legacy and not state.legacy.has(legacy):state.legacy.append(legacy)
	data.characterId=id
	data.revision=int(state.data.get("revision",data.get("revision",0)))
	state.data=data.duplicate(true)
	state.dirty=true
	state.error=""
	state.generation+=1
	_send(id)

func _send(id:String) -> void:
	var state:=_state(id)
	if not state.dirty or state.sending:return
	if not _current(id):
		state.error="Sign in to save notes"
		_wake(id)
		return
	state.sending=true
	var generation:int=state.generation
	var payload:Dictionary=state.data.duplicate(true)
	game.api.request_json(PATH,HTTPClient.METHOD_PUT,payload,func(ok:bool,data:Dictionary,code:int):
		state.sending=false
		if ok and data.get("characterId")==id:
			state.data.revision=int(data.revision)
			for file in state.legacy:
				if FileAccess.file_exists(file):DirAccess.remove_absolute(file)
			state.legacy.clear()
			if generation==state.generation:
				state.dirty=false
				state.data=data.duplicate(true)
				_wake(id)
			else:_send(id)
			return
		if code==409 and _current(id):
			_merge(id)
			return
		state.error="Notes could not be saved. Reopen the pad to retry."
		if _current(id):game.show_status(state.error)
		_wake(id)
		if code==0 or code>=500:
			get_tree().create_timer(5.0).timeout.connect(func():
				if _current(id) and state.dirty:_send(id)),true)

func _merge(id:String) -> void:
	var state:=_state(id)
	state.sending=true
	game.api.request_json(PATH,HTTPClient.METHOD_GET,{},func(ok:bool,remote:Dictionary,_code:int):
		state.sending=false
		if not ok or remote.get("characterId")!=id or not _current(id):
			state.error="Notes changed elsewhere. Reopen to retry."
			_wake(id)
			return
		var combined:Array=remote.pages.duplicate(true)
		for entries in state.data.pages:
			if not entries.is_empty() and not combined.has(entries):combined.append(entries.duplicate(true))
		if combined.size()>100:
			state.error="Both versions exceed 100 pages. Remove unused pages before retrying."
			_wake(id)
			return
		state.data={"characterId":id,"revision":remote.revision,"page":mini(int(remote.page),combined.size()-1),"pages":combined}
		state.generation+=1
		game.show_status("Notes changed on another device. Both versions were kept.")
		_send(id),true)

func _wake(id:String) -> void:
	var state:=_state(id)
	var waiting:Array=state.waiting.duplicate()
	state.waiting.clear()
	for callback in waiting:
		if callback.is_valid():callback.call(true,state.data.duplicate(true),state.error)

func has_pending() -> bool:
	for state in states.values():
		if state.dirty:return true
	return false
