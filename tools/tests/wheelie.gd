extends SceneTree
## Acceleration, natural and held wheelies, top speed.
func key(k,on):
	var e:=InputEventKey.new(); e.physical_keycode=k; e.pressed=on; Input.parse_input_event(e); await process_frame; await process_frame
var b: Motorcycle; var d: WorldData
func put(x,z,yaw,v): b.global_position=Vector3(x,b._height(x,z),z); b.rotation.y=yaw; b.velocity=-b.global_basis.z*v; b._rise=0; b.grounded=true; b.wheelie=0; b._wheelie_rate=0; b._pitch=0; b.steer=0
func deg(x): return snappedf(rad_to_deg(x),1)
func _initialize(): _run.call_deferred()
func _run():
	Engine.time_scale=2.0; Engine.physics_ticks_per_second=240; Engine.max_physics_steps_per_frame=32
	var m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); b=m.moto; d=m.DATA
	for i in 20: await physics_frame
	b.mount(m.player); put(-15,-42,.8,0); await key(KEY_W,true)
	var mx:=0.0; var up:=0; var t50:=0.0; var t100:=0.0; var line:=""
	for i in 720:
		await physics_frame
		mx=maxf(mx,b.wheelie); up+=int(b.wheelie>.03)
		if t50==0 and b.speed>13.9: t50=i/120.0
		if t100==0 and b.speed>27.8: t100=i/120.0
		if i%60==0: line+="%d/%d " % [b.speed*3.6,rad_to_deg(b.wheelie)]
	print("depart gaz a fond: cabrage max ",deg(mx)," deg, avant leve ",snappedf(up/120.0,.1)," s, 50 km/h ",snappedf(t50,.1)," s, 100 km/h ",snappedf(t100,.1)," s"); print("  km/h / deg toutes les 0,5 s: ",line)
	await key(KEY_W,false)
	put(-15,-42,.8,8); await key(KEY_W,true); await key(KEY_SHIFT,true); line=""; var lo:=9.0
	for i in 300:
		await physics_frame
		if i>90 and b.grounded: lo=minf(lo,b.wheelie); mx=maxf(mx,b.wheelie)
		if i%30==0: line+="%d%s " % [rad_to_deg(b.wheelie),"" if b.grounded else "(air)"]
	print("Maj + gaz: ",line," mini tenu ",deg(lo))
	await key(KEY_SHIFT,false); await key(KEY_W,false); put(-15,-42,.8,14); await key(KEY_W,true); await key(KEY_SHIFT,true)
	for i in 70: await physics_frame
	print('avant freinage ',deg(b.wheelie),' deg, au sol ',b.grounded); await key(KEY_SHIFT,false); await key(KEY_W,false); await key(KEY_S,true); var n:=0
	while b.wheelie>0 and n<400: await physics_frame; n+=1
	await key(KEY_S,false); print("frein: avant repose en ",snappedf(n/120.0,.02)," s, choc camera ",snappedf(b._shake,.01))
	put(-15,-42,.8,9); await key(KEY_SHIFT,true); mx=0
	for i in 90: await physics_frame; mx=maxf(mx,b.wheelie)
	await key(KEY_SHIFT,false); print("Maj sans gaz: ",deg(mx)," deg")
	# top speed on the longest straight of the map, firm ground assumed
	await key(KEY_W,true)
	for r in [[1.0,"piste"],[0.0,"herbe"]]:
		b.collision_mask=0; m.set_process(false); b.grip_path=r[0]; b.water_depth=0
		if b.crashed: b.remount()
		put(-440,300,-PI/2,20); mx=0
		for i in 2600:
			await physics_frame; b.grip_path=r[0]; mx=maxf(mx,b.speed)
			if b.crashed: b.remount(); b.velocity=-b.global_basis.z*20
			if b.global_position.x>440: break
		print("  fin x=",snappedf(b.global_position.x,1)); print("pointe ",r[1],": ",snappedf(mx*3.6,1)," km/h")
	quit()
