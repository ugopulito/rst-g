extends SceneTree
## Gamepad: walking, looking, mounting, analog throttle and brake, steering, quality levels, sounds.
func axis(a,v): var e:=InputEventJoypadMotion.new(); e.axis=a; e.axis_value=v; Input.parse_input_event(e); await process_frame; await process_frame
func press(b,hold:=2):
	var e:=InputEventJoypadButton.new(); e.button_index=b; e.pressed=true; Input.parse_input_event(e); for i in hold: await physics_frame
	await process_frame; await process_frame; e=InputEventJoypadButton.new(); e.button_index=b; Input.parse_input_event(e); await process_frame; await process_frame
func wait(n): for i in n: await physics_frame
func _initialize(): _run.call_deferred()
func _run():
	var m=load("res://scenes/main.tscn").instantiate(); root.add_child(m); var b: Motorcycle=m.moto; var p: Player=m.player; var s: RideSound=b.engine
	while m._scout: await process_frame
	var at:=p.global_position; await axis(1,-1.0); await wait(120); await axis(1,0.0); print("stick 1 s: marche ",snappedf(at.distance_to(p.global_position),.1)," m")
	var y:=p.rotation.y; await axis(2,1.0); await wait(60); await axis(2,0.0); print("regard 0,5 s: ",snappedf(rad_to_deg(p.rotation.y-y),1)," deg")
	p.global_position=b.global_position+Vector3(1.6,.3,0); await wait(20); print("invite: ",m.hint.text); await press(3); print("Y monte: ",p.riding," moteur ",s.playing)
	for g in [.3,1.0]:
		b.global_position=Vector3(-15,b._height(-15,-42),-42); b.rotation.y=.8; b.velocity=Vector3.ZERO; await axis(5,g); var gears:=[]; var top:=0.0
		for i in 360: await physics_frame; top=maxf(top,s._revs); if not gears.has(s._gear): gears.append(s._gear)
		print("gachette ",g,": 3 s -> ",snappedf(b.speed*3.6,1)," km/h, rapports ",gears,", regime max ",snappedf(top*120,1)," tr/min, volumes ",(s._pull+s._coast).map(func(q): return snappedf(db_to_linear(q.volume_db),.01)))
	await axis(5,0.0); await axis(4,1.0); await wait(30); print("LT 0,25 s: ",snappedf(b.speed*3.6,1)," km/h"); await axis(4,0.0)
	b.velocity=-b.global_basis.z*14; y=b.rotation.y; await axis(0,-.5); await wait(60); print("demi-stick gauche: ",snappedf(rad_to_deg(b.rotation.y-y),1)," deg"); await axis(0,0.0)
	var was: int=m.graphics.level
	for i in Graphics.LEVELS.size(): await press(12); print(m.toast.text,", echelle ",root.scaling_3d_scale,", touffes ",m.grass._tufts[1].visible_instance_count,"/",m.grass._tufts[1].instance_count)
	print("qualite revenue: ",m.graphics.level==was)
	quit()
