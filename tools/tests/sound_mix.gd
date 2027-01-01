extends SceneTree
## One lap by the autopilot: how loud each sound of the motorcycle is, straight ahead and in turns.
var m; var b: Motorcycle; var k:=0; var u:=0.0
func _initialize(): _run.call_deferred()
func steer():
	var p:=Vector2(b.global_position.x,b.global_position.z)
	while WorldData.loop_at(k,u).distance_to(p)<7.0+b.speed*.35:
		u+=.02
		if u>=1.0: u=0.0; k+=1
	var d:=WorldData.loop_at(k,u)-p; var off:=wrapf(atan2(-d.x,-d.y)-b.rotation.y,-PI,PI)
	Input.action_press("bike_left",clampf(off*2.2,0,1)); Input.action_press("bike_right",clampf(-off*2.2,0,1))
	var want:=lerpf(18.0,8.0,clampf(absf(off)*1.6,0,1))
	Input.action_press("bike_gas",clampf((want-b.speed)*.5,0,1)); Input.action_press("bike_brake",clampf((b.speed-want-2)*.3,0,1))
func _run():
	Engine.time_scale=4.0; Engine.physics_ticks_per_second=480; Engine.max_physics_steps_per_frame=32
	m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); b=m.moto
	while m._scout: await process_frame
	m.trial.choose(0,0); b.equip(0); m._restart(); while m._fading: await process_frame
	k=-1; u=.8; var s:=b.engine; var rows:=[]; var shifts:=0; var gear:=0; var log:=PackedStringArray()
	for i in 120*50:
		steer(); await physics_frame
		if b.crashed: m._remount(); while b.crashed: await process_frame
		if i%6: continue
		var v:=func(p): return db_to_linear(p.volume_db)
		var pull:=0.0; for p in s._pull: pull+=pow(v.call(p),2)
		var coast:=0.0; for p in s._coast: coast+=pow(v.call(p),2)
		shifts+=int(s._gear!=gear); gear=s._gear
		rows.append([absf(b.steer)>.3,sqrt(pull),sqrt(coast),v.call(s._slide),v.call(s._roll),v.call(s._wind),absf(b.sliding),b.speed])
		log.append("%.2f,%.2f,%.1f,%d,%.3f,%.3f,%.3f,%.3f,%.3f,%.2f" % [i/120.0,b.speed,s._revs,s._gear,rows[-1][1],rows[-1][2],rows[-1][3],rows[-1][4],rows[-1][5],b.sliding])
	for turn in [false,true]:
		var sel:=rows.filter(func(r): return r[0]==turn); var line:=""
		for c in 7: var sum:=0.0; for r in sel: sum+=r[c+1]
		for c in 7:
			var sum:=0.0
			for r in sel: sum+=r[c+1]
			line+="%s %.2f  " % [["gaz","coupe","glisse","roulement","vent","derive m/s","vitesse m/s"][c],sum/maxi(sel.size(),1)]
		print("virage" if turn else "ligne droite"," (",sel.size()," mesures): ",line)
	print("glisse audible (>0,1): ",snappedf(100.0*rows.filter(func(r): return r[3]>.1).size()/rows.size(),1)," % du temps, changements de rapport ",shifts)
	if OS.get_cmdline_user_args(): FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE).store_string("\n".join(log))
	quit()
