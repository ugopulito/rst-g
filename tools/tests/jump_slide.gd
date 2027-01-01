extends SceneTree
## Air time off a ramp, and slides on dry ground and in mud.
func key(k,on):
	var e:=InputEventKey.new(); e.physical_keycode=k; e.pressed=on; Input.parse_input_event(e); await process_frame; await process_frame
func wait(n): for i in n: await physics_frame
func _initialize(): _run.call_deferred()
func _run():
	Engine.time_scale=2.0; Engine.physics_ticks_per_second=240; Engine.max_physics_steps_per_frame=32
	var m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); var b: Motorcycle=m.moto; var d: WorldData=m.DATA
	await wait(30); b.mount(m.player)
	# steepest take-off: scan the circuit for a crest followed by a drop
	var best:=0.0; var at:=Vector2.ZERO; var dir:=Vector2.ZERO
	for k in 60000:
		var p:=Vector2(randf_range(-145,155),randf_range(-65,130))
		if d.mask.get_pixel(int(p.x+511.5),int(p.y+511.5)).a<.9: continue
		var u:=Vector2.from_angle(randf()*TAU); var h=func(s): return d.height_at(p.x+u.x*s,p.y+u.y*s)
		var ok:=true
		for s in [-20,-10,-5,5,10]: if d.mask.get_pixel(int(p.x+u.x*s+511.5),int(p.y+u.y*s+511.5)).a<.8: ok=false
		if not ok: continue
		var sc: float=h.call(0)-h.call(-8)+h.call(0)-h.call(5)
		if sc>best and sc<2.6: best=sc; at=p; dir=u
	print("tremplin ",at.snappedf(1)," relief ",snappedf(best,.1))
	var s0:=at-dir*20; b.global_position=Vector3(s0.x,b._height(s0.x,s0.y),s0.y); b.rotation.y=atan2(-dir.x,-dir.y); b.velocity=Vector3(dir.x,0,dir.y)*17
	await key(KEY_W,true); var air:=0; var longest:=0; var hmax:=0.0; var imp:=0.0; var low:=INF
	for i in 480:
		await physics_frame
		var g:=b.global_position.y-b._height(b.global_position.x,b.global_position.z); low=minf(low,g)
		if b.grounded: longest=maxi(longest,air); air=0; imp=maxf(imp,b.impact)
		else: air+=1; hmax=maxf(hmax,g)
	print("saut: ",snappedf(longest/120.0,.01)," s en l'air, hauteur ",snappedf(hmax,.01)," m, reception ",snappedf(imp,.1)," m/s, enfoncement ",snappedf(low,.01))
	await key(KEY_W,false)
	for soft in [[Vector2(-15,-42),"sec"],[Vector2(58.3,107.1),"boue"]]:
		var q: Vector2=soft[0]; b.global_position=Vector3(q.x,b._height(q.x,q.y),q.y); b.rotation.y=PI/4 if soft[1]=='sec' else -PI/2; b.velocity=-b.global_basis.z*13; b.grounded=true; b._rise=0; await wait(4)
		var s: float=b.tracks.softness(q.x,q.y); b.steer=0
		await key(KEY_A,true); await key(KEY_SPACE,true); var mx:=0.0; var gr:=0
		for i in 90:
			await physics_frame
			gr+=int(b.grounded)
			mx=maxf(mx,absf(b.velocity.dot(b.global_basis.x)))
			if i%22==0: print("  t",i," v ",snappedf(b.speed,.1)," slip ",snappedf(b.slip,.01)," sol ",b.grounded," frein ",Input.is_physical_key_pressed(KEY_SPACE))
		await key(KEY_A,false); await key(KEY_SPACE,false); print("glisse ",soft[1]," (mollesse ",snappedf(s,.1),"): ",snappedf(mx,.1)," m/s, patinage ",snappedf(b.slip,.01))
	quit()
