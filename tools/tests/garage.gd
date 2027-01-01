extends SceneTree
## Garage: opening, every option, kept choices, then the change of circuit. Map: what it shows along each circuit.
var m
func key(k):
	for on in [true,false]: var e:=InputEventKey.new(); e.physical_keycode=k; e.keycode=k; e.pressed=on; Input.parse_input_event(e); await process_frame; await process_frame
func look(root_node,id,p):
	for mi in root_node.find_children("*","MeshInstance3D",true,false):
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name==id: return mi.get_surface_override_material(s).get_shader_parameter(p)
func _initialize(): _run.call_deferred()
func _run():
	m=load("res://scenes/main.tscn").instantiate(); m.get_node("HUD/Garage").file="user://test_default.cfg"; root.add_child(m); var g: Garage=m.garage; var b: Motorcycle=m.moto
	while m._scout: await process_frame
	g.file="user://test_garage.cfg"; DirAccess.remove_absolute(g.file); g.restore(); m.trial.choose(0,0); b.equip(0); m._paint()
	await key(KEY_TAB); print("ouvert ",g.visible,", pilote montre ",b.figure.visible,", camera du garage ",g.camera.current,", joueur fige ",m.player.held)
	var panel: Control=g.get_child(1); print("ecran ",g.size,", panneau ",panel.get_rect())
	var over:=[]; for l in panel.find_children("*","Label",true,false): if l.get_global_rect().end.x>panel.get_global_rect().end.x: over.append(l.text)
	print("textes qui debordent: ",over)
	var at:=b.global_position; await key(KEY_W); print("Z au garage: moto bouge de ",snappedf(at.distance_to(b.global_position),.01))
	for r in Garage.ROWS.size():
		var id: String=Garage.ROWS[r][0]; g._row=r; var seen:=[]
		for k in Garage.options(id).size(): await key(KEY_RIGHT); seen.append(g._values[r].text)
		print("  ",id,": ",seen.size()," choix, revenu au depart ",g.choice[id]==Garage.ROWS[r][2])
	for r in [["bike",2],["jersey",3],["style",3],["circuit",2]]:
		g._row=Garage.ROWS.map(func(x): return x[0]).find(r[0])
		while g.choice[r[0]]!=r[1]: g.turn(1)
	print("moto ",b.spec.name,", pieces ajoutees ",b.fork.get_node("Kit").get_child_count(),"+",b.get_node("Model/Body/Kit").get_child_count(),", maillot ",look(b.figure,"jersey","base")==Gear.colour(3),", dessin ",look(b.figure,"jersey","style"),", portes ",m.trial._gates.size(),", fichier ",m.trial.file)
	await key(KEY_ESCAPE); while m._fading: await process_frame
	print("ferme ",not g.visible,", en selle ",m.player.riding,", a ",snappedf(b.global_position.distance_to(m.trial._gates[0].origin),.1)," m de la ligne, camera du joueur ",m.player.camera.current)
	var g2:=Garage.new(); g2.file=g.file; g2.restore(); print("choix relus ",g2.choice==g.choice); g2.free(); DirAccess.remove_absolute(g.file)
	b.set_physics_process(false)
	for c in WorldData.CIRCUITS.size():
		m.trial.choose(c,0); var tr: PackedVector2Array=m.trial.trace; var far:=0.0; var part:=0.0; var bad:=0
		for i in range(0,tr.size(),7):
			b.global_position=Vector3(tr[i].x,0,tr[i].y); var d:=tr[(i+1)%tr.size()]-tr[i]; b.rotation.y=atan2(-d.x,-d.y); m.minimap._yaw=b.rotation.y
			var s: PackedVector2Array=m.minimap.stretch(); part=maxf(part,s.size()/float(tr.size())); var j:=int(m.minimap.BEHIND/tr[0].distance_to(tr[1])); if s[j].length()>.01 or s[j+3].y>=0: bad+=1
		b.global_position+=Vector3(600,0,600); print("carte ",WorldData.CIRCUITS[c].name,": ",tr.size()," points, part du tour montree ",snappedf(part*100,1)," %, reperes faux ",bad,", hors piste vide ",m.minimap.stretch().is_empty())
	quit()
