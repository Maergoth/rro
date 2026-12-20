extends RefCounted
## Keep transport diagnostics in the file log. Only game validation can supply
## on-screen text. Never copy a response body, request path or session into logs.
const RETRY := "That didn’t go through. Please try again."
const OFFLINE := "Connection lost. Please reconnect."

static func record(channel:String, status:int, error:Variant={}, result:=0) -> String:
	var info:Dictionary=error if error is Dictionary else {}
	var message:=str(info.get("message","")).strip_edges()
	var ref:=str(info.get("requestId",""))
	var compact:=ref.replace("-","")
	if ref.length()>64 or not (compact.is_valid_identifier() or compact.is_valid_hex_number()):ref=""
	var expected:=status>=400 and status<500 and not message.is_empty() and message.length()<=180
	for marker in ["\n","\r","error:","sqlite","exception","res://","stack trace","<html","bearer ","token="]:
		if message.to_lower().contains(marker):expected=false
	print("[%s] %s status=%d result=%d ref=%s"%[Time.get_datetime_string_from_system(true),channel,status,result,ref])
	if status==0:return OFFLINE
	return message if expected else RETRY

static func account_message(path:String,status:int,message:String) -> String:
	if path in ["/v1/auth/signup","/v1/auth/login"]:
		if status==426 or (status in [400,422] and "character name" in message.to_lower()):
			return "This server still uses the old sign-up form. The host needs to update and restart the server. Choose your name later in the character creator."
	return message

static func quiet(id:String,message:String) -> bool:
	return id.begins_with("move-") or message.begins_with("Move closer to ") or message=="Regain your footing first."
