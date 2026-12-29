extends Node
# Stroje: klec, provaz, mrazák, lis, válec, mikrovlnka, pes + nůžky a pila
var main

const BEG := [["Pusť mě ven!", "c_out"], ["Prosím, pusť mě…", "scared0"], ["Pomoc…", "crawl0"], ["Néé! Pomoc!", "n_help"], ["Nechci… prosím…", "scared0"]]

func _mat(c: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic = metal
	if c.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _mesh(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = m; parent.add_child(mi); mi.position = pos; mi.rotation = rot
	return mi

func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new(); c.top_radius = r; c.bottom_radius = r; c.height = h; c.radial_segments = 12; return c

func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new(); b.size = s; return b

func _hit(pos: Vector2) -> Dictionary:
	var r: Dictionary = main._ray(pos, 0.0, main.COL_HIT | main.COL_RAG)
	if r.is_empty(): return {}
	var c: Object = r.collider
	if not (c.has_meta("bone") or c is PhysicalBone3D): return {}
	var ch = main._who(c)
	if ch == null: return {}
	var b: int = c.get_meta("bone") if c.has_meta("bone") else ch.sk.find_bone((c as PhysicalBone3D).bone_name)
	return {ch = ch, b = b, p = r.position, n = r.normal, dir = r.dir}

func _target(pos: Vector2) -> Node:
	var h := _hit(pos)
	if not h.is_empty(): return h.ch
	return main.copper

func _beg(ch: Node, dt: float) -> void:
	if ch.S.dead: return
	var bt: float = ch.get_meta("beg_t", 2.0) - dt; ch.set_meta("beg_t", bt)
	if bt > 0: return
	ch.set_meta("beg_t", randf_range(3.5, 5.5))
	var l: Array = BEG[randi() % BEG.size()]
	ch._speak(l[0], "scared", l[1]); ch.S.cryT = 4.0; ch.S.fear = min(100.0, ch.S.fear + 20.0)

# =====================================================================
func tap(k: String, pos: Vector2) -> void:
	match k:
		"scissors": _scissors(pos)
		"cage": _toggle_cage(_target(pos))
		"rope": _toggle_rope(_target(pos))
		"freezer": _start_freeze(_target(pos))
		"press": _start_press(_target(pos))
		"roller": _start_roller(_target(pos))
		"microwave": _start_micro(_target(pos))
		"dog": _toggle_dog()
		"guillotine": _start_guillotine(_target(pos))
		"surgery": _start_surgery(main.copper)
		"bag": _toggle_bag(_target(pos))

# hammer/pěst na zmrzlou => roztříštění (vrací true, když se použilo)
func try_shatter(pos: Vector2) -> bool:
	if not main.tool in ["hammer", "fist", "axe"]: return false
	for ch in [main.copper] + main.clones:
		if not is_instance_valid(ch) or ch.freeze < 1.0 or ch.minced: continue
		var h := _hit(pos)
		var sp: Vector2 = main.cam.unproject_position(ch.hips_pos())
		if (not h.is_empty() and h.ch == ch) or sp.distance_to(pos) < 140:
			_shatter(ch); return true
	return false

# ---------- nůžky ----------
func _scissors(pos: Vector2) -> void:
	var h := _hit(pos)
	if h.is_empty(): return
	var ch = h.ch
	main.sfx("slash", -2, 1.9)
	var limb: String = ch.limb_of(h.b)
	if limb.begins_with("ear") or limb == "tail":
		ch.sever(ch.LIMB_ROOTS[limb]); ch.stats.snipped = true
		main.msg("Ustřiženo: %s!" % ("ouško" if limb.begins_with("ear") else "ocásek"))
		return
	ch.add_decal(h.b, h.p, h.n, "bald_%d" % (randi() % 3), randf_range(0.08, 0.12))
	main.spray(h.p, h.n, 10, "chunk", 0.8, 0.006)
	ch.bald_n += 1; ch.S.fear = min(100.0, ch.S.fear + 12.0); ch.S.cryT = 3.0; ch.kick(h.b, 2.0)
	if randf() < 0.35: ch.say("scared")
	if ch.bald_n == 10: main.msg("Plešatý Copper!"); ch.stats.bald = true; ch._speak("Moje srstička…", "pain", "")
	elif ch.bald_n < 10: main.msg("Stříhá srst (%d/10)" % ch.bald_n)

# ---------- pila (držet) ----------
var saw_snd := 0.0
func saw(pos: Vector2, dt: float) -> void:
	var h := _hit(pos)
	if h.is_empty(): return
	var ch = h.ch
	if ch.minced or ch.still: return
	saw_snd -= dt
	if saw_snd <= 0: saw_snd = 0.22; main.sfx("grinder", -6, 0.55); main.sfx("grind_flesh", -8, 0.8)
	main.spray(h.p, h.n + Vector3.UP * 0.5, 3, "blood", 2.2, 0.012)
	if randf() < dt * 6.0: main.spray(h.p, h.n, 2, "chunk", 1.6, 0.01)
	ch.S.pain = min(110.0, ch.S.pain + dt * 40.0); ch.S.fear = 100.0; ch.S.hitT = 0.2; ch.S.walkPause = 3.0
	ch.kick(h.b, dt * 30.0); main.shake = maxf(main.shake, 0.08)
	if randf() < dt * 1.5: ch.say("pain")
	var limb: String = ch.limb_of(h.b)
	var key: String = limb if limb != "" and limb != "head" else "torso"
	var tt: float = ch.get_meta("saw_" + key, 0.0) + dt; ch.set_meta("saw_" + key, tt)
	if randf() < dt * 4.0: ch.add_decal(h.b, h.p, h.n, "bleed_%d" % randi_range(0, 3), 0.06, 1.5)
	if key == "torso" and tt > 2.4:
		ch.set_meta("saw_torso", 0.0); ch.saw_half(); main.copper.stats.sawn = true; main._check_tasks()
	elif key != "torso" and tt > 1.2:
		ch.set_meta("saw_" + key, 0.0); ch.sever(ch.LIMB_ROOTS[key])

# ---------- klec ----------
var cage: Node3D
var cage_who: Node
func _toggle_cage(ch: Node) -> void:
	if cage:
		cage.queue_free(); cage = null
		if is_instance_valid(cage_who): cage_who.caged = false
		main.msg("Klec otevřená"); return
	if ch.S.dead or ch.minced: return
	if ch.S.ragdoll: ch.ragdoll_off()
	cage = Node3D.new(); main.add_child(cage)
	var c: Vector3 = ch.global_position; c.y = 0; cage.global_position = c
	var bar := _mat(Color("8d8fa3"), 0.25, 0.8)
	for i in 14:
		var a := TAU * i / 14.0
		_mesh(cage, _cyl(0.012, 1.25), bar, Vector3(cos(a) * 0.42, 0.625, sin(a) * 0.42))
	for y in [0.02, 0.62, 1.24]:
		var tm := TorusMesh.new(); tm.inner_radius = 0.405; tm.outer_radius = 0.435
		_mesh(cage, tm, bar, Vector3(0, y, 0))
	var top := _mesh(cage, _cyl(0.44, 0.03), bar, Vector3(0, 1.26, 0))
	top.scale = Vector3.ONE
	cage_who = ch; ch.caged = true; ch.cage_c = c
	ch.stats.caged = true
	main.sfx("hammer", -2, 1.6); main.msg("Zavřená v kleci!")
	ch._speak("Pusť mě ven!", "scared", "c_out")

# ---------- provaz ----------
var ropes_on: Array = []
func _toggle_rope(ch: Node) -> void:
	if ch.tied:
		ch.tied = false
		for r in ropes_on: if is_instance_valid(r): r.queue_free()
		ropes_on.clear(); main.msg("Rozvázaná"); return
	if ch.S.dead or ch.minced: return
	if ch.S.ragdoll: ch.ragdoll_off()
	ch.tied = true; ch.stats.tied = true
	var rm := _mat(Color("c9a464"), 0.9)
	for k in ["chest", "spine", "hips"]:
		if not ch.BN.has(k) or not ch.attach.has(ch.BN[k]): continue
		var tm := TorusMesh.new(); var r: float = ch.seg_rad.get(ch.BN[k], 0.1) * 1.18
		tm.inner_radius = r; tm.outer_radius = r + 0.022
		var mi := MeshInstance3D.new(); mi.mesh = tm; mi.material_override = rm
		ch.attach[ch.BN[k]].add_child(mi); ropes_on.append(mi)
	for k in ["legL", "legR"]:
		if not ch.BN.has(k) or not ch.attach.has(ch.BN[k]): continue
		var tm2 := TorusMesh.new(); var r2: float = ch.seg_rad.get(ch.BN[k], 0.05) * 1.3
		tm2.inner_radius = r2; tm2.outer_radius = r2 + 0.018
		var mi2 := MeshInstance3D.new(); mi2.mesh = tm2; mi2.material_override = rm
		ch.attach[ch.BN[k]].add_child(mi2); mi2.position.y = 0.08; ropes_on.append(mi2)
	main.sfx("grab", 0, 0.7); main.msg("Svázaná provazem!")
	ch._speak("Rozvaž mě, prosím!", "scared", "c_untie")

# ---------- mrazák ----------
var ice: MeshInstance3D
var ice_who: Node
func _start_freeze(ch: Node) -> void:
	if ice_who and is_instance_valid(ice_who) and ice_who.freeze > 0: return
	if ch.minced: return
	if ch.S.ragdoll: ch.ragdoll_off()
	ice_who = ch; ch.freeze = 0.01
	ice = MeshInstance3D.new(); ice.mesh = _box(Vector3(0.75, 1.25, 0.75))
	var im := _mat(Color(0.75, 0.9, 1.0, 0.0), 0.05); im.metallic_specular = 1.0; im.rim_enabled = true; im.rim = 0.6
	ice.material_override = im; main.add_child(ice)
	var p: Vector3 = ch.global_position; ice.global_position = Vector3(p.x, 0.62, p.z)
	main.sfx("splash", -6, 0.5); main.msg("Mrazák: pomalu zamrzá…")
	ch._speak("Brr… je mi zima…", "scared", "c_cold")

func _shatter(ch: Node) -> void:
	var cols := [Color("bfe0ff"), Color("e8f6ff"), Color("d4774a"), Color("e4b86f")]
	var c: Vector3 = ch.global_position
	for i in 34:
		var rb := RigidBody3D.new(); rb.collision_layer = main.COL_PIECE; rb.collision_mask = main.COL_FLOOR | main.COL_PIECE
		rb.set_meta("piece", true); rb.set_meta("name", "zmrzlý kousek"); rb.set_meta("hp", 1.0); rb.mass = 0.1
		var s := randf_range(0.04, 0.09)
		var m: StandardMaterial3D = _mat(cols[randi() % cols.size()] if randf() < 0.55 else cols[randi() % 2], 0.08); m.metallic_specular = 1.0
		_mesh(rb, _box(Vector3(s, s * randf_range(0.6, 1.4), s)), m, Vector3.ZERO, Vector3(randf(), randf(), randf()) * 3.0)
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3.ONE * s; cs.shape = bs; rb.add_child(cs)
		main.add_child(rb); rb.global_position = c + Vector3(randf_range(-0.2, 0.2), randf_range(0.1, 1.0), randf_range(-0.2, 0.2))
		rb.linear_velocity = Vector3(randf_range(-2.5, 2.5), randf_range(1.0, 3.5), randf_range(-2.5, 2.5))
		main.pieces.append(rb)
	ch.vanish(); ch.freeze = 0.0; ch.stats.shattered = true; main.copper.stats.shattered = true
	if is_instance_valid(ice): ice.queue_free()
	main.sfx("chop", 6, 1.6); main.sfx("pop", 4, 1.3); main.shake = 0.5; main._flash()
	main.msg("Roztříštěná na kousky ledu!"); main._check_tasks()

# ---------- lis ----------
var press_n: Node3D
func _start_press(ch: Node) -> void:
	if press_n or ch.minced or ch.still: return
	press_n = Node3D.new(); main.add_child(press_n)
	var c: Vector3 = ch.hips_pos() if ch.S.ragdoll else ch.global_position; c.y = 0; press_n.global_position = c
	var steel := _mat(Color("6f7385"), 0.3, 0.7); var red := _mat(Color("d43c3c"), 0.4, 0.3)
	_mesh(press_n, _box(Vector3(0.08, 2.4, 0.08)), steel, Vector3(-0.6, 1.2, 0)); _mesh(press_n, _box(Vector3(0.08, 2.4, 0.08)), steel, Vector3(0.6, 1.2, 0))
	_mesh(press_n, _box(Vector3(1.3, 0.12, 0.3)), steel, Vector3(0, 2.36, 0))
	var plate := Node3D.new(); press_n.add_child(plate); plate.position.y = 2.1
	_mesh(plate, _box(Vector3(1.1, 0.12, 0.9)), red, Vector3.ZERO); _mesh(plate, _cyl(0.06, 0.4), steel, Vector3(0, 0.25, 0))
	_mesh(press_n, _box(Vector3(1.3, 0.04, 1.0)), steel, Vector3(0, 0.02, 0))
	ch.S.walkPause = 6.0; ch._speak("Néé! Co to je?!", "scared", "n_help")
	main.sfx("grinder", -8, 0.35)
	var tw := create_tween(); tw.tween_interval(0.8); tw.tween_property(plate, "position:y", 0.1, 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func(): ch.flatten(); main.shake = 0.8; main._check_tasks())
	tw.tween_interval(1.2); tw.tween_property(plate, "position:y", 2.1, 1.0)
	tw.tween_interval(1.5); tw.tween_callback(func(): press_n.queue_free(); press_n = null)

# ---------- válec ----------
var roller_n: Node3D
func _start_roller(ch: Node) -> void:
	if roller_n or ch.minced or ch.still: return
	var c: Vector3 = ch.hips_pos() if ch.S.ragdoll else ch.global_position; c.y = 0
	roller_n = Node3D.new(); main.add_child(roller_n)
	var rl := _mesh(roller_n, _cyl(0.32, 1.5), _mat(Color("c79a62"), 0.7), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	_mesh(rl, _cyl(0.05, 2.1), _mat(Color("8a6238"), 0.6), Vector3.ZERO)
	roller_n.global_position = Vector3(c.x - 2.2, 0.32, c.z)
	ch.S.walkPause = 6.0; ch._speak("Ne! Ne! Ne!", "scared", "")
	main.sfx("thud", -4, 0.5)
	var tw := create_tween(); var done := [false]
	tw.tween_method(func(x: float):
		roller_n.global_position.x = x; rl.rotation.y = -x / 0.32
		if not done[0] and x >= c.x - 0.15:
			done[0] = true; ch.flatten(); main.shake = 0.6; main._check_tasks()
	, c.x - 2.2, c.x + 2.4, 2.4)
	tw.tween_callback(func(): roller_n.queue_free(); roller_n = null)

# ---------- mikrovlnka ----------
var micro: Node3D
var micro_who: Node
var micro_t := 0.0
var micro_light: OmniLight3D
func _start_micro(ch: Node) -> void:
	if micro or ch.minced or ch.S.dead: return
	if ch.S.ragdoll: ch.ragdoll_off()
	micro = Node3D.new(); main.add_child(micro)
	var c: Vector3 = ch.global_position; c.y = 0; micro.global_position = c
	micro.rotation.y = ch.rotation.y
	var w := _mat(Color("ececf3"), 0.35, 0.1); var dark := _mat(Color("3c3c4a"), 0.4)
	_mesh(micro, _box(Vector3(1.0, 0.06, 0.9)), w, Vector3(0, 0.03, 0)); _mesh(micro, _box(Vector3(1.0, 0.06, 0.9)), w, Vector3(0, 1.45, 0))
	_mesh(micro, _box(Vector3(0.06, 1.48, 0.9)), w, Vector3(-0.5, 0.74, 0)); _mesh(micro, _box(Vector3(0.06, 1.48, 0.9)), w, Vector3(0.5, 0.74, 0))
	_mesh(micro, _box(Vector3(1.0, 1.48, 0.06)), w, Vector3(0, 0.74, -0.45))
	_mesh(micro, _box(Vector3(1.0, 1.48, 0.03)), _mat(Color(0.2, 0.2, 0.25, 0.28), 0.05), Vector3(0, 0.74, 0.45))
	_mesh(micro, _box(Vector3(0.3, 1.48, 0.08)), dark, Vector3(0.66, 0.74, 0.42))
	_mesh(micro, _cyl(0.38, 0.02), _mat(Color(0.9, 0.95, 1.0, 0.5), 0.05), Vector3(0, 0.07, 0))
	micro_light = OmniLight3D.new(); micro_light.light_color = Color(1.0, 0.85, 0.45); micro_light.light_energy = 2.0; micro_light.omni_range = 1.2
	micro.add_child(micro_light); micro_light.position = Vector3(0, 1.2, 0)
	micro_who = ch; micro_t = 0.0; ch.stats.microwaved = true
	main.sfx("squeak", 0, 2.6); main.msg("Mikrovlnka: 1000 W…")
	ch._speak("Pálí to! Pusť mě ven!", "scared", "c_burn")

func _process_micro(dt: float) -> void:
	if not micro or not is_instance_valid(micro_who): return
	var ch = micro_who
	micro_t += dt
	if ch.S.dead:
		if micro_t > 0.0 and not micro.has_meta("end"):
			micro.set_meta("end", true); main.sfx("squeak", 2, 3.0); micro_light.light_energy = 0.0
			var tw := create_tween(); tw.tween_interval(3.0); tw.tween_callback(func(): micro.queue_free(); micro = null)
		return
	ch.S.walkPause = 1.0
	var c: Vector3 = micro.global_position
	ch.global_position = ch.global_position.lerp(Vector3(c.x, ch.global_position.y, c.z), 0.2)
	ch.rotation.y += dt * 0.9
	micro_light.light_energy = 2.0 + sin(micro_t * 9.0) * 0.4
	if int(micro_t * 4.0) != int((micro_t - dt) * 4.0): main.sfx("zap", -22, 0.4)
	_beg(ch, dt)
	if micro_t > 1.5:
		ch.pump(ch.BN.spine, ch.bone_xf(ch.BN.spine).origin, dt * 1.6)
		if micro_t > 3.0 and not ch.is_severed(ch.BN.head): ch.pump(ch.BN.head, ch.bone_xf(ch.BN.head).origin, dt * 1.2)
		if randf() < dt * 3.0: main.spray(ch.bone_xf(ch.BN.chest).origin, Vector3.UP, 2, "smoke", 0.3, 0.03)
	if micro_t > 4.0 and (ch.belly_cuts > 0 or ch.guts_out > 0) and not ch.S.dead:
		ch.S.dead = true; ch.ragdoll_on(); main.msg("Vybuchla v mikrovlnce!")

# ---------- pes ----------
var dog: Node3D
var dog_legs: Array = []
var dog_head: Node3D
var dog_t := 0.0
var dog_bite := 0.0
var dog_meal: RigidBody3D
var dog_ate := 0
func _toggle_dog() -> void:
	if dog:
		dog.queue_free(); dog = null; main.msg("Pes pryč"); return
	dog = Node3D.new(); main.add_child(dog); dog_legs.clear(); dog_ate = 0
	var fur := _mat(Color("8a5a2b"), 0.8); var dk := _mat(Color("4a2c14"), 0.8); var blk := _mat(Color("111111"), 0.3)
	var body := _mesh(dog, CapsuleMesh.new(), fur, Vector3(0, 0.36, 0), Vector3(PI / 2, 0, 0)); (body.mesh as CapsuleMesh).radius = 0.14; (body.mesh as CapsuleMesh).height = 0.62
	dog_head = Node3D.new(); dog.add_child(dog_head); dog_head.position = Vector3(0, 0.5, 0.33)
	var hs := SphereMesh.new(); hs.radius = 0.12; hs.height = 0.22; _mesh(dog_head, hs, fur, Vector3.ZERO)
	var sn := SphereMesh.new(); sn.radius = 0.065; sn.height = 0.1; _mesh(dog_head, sn, fur, Vector3(0, -0.03, 0.11))
	var ns := SphereMesh.new(); ns.radius = 0.022; ns.height = 0.04; _mesh(dog_head, ns, blk, Vector3(0, -0.01, 0.175))
	var ey := SphereMesh.new(); ey.radius = 0.018; ey.height = 0.036
	_mesh(dog_head, ey, blk, Vector3(-0.05, 0.04, 0.095)); _mesh(dog_head, ey, blk, Vector3(0.05, 0.04, 0.095))
	var er := _box(Vector3(0.05, 0.13, 0.03)); _mesh(dog_head, er, dk, Vector3(-0.1, 0.02, 0), Vector3(0, 0, 0.4)); _mesh(dog_head, er, dk, Vector3(0.1, 0.02, 0), Vector3(0, 0, -0.4))
	var tl := _mesh(dog, _cyl(0.025, 0.22), fur, Vector3(0, 0.48, -0.36), Vector3(-0.8, 0, 0)); tl.name = "tail"
	for p in [Vector3(-0.08, 0, 0.2), Vector3(0.08, 0, 0.2), Vector3(-0.08, 0, -0.2), Vector3(0.08, 0, -0.2)]:
		var lg := Node3D.new(); dog.add_child(lg); lg.position = p + Vector3(0, 0.3, 0)
		_mesh(lg, _cyl(0.035, 0.3), fur, Vector3(0, -0.15, 0)); dog_legs.append(lg)
	dog.global_position = Vector3(-2.4, 0, 2.2)
	main.sfx("squeak", 0, 0.5); main.msg("Pes: hledá Coppera…")

func _process_dog(dt: float) -> void:
	if not dog: return
	dog_t += dt
	var ch = main.copper
	var tgt: Vector3
	if dog_meal and is_instance_valid(dog_meal):
		tgt = dog_meal.global_position
	elif is_instance_valid(ch) and not ch.minced:
		tgt = ch.hips_pos() if ch.S.ragdoll else ch.global_position
	else:
		tgt = Vector3(sin(dog_t * 0.4) * 1.5, 0, cos(dog_t * 0.3) * 1.5)
	var to := Vector3(tgt.x - dog.global_position.x, 0, tgt.z - dog.global_position.z)
	var d := to.length()
	var moving := d > 0.42
	if moving: dog.global_position += to.normalized() * min(d, 1.5 * dt)
	if d > 0.05: dog.rotation.y = lerp_angle(dog.rotation.y, atan2(to.x, to.z), 0.2)
	for i in dog_legs.size(): dog_legs[i].rotation.x = (0.6 * sin(dog_t * 14.0 + (PI if i % 3 == 0 else 0.0))) if moving else 0.0
	var tl: Node3D = dog.get_node_or_null("tail")
	if tl: tl.rotation.z = 0.6 * sin(dog_t * 18.0)
	dog_head.rotation.x = 0.0
	if moving: return
	# kouše / žere
	dog_bite -= dt
	dog_head.rotation.x = 0.35 + 0.25 * absf(sin(dog_t * 14.0))
	if dog_bite > 0: return
	dog_bite = 0.8
	if dog_meal and is_instance_valid(dog_meal):
		var n: int = dog_meal.get_meta("dog_bites", 0) + 1; dog_meal.set_meta("dog_bites", n)
		main.sfx("nom", 0, 0.6); main.sfx("squish", -4, 0.7); main.spray(dog_meal.global_position, Vector3.UP, 6, "blood", 1.0, 0.01)
		if n >= 3: main.pieces.erase(dog_meal); main._vanish(dog_meal); dog_meal = null; dog_ate += 1; ch.stats.dog_ate = true; main._check_tasks()
		return
	if not is_instance_valid(ch) or ch.minced: return
	var bones := []
	for k in ["legL", "legR", "armL", "armR", "tail", "earL", "earR", "head"]:
		if ch.BN.has(k) and not ch.is_severed(ch.BN[k]): bones.append(k)
	main.sfx("nom", 2, 0.5); main.sfx("punch", -4, 0.6)
	if bones.is_empty() or (ch.S.dead and bones.size() <= 1):
		main.msg("Pes ho sežral celého…"); ch.vanish(); main.spray(ch.global_position + Vector3.UP * 0.3, Vector3.UP, 50, "blood", 2.5, 0.02)
		for i in 5: main.puddle(ch.global_position + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)), "blood", 0.3)
		ch.stats.dog_ate = true; main._check_tasks(); return
	var k: String = bones[randi() % bones.size()]
	if k == "head" and bones.size() > 1: k = bones[0]
	var b: int = ch.BN[k]
	var pt: Vector3 = ch.bone_xf(b).origin
	var dir: Vector3 = (pt - dog_head.global_position).normalized()
	var old: String = main.tool; main.tool = "knife"
	ch.hit(b, pt, -dir, dir, "knife", 0.7)
	main.tool = old
	main.spray(pt, -dir + Vector3.UP * 0.4, 12, "blood", 1.8, 0.012)
	var bt: int = ch.get_meta("dog_" + k, 0) + 1; ch.set_meta("dog_" + k, bt)
	if bt >= 3:
		var n0: int = main.pieces.size()
		ch.sever(ch.LIMB_ROOTS[k] if ch.LIMB_ROOTS.has(k) else b)
		if main.pieces.size() > n0: dog_meal = main.pieces[main.pieces.size() - 1]
		if not ch.S.dead and randf() < 0.5: ch._speak("Néé! Pomoc!", "pain", "n_help")
	elif not ch.S.dead and randf() < 0.5: ch.say("pain")
	if not ch.S.dead: ch.S.walkPause = 2.0

# =====================================================================
func _physics_process(dt: float) -> void:
	for ch in [main.copper] + main.clones:
		if not is_instance_valid(ch): continue
		if ch.caged:
			if ch.S.dead and ch.S.ragdoll: pass
			elif not ch.S.ragdoll:
				var off: Vector3 = ch.global_position - ch.cage_c; off.y = 0
				if off.length() > 0.28: ch.global_position = ch.cage_c + off.normalized() * 0.28 + Vector3(0, ch.global_position.y, 0)
			_beg(ch, dt)
		if ch.has_meta("guillo"):
			ch.S.walkPause = 99.0; ch.chase_on = false
		if ch.has_meta("surgery"): _surg_hold(ch)
		if ch.tied:
			ch.S.walkPause = 1.0
			_beg(ch, dt)
		if ch.freeze > 0 and ch.freeze < 1.0 and ch == ice_who:
			ch.freeze = min(1.0, ch.freeze + dt / 9.0)
			ch._msp("freeze_amt", ch.freeze)
			ch.S.walkPause = 1.0; ch.S.fear = min(100.0, ch.S.fear + dt * 8.0)
			if is_instance_valid(ice): (ice.material_override as StandardMaterial3D).albedo_color.a = 0.08 + 0.5 * ch.freeze
			if ch.freeze < 0.85: _beg(ch, dt)
			if ch.freeze >= 1.0:
				ch.S.dead = true; ch.still = true; ch.stats.frozen = true
				main.msg("Zmrzl na kost! Rozbij ho kladivem"); main.sfx("pop", -4, 2.2); main._check_tasks()
	_process_micro(dt)
	_process_dog(dt)

# ---------- gilotina ----------
var guil: Node3D
var gpos := Vector3.ZERO; var gyaw := 0.0; var gwho: Node = null
func _guillo_hold(ch: Node) -> void:
	ch.global_position = gpos; ch.rotation.y = gyaw
	ch.model.rotation = Vector3(PI / 2, 0, 0); ch.sleep_y = 0.47; ch.kneel = 0.0
	ch.S.walkPause = 99.0; ch.chase_on = false
func _start_guillotine(ch: Node) -> void:
	if guil or ch.S.dead or ch.still or ch.minced or ch.is_severed(ch.BN.head): return
	if ch.S.ragdoll: ch.ragdoll_off()
	if ch.caged or ch.tied or ch.freeze > 0 or ch.sleeping: return
	var cp: Vector3 = main.cam.global_position
	gpos = Vector3(ch.global_position.x, 0, ch.global_position.z)
	gyaw = atan2(cp.x - gpos.x, cp.z - gpos.z)
	# posuň ji dozadu, ať je hlava tam, kde stála
	gpos -= Vector3(sin(gyaw), 0, cos(gyaw)) * 0.55
	gwho = ch; ch.set_meta("guillo", true); _guillo_hold(ch); main.cam_dist = maxf(main.cam_dist, 3.2)
	ch._speak("Co to je?! Pusť mě odsud!", "scared", "c_guillo")
	main.male("guillotine", true)
	guil = Node3D.new(); main.add_child(guil)
	var wood := _mat(Color("7a4a26"), 0.8); var steel := _mat(Color("c9ced8"), 0.15, 0.9); var dark := _mat(Color("4a2c16"), 0.8)
	get_tree().create_timer(0.15).timeout.connect(func():
		if not is_instance_valid(ch) or ch.S.dead or guil == null: return
		var hp: Vector3 = ch.bone_xf(ch.BN.head).origin
		var bs := Basis(Vector3.UP, gyaw)
		var fw: Vector3 = bs.z
		var nk: float = hp.y
		guil.global_transform = Transform3D(bs, Vector3(hp.x, 0, hp.z) - fw * 0.03)
		# lavice pod tělem
		var blen: float = (Vector3(hp.x, 0, hp.z) - gpos).length() + 0.1
		_mesh(guil, _box(Vector3(0.42, 0.06, blen)), wood, Vector3(0, nk - 0.13, -blen / 2 - 0.05))
		for z in [-0.15, -blen + 0.05]:
			_mesh(guil, _box(Vector3(0.36, nk - 0.16, 0.06)), dark, Vector3(0, (nk - 0.16) / 2, z))
		var top := nk + 1.1
		_mesh(guil, _box(Vector3(0.09, top, 0.09)), wood, Vector3(-0.34, top / 2, 0)); _mesh(guil, _box(Vector3(0.09, top, 0.09)), wood, Vector3(0.34, top / 2, 0))
		_mesh(guil, _box(Vector3(0.8, 0.1, 0.12)), wood, Vector3(0, top, 0))
		_mesh(guil, _box(Vector3(0.6, 0.08, 0.1)), dark, Vector3(0, nk - 0.1, 0))
		var lun := _mesh(guil, _box(Vector3(0.6, 0.08, 0.1)), dark, Vector3(0, nk + 0.5, 0))
		var blade := Node3D.new(); guil.add_child(blade); blade.position.y = top - 0.22
		var bl := _mesh(blade, _box(Vector3(0.6, 0.26, 0.02)), steel, Vector3.ZERO); bl.rotation.z = 0.18
		_mesh(blade, _box(Vector3(0.6, 0.12, 0.05)), wood, Vector3(0, 0.17, 0))
		main.sfx("thud", -2, 0.7)
		var tw := create_tween()
		tw.tween_property(lun, "position:y", nk + 0.1, 0.3)
		tw.tween_interval(1.6)
		tw.tween_callback(func(): if is_instance_valid(ch) and not ch.S.dead: ch._speak("Prosím, nechci tam strkat hlavu…", "scared", "c_nohead"))
		tw.tween_interval(2.2)
		tw.tween_property(blade, "position:y", nk + 0.03, 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(func():
			if not is_instance_valid(ch): return
			main.sfx("chop", 6, 0.8); main.shake = 0.7
			if not ch.is_severed(ch.BN.head) and not ch.S.dead:
				var np: Vector3 = ch.bone_xf(ch.BN.head).origin
				ch.sever(ch.BN.head); ch.stats.guillotined = true
				main.slowmo(1.2, 0.3)
				for i in 10: get_tree().create_timer(i * 0.18).timeout.connect(func(): main.spray(np - fw * 0.05, -fw * 0.6 + Vector3.UP * 0.4 + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.4, 14, "blood", 2.4, 0.016))
				main.puddle(Vector3(np.x, 0, np.z), "blood", 0.55)
				main.msg("Gilotina! Hlava je dole…")
			ch.remove_meta("guillo")
			main._check_tasks())
		tw.tween_interval(5.0)
		tw.tween_callback(func(): if guil: guil.queue_free(); guil = null)
	)

# ---------- natahování ----------
var st := {}
var st_say := 0.0
func stretch(pos: Vector2, dt: float) -> void:
	if st.is_empty():
		# nejbližší končetina na obrazovce (konec ruky/nohy/ucha/ocásku nebo hlava)
		var best := 110.0; var ch = null; var root := -1
		for cc in [main.copper] + main.clones:
			if not is_instance_valid(cc) or cc.S.dead or cc.still or cc.minced: continue
			for k in cc.LIMB_ROOTS:
				var r0: int = cc.LIMB_ROOTS[k]
				if cc.is_severed(r0): continue
				for b in cc.sk.get_bone_count():
					if not cc.in_subtree(b, r0): continue
					var wp: Vector3 = cc.bone_xf(b).origin
					if main.cam.is_position_behind(wp): continue
					var d: float = main.cam.unproject_position(wp).distance_to(pos)
					if d < best: best = d; ch = cc; root = r0
		if ch == null: return
		if ch.is_severed(root): return
		if ch.S.ragdoll: ch.ragdoll_off()
		st = {ch = ch, root = root, p0 = pos, s = 1.0}
		ch.S.walkPause = 99.0; st_say = 0.4
		main.sfx("grab"); main.male("stretch")
		return
	var c = st.ch
	if not is_instance_valid(c) or c.S.dead or c.is_severed(st.root): st.clear(); return
	var want: float = 1.0 + pos.distance_to(st.p0) / 240.0
	st.s = lerpf(st.s, want, minf(1.0, dt * 8.0))
	var s: float = st.s
	var th: float = 1.0 / sqrt(s)
	c.sk.set_bone_pose_scale(st.root, Vector3(th, s, th))
	c.S.walkPause = 99.0; c.S.fear = 100.0
	c.S.pain = clampf((s - 1.0) * 110.0, 0.0, 100.0)
	if s > 1.25: c.S.hitT = 0.15; c.S.cryT = maxf(c.S.cryT, 2.0)
	st_say -= dt
	if st_say <= 0 and s > 1.2:
		st_say = 2.2
		if s < 1.6: c._speak("Au! To bolí!", "pain", "c_ouch")
		elif s < 2.0: c._speak("Přestaň tahat!", "pain", "c_stoppull")
		else: c._speak("Ááá! Utrhneš mi to!", "pain", "c_tearing")
		main.sfx("squeak", -6, 0.8 + s * 0.2)
	if s > 2.3:
		c.sk.set_bone_pose_scale(st.root, Vector3.ONE)
		var jp: Vector3 = c.bone_xf(st.root).origin
		var n0: int = main.pieces.size()
		c.sever(st.root); c.stats.torn = true
		main.sfx("squish", 6, 0.7)
		main.spray(jp, (jp - c.hips_pos()).normalized(), 30, "blood", 2.2, 0.016)
		var dir: Vector3 = main.cam.project_ray_normal(pos) - main.cam.project_ray_normal(st.p0)
		for i in range(n0, main.pieces.size()):
			var pc: RigidBody3D = main.pieces[i]
			if is_instance_valid(pc): pc.linear_velocity = dir.normalized() * 4.0 + Vector3.UP * 1.5
		var ch = c
		get_tree().create_timer(0.7).timeout.connect(func(): main.male("torn", true))
		get_tree().create_timer(3.0).timeout.connect(func(): if is_instance_valid(ch) and not ch.S.dead: ch._speak("Utrhls mi to…", "pain", "c_torn"))
		main.msg("Utrženo!"); main._check_tasks()
		c.S.walkPause = 2.0; st.clear()

func stretch_end() -> void:
	if st.is_empty(): return
	var c = st.ch; var root: int = st.root; var s: float = st.s
	st.clear()
	if not is_instance_valid(c): return
	c.S.walkPause = 1.5
	if c.is_severed(root): return
	var tw := create_tween()
	tw.tween_method(func(x: float):
		if is_instance_valid(c) and not c.is_severed(root):
			var th := 1.0 / sqrt(x); c.sk.set_bone_pose_scale(root, Vector3(th, x, th))
	, s, 1.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if s > 1.4: main.sfx("squish", -6, 1.5)

# ---------- strojek na vlasy ----------
var clip_t := 0.0; var clip_snd := 0.0; var clip_say := 0.0
func clip(pos: Vector2, dt: float) -> void:
	clip_snd -= dt
	if clip_snd <= 0: clip_snd = 0.22; main.sfx("grinder", -16, 3.2)
	var h := _hit(pos)
	if h.is_empty(): return
	var ch = h.ch
	if ch.minced or ch.still: return
	clip_t -= dt
	if clip_t > 0: return
	clip_t = 0.04
	if ch.shave_at(h.b, h.p):
		main.spray(h.p, h.n + Vector3.DOWN * 0.3, 6, "fur", 0.7, 0.012)
		if not ch.S.dead:
			ch.S.fear = minf(100.0, ch.S.fear + 3.0); ch.S.walkPause = maxf(ch.S.walkPause, 1.5)
			clip_say -= 1.0
			if clip_say <= 0:
				clip_say = 9.0
				var L := [["Moje srstička!", "scared0"], ["Ne! Nestříhej mě!", "n_help"], ["Prosím, nech mi srst…", "scared0"]]
				var pk: Array = L[randi() % L.size()]; ch._speak(pk[0], "scared", pk[1])
		var pct := mini(100, int(ch.shave.size() * 100.0 / ch.SHAVE_FULL))
		if pct < 100: main.msg("Holení: %d %%" % pct)

# ---------- operace (sklep) ----------
const TABLE := Vector3(0.7, 0, -1.3)
const TABLE_H := 0.82
var surg: Node = null
var surg_n := 0
var surg_cut := Vector2.ZERO
var flick := []
func _surg_hold(ch: Node) -> void:
	if ch.S.ragdoll: ch.ragdoll_off()
	ch.global_position = TABLE + Vector3(0.15, 0, 0); ch.rotation.y = -PI / 2
	ch.model.rotation = Vector3(-PI / 2, 0, 0); ch.sleep_y = (TABLE_H + 0.13) if ch.FOOT < 0.1 else (TABLE_H - 0.53); ch.kneel = 0.0
	ch.S.walkPause = 99.0; ch.chase_on = false
func _start_surgery(ch: Node) -> void:
	if main.room != 2: main.msg("Operační stůl je ve sklepě (Menu → Místnost: Sklep)"); return
	if surg or ch.minced or ch.still or ch.S.dead: return
	if ch.S.ragdoll: ch.ragdoll_off()
	if ch.caged or ch.tied or ch.freeze > 0 or ch.sleeping or ch.has_meta("guillo"): return
	surg = ch; surg_n = 0; ch.set_meta("surgery", true); _surg_hold(ch)
	ch.S.fear = 100.0; ch.S.cryT = 10.0
	get_tree().create_timer(3.2).timeout.connect(func(): if is_instance_valid(ch) and not ch.S.dead: ch.say("surgpre", true))
	main.male("surgery", true); surg_t = 6.0; surg_open = false
	main.cam_target = TABLE + Vector3(-0.1, TABLE_H + 0.1, 0); main.cam_dist = 1.5; main.cam_pitch = -0.7; main.cam_yaw = 0.0; scal_n = 0
	main._set_tool("scalpel")
	main.msg("Je přivázaná. Skalpelem jí veď řez přes bříško")
# ---------- igelitový sáček (dušení) ----------
var bag: MeshInstance3D
var bag_who: Node
var bag_t := 0.0
var bag_say := 0.0
func _toggle_bag(ch: Node) -> void:
	if bag and is_instance_valid(bag):
		bag.queue_free(); bag = null
		if is_instance_valid(bag_who):
			bag_who.set_meta("bagged", false); bag_who.S.faintT = minf(bag_who.S.faintT, 2.0)
			if not bag_who.S.dead:
				main.msg("Sáček pryč – lapá po dechu")
				bag_who._speak("Děkuju… já… nemohl jsem dýchat…", "pain", "bag_off"); bag_who.S.cryT = 8.0
		bag_who = null; return
	if ch == null or ch.S.dead or ch.minced or ch.is_severed(ch.BN.head) or not ch.attach.has(ch.BN.head): return
	bag_who = ch; bag_t = 0.0; bag_say = 0.5; ch.set_meta("bagged", true)
	var r: float = ch.seg_rad.get(ch.BN.head, 0.14) * 1.3
	var sm := SphereMesh.new(); sm.radius = r; sm.height = r * 2.4
	var m := StandardMaterial3D.new(); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.92, 0.95, 1.0, 0.38); m.roughness = 0.08; m.metallic_specular = 1.0; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	bag = MeshInstance3D.new(); bag.mesh = sm; bag.material_override = m
	ch.attach[ch.BN.head].add_child(bag); bag.position = Vector3(0, r * 0.75, 0)
	main.sfx("grab", 0, 1.4); main.msg("Igelitový sáček přes hlavu!")
	ch.S.fear = 100.0

func _bag_tick(dt: float) -> void:
	if not bag or not is_instance_valid(bag) or not is_instance_valid(bag_who): return
	var ch = bag_who
	if ch.S.dead: return
	bag_t += dt
	var br := 1.0 - 0.12 * absf(sin(bag_t * (5.0 if bag_t < 8.0 else 2.0)))
	bag.scale = Vector3(br, 1.0 - (1.0 - br) * 0.5, br)
	ch.S.fear = 100.0; ch.S.cryT = maxf(ch.S.cryT, 1.0); ch.S.pain = minf(100.0, ch.S.pain + dt * 6.0)
	bag_say -= dt
	if bag_say <= 0 and bag_t < 11.0:
		bag_say = randf_range(2.8, 4.0)
		var i := randi() % 3
		ch._speak(ch.LINES_COPPER.bag_m[i], "scared", "bag_m%d" % i)
		if ch._vplayer: ch._vplayer.pitch_scale *= 0.92
	if bag_t > 10.0 and ch.S.faintT <= 0 and bag_t < 10.2: ch.S.faintT = 99.0; main.msg("Ztrácí vědomí…")
	if bag_t > 16.0:
		ch.S.dead = true; ch.ragdoll_on(); main.msg("Udusil se…")

func _process(_dt: float) -> void:
	_bag_tick(_dt)
	if gwho and is_instance_valid(gwho) and gwho.has_meta("guillo") and not gwho.S.ragdoll: _guillo_hold(gwho)
	if surg and is_instance_valid(surg) and surg.has_meta("surgery"): _surg_hold(surg); _surg_tick(surg, _dt)
	for l in get_tree().get_nodes_in_group("flicker"):
		var base: float = l.get_meta("e")
		l.light_energy = base * (0.15 if randf() < 0.04 else (0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.013)))
var scal_t := 0.0
var scal_n := 0
func scalpel(pos: Vector2, dt: float, knife := false) -> void:
	var h := _hit(pos)
	if h.is_empty(): return
	var ch = h.ch
	if ch.minced: return
	var torso: bool = h.b in [ch.BN.hips, ch.BN.spine, ch.BN.chest]
	if not torso and not knife: return
	if not torso:
		# nůž: řez kdekoliv tažením prstu
		scal_t -= dt
		if scal_t > 0 or pos.distance_to(surg_cut) < 18.0: return
		scal_t = 0.1; surg_cut = pos
		ch.hit(h.b, h.p, h.n, h.dir, "knife", 0.45); main.sfx("slash", -6, 1.3); _surg_react(ch)
		return
	scal_t -= dt
	if scal_t > 0 or pos.distance_to(surg_cut) < 14.0: return
	scal_t = 0.09; surg_cut = pos
	var n0: int = main.pieces.size(); var g0: int = ch.guts_out
	ch.hit(h.b, h.p, h.n, h.dir, "knife", 0.35)
	main.sfx("slash", -8, 1.6)
	_surg_react(ch)
	scal_n += 1
	if scal_n % 3 == 0: ch._belly_cut(h.p, h.n, 1)
	if scal_n == 2: main._male_play("m39")
	if ch.guts_out > g0 and ch.has_meta("surgery"):
		# orgány zůstanou v bříšku – vytahuje se rukou
		var cav: Vector3 = ch.bone_xf(ch.BN.spine if ch.guts_out > 1 else ch.BN.hips).origin + Vector3.UP * 0.1
		var i := 0
		for k in range(n0, main.pieces.size()):
			var rb: RigidBody3D = main.pieces[k]
			if not is_instance_valid(rb) or not rb.has_meta("organ"): continue
			rb.freeze = true; rb.linear_velocity = Vector3.ZERO
			rb.global_position = cav + Vector3((i % 2) * 0.08 - 0.04, 0.0, (i / 2) * 0.07 - 0.04); rb.set_meta("in_body", ch); i += 1
		main.msg("Bříško je otevřené – vytahuj vnitřnosti rukou!")
		if not surg_open:
			surg_open = true
			get_tree().create_timer(0.8).timeout.connect(func(): main._male_play("m40"))
			get_tree().create_timer(3.4).timeout.connect(func(): if is_instance_valid(ch) and not ch.S.dead: ch._speak("Vidím… vidím svoje střívka…", "pain", "c_s2"))
			_cavity(ch)
		get_tree().create_timer(0.6).timeout.connect(func(): main._set_tool("grab"))
func organ_out(rb: RigidBody3D) -> void:
	var ch = rb.get_meta("in_body"); rb.remove_meta("in_body"); rb.freeze = false
	main.spray(rb.global_position, Vector3.UP, 16, "blood", 1.4, 0.014); main.sfx("squish", 2, 0.8)
	if not is_instance_valid(ch): return
	surg_n += 1
	if surg_n >= 3: ch.stats.surgeon = true; main._check_tasks()
	var kind: String = rb.get_meta("organ")
	if ch.S.dead: return
	ch.S.pain = 100.0; ch.S.hitT = 0.6; ch.S.cryT = 9.0
	if kind == "heart":
		ch._speak("…", "dying", ""); ch.S.dead = true; main.msg("Vyndal jsi jí srdíčko…")
		return
	var L := [["Ááá! To je moje…", "c_tearing"], ["Bolí to… tolik to bolí…", "c_s3"], ["Prosím, už ne!", "pain0"], ["Vrať mi to…", "c_torn"]]
	var pk: Array = L[randi() % L.size()]; ch._speak(pk[0], "pain", pk[1])
	get_tree().create_timer(1.6).timeout.connect(func(): main.male("organ", true))
	if surg_n == 3: get_tree().create_timer(5.0).timeout.connect(func(): if is_instance_valid(ch) and not ch.S.dead: ch._speak("Nech mi aspoň srdíčko… prosím…", "pain", "c_s4"))

var react_t := 0.0
# při bolestivém zákroku: kňučí (popotahování) a občas k nám mluví
func _surg_react(ch: Node) -> void:
	if ch.S.dead: return
	ch.S.cryT = maxf(ch.S.cryT, 6.0); ch.S.fear = 100.0
	var now := Time.get_ticks_msec() / 1000.0
	if now < react_t: return
	react_t = now + randf_range(2.2, 3.6)
	if now < ch.talk_until: return
	if randf() < 0.45: ch.play_snd(["snd_sniff0", "snd_sniff1", "snd_cry1", "snd_cry3"][randi() % 4], 0.0)
	elif ch.has_meta("surgery") and randf() < 0.75: ch.say("surg", true)
	else: ch.pain_sound()
var surg_t := 0.0; var surg_open := false; var drip_t := 0.0
func _surg_tick(ch: Node, dt: float) -> void:
	# krev stéká ze stolu, louže roste
	if ch.belly_cuts > 0 or ch.guts_out > 0 or ch.wounds.size() > 0:
		drip_t -= dt
		if drip_t <= 0:
			drip_t = 0.35
			var e := TABLE + Vector3(randf_range(-0.5, 0.5), TABLE_H - 0.01, 0.32 * (1 if randf() < 0.5 else -1))
			main.spray(e, Vector3.DOWN, 2, "blood", 0.4, 0.012)
			if randf() < 0.12: main.puddle(Vector3(e.x, 0, e.z * 1.15 + TABLE.z * 0.0), "blood", randf_range(0.15, 0.35))
	if ch.S.dead: return
	surg_t -= dt
	if surg_t <= 0:
		surg_t = randf_range(7.0, 11.0)
		if not surg_open:
			if randf() < 0.5: ch.say("surgpre", true)
			else: main._male_play("m42")
		else:
			if randf() < 0.6: ch.say("surg", true)
			else:
				var L := [["Bolí to… tolik to bolí…", "c_s3"], ["Vidím… vidím svoje střívka…", "c_s2"]]
				var pk: Array = L[randi() % L.size()]; ch._speak(pk[0], "pain", pk[1])
		ch.S.cryT = 8.0
func _cavity(ch: Node) -> void:
	var o: int = ch.BN.hips
	if not ch.attach.has(o): return
	var p: Vector3 = ch.bone_xf(ch.BN.spine).origin.lerp(ch.bone_xf(o).origin, 0.4) + Vector3.UP * 0.12
	var dark := _mat(Color("3a0006"), 0.2); var wet := _mat(Color("b0101c"), 0.15)
	var cav := Node3D.new(); ch.attach[o].add_child(cav); cav.global_position = p
	var m1 := _mesh(cav, SphereMesh.new(), dark, Vector3.ZERO); m1.scale = Vector3(0.11, 0.02, 0.17); m1.global_rotation = Vector3.ZERO
	for sx in [-1.0, 1.0]:   # odchlípnuté kůže
		var fl := _mesh(cav, _box(Vector3(0.035, 0.01, 0.15)), wet, Vector3(0.065 * sx, 0.012, 0)); fl.global_rotation = Vector3(0, 0, -0.5 * sx)
