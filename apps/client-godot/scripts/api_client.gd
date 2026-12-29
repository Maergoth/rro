class_name RroApiClient
extends Node
const Feedback=preload("res://scripts/player_feedback.gd")

signal request_failed(message: String)

var server_url := "http://127.0.0.1:8788"
var session_token := ""
var recover_missing: Callable
var _orders: Dictionary = {}

# A moving car crosses a 160 m chunk boundary with the next few blocks
# still in memory. Decode the district on a worker while the car continues.
# Keep the travel sequence guard and callbacks on the main thread.
class Reply:
	var data:Variant={}
	var valid:=false

	func decode(body:PackedByteArray) -> void:
		var text:=body.get_string_from_utf8()
		var json:=JSON.new()
		valid=text.is_empty() or json.parse(text)==OK
		if valid and not text.is_empty():data=json.data

class ChunkRequest extends HTTPRequest:
	var reply:=Reply.new()
	var task:=-1
	var dispatch:Callable

	func start_decode(body:PackedByteArray,completed:Callable) -> void:
		dispatch=completed
		task=WorkerThreadPool.add_task(reply.decode.bind(body),false,"Street chunk JSON")

	func _process(_delta:float) -> void:
		if task<0 or not WorkerThreadPool.is_task_completed(task):return
		WorkerThreadPool.wait_for_task_completion(task)
		task=-1
		dispatch.call(reply)

	func _exit_tree() -> void:
		if task>=0:WorkerThreadPool.wait_for_task_completion(task)
		task=-1

# Keep a request reference across a lost response and the player's next retry.
# Only repeatable purchases need this. Movement, reads and other requests skip it.
func _order(path:String,payload:Dictionary)->Dictionary:
	match path:
		"/v1/shift/closet":
			if payload.get("action")!="buy":return {}
		"/v1/restaurant/supplier":
			if payload.get("action") in [null,"view"]:return {}
		"/v1/character/inventory/purchase","/v1/character/inventory/use":pass
		_:return {}
	var key:=(server_url+"|"+session_token+"|"+path+"|"+JSON.stringify(payload)).sha256_text()
	var now:=Time.get_ticks_msec()
	for old in _orders.keys():
		if _orders[old].until<=now:_orders.erase(old)
	if not _orders.has(key):
		_orders[key]={"id":Crypto.new().generate_random_bytes(16).hex_encode(),"until":now+120000}
	return _orders[key]

func request_json(path: String, method: int, payload: Dictionary, callback: Callable, quiet:=false) -> void:
	var housing:=path.begins_with("/v1/housing") or path=="/v1/city"
	var streaming:bool=(path=="/v1/commute" and payload.get("action")=="chunks") or path=="/v1/city"
	var order:=_order(path,payload) if method==HTTPClient.METHOD_POST else {}
	if not order.is_empty():
		payload=payload.merged({"operationId":order.id})
	var request:=ChunkRequest.new() if streaming else HTTPRequest.new()
	# A cold street, cockpit or phone can hold up the next frame. Let the
	# connection progress for city interactions, including ride consent and
	# roadside service. Frequent presence reports stay on the normal path.
	request.use_threads=(path=="/v1/city" and (not quiet or payload.has("ride"))) or path=="/v1/character/energy"
	request.timeout = 15.0
	add_child(request)
	var dispatch:=func(reply:Reply,result:int,response_code:int) -> void:
		var parsed:Variant=reply.data
		var ok := reply.valid and result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300
		if ok and housing and parsed is Dictionary and not unpack_home(parsed):
			result=HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED
			ok=false
		if not order.is_empty() and (ok or (response_code>=400 and response_code<500)):
			order.until=Time.get_ticks_msec()+400
		if not ok:
			var message:=Feedback.record("HTTP",response_code,parsed.get("error",{}) if parsed is Dictionary else {},result)
			message=Feedback.account_message(path,response_code,message)
			# A stale screen may have its own recovery path. Keep the diagnostic
			# above, but skip the generic alert and any retry on the old screen.
			if response_code==404 and callback.is_valid() and recover_missing.is_valid() and recover_missing.call(path):
				request.queue_free()
				return
			# Some panels handle the callback directly in addition to the signal.
			parsed={"error":{"status":response_code,"message":message}}
			if not quiet:request_failed.emit(message)
		# Closing a window while a map refresh is in flight releases its callback.
		if callback.is_valid():
			callback.call(ok, parsed, response_code)
		request.queue_free()
	request.request_completed.connect(func(result:int,response_code:int,_headers:PackedStringArray,body:PackedByteArray) -> void:
		if request is ChunkRequest and body.size()>=32*1024:
			request.start_decode(body,dispatch.bind(result,response_code))
			return
		var direct_reply:=Reply.new()
		direct_reply.decode(body)
		dispatch.call(direct_reply,result,response_code)
	)
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if housing:headers.append("X-RRO-Home-Format: finish-runs")
	if not session_token.is_empty():
		headers.append("Authorization: Bearer %s" % session_token)
	var request_body := "" if method == HTTPClient.METHOD_GET or method == HTTPClient.METHOD_DELETE else JSON.stringify(payload)
	var error := request.request(server_url.trim_suffix("/") + path, headers, method, request_body)
	if error != OK:
		var message:=Feedback.record("HTTP",0,{},error)
		if not quiet:request_failed.emit(message)
		if callback.is_valid():callback.call(false, {"error": {"message": message}}, 0)
		request.queue_free()

# Finish runs cross row boundaries. Paved strips on a full deed also
# include an offset so untouched ground needs no dictionary per tile.
# Keep an immutable copy per distinct grid and let the editor replace rows
# on the first stroke. Legacy responses and reused ground floors pass through.
static func unpack_home(response:Dictionary) -> bool:
	for site in response.get("homes",[]):
		if site is Dictionary and site.get("layout") is Dictionary and not unpack_floors(site.layout):return false
	var data:Variant=response.get("data",response)
	if not data is Dictionary or not data.get("home") is Dictionary:return true
	var layout:Variant=data.home.get("layout")
	if not layout is Dictionary:return true
	return unpack_floors(layout)

static func unpack_floors(layout:Dictionary) -> bool:
	var upper:Variant=layout.get("upperFloors",[])
	if not upper is Array or upper.size()>19:return false
	var grids:={}
	for storey in [layout]+upper:
		if not storey is Dictionary:return false
		if not storey.has("finishRuns") and not storey.has("tileRuns"):continue
		var width:=int(storey.get("width",0))
		var height:=int(storey.get("height",0))
		if storey.has("tileRuns"):
			if not storey.get("sparse") or not storey.tileRuns is Array or width<1 or height<1 or width>1000 or height>1000:return false
			var end:=0
			var paving:=[]
			for strip in storey.tileRuns:
				if not strip is Array or strip.size()!=3 or not strip[2] is String:return false
				if typeof(strip[0]) not in [TYPE_FLOAT,TYPE_INT] or typeof(strip[1]) not in [TYPE_FLOAT,TYPE_INT]:return false
				var start:=int(strip[0])
				var count:=int(strip[1])
				if start!=strip[0] or count!=strip[1] or start<end or count<1 or count>width*height-start:return false
				end=start+count
				for j in range(start,end):
					paving.append({"x":float(j%width),"y":floorf(float(j)/width),"surfaceId":strip[2],"walkable":true,"roomTag":"home"})
			storey.cells=paving
			storey.erase("tileRuns")
			continue
		if width<=0 or height<=0 or width>56 or height>44 or not storey.finishRuns is Array:return false
		var key:=[width,height,storey.finishRuns]
		if not grids.has(key):
			var cells:=[]
			for run in storey.finishRuns:
				if not run is Array or run.size() not in [2,3] or not run[1] is String:return false
				if typeof(run[0]) not in [TYPE_FLOAT,TYPE_INT] or int(run[0])!=run[0] or run[0]<1 or run[0]>width*height-cells.size():return false
				if run.size()==3 and run[2]!=1:return false
				for i in int(run[0]):
					var index:=cells.size()
					# JSON numbers are floats. Preserve that type for exact
					# comparisons with a staged or previously saved grid.
					var tile:={"x":float(index%width),"y":floorf(float(index)/width),"surfaceId":run[1],"walkable":true,"roomTag":"home"}
					if run.size()==3:tile.unfinished=true
					cells.append(tile)
			if cells.size()!=width*height:return false
			grids[key]=cells
		storey.cells=grids[key]
		storey.erase("finishRuns")
	return true

func get_json(path: String, callback: Callable) -> void:
	request_json(path, HTTPClient.METHOD_GET, {}, callback)

func post_json(path: String, payload: Dictionary, callback: Callable) -> void:
	request_json(path, HTTPClient.METHOD_POST, payload, callback)

func patch_json(path: String, payload: Dictionary, callback: Callable) -> void:
	request_json(path, HTTPClient.METHOD_PATCH, payload, callback)

func put_json(path: String, payload: Dictionary, callback: Callable) -> void:
	request_json(path, HTTPClient.METHOD_PUT, payload, callback)

func delete_json(path: String, callback: Callable) -> void:
	request_json(path, HTTPClient.METHOD_DELETE, {}, callback)
