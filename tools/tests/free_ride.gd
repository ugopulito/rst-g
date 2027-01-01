extends SceneTree
## Blind full-throttle riding: how often, and why, does the bike fall? Argument: random seed.
func key(k,on): 
	var e:=InputEventKey.new(); e.physical_keycode=k; e.pressed=on; Input.parse_input_event(e)
func _initialize(): _run.call_deferred()
func _run():
	Engine.time_scale=4.0; Engine.physics_ticks_per_second=480; Engine.max_physics_steps_per_frame=64
	seed(int(OS.get_cmdline_user_args()[0]))
	var m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); var b: Motorcycle=m.moto
	while m._scout: await process_frame
	b.mount(m.player); b.collision_mask=0; key(KEY_W,true)
	var falls:=[]; var t:=0; var dist:=0.0; var top:=0.0; var air:=0; var lands:=[]; var was:=true; var side:=0; var sum:=0.0
	b.global_position=Vector3(randf_range(-300,300),0,randf_range(-300,300)); b.global_position.y=b._height(b.global_position.x,b.global_position.z)
	while t<120*100:
		await physics_frame; t+=1; dist+=b.speed/120; top=maxf(top,b.speed); air+=int(not b.grounded); sum+=b.speed
		if b.grounded and not was: lands.append(b.impact)
		was=b.grounded
		if t%90==0:
			key(KEY_A,false); key(KEY_D,false); var p:=b.global_position; var home:=wrapf(atan2(p.x,p.z)-b.rotation.y,-PI,PI)
			if Vector2(p.x,p.z).length()>330: key(KEY_A if home>0 else KEY_D,true)
			elif randf()<.4: key(KEY_A if randf()<.5 else KEY_D,true)
		if b.crashed:
			falls.append("%d km/h impact %.1f nez %.2f cote %.2f" % [Vector2(b.velocity.x,b.velocity.z).length()*3.6,b.impact,b._pitch-b._slope,b._whip]); b.remount(); b.velocity=-b.global_basis.z*8; was=true
	lands.sort()
	print("100 s, ",roundi(dist)," m, moyenne ",roundi(sum/t*3.6)," pointe ",roundi(top*3.6)," km/h, en l'air ",roundi(100.0*air/t)," %, ",lands.size()," receptions, impact median ",snappedf(lands[lands.size()/2],.1)," 90% ",snappedf(lands[int(lands.size()*.9)],.1),", CHUTES ",falls.size()); for f in falls.slice(0,8): print("   ",f)
	quit()
