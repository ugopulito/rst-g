extends SceneTree
## Falls and remounting, flips, whips, spins and doughnuts.
func key(k,on):
	var e:=InputEventKey.new(); e.physical_keycode=k; e.pressed=on; Input.parse_input_event(e); await process_frame; await process_frame
var b: Motorcycle; var m; var said:=""
func put(x,z,yaw,v): b.global_position=Vector3(x,b._height(x,z),z); b.rotation.y=yaw; b.velocity=-b.global_basis.z*v; b._rise=0; b.grounded=true; b.wheelie=0; b._wheelie_rate=0; b._pitch=0; b._pitch_rate=0; b.steer=0; b._whip=0; b.lean=0; said=""
func toss(h,v): put(-15,-42,.8,v); b.global_position.y+=h; b.grounded=false; b._rise=6.5; b.velocity.y=6.5; b._spun=0
func watch(name):
	var hip: Vector3=b.figure.centre(); var t:=0; var worst:=0.0; var low:=9.0; var far:=0.0; var s: Vector3=b.global_position
	while b.crashed and t<600:
		await physics_frame; t+=1
		for r in b.figure._rods: worst=maxf(worst,absf(b.figure._p[r[0]].distance_to(b.figure._p[r[1]])-r[2]))
		for q in b.figure._p: low=minf(low,q.y-b._height(q.x,q.z))
		if not b.crashed: break
		hip=b.figure.centre()
	print(name,": chute, pilote a ",snappedf(hip.distance_to(s),.1)," m du choc, membres etires max ",snappedf(worst,.01)," m, point le plus bas ",snappedf(low,.02),", remis en selle apres ",snappedf(t/120.0,.1)," s, en selle ",not b.crashed and not b.figure.top_level)
func land(n:=400): 
	for i in n: 
		await physics_frame
		if b.grounded or b.crashed: return
func _initialize(): _run.call_deferred()
func _run():
	Engine.time_scale=2.0; Engine.physics_ticks_per_second=240; Engine.max_physics_steps_per_frame=32
	m=load("res://scenes/main.tscn").instantiate(); root.add_child(m); b=m.moto; b.told.connect(func(t): said=t)
	while m._scout: await process_frame
	b.mount(m.player); for i in 10: await physics_frame
	put(-15,26,0,16); await key(KEY_W,true)
	for i in 200: await physics_frame; if b.crashed: break
	await key(KEY_W,false); if b.crashed: await watch("tronc a 60 km/h") 
	else: print("tronc: PAS de chute")
	put(-15,24,0,5); for i in 200: await physics_frame
	print("tronc a 18 km/h: chute ",b.crashed); if b.crashed: await watch("lent")
	put(-15,-42,.8,9); b.collision_mask=0; await key(KEY_W,true); await key(KEY_SHIFT,true); var n:=0
	while not b.crashed and n<1800: await physics_frame; n+=1
	print("Maj tenu: bascule apres ",snappedf(n/120.0,.1)," s"); await key(KEY_W,false); await key(KEY_SHIFT,false); if b.crashed: await watch("retournement")
	toss(3.0,14); await land(); print("saut simple 5 m: chute ",b.crashed," impact ",snappedf(b.impact,.1)); if b.crashed: await watch("saut")
	toss(3.0,14); await key(KEY_Q,true); 
	for i in 400:
		await physics_frame
		if b._spun>5.6 or b.grounded or b.crashed: break
	await key(KEY_Q,false); await land(); for i in 3: await physics_frame
	print("salto: tour ",snappedf(b._spun/TAU,.01),", chute ",b.crashed,", message ",said); if b.crashed: await watch("salto")
	toss(0.5,14); b._rise=3.5; b.velocity.y=3.5; await key(KEY_Q,true); 
	for i in 58: await physics_frame
	await key(KEY_Q,false); await land(); print("salto rate: chute ",b.crashed); if b.crashed: await watch("salto rate")
	toss(3.0,14); await key(KEY_A,true)
	for i in 70: await physics_frame
	var w:=b._whip; await key(KEY_A,false); await land(); for i in 3: await physics_frame
	print("whip: ",snappedf(rad_to_deg(w),1)," deg, chute ",b.crashed,", message ",said); if b.crashed: await watch("whip")
	put(-15,-42,.8,16); var y:=b.rotation.y; await key(KEY_A,true); await key(KEY_SPACE,true); var mx:=0.0; var turn:=0.0; var last:=b.rotation.y
	for i in 200: await physics_frame; mx=maxf(mx,absf(b._drift)); turn+=wrapf(b.rotation.y-last,-PI,PI); last=b.rotation.y
	print("frein + virage a 58 km/h: glisse ",snappedf(mx,.1)," m/s, rotation ",snappedf(rad_to_deg(turn),1)," deg")
	put(-15,-42,.8,0); await key(KEY_W,true); turn=0; last=b.rotation.y; var s:=b.global_position
	for i in 240: await physics_frame; turn+=wrapf(b.rotation.y-last,-PI,PI); last=b.rotation.y
	print("rond sur place 2 s: ",snappedf(rad_to_deg(turn),1)," deg, deplacement ",snappedf(s.distance_to(b.global_position),.1)," m, chute ",b.crashed)
	quit()
