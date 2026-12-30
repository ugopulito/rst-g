extends SceneTree
## Measures frame times at fixed viewpoints and saves a picture of each.
## godot --path . -s tools/bench.gd -- <out dir>

const VIEWS := {
	"depart": [Vector2(0, 14), 60.0, 16.8], "bosquet": [Vector2(-10, 6), 100.0, 16.8],
	"mare": [Vector2(-52, -10), 60.0, 16.8], "nuit": [Vector2(-2, 23.5), 38.0, 21.5],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var log := FileAccess.open(out.path_join("bench.txt"), FileAccess.WRITE)
	var t0 := Time.get_ticks_msec()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	main.player.set_physics_process(false)
	main.daylight.set_process(false)
	await process_frame
	log.store_line("%s | %s | %s | chargement %d ms" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method(), root.size, Time.get_ticks_msec() - t0])
	for id: String in VIEWS:
		var v: Array = VIEWS[id]
		main.player.position = Vector3(v[0].x, main.DATA.height_at(v[0].x, v[0].y), v[0].y)
		main.player.rotation_degrees.y = v[1]
		main.daylight.hour = v[2]
		main.daylight.apply()
		for _f in 40:
			await process_frame
		var times := PackedFloat32Array()
		var gpu := 0.0
		var last := Time.get_ticks_usec()
		var end := last + 3000000
		while last < end:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			last = now
		times.sort()
		var n := times.size()
		log.store_line("%s: median %.1f ms (%d img/s), 95%% %.1f ms, gpu %.1f ms, %d draws, %d k tris" % [id, times[n / 2], 1000.0 / times[n / 2], times[int(n * 0.95)], gpu / n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
		log.flush()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(out.path_join(id + ".jpg"), 0.9)
	log.close()
	quit()
