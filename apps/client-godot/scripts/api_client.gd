class_name RroApiClient
extends Node
const Feedback=preload("res://scripts/player_feedback.gd")

signal request_failed(message: String)

var server_url := "http://127.0.0.1:8788"
var session_token := ""
var recover_missing: Callable
var _orders: Dictionary = {}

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
	var order:=_order(path,payload) if method==HTTPClient.METHOD_POST else {}
	if not order.is_empty():
		payload=payload.merged({"operationId":order.id})
	var request := HTTPRequest.new()
	request.timeout = 15.0
	add_child(request)
	request.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		var text := body.get_string_from_utf8()
		var json:=JSON.new()
		var valid:=text.is_empty() or json.parse(text)==OK
		var parsed:Variant=json.data if valid and not text.is_empty() else {}
		var ok := valid and result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300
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
	)
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if not session_token.is_empty():
		headers.append("Authorization: Bearer %s" % session_token)
	var request_body := "" if method == HTTPClient.METHOD_GET or method == HTTPClient.METHOD_DELETE else JSON.stringify(payload)
	var error := request.request(server_url.trim_suffix("/") + path, headers, method, request_body)
	if error != OK:
		var message:=Feedback.record("HTTP",0,{},error)
		if not quiet:request_failed.emit(message)
		if callback.is_valid():callback.call(false, {"error": {"message": message}}, 0)
		request.queue_free()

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
