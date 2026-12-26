extends "check-home-builder.gd"
## Headless. Reuse the actual furnished cottage and light switches.

func run() -> void:
	if DisplayServer.get_name()!="headless" or not FileAccess.file_exists(fixture_path("furnished")):
		push_error("Use headless Godot after generating the housing fixtures.")
		quit(1)
		return
	Video.read_preferences(ConfigFile.new(),root)
	Video.preset("Ultra")
	root.content_scale_size=Vector2i(1600,900)
	var b:=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("furnished"),false)
	await process_frame
	home_shadows(b)
	var view:=b.view
	check(not Video.rt_mask() and view.shadow_slots==14 and not view.hardware.effect,"Ultra should cast raster shadows independently")
	var cache:=view.fixed_shadows
	check(cache.layer and cache.entries and cache.lamps.size()>=view.overhead.size()+view.weather.windows.size(),"Furnished home missed its shadow cache")
	var revision:=cache.revisions
	view.outdoor_light({"localTime":"01:00"})
	view.switch_lights(false,{})
	for lamp in cache.entries:
		if lamp in view.overhead or lamp in view.weather.windows:check(cache.entries[lamp].data.b==0.,"A dark circuit retained its floor shade")
	view.switch_lights(true,{})
	view.outdoor_light({"localTime":"12:00"})
	check(revision==cache.revisions,"Switches or window daylight rebuilt a fixed silhouette")
	# Densely furnished rooms include both bare bulbs and ceiling spots.
	# Turn a full circle while moving between two banks of lamps.
	for i in 24:
		var lamp:Light3D=OmniLight3D.new() if i%5==0 else SpotLight3D.new()
		lamp.position=Vector3(4.+4.*cos(i*TAU/24.),1.95,4.+4.*sin(i*TAU/24.))
		lamp.rotation.x=-PI*.5
		view.room.add_child(lamp)
		view.ray_lights.append(lamp)
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.position=Vector3(4.,1.6,4.)
	view._update_shadows(true,camera)
	var peak:=0
	var max_change:=0.
	var prior:={}
	var changes:=0
	for i in 300:
		var t:=minf(1.,i/240.)
		camera.position.x=4.+1.8*sin(t*TAU)
		camera.rotation.y=t*TAU
		view._update_shadows(false,camera,1./60.)
		var tiles:=0
		for lamp in view.ray_lights:
			var opacity:=lamp.shadow_opacity if lamp.shadow_enabled else 0.
			if lamp.shadow_enabled:tiles+=view.Raster.cost(lamp)
			if prior.has(lamp):
				max_change=maxf(max_change,absf(opacity-prior[lamp]))
				if prior[lamp]==0. and opacity>0.:changes+=1
			prior[lamp]=opacity
		if i==0:check(tiles==14,"Ultra did not use fourteen available tiles")
		if i==299:check(tiles==14,"An overlap survived after the camera stopped")
		peak=maxi(peak,tiles)
	check(changes>0 and peak<=16 and max_change<.061,"Competing home lights popped or exceeded the overlap cap")
	var held:=view.shadow_lights.duplicate()
	for i in 120:
		camera.position.x=4.+.11*sin(i*.25)
		view._update_shadows(false,camera,1./60.)
		check(view.shadow_lights==held,"Small head motion reshuffled settled lights")
	print("Home raster shadows, map changes ",changes,", peak tiles ",peak,", max opacity step ",max_change)
	camera.free()
	b.free()
	if not errors:print("PASS Home switches, window spill, 14 stable tiles, mixed bulbs, street camera, turning and sway")
	quit(1 if errors else 0)
