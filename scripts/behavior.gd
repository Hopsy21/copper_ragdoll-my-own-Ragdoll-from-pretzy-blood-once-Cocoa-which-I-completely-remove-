extends Node
# Chování Copper: hlad a žízeň, spánek v posteli, prosení na kolenou
var main
var BED := Vector3(-2.35, 0, -2.05)
var has_bed := true
var spot := Vector3.ZERO
const WEAPONS := ["pistol", "shotgun", "akm", "rocket", "knife", "axe", "saw", "grinder", "hammer", "scissors", "dynamite"]
var bed: StaticBody3D
var zzz: Label3D
var talk_t := 6.0
var beg_t := 0.0

func _ready() -> void:
	has_bed = main.room == 0
	if has_bed: _build_bed()
	else:
		zzz = Label3D.new(); zzz.text = "Z z z"; zzz.font_size = 64; zzz.modulate = Color("8f7cff"); zzz.outline_size = 12
		zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED; zzz.visible = false; main.add_child(zzz)

func _mat(c: Color, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; return m

func _box(parent: Node3D, s: Vector3, p: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = s; mi.mesh = b; mi.material_override = m; mi.position = p; parent.add_child(mi)

func _build_bed() -> void:
	bed = StaticBody3D.new(); bed.collision_layer = 64; bed.collision_mask = 0; bed.set_meta("bed", true)
	main.add_child(bed); bed.position = BED
	var RM := preload("res://scripts/remaster.gd"); var bm := Node3D.new(); bm.scale = Vector3(0.88, 0.88, 0.8); bed.add_child(bm)
	RM._bed(bm, Vector3.ZERO, RM.tmat("planks", Vector3.ONE * 1.2, Color("e0b98a"), 0.6, true), RM.mat(Color("5a3822"), 0.8))
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(0.9, 0.7, 1.45); cs.shape = bs; cs.position.y = 0.35; bed.add_child(cs)
	zzz = Label3D.new(); zzz.text = "Z z z"; zzz.font_size = 64; zzz.modulate = Color("8f7cff"); zzz.outline_size = 12
	zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED; zzz.visible = false; main.add_child(zzz)

# ťuknutí na postel pošle Copper spát
func tap_bed(pos: Vector2) -> bool:
	var from: Vector3 = main.cam.project_ray_origin(pos); var dir: Vector3 = main.cam.project_ray_normal(pos)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 20.0, 64 | main.COL_HIT | main.COL_RAG)
	var r: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	if not has_bed or r.is_empty() or not r.collider.has_meta("bed"): return false
	var c = main.copper
	if c.sleeping: wake(c, true); return true
	if c.S.dead or c.minced or c.still: return true
	c.set_meta("to_bed", true); c.tired = maxf(c.tired, 60.0)
	main.msg("Copper jde spát…"); c._speak("Jsem ospalá…", "idle", "c_sleepy")
	return true

func lie_down(c: Node) -> void:
	spot = (BED + Vector3(0, 0, 0.42)) if has_bed else Vector3(c.global_position.x, 0, c.global_position.z)
	c.sleeping = true; c.remove_meta("to_bed"); c.chase_on = false; c.tired = maxf(c.tired, 70.0)
	if c.S.ragdoll: c.ragdoll_off()
	c.stats.slept = true; main.msg("Spí… (ťukni na něj a vzbudíš ho)"); main._check_tasks()

func wake(c: Node, startled: bool) -> void:
	if not c.sleeping: return
	c.sleeping = false; c.sleep_y = 0.0; c.model.rotation.x = 0.0
	if has_bed: c.global_position = BED + Vector3(0.8, 0, 0.3)
	zzz.visible = false
	if startled:
		c.S.fear = minf(100.0, c.S.fear + 55.0); c.S.hitT = 0.4; c.S.cryT = 4.0; c.stats.woken = true
		c._speak("Áá! Co je?! Já spal!", "scared", "c_woke"); main._check_tasks()
	else:
		c._speak("Dobré ráno!", "idle", "c_morning")

func _physics_process(dt: float) -> void:
	var c = main.copper
	if not is_instance_valid(c): return
	if c.S.dead or c.minced or c.still:
		c.begging = false; c.kneel = 0.0
		if c.sleeping: c.sleeping = false; c.model.rotation.x = 0.0; c.sleep_y = 0.0; zzz.visible = false
		return
	# --- spánek ---
	if c.sleeping:
		c.S.walkPause = 1.0; c.chase_on = false
		c.global_position = spot; c.rotation.y = 0.0
		c.model.rotation.x = -PI / 2; c.sleep_y = 0.24 if has_bed else 0.1
		c.tired = maxf(0.0, c.tired - dt * 3.5)
		zzz.visible = true; zzz.global_position = spot + Vector3(0, (0.75 if has_bed else 0.45) + 0.08 * sin(c.t * 2.0), -0.85)
		zzz.modulate.a = 0.5 + 0.5 * absf(sin(c.t * 1.5))
		if c.tired <= 0.0: wake(c, false)
		return
	c.hunger = minf(100.0, c.hunger + dt * 0.4)
	c.thirst = minf(100.0, c.thirst + dt * 0.55)
	c.tired = minf(100.0, c.tired + dt * 0.3)
	if c.hunger >= 100.0: c.stats.starving = true
	# --- jde do postele ---
	if c.tired >= 95.0 and not c.has_meta("to_bed") and not c.caged and not c.tied: c.set_meta("to_bed", true); main.msg("Copper je unavený – jde spát")
	if c.has_meta("to_bed"):
		if c.caged or c.tied or c.S.ragdoll: return
		if not has_bed: lie_down(c); return
		var tgt: Vector3 = BED + Vector3(0.65, 0, 0.3)
		c.chase_on = true; c.chase = tgt
		if Vector2(c.global_position.x - tgt.x, c.global_position.z - tgt.z).length() < 0.4: lie_down(c)
		return
	# --- prosení na kolenou ---
	var want_beg: bool = main.tool in WEAPONS and c.rage_t <= 0 and not c.S.ragdoll and not c.caged and c.freeze <= 0 and not (main.fps and main.fps.active) and c.S.faintT <= 0
	c.kneel = move_toward(c.kneel, 1.0 if ((want_beg or c.cmd == "sit") and not c.has_meta("guillo")) else 0.0, dt * 1.7)
	if want_beg:
		if not c.begging: c.begging = true; beg_t = 0.4
		c.S.walkPause = 0.6
		var cp: Vector3 = main.cam.global_position - c.global_position
		c.rotation.y += wrapf(atan2(cp.x, cp.z) - c.rotation.y, -PI, PI) * minf(1.0, 4.0 * dt)
		beg_t -= dt
		if beg_t <= 0:
			beg_t = randf_range(4.0, 6.0); c.stats.begged = true
			var L: Array = [["Prosím, nedělej to…", "scared0"], ["Nechci umřít…", "c_beg0"], ["Prosím… budu hodný…", "c_beg1"], ["Polož to, prosím!", "c_beg2"], ["Néé! Pomoc!", "n_help"]]
			var l: Array = L[randi() % L.size()]
			c._speak(l[0], "scared", l[1]); c.S.fear = minf(100.0, c.S.fear + 15.0); c.S.cryT = 3.0
			main._check_tasks()
	else:
		c.begging = false
	# --- hlad a žízeň ---
	talk_t -= dt
	if talk_t <= 0 and not c.begging:
		talk_t = randf_range(10.0, 15.0)
		if c.thirst > 60 and c.thirst >= c.hunger: c._speak("Mám žízeň…", "idle", "c_thirsty")
		elif c.hunger > 60: c._speak("Mám hlad…", "idle", "c_hungry")
	if (c.hunger > 85 or c.thirst > 85) and c.rage_t <= 0 and c.get_meta("forced", 0.0) <= 0 and not c.caged and not c.tied and not c.S.ragdoll:
		if _has_mess():
			if not c.has_meta("starve_msg"): c.set_meta("starve_msg", true); main.msg("Hladový Copper sní cokoliv ze země…")
			main._rage_snack(c, dt, true)
		elif c.has_meta("starve_msg"): c.remove_meta("starve_msg"); c.chase_on = false

func _has_mess() -> bool:
	for rb in main.pieces:
		if is_instance_valid(rb) and rb != main.held_piece and not rb.has_meta("barrel"): return true
	for pd in main.puddles:
		if is_instance_valid(pd) and not pd.has_meta("drunk"): return true
	return false

func _process(_dt: float) -> void:
	var c = main.copper
	if is_instance_valid(c) and c.sleeping:
		c.global_position = spot; c.rotation.y = 0.0; c.model.rotation = Vector3(-PI / 2, 0, 0)
