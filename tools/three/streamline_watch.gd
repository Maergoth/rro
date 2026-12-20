extends Logger
## Staged only for the NVIDIA build. Swapchain callbacks can run on the render
## thread. Never inspect nodes, write a log or reconfigure the device here.
var events:=0
var lock:=Mutex.new()

func _log_error(_function:String,_file:String,_line:int,code:String,rationale:String,_notify:bool,_type:int,_trace:Array[ScriptBacktrace]) -> void:
	if not (code.contains("Force disabling DLSS-G") or rationale.contains("Force disabling DLSS-G")):return
	lock.lock()
	events+=1
	lock.unlock()

func take() -> int:
	lock.lock()
	var count:=events
	events=0
	lock.unlock()
	return count
