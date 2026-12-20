extends SceneTree
## Headless check of the real modal and file writer with disposable data.
const ExportPanel=preload("res://scripts/account_export.gd")
var replies:Array[Callable]=[]
var bodies:Array[Dictionary]=[]
var failed:=false

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,detail:String) -> void:
	if ok:return
	failed=true
	push_error(detail)

func request_json(path:String,method:int,body:Dictionary,callback:Callable,quiet:bool) -> void:
	check(path=="/v1/account/export" and method==HTTPClient.METHOD_POST and quiet,"Wrong export request")
	bodies.append(body)
	replies.append(callback)

func modal() -> Panel:
	var panel:=ExportPanel.new()
	root.add_child(panel)
	panel.setup(self)
	return panel

func run() -> void:
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run").simplify_path()
	var panel=modal()
	panel.choose_folder()
	check(panel.picker.visible and replies.is_empty(),"Choosing a folder must precede consent")
	panel.go_back()
	check(not panel.picker.visible and not panel.is_queued_for_deletion(),"Back should dismiss only the picker")
	var page:={"format":"rro.account.v1","account":{"id":"demo"},"exportedAt":1234,"records":{"characters":[{"name":"Ada"}]},"cursor":"page-2"}
	panel.request_copy(folder)
	panel.request_copy(folder)
	check(bodies==[{"consent":true}],"Double request")
	replies.pop_front().call(true,page,200)
	await process_frame
	check(bodies.size()==2 and bodies[-1].cursor=="page-2" and not panel.saved_path,"Partial response saved")
	var next:=page.duplicate(true)
	next.cursor=null
	next.records={"characters":[{"name":"Sage"}]}
	replies.pop_front().call(true,next,200)
	var path:String=panel.saved_path
	if path.get_base_dir()!=folder or not path.get_file().begins_with("RRO-account-"):
		check(false,"Missing account file")
	else:
		var result:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
		check(result.records.characters==[{"name":"Ada"},{"name":"Sage"}],"Lost a page")
		check(not result.has("cursor") and not panel.write_private(path),"Cursor saved or export overwritten")
		check(DirAccess.remove_absolute(path)==OK,"Could not remove test export")
	panel.go_back()
	panel=modal()
	panel.request_copy(folder)
	replies.pop_front().call(false,{"error":{"message":"Please wait."}},429)
	check(not panel.action.disabled and not panel.saved_path and "Please wait" in panel.status.text,"Retry feedback missing")
	panel.request_copy(folder)
	panel.go_back()
	replies.pop_front().call(true,next,200)
	check(not panel.saved_path,"Late response saved a cancelled export")
	await process_frame
	if not failed:print("Account export picker, consent, paging, save, retry and cancellation passed.")
	quit(1 if failed else 0)
