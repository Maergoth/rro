extends "check-commute-street.gd"

func look(b:Street,yaw:float,pitch:float) -> void:
	b.orbit=yaw
	b.pitch=pitch
	b.update_camera(.1)
	b.hud.refresh(1.)

func point_at(b:Street,at:Vector3,expected:String) -> void:
	for n in 4:
		var v:Vector3=b.cockpit.to_local(at)-b.cockpit.to_local(b.lens.global_position)
		look(b,atan2(-v.x,-v.z),atan2(v.y,Vector2(v.x,v.z).length()))
	check(b.cockpit.cabin_view.focus==expected,"aim for "+expected+" hit "+b.cockpit.cabin_view.focus)

func click(b:Street) -> void:
	b.cockpit.cabin_view.interact(b)
	b.update_camera(.04)

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	for night in [false,true]:
		var data:=fixture(23. if night else 11.)
		data.vehicle="vesper-wedge-supercar-00" if night else "boardwalk-surf-wagon-00"
		data.boarded=true
		data.destination=cafe
		var b:=make(data)
		var cab=b.cockpit.cabin_view
		if b.blend:b.blend.kill()
		b.veil.hide()
		b.speed=14.
		look(b,0.,-.14)
		await shot("night" if night else "road")
		look(b,-.19,-.56)
		await shot("nightdash" if night else "dash")
		check(cab.cluster.speed.text=="31","actual mph")
		check(cab.media.labels.temp.text=="70°F","regional climate")
		cab.media.press("quieter")
		check(cab.media.setting==5,"volume control")
		cab.media.press("mute")
		cab.media.press("mute")
		check(cab.media.setting==5,"restore muted volume")
		check(cab.cluster.engine_rpm>900.,"running engine")
		point_at(b,cab.wheel.global_position,"horn")
		click(b)
		if cab.touch_display():point_at(b,cab.navigation.global_position,"map")
		else:
			check(not cab.has_gps() and b.hud.directions(b.position_2d,cafe).length()>0,"written directions")
			b.has_phone=true
			b.update_camera(.1)
			point_at(b,cab.mount.global_position,"mount")
			click(b)
			check(cab.has_gps() and cab.phone.screen!=null,"phone GPS")
			point_at(b,cab.phone.global_position,"map")
		click(b)
		check(b.hud.map_open,"dashboard opens map")
		press(b,KEY_ESCAPE)
		check(not b.hud.map_open,"close map")
		for i in 3:
			point_at(b,cab.navigation.to_global(cab.button_at(0)),"beams")
			click(b)
			look(b,0.,-.14)
			check(b.lamps.visible==cab.lights,"lamp switch")
			if night:await shot(["high","off","low"][i])
		var first_icon:Texture2D
		for i in 3:
			var level:int=(1+i+int(night))%3
			press(b,KEY_L)
			look(b,0.,-.40)
			var icon:Sprite3D=cab.cluster.beam_signal
			check(cab.cluster.beam_mode==level and icon.visible==(level!=0),"L cycles the cluster")
			check(cab.lights==(level!=0) and cab.high_beams==(level==2),"L selects headlights")
			if not level:continue
			var color:Color=cab.Cluster.HIGH if level==2 else cab.Cluster.DIPPED
			check(icon.modulate==color and cab.labels[0].modulate==color,"beam lamp matches the console")
			check(icon.texture and icon.texture!=first_icon,"beam indicator shapes")
			first_icon=icon.texture
			await shot(("digital-" if night else "analog-")+("high" if level==2 else "low"))
		if not cab.lights:press(b,KEY_L)
		look(b,.86,-.18)
		await shot("left" if not night else "left-night")
		point_at(b,cab.doors[0].to_global(Vector3(.08,.711,.449)),"door0")
		click(b)
		check(not b.doors_open(),"moving interlock")
		b.speed=0.
		b.hud.timer=0.
		for i in 2:
			var side:=1.-i*2.
			var door:Node3D=cab.doors[i]
			point_at(b,door.to_global(Vector3(side*.05,.7,.29)),"glass"+str(i))
			click(b)
			b.update_camera(1.)
			check(cab.windows[i].position.y<.64,"lower glass")
			point_at(b,door.to_global(Vector3(side*.08,.71,.45)),"door"+str(i))
			if not night:await shot("handle"+str(i))
			click(b)
			b.update_camera(.5)
			check(b.doors_open() and cab.cluster.door_warning.visible,"door warning")
			check(cab.cluster.beam_signal.visible==cab.cluster.digital and cab.labels[0].modulate==cab.Cluster.DIPPED,"door warning priority")
			look(b,0.,-.14)
			b.drive(Vector2.UP,.12)
			press(b,KEY_F)
			press(b,KEY_SPACE)
			check(b.speed==0. and not b.automatic and not b.frozen,"stopped with door open")
			b.hud.timer=0.
			point_at(b,door.to_global(Vector3(side*.08,.71,.45)),"door"+str(i))
			if not night:await shot("open"+str(i))
			click(b)
			b.update_camera(.55)
			check(not b.doors_open() and not cab.cluster.door_warning.visible,"closed")
			check(cab.cluster.beam_signal.visible,"low beam indicator resumes")
		point_at(b,cab.navigation.to_global(cab.button_at(1)),"route")
		click(b)
		check(b.automatic,"auto via console")
		b.manual()
		point_at(b,cab.navigation.to_global(cab.button_at(2)),"map" if cab.touch_display() else "mute")
		point_at(b,cab.doors[0].to_global(Vector3(.08,.711,.449)),"door0")
		click(b)
		b.update_camera(.55)
		check(b.driving and cab.open[0],"opening the door alone keeps you seated")
		b.drive(Vector2.LEFT,.01)
		check(not b.driving and not b.lamps.visible and not b.cockpit.visible,"stop cockpit")
		if cab.mirrors.capture:check(cab.mirrors.capture.render_target_update_mode==SubViewport.UPDATE_DISABLED,"mirror idle")
		b.free()
	print("Cabin checks ",errors)
	quit(1 if errors else 0)
