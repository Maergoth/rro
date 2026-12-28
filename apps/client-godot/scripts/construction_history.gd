extends RefCounted
## Immutable plan snapshots. Both builders replace arrays on edits, so history
## shares untouched floors and furnishings even on a large deed.
const LIMIT:=64
var past:Array[Dictionary]=[]
var future:Array[Dictionary]=[]

# Called after the editor checks focus, pending requests and Ctrl / Command.
static func shortcut(event:InputEventKey,save_plan:Callable,step:Callable) -> bool:
	match event.keycode:
		KEY_S:save_plan.call()
		KEY_Z:step.call(event.shift_pressed)
		KEY_Y:step.call(true)
		_:return false
	return true

func clear() -> void:
	past.clear()
	future.clear()

func remember(snapshot:Dictionary) -> void:
	past.append(snapshot)
	if past.size()>LIMIT:past.pop_front()
	future.clear()

func can_undo() -> bool:
	return not past.is_empty()

func can_redo() -> bool:
	return not future.is_empty()

func undo(current:Dictionary) -> Dictionary:
	if not can_undo():return current
	future.append(current)
	return past.pop_back()

func redo(current:Dictionary) -> Dictionary:
	if not can_redo():return current
	past.append(current)
	return future.pop_back()
