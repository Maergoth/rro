extends SceneTree

func _initialize() -> void:
	var file:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	file.store_line(Engine.get_license_text())
	file.store_line(JSON.stringify(Engine.get_copyright_info(),"  "))
	var licenses:=Engine.get_license_info()
	for key in licenses:
		file.store_line("\n"+key+"\n"+licenses[key])
	file.close()
	quit()
