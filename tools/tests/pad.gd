extends SceneTree
## Gamepad: walking, looking, mounting, analog throttle and brake, steering, quality levels, sounds.
func axis(a,v): var e:=InputEventJoypadMotion.new(); e.axis=a; e.axis_value=v; Input.parse_input_event(e); await process_frame; await process_frame
func press(b,hold:=2):
	var e:=InputEventJoypadButton.new(); e.button_index=b; e.pressed=true; Input.parse_input_event(e); for i in hold: await physics_frame
	await process_frame; await process_frame; e=InputEventJoypadButton.new(); e.button_index=b; Input.parse_input_event(e); await process_frame; await process_frame
func wait(n): for i in n: await physics_frame
func _initialize(): _run.call_deferred()
func _run():
	var m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); var b: Motorcycle=m.moto; var p: Player=m.player; var s: RideSound=b.engine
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
	# Left stick: down with throttle = wheelie, up with the brake = stoppie, half way = lower.
	for c in [["wheelie",5,1.0,8.0,1.0],["wheelie demi-stick",5,.65,8.0,1.0],["stick haut sans frein",4,-1.0,14.0,0.0],["stoppie",4,-1.0,14.0,1.0],["stoppie demi-stick",4,-.65,14.0,1.0],["stoppie tenu trop vite",4,-1.0,30.0,1.0]]:
		b.place(Vector3(-15,0,-42),.8); b.collision_mask=0; b.velocity=-b.global_basis.z*c[3]; await axis(c[1],c[4]); await axis(1,c[2]); var up:=0.0; var nose:=0.0; var n:=0
		while n<(330 if c[3]>20 else 150) and not b.crashed: await physics_frame; n+=1; up=maxf(up,b.wheelie); nose=maxf(nose,b.stoppie)
		print(c[0],": avant ",snappedf(rad_to_deg(up),1)," deg, arriere ",snappedf(rad_to_deg(nose),1)," deg, vitesse ",snappedf(b.speed*3.6,1)," km/h, chute ",b.crashed)
		await axis(1,0.0); await axis(c[1],0.0); await wait(40); print("   relache: ",snappedf(rad_to_deg(b.wheelie),1),"/",snappedf(rad_to_deg(b.stoppie),1)," deg")
	b.place(Vector3(-15,0,-42),.8)
	var was: int=m.graphics.level
	for i in Graphics.LEVELS.size(): await press(12); print(m.toast.text,", echelle ",root.scaling_3d_scale,", touffes ",m.grass._tufts[1].visible_instance_count,"/",m.grass._tufts[1].instance_count)
	print("qualite revenue: ",m.graphics.level==was)
	quit()
