extends SceneTree
## What happens on every slow frame while riding. Argument: output folder.
var OUT := OS.get_cmdline_user_args()[0].path_join("")
func _initialize(): _run.call_deferred()
func key(k,on):
	var e:=InputEventKey.new(); e.physical_keycode=k; e.pressed=on; Input.parse_input_event(e)
func _run():
	var log:=FileAccess.open(OUT+"perf_hitches.txt",FileAccess.WRITE); seed(4)
	var m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	while m._scout: await process_frame
	for i in 60: await process_frame
	var b: Motorcycle=m.moto; b.mount(m.player); b.collision_mask=0; b.global_position=Vector3(52,b._height(52,107),107); b.rotation.y=-1.5; key(KEY_W,true)
	var pc:=func(): return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)+RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE)+RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH)+RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)
	var rid:=root.get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(rid,true)
	# variant A: as is; B: sky frozen; C: sky frozen and no ruts upload
	for part in ["normal","ciel fige","ciel fige + sans ornieres","normal"]:
		var frozen: bool=part!="normal"; m.daylight.set_process(not frozen); m.tracks.set_meta("off",part.contains("sans"))
		var ts:=PackedFloat32Array(); var last:=Time.get_ticks_usec(); var e:=last+8000000; var turn:=0; var slow:={}; var worst:=[]
		var page=m.tracks._centre; var sky: float=m.daylight._sky_wait; var pipes: int=pc.call(); var fell:=false; var mem:=Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		while last<e:
			await process_frame
			var n:=Time.get_ticks_usec(); var ms:=(n-last)/1000.0; ts.append(ms); last=n
			var why:=[]
			if m.tracks._centre!=page: why.append("page")
			if m.daylight._sky_wait>sky: why.append("ciel")
			if pc.call()!=pipes: why.append("pipeline")
			if fell: why.append("remise en selle")
			if m.water._view.render_target_update_mode!=SubViewport.UPDATE_DISABLED: why.append("miroir")
			page=m.tracks._centre; sky=m.daylight._sky_wait; pipes=pc.call(); fell=b.crashed
			if ms>32:
				var k:=" + ".join(why) if why else "aucun"; slow[k]=slow.get(k,0)+1; worst.append("%d ms [%s] gpu %.0f cpu rendu %.0f" % [ms,k,RenderingServer.viewport_get_measured_render_time_gpu(rid),RenderingServer.viewport_get_measured_render_time_cpu(rid)])
			if b.crashed: b.remount()
			if m.tracks.get_meta("off"): m.tracks._changed=false
			if n/700000!=turn:
				turn=n/700000; key(KEY_A,false); key(KEY_D,false); var p:=b.global_position; var home:=wrapf(atan2(p.x,p.z)-b.rotation.y,-PI,PI)
				if Vector2(p.x,p.z).length()>170: key(KEY_A if home>0 else KEY_D,true)
				elif randf()<.4: key(KEY_A if randf()<.5 else KEY_D,true)
		ts.sort(); log.store_line("%s: median %.1f, 95%% %.1f, max %.1f, lentes %s" % [part,ts[ts.size()/2],ts[int(ts.size()*.95)],ts[-1],slow]); worst.sort_custom(func(a,c): return int(a)>int(c))
		for w in worst.slice(0,5): log.store_line("     "+w)
		log.flush()
	log.close(); quit()
