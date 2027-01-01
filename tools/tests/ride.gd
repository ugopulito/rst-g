extends SceneTree
## Mounting, throttle, turning, braking, trunk, reverse, waterhole, dismounting.
func key(k, on):
	var e := InputEventKey.new(); e.physical_keycode=k; e.pressed=on; Input.parse_input_event(e)
func wait(n): for i in n: await physics_frame
var m: Node
func put(x,z,yaw): m.moto.global_position=Vector3(x,m.DATA.height_at(x,z)+.05,z); m.moto.rotation.y=deg_to_rad(yaw); m.moto.speed=0; m.moto.velocity=Vector3.ZERO; await wait(20)
func gap(): var p=m.moto.global_position; return snappedf(p.y-m.DATA.height_at(p.x,p.z),.02)
func _initialize(): _run.call_deferred()
func _run():
	Engine.time_scale=4.0; Engine.physics_ticks_per_second=480; Engine.max_physics_steps_per_frame=32
	m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); var b: Motorcycle=m.moto; var p: Player=m.player
	await wait(120); print("garee, ecart sol ",gap()," invite visible ",m.hint.visible," dist ",snappedf(b.global_position.distance_to(p.global_position),.1))
	p.global_position=b.global_position+Vector3(1.6,.3,0); await wait(30); print("approche: invite ",m.hint.visible)
	key(KEY_E,true); await process_frame; await process_frame; key(KEY_E,false); await process_frame; await wait(10); print("monte: ",p.riding)
	await put(-15,-42,45); key(KEY_W,true)
	var worst:=0.0; var t:=0.0
	for i in 60: await wait(12); worst=maxf(worst,absf(gap())); if t==0 and b.speed>13.9: t=i*.1
	print("6 s de gaz: ",snappedf(b.speed*3.6,1)," km/h, 50 km/h en ",t," s, ecart sol max ",worst," piste ",snappedf(b.grip_path,.1))
	await put(-15,-42,45); b.velocity=-b.global_basis.z*14; await wait(8)
	var y:=b.rotation.y; key(KEY_A,true); await wait(120); key(KEY_A,false); print("virage gauche 1 s: ",snappedf(rad_to_deg(wrapf(b.rotation.y-y,-PI,PI)),1)," deg, inclinaison ",snappedf(rad_to_deg(b.lean),1))
	await put(-15,-42,45); b.velocity=-b.global_basis.z*14; await wait(8)
	key(KEY_E,true); await process_frame; await process_frame; key(KEY_E,false); await process_frame; await wait(6); print("E en roulant -> ",m.toast.text," a bord ",p.riding); key(KEY_W,false)
	key(KEY_SPACE,true); await wait(300); key(KEY_SPACE,false); print("frein: ",snappedf(b.speed*3.6,.1)," km/h")
	await put(-15,26,0); key(KEY_W,true); await wait(480); if b.get_slide_collision_count(): print("  obstacle: ",b.get_last_slide_collision().get_position().snappedf(.1))
	print("contre un tronc (z=14): z=",snappedf(b.global_position.z,.1)," vitesse ",snappedf(b.speed*3.6,.1)); key(KEY_W,false)
	key(KEY_S,true); await wait(240); key(KEY_S,false); print("marche arriere: z=",snappedf(b.global_position.z,.1))
	var w: Vector4=m.DATA.pond; await put(w.x+30,w.z,90); key(KEY_W,true); var mx:=0.0; var sl:=99.0
	for i in 100: await wait(12); if b.water_depth>.6: sl=minf(sl,b.speed); mx=maxf(mx,b.water_depth)
	key(KEY_W,false); print("mare: prof max ",snappedf(mx,.01)," vitesse mini ",snappedf(sl*3.6,1)," km/h, ressortie prof ",snappedf(b.water_depth,.01))
	print("apres la mare: tombe ",b.crashed); if b.crashed: b.remount()
	b.velocity=Vector3.ZERO; await wait(40); key(KEY_E,true); await process_frame; await process_frame; key(KEY_E,false); await process_frame; await wait(120)
	print("descendu: ",not p.riding," au sol ",p.is_on_floor()," a ",snappedf(p.global_position.distance_to(b.global_position),.1)," m, moteur ",b.engine.playing)
	quit()
