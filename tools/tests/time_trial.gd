extends SceneTree
## Two laps by an autopilot: gates, wrong way, cutting, record, ghost, saved file, restart.
## Options after --: circuit and bike, by number from 0.
var m; var b: Motorcycle; var t: TimeTrial; var k:=0; var u:=0.0; var falls:=0; var top:=15.0; var c:=0
func _initialize(): _run.call_deferred()
func steer():
	# Aims at the point of the circuit a few metres ahead.
	var p:=Vector2(b.global_position.x,b.global_position.z)
	while WorldData.loop_at(k,u,c).distance_to(p)<7.0+b.speed*.35:
		u+=.02
		if u>=1.0: u=0.0; k+=1
	var d:=WorldData.loop_at(k,u,c)-p; var off:=wrapf(atan2(-d.x,-d.y)-b.rotation.y,-PI,PI)
	# In the air it holds the bike straight, as a rider would.
	if not b.grounded: off=-(b._whip*1.5+b._whip_rate*.3+b.lean*.5)
	Input.action_press("bike_left",clampf(off*2.2,0,1)); Input.action_press("bike_right",clampf(-off*2.2,0,1))
	var want:=lerpf(top,7.0,clampf(absf(off)*1.6,0,1))
	Input.action_press("bike_gas",clampf((want-b.speed)*.5,0,1)); Input.action_press("bike_brake",clampf((b.speed-want-2)*.3,0,1))
func ride(until: Callable, limit:=26000):
	var n:=0; var was:=false
	while not until.call() and n<limit:
		steer(); await physics_frame; n+=1
		if b.crashed and not was: falls+=1; print("chute en ",b.global_position.snapped(Vector3.ONE*.1)," vitesse ",snappedf(b.speed,.1))
		was=b.crashed
	return n<limit
func _run():
	Engine.time_scale=4.0; Engine.physics_ticks_per_second=480; Engine.max_physics_steps_per_frame=32
	var a:=OS.get_cmdline_user_args(); var bike:=int(a[1]) if a.size()>1 else 0; c=int(a[0]) if a else 0
	# The map follows the saved circuit: choose it in a file of our own.
	var own:="user://test_garage_%d_%d.cfg" % [c,bike]; var cfg:=ConfigFile.new(); cfg.set_value("garage","circuit",c); cfg.save(own)
	m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file=own; root.add_child(m); b=m.moto; t=m.trial; DirAccess.remove_absolute(own)
	while m._scout: await process_frame
	t.choose(c,bike); b.equip(bike); print(WorldData.CIRCUITS[c].name,", ",b.spec.name)
	t.file="user://test_lap_%d_%d.dat" % [c,bike]; t.best=0.0; t._best_track.clear(); t._best_splits.clear(); DirAccess.remove_absolute(t.file)
	m._restart(); while m._fading: await process_frame
	print("depart: en selle ",m.player.riding,", a ",snappedf(b.global_position.distance_to(t._gates[0].origin),.1)," m de la ligne, chrono ",t.running)
	# Wrong way over the line, then through a later gate.
	var g:=t._gates[0]; b.place(g*Vector3(0,0,-8),b.rotation.y+PI); b.velocity=-b.global_basis.z*12; for i in 100: await physics_frame
	print("a contresens: chrono lance ",t.running); g=t._gates[4]; b.place(g*Vector3(0,0,6),g.basis.get_euler().y); b.velocity=-b.global_basis.z*12; for i in 100: await physics_frame
	print("porte 4 hors course: chrono lance ",t.running)
	t.restart(); k=-1; u=.8
	for lap in 2:
		var had:=t.best; var before:=t.last; top=15.0+1.5*lap
		if lap==0: await ride(func(): return t.next==6)
		if lap==0: print("mi-tour: chrono ",TimeTrial.clock(t.time),", portes ",t._splits.size())
		var ok=await ride(func(): return t.last!=before)
		print("tour ",lap+1," boucle ",ok,": ",TimeTrial.clock(t.last),", record ",TimeTrial.clock(t.best),", ecart ",t.gap,", chutes ",falls,", message ",m.toast.text,", fantome ",t._best_track.size()/7," points")
	await ride(func(): return t.next==3); print("fantome visible ",t._ghost.visible,", ecart affiche: ",m.lap.text.replace("\n"," / "))
	var u2:=TimeTrial.new(); u2.file=t.file; u2.circuit=c; u2._load(); print("fichier relu: ",TimeTrial.clock(u2.best),", ",u2._best_splits.size()," temps"); u2.free()
	# Skipping a gate must not count.
	g=t._gates[4]; b.place(g*Vector3(0,0,6),g.basis.get_euler().y); b.velocity=-b.global_basis.z*12; for i in 100: await physics_frame
	print("porte sautee: attendue ",t.next,", message ",m.toast.text); DirAccess.remove_absolute(t.file); quit()
