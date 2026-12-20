extends Panel
## A private export stays in memory until every authenticated page arrives.
signal dismissed
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const DANGER:=Color("a13028")
var api
var picker:FileDialog
var status:Label
var action:Button
var cancel:Button
var folder:=""
var saved_path:=""
var document:Dictionary={}
var fetching:=false
var records:=0

func setup(client) -> void:
	api=client
	add_theme_stylebox_override("panel",UI.box(Color("fbfeff"),Color.TRANSPARENT,44))
	UI.text(self,Rect2(44,22,659,74),"Your account data",40,INK,800,HORIZONTAL_ALIGNMENT_LEFT,true)
	var intro:=UI.text(self,Rect2(46,100,655,100),"Save one JSON file with your account, all characters, progress, purchases and available moderation history. The file includes your email address.",21,INK,610)
	intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var note:=Panel.new()
	UI.place(self,note,Rect2(44,222,659,130))
	note.add_theme_stylebox_override("panel",UI.box(Color("ffede4"),Color.TRANSPARENT,22))
	UI.text(note,Rect2(20,10,619,36),"Choose a private folder",21,DANGER,800)
	var warning:=UI.text(note,Rect2(20,46,619,72),"Anyone who can open this file can read it. Passwords, login tokens, notes, private messages and photos stay out of the export.",18,Color("733827"),580)
	warning.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status=UI.text(self,Rect2(46,358,655,94),"Choosing a folder confirms your request. You can start one export per minute.",18,SEA,650)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	cancel=UI.back_button(self,Rect2(44,458,219,58),go_back,"Cancel")
	action=UI.button(self,Rect2(278,458,425,58),"Choose folder & save",choose_folder,20)
	UI.skin(action,SEA,SEA,SEA.lightened(.1),30)
	action.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,30,3))
	picker=FileDialog.new()
	picker.title="Save my account data in this folder"
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.file_mode=FileDialog.FILE_MODE_OPEN_DIR
	picker.dir_selected.connect(request_copy)
	picker.canceled.connect(action.grab_focus)
	add_child(picker)
	picker.current_dir=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	cancel.grab_focus()

func go_back() -> void:
	if picker.visible:
		picker.hide()
		action.grab_focus()
		return
	fetching=false
	document.clear()
	hide()
	queue_free()
	dismissed.emit()

func choose_folder() -> void:
	if fetching:return
	if saved_path:
		if OS.shell_show_in_file_manager(saved_path)!=OK:
			feedback("Open the saved file in "+folder,true)
		return
	picker.popup_centered_ratio(.8)

func request_copy(path:String) -> void:
	if fetching or saved_path or is_queued_for_deletion():return
	folder=path
	if not document.is_empty():
		save_copy()
		return
	fetching=true
	records=0
	action.disabled=true
	action.text="Preparing…"
	cancel.grab_focus()
	next_page("")

func next_page(cursor:String) -> void:
	if not fetching:return
	feedback("Gathering your account data…" if records==0 else "Downloaded %d records…"%records)
	var request:={"consent":true}
	if cursor:request.cursor=cursor
	api.request_json("/v1/account/export",HTTPClient.METHOD_POST,request,receive_page,true)

func receive_page(ok:bool,data:Dictionary,code:int) -> void:
	if not fetching or is_queued_for_deletion():return
	if not ok:
		var reason:String=data.get("error",{}).get("message","Couldn’t download your data.")
		if code in [401,403]:reason="Your session ended. Sign in again to start a new export."
		elif code==404:reason="This server needs an update to support account exports."
		failed(reason)
		return
	if data.get("format")!="rro.account.v1" or not data.get("account") is Dictionary or not data.get("records") is Dictionary or not data.has("cursor"):
		failed("The server returned an incomplete export.")
		return
	if document.is_empty():
		document={"format":data.format,"exportedAt":data.exportedAt,"account":data.account,"records":{}}
	elif data.account.id!=document.account.id or data.exportedAt!=document.exportedAt:
		failed("Your account changed during download. Start a new export.")
		return
	for key in data.records:
		var rows=data.records[key]
		if not rows is Array:
			failed("The server returned an invalid record.")
			return
		if not document.records.has(key):document.records[key]=[]
		document.records[key].append_array(rows)
		records+=rows.size()
	if data.cursor:
		next_page.call_deferred(str(data.cursor))
		return
	fetching=false
	save_copy()

func failed(message:String) -> void:
	fetching=false
	document.clear()
	feedback(message+" No file was saved.",true)
	action.text="Choose folder & save"
	action.disabled=false

func save_copy() -> void:
	# Never overwrite another export or use an account name in the filename.
	var stamp:=Time.get_datetime_string_from_system(true).replace(":","-")
	var target:=folder.path_join("RRO-account-%s-%s.json"%[stamp,Crypto.new().generate_random_bytes(6).hex_encode()])
	action.disabled=false
	if not write_private(target):
		feedback("Save failed. Choose another writable folder to save this copy without downloading again.",true)
		action.text="Choose another folder"
		return
	document.clear()
	saved_path=target
	feedback("Saved %d records to %s"%[records,saved_path])
	status.tooltip_text=saved_path
	action.text="Show file in folder"
	cancel.text="Done"
	cancel.grab_focus()

func write_private(path:String) -> bool:
	if FileAccess.file_exists(path):return false
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if not file:return false
	var writable:=OS.get_name()!="Linux" or FileAccess.set_unix_permissions(path,FileAccess.UNIX_READ_OWNER|FileAccess.UNIX_WRITE_OWNER)==OK
	if writable:
		var bytes:=JSON.stringify(document,"\t",false,true).to_utf8_buffer()
		file.store_buffer(bytes)
		file.flush()
		writable=file.get_error()==OK and file.get_length()==bytes.size()
	file.close()
	if not writable:DirAccess.remove_absolute(path)
	return writable

func feedback(message:String,problem:=false) -> void:
	status.text=message
	status.add_theme_color_override("font_color",DANGER if problem else SEA)
