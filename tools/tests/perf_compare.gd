extends SceneTree
## Frame cost of each effect, against baselines measured just before and after. Argument: output folder.
var OUT := OS.get_cmdline_user_args()[0].path_join("")
var m: Node; var rid: RID
func _initialize(): _run.call_deferred()
func key(k,on):
	var e:=InputEventKey.new(); e.physical_keycode=k; e.pressed=on; Input.parse_input_event(e)
func meter(sec):
	for i in 6: await process_frame
	var ts:=PackedFloat32Array(); var g:=0.0; var last:=Time.get_ticks_usec(); var e:=last+int(sec*1e6)
	while last<e:
		await process_frame
		var n:=Time.get_ticks_usec(); ts.append((n-last)/1000.0); last=n; g+=RenderingServer.viewport_get_measured_render_time_gpu(rid)
	ts.sort(); return [ts[ts.size()/2],g/ts.size()]
func _run():
	var log:=FileAccess.open(OUT+"perf_compare.txt",FileAccess.WRITE)
	m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	while m._scout: await process_frame
	for i in 40: await process_frame
	rid=root.get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(rid,true)
	var env: Environment=m.daylight.world.environment; var b: Motorcycle=m.moto; b.mount(m.player); b.set_physics_process(false); m.daylight.set_process(false)
	var scale:=root.scaling_3d_scale
	var opts:={
		"ombres off":func(on): m.daylight.shadow_enabled=not on,
		"herbe off":func(on): m.grass.visible=not on,
		"arbres/objets off":func(on): m.get_node("Scatter").visible=not on,
		"glow off":func(on): env.glow_enabled=not on,
		"echelle x0.8":func(on): root.scaling_3d_scale=scale*(.8 if on else 1.0),
		"sol fin off":func(on): m.tracks.visible=not on}
	for v in [["bosquet",-4,8,1.7],["piste",52,107,-1.4]]:
		b.global_position=Vector3(v[1],b._height(v[1],v[2]),v[2]); b.rotation.y=v[3]; m.player.rotation.y=v[3]
		for i in 25: await process_frame
		var a=await meter(.8); log.store_line("%s: base %.1f ms, gpu %.1f" % [v[0],a[0],a[1]])
		for o in opts:
			opts[o].call(true); var x=await meter(.8); opts[o].call(false); var c=await meter(.8)
			log.store_line("  %-20s %+.1f ms  (gpu %+.1f)  base %.1f" % [o,x[0]-(a[0]+c[0])/2,x[1]-(a[1]+c[1])/2,(a[0]+c[0])/2]); a=c; log.flush()
	# CPU cost while really riding
	b.set_physics_process(true); b.collision_mask=0; b.global_position=Vector3(52,b._height(52,107),107); key(KEY_W,true)
	var pr:=0.0; var ph:=0.0; var n:=0; var t0:=Time.get_ticks_msec(); var rc:=0.0; var worst:=0.0
	while Time.get_ticks_msec()-t0<12000:
		await process_frame; n+=1; pr+=Performance.get_monitor(Performance.TIME_PROCESS); ph+=Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS); rc+=RenderingServer.viewport_get_measured_render_time_cpu(rid)
	log.store_line("en roulant: %.1f ms/image, scripts %.2f ms, physique %.2f ms par pas (120/s), rendu cpu %.2f ms, draws %d, echelle finale %.2f" % [12000.0/n,pr/n*1000,ph/n*1000,rc/n,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),root.scaling_3d_scale])
	log.close(); quit()
