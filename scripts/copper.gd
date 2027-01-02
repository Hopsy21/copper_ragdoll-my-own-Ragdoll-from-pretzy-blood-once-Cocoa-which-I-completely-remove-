extends Node3D
## Postava: výrazy, psychika, procedurální animace, ragdoll, rány, useknutí.
## Model: "Copper" od Shroomy (Sketchfab), CC-BY 4.0 – soukromé použití.

signal said(text: String)
signal event(name: String)

const COPPER := true                      # postava je Copper (převedený na vlastní kostru)
var FOOT := 0.552                         # posun, aby chodidla byla na y = 0
const L_CHAR := 2                         # vizuální vrstva postavy (pro decaly)
const COL_FLOOR := 1
const COL_RAG := 4
const COL_HIT := 8
const COL_PIECE := 16

var main: Node3D                          # odkaz na main.gd (částice, zvuky…)
var model: Node3D
var sk: Skeleton3D
var meshes: Array[MeshInstance3D] = []
var mat: ShaderMaterial
var sim: PhysicalBoneSimulator3D

# ---------- kosti ----------
var BN := {}                              # jméno -> index
var LIMB_ROOTS := {}                      # "armR" -> index kořenové kosti
var attach := {}                          # bone -> BoneAttachment3D
var hitbox := {}                          # bone -> StaticBody3D
var pbone := {}                           # bone -> PhysicalBone3D
var seg_len := {}                         # bone -> délka
var seg_rad := {}                         # bone -> poloměr
var seg_dir := {}                         # bone -> směr (lokálně)
var rest_q := {}                          # bone -> rest quaternion
var cur := {}                             # bone -> Vector3 (aktuální euler offset póza)
var spring_a := {}                        # bone -> Vector3
var spring_v := {}
var vdata := []                           # per mesh: {arr, dom (PackedInt32Array), bindmap}
var eye_local := [Vector3.ZERO, Vector3.ZERO]
var mouth_local := Vector3.ZERO
var eye_r := 0.05

# ---------- stav ----------
var S := {
	pain = 0.0, fear = 0.0, nausea = 0.0, hitT = 0.0, vomitT = 0.0, dizzyT = 0.0, faintT = 0.0,
	blinkT = 0.0, nextBlink = 3.0, cryT = 0.0, knockT = 0.0, dyingT = 0.0, dead = false,
	mono_l = false, mono_r = false, held = false, ragdoll = false, ragT = 0.0,
	fell = false, limp = "", limp_depth = 9, walkPause = 0.0,
}
var severed: Array[int] = []
var seg_hp := {}
var stats := {}
var walk_on := true
var is_clone := false
var chase_on := false
var rage_t := 0.0
var base_scale := Vector3.ONE
var rage_target: Node = null
var food_on := false
var food_pos := Vector3.ZERO
var chase := Vector3.ZERO
var walk := {target = Vector3.ZERO, speed = 0.0, phase = 0.0, wait = 1.0}
var t := 0.0
var stumps: Array[Node3D] = []


func _ready() -> void:
	if COPPER:
		cpi = preload("res://scripts/copper_build.gd").build(self, 1.19)
		model = cpi.model; add_child(model); FOOT = 0.0
	model.position.y = FOOT; base_scale = model.scale
	sk = model.find_children("*", "Skeleton3D", true, false)[0]
	for m in sk.find_children("*", "MeshInstance3D", true, false):
		meshes.append(m)
	_setup_material()
	_find_bones()
	_analyse_vertices()
	_build_hitboxes_and_ragdoll()
	# vnitřnosti se staví až při prvním otevření těla; modely se mezitím načítají na pozadí
	if COPPER:
		for nm in ["mozek", "mozecek", "plice", "srdce", "zaludek", "jatra", "slezina", "slinivka", "ledvina", "mechyr", "maso"]:
			var pth := "res://assets/organs/%s.glb" % nm
			if ResourceLoader.exists(pth): ResourceLoader.load_threaded_request(pth)
	_set_face_now()

# =====================================================================
# MATERIÁL / VÝRAZY
# =====================================================================
var cpi := {}
var mats: Array[ShaderMaterial] = []
var head_mat: ShaderMaterial
var HEADTEX := {}
func _msp(k: String, v) -> void:
	for m in mats: m.set_shader_parameter(k, v)
	if k.begins_with("clip"):
		for m in omats: m.set_shader_parameter(k, v)

func _setup_material() -> void:
	mat = ShaderMaterial.new()
	mat.shader = load("res://scripts/character.gdshader")
	mats = [mat]
	if COPPER:
		var blank := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
		for n in ["normal", "blink", "happy", "laugh", "talk", "sad", "sad_talk", "cry", "cry_open", "hurt", "hurt_open"]:
			HEADTEX[n] = load("res://assets/oc/headtex/%s.png" % n)
		var by_tex := {}
		for m in meshes:
			var sm: Material = m.mesh.surface_get_material(0)
			var tx: Texture2D = sm.albedo_texture if sm is StandardMaterial3D else null
			if String(m.name) == "Mesh_Head": tx = HEADTEX["normal"]
			var key := String(m.name) if String(m.name) == "Mesh_Head" else (tx.resource_path if tx else "x")
			if not by_tex.has(key):
				var nm := mat if by_tex.is_empty() else ShaderMaterial.new()
				nm.shader = mat.shader; nm.set_shader_parameter("base_tex", tx)
				for k in ["eyes", "mouth", "mono_l", "mono_r", "tears", "blush", "nausea"]: nm.set_shader_parameter(k + "_tex", blank)
				by_tex[key] = nm
				if nm != mat: mats.append(nm)
			m.material_override = by_tex[key]
			if String(m.name) == "Mesh_Head":
				head_mat = by_tex[key]
				head_mat.set_shader_parameter("sock_ctr_l", Vector2(393, 277) / 1024.0); head_mat.set_shader_parameter("sock_ctr_r", Vector2(244, 340) / 1024.0)
				head_mat.set_shader_parameter("sock_rad", 0.058)
			m.layers = L_CHAR
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			m.extra_cull_margin = 1.0
		return

var _face_key := ""
func pick_face() -> Array:
	if S.dead: return ["dead", "worried"]
	if shock_t > 0: return ["squeeze", "scream"]
	if shock_a > 0.3: return ["dizzy", "frown"]
	if gag_t > 0: return ["worried", "frown"]
	if sleeping: return ["closed", "smile"]
	if begging and S.hitT <= 0: return ["closed" if S.blinkT > 0 else "cry", "cry"]
	if rage_t > 0 and S.faintT <= 0: return ["closed" if S.blinkT > 0 else ("squeeze" if S.hitT > 0 else "open"), "scream" if talking > 0 else "frown"]
	if S.held: return ["cry" if S.pain > 50 else "worried", "scream"]
	if lead_side != "": return ["worried" if happy_t <= 0 else "open", "frown"]
	if S.dyingT > 0: return ["closed" if S.dyingT < 1.0 else "cry", "worried" if S.dyingT < 1.0 else "scream"]
	if S.faintT > 0: return ["closed", "worried"]
	if S.vomitT > 0: return ["squeeze", "vomit"]
	if S.dizzyT > 0: return ["dizzy", "worried"]
	if S.hitT > 0: return ["squeeze", "scream"]
	var blink: bool = S.blinkT > 0
	if S.cryT > 0 or S.fell or S.limp != "" or S.pain > 80: return ["closed" if blink else "cry", "cry"]
	if S.pain > 60: return ["closed" if blink else "worried", "frown"]
	if S.pain > 25: return ["closed" if blink else "worried", "frown" if blink else "worried"]
	if S.fear > 40: return ["closed" if blink else "open", "frown"]
	return ["closed" if blink else "open", "smile"]

var happy_t := 0.0
func _copper_face(f: Array) -> void:
	var talk: bool = talking > 0 and int(t * 8) % 2 == 1 and not S.dead
	var e: String = f[0]; var mo: String = f[1]
	var n := "normal"
	if S.dead: n = "hurt"
	elif happy_t > 0: n = "laugh" if talk else "happy"
	elif e == "squeeze" or mo == "vomit": n = "hurt_open" if mo in ["scream", "vomit"] else "hurt"
	elif e == "cry" or mo == "cry": n = "cry_open" if talk or mo == "scream" else "cry"
	elif e == "dizzy" or e == "worried" or mo in ["frown", "worried"]: n = "sad_talk" if talk or mo == "scream" else "sad"
	elif e == "closed": n = "blink"
	elif talk or mo == "scream": n = "talk"
	if head_mat: head_mat.set_shader_parameter("base_tex", HEADTEX[n])

var talking := 0.0
func _set_face_now() -> void:
	var f := pick_face()
	if talking > 0 and not S.dead and S.vomitT <= 0 and S.faintT <= 0 and int(t * 8) % 2 == 1 and f[1] != "cry":
		f[1] = "scream"
	var key := "%s%s%s%s%s%s%s" % [f[0], f[1], S.mono_l, S.mono_r, S.pain > 40, S.pain > 70, S.nausea > 50]
	if COPPER: key += "%s%s%s" % [talking > 0 and int(t * 8) % 2 == 1, happy_t > 0, S.dead]
	if key == _face_key: return
	_face_key = key
	_copper_face(f)

# =====================================================================
# KOSTI A GEOMETRIE
# =====================================================================
func _bone(prefix: String) -> int:
	var p := prefix.replace(".", "")
	for i in sk.get_bone_count():
		if sk.get_bone_name(i).replace(".", "").begins_with(p): return i
	return -1

func _find_bones() -> void:
	for k in preload("res://scripts/copper_build.gd").ORDER: BN[k] = _bone(k)
	for k in ["armR", "armL", "legR", "legL", "earR", "earL", "tail", "head"]: LIMB_ROOTS[k] = BN[k]
	for i in sk.get_bone_count():
		rest_q[i] = sk.get_bone_rest(i).basis.get_rotation_quaternion()
		cur[i] = Vector3.ZERO; spring_a[i] = Vector3.ZERO; spring_v[i] = Vector3.ZERO

func in_subtree(b: int, root: int) -> bool:
	var o := b
	while o >= 0:
		if o == root: return true
		o = sk.get_bone_parent(o)
	return false

func limb_of(b: int) -> String:
	var o := b
	while o >= 0:
		for k in LIMB_ROOTS:
			if LIMB_ROOTS[k] == o: return k
		o = sk.get_bone_parent(o)
	return ""

func seg_info(b: int) -> Dictionary:
	if saw_cut and b == BN.spine: return {k = "torso", depth = 0, name = "horní půlka"}
	var k := limb_of(b)
	if k == "": return {}
	var depth := 0
	var o := b
	while o != LIMB_ROOTS[k]:
		depth += 1; o = sk.get_bone_parent(o)
	var NAMES := {arm = ["celá ruka", "předloktí", "ruka", "prsty"], leg = ["celá noha", "lýtko", "chodidlo", "prsty"],
		ear = ["celé ucho", "půlka ucha", "konec ucha", "špička ucha"], tail = ["ocas"], head = ["hlava"]}
	var arr: Array = NAMES[k.trim_suffix("R").trim_suffix("L")]
	return {k = k, depth = depth, name = arr[min(depth, arr.size() - 1)]}

func _analyse_vertices() -> void:
	for m in meshes:
		var arr := m.mesh.surface_get_arrays(0)
		var bindmap := PackedInt32Array()
		for i in m.skin.get_bind_count():
			var bb := m.skin.get_bind_bone(i)
			if bb < 0: bb = sk.find_bone(m.skin.get_bind_name(i))
			bindmap.append(bb)
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		# vrcholy na kořenové / neutrální kosti přepojit na boky (jinak při ragdollu visí ve vzduchu)
		var hips_bind := bindmap.find(BN.hips)
		var changed := false
		for q in bones.size():
			var sb := bindmap[bones[q]]
			if (sb == 0 or sk.get_bone_name(sb).begins_with("neutral")) and w[q] > 0.0 and hips_bind >= 0:
				bones[q] = hips_bind; changed = true
		if changed:
			arr[Mesh.ARRAY_BONES] = bones
			var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); m.mesh = am
		var n: int = arr[Mesh.ARRAY_VERTEX].size()
		var per := bones.size() / n
		var dom := PackedInt32Array(); dom.resize(n)
		for v in n:
			var best := 0; var bw := -1.0
			for c in per:
				if w[v * per + c] > bw: bw = w[v * per + c]; best = bones[v * per + c]
			dom[v] = bindmap[best]
		vdata.append({arr = arr, dom = dom, bindmap = bindmap, per = per})
	if COPPER:
		var ih := sk.get_bone_global_rest(BN.head).affine_inverse()
		eye_local[0] = ih * cpi.eyes[0]; eye_local[1] = ih * cpi.eyes[1]; mouth_local = ih * cpi.mouth
		eye_r = eye_local[0].distance_to(eye_local[1]) * 0.42
		return
	# oči a pusa: vrcholy hlavy s UV nejblíž středům v textuře
	var hm := 2
	for i in meshes.size():
		if vdata[i].arr[Mesh.ARRAY_VERTEX].size() > 1000: hm = i
	var uv: PackedVector2Array = vdata[hm].arr[Mesh.ARRAY_TEX_UV]
	var vx: PackedVector3Array = vdata[hm].arr[Mesh.ARRAY_VERTEX]
	var targets := [Vector2(575, 222) / 1024.0, Vector2(831, 222) / 1024.0, Vector2(505, 432) / 1024.0]
	var inv_head := sk.get_bone_global_rest(BN.head).affine_inverse()
	for ti in 3:
		var bd := 1e9; var bv := 0
		for i in uv.size():
			var d := uv[i].distance_squared_to(targets[ti])
			if d < bd: bd = d; bv = i
		var lp: Vector3 = inv_head * vx[bv]
		if ti < 2: eye_local[ti] = lp
		else: mouth_local = lp
	eye_r = eye_local[0].distance_to(eye_local[1]) * 0.42

func bone_xf(b: int) -> Transform3D:
	# skutečná (i ragdoll) poloha kosti
	if S.ragdoll and pbone.has(b): return pbone[b].global_transform
	return sk.global_transform * sk.get_bone_global_pose(b)

func head_point(local: Vector3) -> Vector3:
	return bone_xf(BN.head) * local

func eye_world(i: int) -> Vector3: return head_point(eye_local[i])
func mouth_world() -> Vector3: return head_point(mouth_local)
func nose_world() -> Vector3:
	var mid: Vector3 = (eye_local[0] + eye_local[1]) * 0.5
	return head_point(mid.lerp(mouth_local, 0.55))
var nose_t := 0.0

func _child_of(i: int) -> int:
	# hlavní dítě kosti (pro délku segmentu)
	var best := -1; var bl := -1.0
	for c in sk.get_bone_children(i):
		if c == BN.tail: continue
		if i == BN.hips and c != BN.spine: continue
		if i == BN.chest and c != BN.head: continue
		if i == BN.head: continue
		var l := sk.get_bone_rest(c).origin.length()
		if l > bl: bl = l; best = c
	return best

func _build_hitboxes_and_ragdoll() -> void:
	# kosti, které mají hitbox a fyzikální článek
	var list: Array[int] = []
	for k in ["hips", "spine", "chest", "head", "tail", "armR", "foreR", "handR", "fingR", "armL", "foreL", "handL", "fingL",
			"legR", "shinR", "footR", "toeR", "legL", "shinL", "footL", "toeL", "earR", "ear2R", "ear3R", "ear4R", "earL", "ear2L", "ear3L", "ear4L"]:
		if BN[k] >= 0: list.append(BN[k])
	# vrcholy podle kosti (v rest prostoru)
	var pts := {}
	for i in meshes.size():
		var vx: PackedVector3Array = vdata[i].arr[Mesh.ARRAY_VERTEX]
		for v in vx.size():
			var b: int = vdata[i].dom[v]
			if not pts.has(b): pts[b] = PackedVector3Array()
			pts[b].append(vx[v])
	for b in list:
		var inv := sk.get_bone_global_rest(b).affine_inverse()
		var c := _child_of(b)
		var dir: Vector3; var length: float
		var local_pts := PackedVector3Array()
		for p in pts.get(b, PackedVector3Array()): local_pts.append(inv * p)
		if c >= 0:
			dir = sk.get_bone_rest(c).origin; length = dir.length(); dir = dir / max(length, 1e-5)
		else:
			var cen := Vector3.ZERO
			for p in local_pts: cen += p
			cen = cen / max(1, local_pts.size())
			length = max(0.03, cen.length() * 1.6); dir = cen.normalized() if cen.length() > 1e-4 else Vector3.UP
		if b == BN.head:   # hlava = velká koule nad krkem
			var cen2 := Vector3.ZERO
			for p in local_pts: cen2 += p
			cen2 /= max(1, local_pts.size()); dir = cen2.normalized(); length = cen2.length() * 1.6
		# poloměr = 70. percentil vzdálenosti od osy
		var ds: Array[float] = []
		for p in local_pts:
			var tt: float = clamp(p.dot(dir), 0.0, length)
			ds.append(p.distance_to(dir * tt))
		ds.sort()
		var r: float = ds[int(ds.size() * 0.7)] if ds.size() > 4 else 0.03
		r = clamp(r, 0.012, 0.3)
		seg_len[b] = length; seg_rad[b] = r; seg_dir[b] = dir
		# kotva
		var at := BoneAttachment3D.new(); at.bone_idx = b; sk.add_child(at); attach[b] = at
		# hitbox
		var sb := StaticBody3D.new(); sb.collision_layer = COL_HIT; sb.collision_mask = 0; sb.set_meta("bone", b)
		var cs := CollisionShape3D.new(); cs.shape = _capsule(r, length); cs.transform = _seg_xf(dir, length)
		sb.add_child(cs); at.add_child(sb); hitbox[b] = sb
	# ragdoll
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	sim = PhysicalBoneSimulator3D.new(); sk.add_child(sim)
	for b in list:
		var pb := PhysicalBone3D.new()
		pb.name = "PB_%d" % b
		pb.bone_name = sk.get_bone_name(b)
		var is_ear: bool = limb_of(b).begins_with("ear") or b == BN.tail
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE if b == BN.hips else PhysicalBone3D.JOINT_TYPE_PIN
		pb.collision_layer = COL_RAG; pb.collision_mask = COL_FLOOR
		var vol: float = PI * seg_rad[b] * seg_rad[b] * (seg_len[b] + seg_rad[b])
		pb.mass = clamp(vol * 900.0, 0.7, 1.8) if not is_ear else 0.3
		pb.linear_damp = 0.9; pb.angular_damp = 9.0 if not is_ear else 5.0
		pb.friction = 0.9; pb.bounce = 0.05
		var cs := CollisionShape3D.new(); cs.shape = _capsule(seg_rad[b] * (0.8 if is_ear else 0.9), seg_len[b]); cs.transform = _seg_xf(seg_dir[b], seg_len[b])
		pb.add_child(cs)
		sim.add_child(pb)
		pb.transform = sk.get_bone_global_rest(b)
		if pb.joint_type == PhysicalBone3D.JOINT_TYPE_CONE:
			var core: bool = b == BN.spine or b == BN.chest or b == BN.head
			pb.set("joint_constraints/swing_span", 22.0 if core else 55.0)
			pb.set("joint_constraints/twist_span", 10.0 if core else 25.0)
			pb.set("joint_constraints/softness", 0.9)
			pb.set("joint_constraints/relaxation", 0.6)
		pbone[b] = pb
	var bodies := pbone.values()
	for i in bodies.size():
		for j in range(i + 1, bodies.size()):
			var bi: int = sk.find_bone(bodies[i].bone_name); var bj: int = sk.find_bone(bodies[j].bone_name)
			bodies[i].add_collision_exception_with(bodies[j])
	sim.active = true

func _near_bones(a: int, b: int) -> bool:
	# sousední články (do 2 kloubů) se nesrážejí, ostatní ano -> tělo se nesloží samo do sebe
	var pa := sk.get_bone_parent(a); var pb := sk.get_bone_parent(b)
	if a == pb or b == pa or pa == pb: return true
	if pa >= 0 and (sk.get_bone_parent(pa) == b or (pb >= 0 and sk.get_bone_parent(pb) == a)): return true
	var torso := [BN.hips, BN.spine, BN.chest, BN.head]
	if a in torso and b in torso: return true
	if limb_of(a).begins_with("ear") or limb_of(b).begins_with("ear"): return true
	return false

func _capsule(r: float, length: float) -> CapsuleShape3D:
	var c := CapsuleShape3D.new(); c.radius = r; c.height = max(length + r * 1.2, r * 2.01); return c

func _seg_xf(dir: Vector3, length: float) -> Transform3D:
	var up := dir.normalized()
	var b := Basis(Quaternion(Vector3.UP, up)) if up.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)
	return Transform3D(b, up * length * 0.5)

# =====================================================================
# RAGDOLL
# =====================================================================
func ragdoll_on() -> void:
	if has_meta("surgery"): return   # přivázaná na stole
	if S.ragdoll: return
	S.ragdoll = true; S.ragT = 0.0
	sim.physical_bones_stop_simulation()
	# klouby se počítají z výchozí pózy -> krátce vrátit kosti do ní
	for i in sk.get_bone_count():
		sk.set_bone_pose_rotation(i, rest_q[i]); cur[i] = Vector3.ZERO; spring_a[i] = Vector3.ZERO; spring_v[i] = Vector3.ZERO
	sk.force_update_all_bone_transforms()
	_sync_pose_now()
	sim.physical_bones_start_simulation()   # vždy všechny (částečná simulace v 4.3 rozbíjí klouby)
	# předat pohyb (odhození) do těl
	for b in pbone:
		pbone[b].linear_velocity = kb

func ragdoll_off() -> void:
	if not S.ragdoll: return
	# přesuň kořen tam, kde leží boky
	var hp: Vector3 = pbone[BN.hips].global_position
	var fwd: Vector3 = (pbone[BN.chest].global_transform.basis * Vector3.FORWARD)
	sim.physical_bones_stop_simulation()
	S.ragdoll = false
	sk.set_bone_pose_position(0, sk.get_bone_rest(0).origin); sk.set_bone_pose_rotation(0, rest_q[0])
	global_position = Vector3(hp.x, 0, hp.z)
	var yaw := atan2(fwd.x, fwd.z)
	rotation.y = yaw
	kb = Vector3.ZERO

func _sync_pose_now() -> void:
	# fyzikální články na aktuální pózu kostí
	for b in pbone:
		pbone[b].global_transform = sk.global_transform * sk.get_bone_global_pose(b)

func pb_impulse(b: int, imp: Vector3, at: Vector3) -> void:
	var o := b
	while o >= 0 and not pbone.has(o): o = sk.get_bone_parent(o)
	if o >= 0: pbone[o].apply_impulse(imp, at - pbone[o].global_position)

# pojistka proti „vystřelení“ ragdollu (výbuch uvnitř těla, utržené články)
var rest_rel := {}
var shape_lock := true
func _ragdoll_guard() -> void:
	for b in pbone:
		var pb: PhysicalBone3D = pbone[b]
		if pb.collision_layer == 0: continue
		if pb.linear_velocity.length() > 6.0: pb.linear_velocity = pb.linear_velocity.normalized() * 6.0
		if pb.angular_velocity.length() > 25.0: pb.angular_velocity = pb.angular_velocity.normalized() * 25.0
		# ztužení: článek se točí s rodičem (méně hadrová, nesloží se do sebe)
		var par := sk.get_bone_parent(b)
		while par >= 0 and not pbone.has(par): par = sk.get_bone_parent(par)
		if par >= 0 and pbone[par].collision_layer != 0 and not is_severed(b):
			var k: float = (0.35 if S.dead else 0.7) * (0.6 if limb_of(b).begins_with("ear") else 1.0)
			pb.angular_velocity = pb.angular_velocity.lerp(pbone[par].angular_velocity, k)
			# drží tvar: kloub se nenatáhne ani nerozpadne a článek se vrací k přirozené poloze
			if shape_lock: _shape_fix(b, par, pb)
		var p := pb.global_position
		if p.y < -0.15 or absf(p.x) > 3.0 or absf(p.z) > 3.0 or not p.is_finite():
			var q := Vector3(clamp(p.x, -2.9, 2.9) if is_finite(p.x) else 0.0, 0.1, clamp(p.z, -2.9, 2.9) if is_finite(p.z) else 0.0)
			pb.global_position = q; pb.linear_velocity = Vector3.ZERO; pb.angular_velocity = Vector3.ZERO

func _shape_fix(b: int, par: int, pb: PhysicalBone3D) -> void:
	if not rest_rel.has(b): rest_rel[b] = sk.get_bone_global_rest(par).affine_inverse() * sk.get_bone_global_rest(b)
	var tgt: Transform3D = pbone[par].global_transform * rest_rel[b]
	var err: Vector3 = tgt.origin - pb.global_position
	if err.length() > 0.01:
		pb.global_position += err * 0.6
		pb.linear_velocity = pb.linear_velocity.lerp(pbone[par].linear_velocity, 0.35)
	if S.held: return   # při držení neotáčet články (jinak se ruce/nohy přetočí naopak)
	var st: float = 0.06 if S.dead else 0.12
	var q0: Quaternion = pb.global_basis.get_rotation_quaternion(); var q1: Quaternion = tgt.basis.get_rotation_quaternion()
	pb.global_basis = Basis(q0.slerp(q1, st)).scaled(pb.global_basis.get_scale())

func hips_pos() -> Vector3:
	return bone_xf(BN.hips).origin

# =====================================================================
# ZÁSAHY
# =====================================================================
var kb := Vector3.ZERO
func is_severed(b: int) -> bool:
	for s in severed:
		if in_subtree(b, s): return true
	return false

func which_eye(p: Vector3) -> int:
	for i in 2:
		if p.distance_to(eye_world(i)) < eye_r: return i
	return -1

var _no_marks := false
func hit(b: int, point: Vector3, normal: Vector3, dir: Vector3, tool: String, power := 1.0) -> void:
	if COPPER and randf() < 0.6: pain_sound()
	if sleeping and main.behavior: main.behavior.wake(self, true)
	b = real_bone(b, point)
	var limb := limb_of(b)
	var eye := which_eye(point) if b == BN.head else -1
	_no_marks = eye >= 0
	var body: bool = b == BN.hips or b == BN.spine or b == BN.chest
	stats.hits = stats.get("hits", 0) + 1
	if not S.dead:
		S.hitT = 0.35; S.fear = min(100.0, S.fear + 12.0); S.walkPause = 4.0
	var force: float = {grab = 0.0, fist = 0.9, hammer = 2.2, knife = 0.25, axe = 1.1, pistol = 1.0, shotgun = 1.2}.get(tool, 1.0) * power
	kick_tree(b, 3.0 * power); kick(BN.spine, 1.0); kick(BN.head, 1.4)
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	if S.ragdoll: pb_impulse(b, dir * force * 2.5, point)
	else: kb += flat * force
	var sz := 0.06 if (limb.begins_with("arm") or limb.begins_with("ear")) else 0.1
	match tool:
		"fist", "hammer":
			var heavy := tool == "hammer"
			if COPPER: _punch_fx(b, point, dir, heavy, power)
			S.pain += 22.0 if heavy else 10.0
			if eye >= 0:
				if eye == 0: S.mono_l = true
				else: S.mono_r = true
				stats.mono = true; main.msg("Monokl na %s oko!" % ("levé" if eye == 0 else "pravé"))
			elif b == BN.head and point.distance_to(nose_world()) < eye_r * 1.6:
				nose_t = min(25.0, nose_t + (14.0 if heavy else 9.0)); stats.nosebleed = true
				main.spray(nose_world(), -dir + Vector3.DOWN * 0.3, 8 if heavy else 5, "blood", 1.4, 0.011)
				main.msg("Teče jí krev z nosu!"); S.cryT = 5.0
				add_decal(b, point, normal, "bleed_%d" % randi_range(0, 3), 0.05, 0.0)
			else: add_decal(b, point, normal, "bruise_%d" % randi_range(0, 3), sz * (1.3 if heavy else 1.0))
			if eye < 0: add_wound(b, point, normal, dir, false, sz * (0.75 if heavy else 0.55), sz * (0.32 if heavy else 0.13))
			if heavy and b == BN.head: S.dizzyT = 3.0; stats.dizzy = true; main.msg("Točí se jí hlava")
			if body: S.nausea += 55.0 if heavy else 34.0; if S.nausea >= 100.0: vomit()
			if heavy:
				main.spray(point, -dir, 6, "blood", 1.5, 0.012)
				if limb != "" and limb != "head": hurt_seg(b, 0.5)
				if randf() < 0.4 and not S.ragdoll: knock(2.5)
		"knife":
			S.pain += 15.0
			var cut := randf() < 0.35
			add_decal(b, point, normal, ("cut_%d" if cut else "scratch_%d") % randi_range(0, 3), sz * 0.9)
			add_wound(b, point, normal, dir, true, sz * (0.16 if cut else 0.09), sz * (0.18 if cut else 0.06), sz * (1.3 if cut else 0.9))
			if cut: stats.cuts = stats.get("cuts", 0) + 1; add_decal(b, point, normal, "bleed_%d" % randi_range(0, 3), sz * 0.7, 4.0)
			main.spray(point, -dir, 10 if cut else 3, "blood", 1.6, 0.012)
			if limb.begins_with("ear") or limb == "tail": hurt_seg(b, 1.0)
			if b == BN.hips or b == BN.spine: _belly_cut(point, normal, 1 if cut else 0)
		"axe":
			S.pain += 30.0; stats.cuts = stats.get("cuts", 0) + 1
			add_decal(b, point, normal, "cut_%d" % randi_range(0, 3), sz * 1.2)
			add_decal(b, point, normal, "bleed_%d" % randi_range(0, 3), sz, 6.0)
			add_wound(b, point, normal, dir, true, sz * 0.3, sz * 0.42, sz * 1.9)
			main.spray(point, -dir, 25, "blood", 2.4)
			if limb != "": hurt_seg(b, 1.0)
			if b == BN.hips or b == BN.spine: _belly_cut(point, normal, 2)
		"pistol", "shotgun":
			S.pain += 22.0 * power
			add_decal(b, point, normal, "bullet_hole", 0.04)
			add_wound(b, point, normal, dir, false, 0.022 * power, 0.012 * power)
			if randf() < 0.6: add_decal(b, point, normal, "bleed_%d" % randi_range(0, 3), 0.06, 5.0)
			main.spray(point, -dir, 8, "blood", 2.0); main.spray(point, dir, 10, "blood", 3.0, 0.015)
			main.spray(point, -dir + Vector3.UP * 0.3, 3 if tool == "pistol" else 6, "flesh", 1.6, 0.014)
			if limb != "" and limb != "head": hurt_seg(b, power * 0.8)
			var heart: bool = (b == BN.chest or b == BN.spine)
			var brain: bool = b == BN.head and eye < 0
			if eye >= 0:
				if eye == 0: S.mono_l = true
				else: S.mono_r = true
			if (heart or brain or eye >= 0) and not S.dead and S.dyingT <= 0:
				var hs: bool = brain or eye >= 0
				S.dyingT = 1.4 if hs else 3.5
				stats["headshot" if hs else "heartshot"] = true; main.slowmo(1.2, 0.25)
				main.msg("Zásah do hlavy!" if hs else "Zásah do srdce!")
				say("faint" if hs else "dying", true)
				main.spray(point, dir, 40, "blood", 3.5, 0.02)
				ragdoll_on()
	S.pain = min(110.0, S.pain)
	if S.dead: return
	_no_marks = false
	if eye >= 0 and (tool in ["knife", "axe", "pistol", "shotgun"] or (tool == "hammer" and (S.mono_l if eye == 0 else S.mono_r) and stats.get("hits", 0) > 1)):
		damage_eye(eye, dir)
	_react_hit(b, dir, tool, point)
	if eye >= 0: say("eye", true)
	elif S.dizzyT > 2.9: say("dizzy", true)
	elif hit_streak >= 7: S.cryT = maxf(S.cryT, 6.0); say("cry", true)      # už nemůže – brečí
	elif hit_streak >= 4: say("scared", true)                               # prosí
	elif hurt_spot == "groin": var gi := randi() % 3; _speak(LINES_COPPER.groin[gi], "pain", "groin%d" % gi); S.cryT = maxf(S.cryT, 4.0)
	elif hurt_spot.begins_with("ear"): say("ear")
	elif hurt_spot == "belly" and belly_hole: say("bpain")
	elif hurt_spot in ["legR", "legL"] and randf() < 0.5: say("limp")
	else: say("pain" if S.pain > 60 else "hit")
	if S.pain >= 100.0 and S.faintT <= 0 and S.dyingT <= 0:
		S.faintT = 5.0; stats.fainted = true; main.msg("Omdlela!"); say("faint", true); ragdoll_on()

# rána pěstí / kladivem: ať je to vidět – hlava ucukne, slzy a pot odlétnou, zakymácí se, při sérii upadne
var punch_combo := 0.0
# reakce podle místa zásahu: drží si bolavé místo, ucukne od rány, série ran → prosí a brečí
var hurt_spot := ""; var hurt_spot_t := 0.0; var hit_streak := 0.0; var recoil_side := 0.0; var flinch_t := 0.0
func _spot_of(b: int) -> String:
	if b == BN.chest: return "chest"
	if b == BN.spine or b == BN.hips: return "belly"
	var lm := limb_of(b)
	if lm.begins_with("ear"): return "ear" + lm.substr(3)
	if lm in ["armR", "armL", "legR", "legL", "tail"]: return lm
	if b == BN.head or lm == "head": return "head"
	if b == BN.chest: return "chest"
	return "belly"
func _react_hit(b: int, dir: Vector3, tool: String, point := Vector3.ZERO) -> void:
	hurt_spot = _spot_of(b)
	# rána do rozkroku: nízko mezi nohama, zepředu
	var hp := bone_xf(BN.hips).origin
	if point != Vector3.ZERO and (b == BN.hips or limb_of(b) in ["legR", "legL"]) and point.y < hp.y + 0.02 and absf((point - hp).dot(global_basis.x)) < 0.07 and (point - hp).dot(global_basis.z) > -0.02:
		hurt_spot = "groin"
	if hurt_spot == "groin":
		var again := hurt_spot_t > 3.0 and pee_t > 0
		hurt_spot_t = 6.5; S.pain = minf(95.0, S.pain + 25.0); S.walkPause = 7.0; S.cryT = maxf(S.cryT, 9.0)
		if not again:
			get_tree().create_timer(1.1).timeout.connect(_pain_accident)
			get_tree().create_timer(2.8).timeout.connect(func(): if is_instance_valid(self) and not S.dead: say("cry", true))
		play_snd("co_snd_pain3", 2.0)
		if randf() < 0.35: get_tree().create_timer(5.6).timeout.connect(func(): if is_instance_valid(self) and not S.dead and not S.ragdoll: knock(2.0))
	else: hurt_spot_t = 3.0 if tool in ["fist", "slap", "knife"] else 4.5
	hit_streak = minf(10.0, hit_streak + 1.0); flinch_t = 0.45
	recoil_side = clampf(dir.dot(global_basis.x), -1.0, 1.0)
	S.walkPause = maxf(S.walkPause, 2.5)
var hop_y := 0.0; var hop_ph := 0.0
func _hop(h: float, freq: float) -> void:
	# poskakování: při každém dopadu žuchnutí
	var pv := hop_ph; hop_ph = fmod(hop_ph + freq * get_physics_process_delta_time(), 1.0)
	hop_y = sin(hop_ph * PI) * h
	if hop_ph < pv: main.sfx("thud", -14, 1.6)
func _pose_hurt(P: Dictionary) -> void:
	if hurt_spot_t <= 0 or S.dead or S.held or S.ragdoll: return
	var w := sin(t * 14.0) * 0.04   # třes
	var o := {R = "L", L = "R"}
	match hurt_spot:
		"groin":   # kolena k sobě, předkloní se, ruce do klína, poskakuje
			_hop(0.09, 2.6); var hop := hop_y * 2.0
			P[BN.spine] = Vector3(0.5 + w, 0, 0); P[BN.head] = Vector3(0.2, 0, w * 3.0)
			P[BN.legR] = Vector3(0.2 + hop, 0, 0.16); P[BN.legL] = Vector3(0.2 + (0.18 - hop), 0, -0.16)
			touch("R", "groin"); touch("L", "groin")
		"head":   # obě packy na hlavu, krčí se
			P[BN.head] = Vector3(0.25 + w, 0, w); P[BN.spine] = Vector3(0.15, 0, 0)
			touch("R", "head"); touch("L", "head")
		"earR", "earL":   # drží si bolavé ouško, druhou packu má na tváři
			var sd: String = hurt_spot.substr(3)
			if is_severed(BN["ear" + sd]): touch(sd, "head"); P[BN.head] = Vector3(0.15, 0, (0.25 if sd == "R" else -0.25) + w)
			else: _ear_reach(P, sd, 1.0); touch(sd, "ear"); P[BN.head].z += w
			touch(o[sd], "cheek")
		"chest":
			P[BN.spine] = Vector3(0.25, 0, 0); P[BN.head] = Vector3(0.2 + w, 0, 0); touch("R", "chest"); touch("L", "chest")
		"belly":   # zlomí se v pase, packy na bříško
			P[BN.spine] = Vector3(0.42 + w, 0, 0); P[BN.head] = Vector3(0.18, 0, 0); touch("R", "belly"); touch("L", "belly")
		"armR", "armL":   # druhou packou si drží bolavou ruku
			var sd: String = hurt_spot.substr(3); var g := 1.0 if sd == "R" else -1.0
			P[BN["arm" + sd]] = Vector3(0.55, 0, g * 1.15); P[BN["fore" + sd]] = Vector3(0.6, 0, 0)
			P[BN.spine] = Vector3(0.18, 0, 0); P[BN.head] = Vector3(0.2 + w, 0, g * 0.15)
			if is_severed(BN["arm" + sd]): touch(o[sd], "chest")
			else: touch(o[sd], "arm")
		"legR", "legL":   # nadzvedne bolavou nohu a drží si ji
			var sd: String = hurt_spot.substr(3)
			P[BN.spine] = Vector3(0.5 + w, 0, 0); P[BN.head] = Vector3(0.1, 0, 0); P[BN[hurt_spot]] = Vector3(0.75, 0, 0)
			if not is_severed(BN.legR) and not is_severed(BN.legL): _hop(0.07, 2.2)   # skáče na zdravé noze
			S.cryT = maxf(S.cryT, 1.0)
			if is_severed(BN[hurt_spot]): touch("R", "groin"); touch("L", "groin")
			else: touch(sd, "knee"); touch(o[sd], "at", _touch_world(sd, "knee") + Vector3.UP * 0.05)
		"tail":   # packy dozadu k ocásku
			P[BN.spine] = Vector3(-0.1, 0, 0); P[BN.head] = Vector3(-0.1, 0, w); touch("R", "back"); touch("L", "back")
	if flinch_t > 0:   # ucukne hlavou od rány
		P[BN.head].z += recoil_side * 0.45 * (flinch_t / 0.45); P[BN.spine].z += recoil_side * 0.18 * (flinch_t / 0.45)
func _pose_look(P: Dictionary) -> void:
	# když mluví nebo se bojí, dívá se na hráče
	if S.dead or S.held or S.ragdoll or hurt_spot_t > 0 or not main.cam: return
	if talking <= 0 and S.fear < 30: return
	var to: Vector3 = main.cam.global_position - global_position
	var fw := global_basis.z; var ang := atan2(fw.cross(to).y, fw.dot(to))
	P[BN.head].y = clampf(ang, -0.8, 0.8) * 0.8
func _punch_fx(b: int, point: Vector3, dir: Vector3, heavy: bool, power: float) -> void:
	var k := (2.2 if heavy else 1.0) * maxf(power, 0.4)
	punch_combo = minf(punch_combo + 1.0, 8.0)
	kick(BN.head, (4.0 if COPPER else 7.0) * k); kick(BN.spine, 3.0 * k); kick(BN.chest, 3.0 * k)
	for e in [BN.earL, BN.earR, BN.ear2L, BN.ear2R]: kick(e, 6.0 * k)
	main.shake = maxf(main.shake, 0.25 * k)
	if main.has_method("_flash") and heavy: main._flash()
	# slzy a pot odletí od obličeje
	var fwd: Vector3 = eye_frame(0)[1]
	for i in 2: main.spray(eye_world(i) + fwd * 0.03, fwd * 0.5 - dir * 0.6 + Vector3.UP * 0.6, 2, "tear", 1.4, 0.006)
	if b == BN.head:
		main.spray(point, -dir + Vector3.UP * 0.4, 2, "tear", 1.0, 0.006)
		if point.distance_to(mouth_world()) < eye_r * 1.4:
			main.spray(mouth_world(), -dir + Vector3.DOWN * 0.2, 6, "blood", 1.3, 0.012); main.msg("Krev z pusy!")
	# odhození / zavrávorání
	if not S.ragdoll:
		var flat := Vector3(dir.x, 0, dir.z).normalized()
		kb += flat * 1.5 * k
		guard_t = 1.6
		if COPPER and punch_combo >= 5.0 and randf() < 0.35: electric_burst(false)
		if punch_combo >= (7.5 if COPPER else 4.0) and randf() < 0.3:
			punch_combo = 0.0; knock(1.6)
			main.msg("Copper upadl!")
	S.cryT = maxf(S.cryT, 3.0 + k)

var guard_t := 0.0
var gut_dodge_w := 0.0  # 0..1 uhýbání od střev před obličejem
var gut_threat_pos := Vector3.ZERO
# ---------- rozpouštěcí injekce ----------
var melt := 0.0
var melting := false
var _melt_said := 0
var _melt_pd: Decal = null
func start_dissolve() -> void:
	if melting or S.dead or minced: return
	melting = true; melt = 0.0; _melt_said = 0
	if S.ragdoll: ragdoll_off()
	main.sfx("pop", 0, 0.6); main.msg("Rozpouštěcí injekce! Copper se rozpouští zaživa…")
	S.fear = 100.0; S.pain = 100.0; S.cryT = 30.0
	stats.dissolved_start = true
func _melt_tick(dt: float) -> void:
	if not melting: return
	if S.dead and melt >= 1.0: return
	melt = minf(1.0, melt + dt / 24.0)
	S.walkPause = 9.0; S.fear = 100.0; S.pain = 110.0; S.cryT = maxf(S.cryT, 2.0)
	if S.ragdoll and not S.dead: ragdoll_off()
	_msp("melt", melt); _msp("melt_c", Vector3(global_position.x, 0.0, global_position.z))
	if randf() < dt * (4.0 + melt * 10.0):
		var p := global_position + Vector3(randf_range(-0.2, 0.2), randf_range(0.2, 1.0) * (1.0 - melt), randf_range(-0.2, 0.2))
		main.spray(p, Vector3.DOWN, 2, "blood", 0.4, 0.012)
	if randf() < dt * 2.0: main.sfx("sizzle", -8, randf_range(0.8, 1.1))
	if not is_instance_valid(_melt_pd) and melt > 0.1: _melt_pd = main.puddle_pee(global_position); _melt_pd.modulate = Color(0.55, 0.08, 0.06)
	if is_instance_valid(_melt_pd): _melt_pd.size = Vector3(0.3 + melt * 1.4, 0.1, 0.3 + melt * 1.2)
	var lines := [[0.15, "Pálí to… zevnitř… já se rozpouštím!", "melt0"], [0.45, "Moje ručičky… tečou mi…", "melt1"], [0.78, "Pomoc… už… nejsem…", "melt2"]]
	if _melt_said < 3 and melt >= lines[_melt_said][0]:
		_speak(lines[_melt_said][1], "pain", lines[_melt_said][2]); _melt_said += 1
	if melt >= 1.0 and not S.dead:
		S.dead = true; stats.dissolved = true; main.msg("Copper se rozpustil na louži…")
		for h in hitbox.values(): h.collision_layer = 0

# =====================================================================
# POVELY + COPPEROVA ELEKTŘINA
# =====================================================================
var cmd := ""
var zap_cd := 0.0
const CMD_TXT := {lie = "Dobře… lehnu si… jen mi neubližuj.", sit = "Sednu si… slibuju, že budu hodný.", come = "Už jdu… už jdu k tobě.", stand = "Vstávám… vidíš? Poslouchám.", stay = "Zůstanu tady… nehnu se.", table = "Na stůl? Prosím… co mi uděláš?", no = "Nemůžu… nemám čím…"}
const CMD_MALE := {lie = "Lehni.", sit = "Sedni.", come = "Ke mně.", stand = "Vstaň.", stay = "Zůstaň.", rip = "Vyrvi si to.", table = "Lehni si na stůl.", zap = "Ukaž, co umíš."}
func command(c: String) -> void:
	if S.dead or minced or S.faintT > 0 or has_meta("surgery") or caged or freeze > 0: return
	if ResourceLoader.exists("res://assets/voice/mc_%s.ogg" % c): main._male_play("mc_" + c)
	main.msg("🗣 " + CMD_MALE.get(c, c))
	get_tree().create_timer(0.9).timeout.connect(func(): _do_command(c))
func _do_command(c: String) -> void:
	if not is_instance_valid(self) or S.dead: return
	if sleeping: sleeping = false; model.rotation.x = 0.0; sleep_y = 0.0
	var no_legs: bool = is_severed(BN.legL) and is_severed(BN.legR)
	if no_legs and c in ["come", "stand", "sit", "table"]:
		_speak(CMD_TXT.no, "pain", "cmd_no"); return
	if c == "zap": electric_burst(true); return
	if c == "rip": force_breakdown(); return
	# občas neposlechne a dělá si, co chce
	if COPPER and S.fear < 70 and c != "table" and obey_t <= 0 and randf() < 0.2:
		if randf() < 0.5: _speak(NAUGHTY[0 if randf() < 0.5 else 1], "idle", "nau%d" % (0 if randf() < 0.5 else 1))
		else: naughty_act()
		main.msg("Copper neposlechl!"); return
	if S.ragdoll and c != "lie": ragdoll_off()
	S.fear = minf(100.0, S.fear + 8.0)
	match c:
		"lie":
			if S.ragdoll: ragdoll_off()
			cmd = "lie"
		"sit": cmd = "sit"
		"stay": cmd = "stay"
		"stand":
			cmd = ""; S.walkPause = 0.0; S.knockT = 0.0
		"come":
			cmd = ""; S.walkPause = 0.0
			var cam := get_viewport().get_camera_3d()
			var p := cam.global_position + (-cam.global_basis.z) * 1.2; p.y = 0
			walk.target = Vector3(clamp(p.x, -1.8, 1.8), 0, clamp(p.z, -1.8, 1.4)); walk.wait = 6.0
		"table":
			cmd = ""
			if main.room != 2: main.msg("Operační stůl je ve sklepě (Menu → Místnost: Sklep)"); return
			main.tools2._start_surgery(self)
	if main.tools2 and main.tools2.surg == self: _speak(CMD_TXT.table, "scared", "cmd_table")
	else: _speak(CMD_TXT.get(c, ""), "scared", "cmd_" + c)
	stats.obeyed = true

const NAUGHTY := ["Hihi… nechce se mi. Udělám si, co chci.", "Ne! Teď neposlechnu… bleee!", "Ups… schválně jsem počůral koberec… hihi.", "Ještě chvilku… ještě chvilku čůrám…", "Bzzz! Kopl jsem tě elektřinou! Hihi!", "To máš za to, že mi ubližuješ! Bzzz!", "Lalala… dneska si hraju sám.", "Koukej, jiskřičky! Hihi!", "Nech mě! Já… já nechtěl…"]
var naughty_t := 70.0
func naughty_act(reason := "") -> void:
	if S.dead or S.ragdoll or minced or has_meta("surgery") or caged or tied or freeze > 0 or sleeping: return
	var r := randf()
	if reason == "hurt" or r < 0.3: zap_player(reason == "hurt")
	elif r < 0.65: pee(true)
	else:
		cmd = ""; S.walkPause = 0.0; walk.target = Vector3(randf_range(-1.6, 1.6), 0, randf_range(-1.3, 1.0)); walk.wait = 0.2
		_speak(NAUGHTY[6], "idle", "nau6")
	stats.naughty = true
# Copper kopne hráče elektřinou (obrazovka zmodrá a zatřese se)
func zap_player(revenge := false) -> void:
	zap_cd = 0.0; electric_burst(true, false)
	main.shake = maxf(main.shake, 1.2)
	var cr := ColorRect.new(); cr.color = Color(0.45, 0.7, 1.0, 0.75); cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.ui.add_child(cr); cr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tw := cr.create_tween(); for i in 4: tw.tween_property(cr, "modulate:a", 0.15, 0.06); tw.tween_property(cr, "modulate:a", 1.0, 0.06)
	tw.tween_property(cr, "modulate:a", 0.0, 0.4); tw.tween_callback(cr.queue_free)
	main.msg("⚡ Copper tě kopl elektřinou!")
	var i := 5 if revenge else 4
	_speak(NAUGHTY[i], "idle", "nau%d" % i)
	stats.zapped_player = true

# neverbální zvuky: vzlyky při pláči, sténání/výkřiky při bolesti
var _sndp: AudioStreamPlayer3D
var cry_snd_t := 3.0
func play_snd(clip: String, vol := 0.0) -> void:
	var path := "res://assets/voice/co_%s.ogg" % clip
	if not voice_on or not ResourceLoader.exists(path): return
	if not _sndp: _sndp = AudioStreamPlayer3D.new(); _sndp.unit_size = 6.0; add_child(_sndp)
	if _sndp.playing and not clip.begins_with("snd_pain"): return
	_sndp.global_position = global_position + Vector3(0, 1, 0)
	_sndp.stream = load(path); _sndp.volume_db = vol; _sndp.pitch_scale = randf_range(0.97, 1.08); _sndp.play()
func pain_sound() -> void:
	if not COPPER or S.dead or sleeping or S.faintT > 0: return
	if Time.get_ticks_msec() / 1000.0 < talk_until: return
	play_snd("snd_pain%d" % [0, 2, 3, 4][randi() % 4], 2.0)
func _cmd_tick(dt: float) -> void:
	zap_cd -= dt
	if COPPER and S.cryT > 0 and not S.dead and not sleeping and S.faintT <= 0:
		cry_snd_t -= dt
		if cry_snd_t <= 0 and Time.get_ticks_msec() / 1000.0 > talk_until + 0.5:
			cry_snd_t = randf_range(2.0, 4.5); play_snd(["snd_sniff0", "snd_sniff1", "snd_cry3", "snd_cry1", "snd_cry4", "snd_sniff0"][randi() % 6], -3.0)
	if belly_hole and not S.dead:
		# s otevřeným bříškem nepřestane mít strach a brečí
		S.fear = maxf(S.fear, 80.0); S.cryT = maxf(S.cryT, 1.0); S.pain = maxf(S.pain, 50.0)
	if COPPER and not S.dead:
		naughty_t -= dt
		if naughty_t <= 0:
			naughty_t = randf_range(60.0, 130.0)
			if S.fear < 60 and main.tool not in ["shotgun", "bag"]: naughty_act()
	if cmd == "" or S.dead or S.ragdoll or has_meta("surgery"):
		if cmd == "lie" and not sleeping and (S.dead or has_meta("surgery")): cmd = ""
		return
	S.walkPause = maxf(S.walkPause, 0.5)
	if cmd == "lie":
		model.rotation.x = lerp(model.rotation.x, -PI / 2, minf(1.0, dt * 4.0)); sleep_y = lerp(sleep_y, 0.1, minf(1.0, dt * 4.0))
	elif model.rotation.x < -0.05 and not sleeping:
		model.rotation.x = lerp(model.rotation.x, 0.0, minf(1.0, dt * 4.0)); sleep_y = lerp(sleep_y, 0.0, minf(1.0, dt * 4.0))

# Copper umí elektřinu: výboj kolem sebe (na povel nebo když ho moc biješ)
func electric_burst(ordered := false, talk := true) -> void:
	if zap_cd > 0 or S.dead: return
	zap_cd = 4.0
	if not S.ragdoll and not sleeping and not tied:
		zap_a = ZAP_LEN; S.walkPause = maxf(S.walkPause, ZAP_LEN + 0.2); main.sfx("zap", -12, 1.9)
		await get_tree().create_timer(ZAP_CHARGE, false, true).timeout
		if not is_instance_valid(self) or S.dead: return
	var c := global_position + Vector3(0, 0.6, 0)
	for i in 6: main.spray(c, Vector3(randf() - 0.5, randf(), randf() - 0.5).normalized(), 8, "spark", 3.5, 0.007)
	var l := OmniLight3D.new(); l.light_color = Color(0.5, 0.75, 1.0); l.light_energy = 6.0; l.omni_range = 3.5; main.add_child(l); l.global_position = c
	var tw := l.create_tween(); tw.tween_property(l, "light_energy", 0.0, 0.5); tw.tween_callback(l.queue_free)
	_msp("shock_on", 0.6); get_tree().create_timer(0.5).timeout.connect(func(): if is_instance_valid(self): _msp("shock_on", 0.0))
	main.sfx("zap", 4, 1.2); main.shake = maxf(main.shake, 0.5); main._flash()
	stats.copper_zap = true
	if not talk: return
	if ordered:
		main.msg("⚡ Copper vypustil jiskry!")
		_speak(NAUGHTY[7], "idle", "nau7")
	else:
		main.msg("⚡ Copper se bránil elektřinou!")
		punch_combo = 0.0; S.walkPause = 1.0
		if randf() < 0.4: zap_player(true)
		else: _speak(NAUGHTY[8], "scared", "nau8")

var belly_cuts := 0
var belly_wound := {}
var guts_out := 0
func _belly_cut(point: Vector3, normal: Vector3, n: int) -> void:
	if COPPER and n == 0: n = 1
	belly_cuts += n
	if belly_cuts < 3 or guts_out >= 2: return
	belly_cuts = 0; guts_out += 1
	var o := _owner_bone(BN.hips if guts_out == 1 else BN.spine)
	var snp := surface_snap(o, point)
	var p: Vector3 = snp[0]; var nn: Vector3 = snp[1] if snp[1].length() > 0.5 else normal
	# velká otevřená rána
	add_wound(o, p, nn, -nn, true, 0.05, 0.05, 0.16)
	add_decal(o, p, nn, "bleed_%d" % randi_range(0, 3), 0.16, 15.0)
	# střeva vycházejí přímo z rány (bod na povrchu, kousek uvnitř)
	if not COPPER:
		main.spawn_guts(attach[o], p - nn * 0.012, nn + Vector3.DOWN * 0.4, 14 if guts_out == 1 else 10)
		main.spill_organs(p + nn * 0.03, nn, guts_out > 1)
	belly_wound = {node = attach[o], local = attach[o].global_transform.affine_inverse() * p}
	if COPPER: _open_belly_hole(o, p, nn)
	else: _belly_interior(attach[o], p, nn)
	stats.guts = true
	main.msg("Vnitřnosti venku!")
	if not S.dead:
		S.pain = 110.0; S.fear = 100.0; S.cryT = 12.0; S.nausea = min(100.0, S.nausea + 40.0)
		_speak("Moje bříško…!", "pain", "n_belly")

# vnitřnosti vidět uvnitř otevřeného břicha (drží na těle, hýbou se s ním)
func _belly_interior(par: Node3D, p: Vector3, nn: Vector3) -> void:
	var root := Node3D.new(); par.add_child(root); root.global_position = p - nn * 0.035
	var x := nn.cross(Vector3.UP if absf(nn.y) < 0.9 else Vector3.RIGHT).normalized(); var y := x.cross(nn).normalized()
	root.global_basis = Basis(x, y, nn)
	var cav := MeshInstance3D.new(); var cs := SphereMesh.new(); cs.radius = 0.075; cs.height = 0.12; cav.mesh = cs
	var cm := StandardMaterial3D.new(); cm.albedo_color = Color(0.32, 0.0, 0.03); cm.roughness = 0.3; cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cav.material_override = cm; cav.scale = Vector3(1.1, 1.3, 0.7); root.add_child(cav)
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("ef86a2"); gm.roughness = 0.15; gm.clearcoat_enabled = true; gm.clearcoat = 1.0
	var gm2 := gm.duplicate(); gm2.albedo_color = Color("d9607f")
	# klubko střev
	for i in 9:
		var g := MeshInstance3D.new(); var c := CapsuleMesh.new(); c.radius = 0.016; c.height = 0.07; g.mesh = c
		g.material_override = gm if i % 2 == 0 else gm2; root.add_child(g)
		var a := i * 1.3
		g.position = Vector3(cos(a) * 0.035, sin(a) * 0.045 - 0.01, 0.012 + 0.006 * (i % 3))
		g.rotation = Vector3(randf() * PI, randf() * PI, a)
	# žaludek a játra
	for e in [[Color("c94e6a"), Vector3(-0.03, 0.04, 0.01), Vector3(0.035, 0.028, 0.022)], [Color("7a1426"), Vector3(0.035, 0.045, 0.0), Vector3(0.04, 0.022, 0.02)]]:
		var o := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 1.0; sm.height = 2.0; o.mesh = sm
		var om := StandardMaterial3D.new(); om.albedo_color = e[0]; om.roughness = 0.2; o.material_override = om
		o.position = e[1]; o.scale = e[2]; root.add_child(o)
	belly_inside = root

var belly_inside: Node3D
# otvor v bříšku: shader vyřízne přední stěnu, uvnitř jsou vidět orgány; dá se roztáhnout
var belly_hole: Node3D = null
var hole_open := 0.0
var hole_want := 0.0
var hole_nl := Vector3.FORWARD
var hole_ul := Vector3.UP
func _open_belly_hole(o: int, p: Vector3, nn: Vector3) -> void:
	if belly_hole and is_instance_valid(belly_hole): hole_want = minf(1.0, hole_want + 0.3); return
	var sp: int = BN.spine
	belly_hole = Node3D.new(); attach[sp].add_child(belly_hole); belly_hole.global_position = p
	var inv: Basis = attach[sp].global_basis.inverse()
	hole_nl = (inv * nn).normalized(); hole_ul = (inv * Vector3.UP).normalized()
	hole_open = 0.05; hole_want = 0.35
	_ensure_insides()
	if insides.has("spine"): insides.spine.visible = true
	if insides.has("hips"): insides.hips.visible = true
var eaten_organs := 0
# zhroucení: s otevřeným bříškem to někdy nevydrží, sám si vyrve vnitřnosti a sní je
var breakdown_t := 40.0
var breakdown_n := 0
var breakdown_step := 0.0
func _breakdown_tick(dt: float) -> void:
	if not COPPER or S.dead or not belly_hole or S.ragdoll or hole_open < 0.3: return
	if breakdown_n > 0:
		if S.vomitT > 0 or gag_t > 0: breakdown_step = maxf(breakdown_step, 0.8); return
		breakdown_step -= dt
		if breakdown_step <= 0:
			breakdown_step = randf_range(4.2, 5.0); breakdown_n -= 1
			S.pain = 110.0; S.fear = 100.0; S.cryT = 10.0; S.walkPause = 4.0
			if randf() < 0.5: pain_sound()
			eat_own_organ(true)
		return
	breakdown_t -= dt
	if breakdown_t <= 0:
		breakdown_t = randf_range(35.0, 70.0)
		if randf() < 0.45:
			breakdown_n = randi_range(2, 4); breakdown_step = 1.2
			main.msg("Copper to nevydržel… rve si vnitřnosti")
			say("bcry", true)
func force_breakdown() -> void:
	# příkaz hráče: donutí ho, aby si sám rval vnitřnosti
	if cut_phase > 0 or eat_prop: return
	if not has_arms(): _speak(CMD_TXT.no, "pain", "cmd_no"); return
	if S.ragdoll and S.knockT <= 0: ragdoll_off()
	if not belly_hole: start_self_cut(); return   # bříško má zavřené → vezme si skalpel
	hole_want = maxf(hole_want, 0.5)
	if breakdown_n > 0: return
	S.fear = 100.0; S.cryT = 10.0
	var fi := randi() % 3; _speak(LINES_COPPER.forcebeg[fi], "beg", "forcebeg%d" % fi)
	main.msg("Nutíš Coppera, aby si vyrval vnitřnosti…")
	get_tree().create_timer(2.6).timeout.connect(func():
		if not is_instance_valid(self) or S.dead or not belly_hole: return
		if S.ragdoll: ragdoll_off()
		breakdown_n = randi_range(2, 3); breakdown_step = 0.4)
# z vlastního masa je mu zle: dáví se, slintá, svěsí uši a nakonec zvrací
var gag_t := 0.0; var own_eaten := 0
func _sick_own() -> void:
	if S.dead: return
	own_eaten += 1; S.nausea = minf(100.0, maxf(S.nausea, 55.0) + 22.0); S.cryT = maxf(S.cryT, 6.0)
	if S.ragdoll or S.vomitT > 0: return
	if own_eaten >= 2 and (own_eaten % 2 == 0 or breakdown_n <= 0) or S.nausea >= 100.0:
		gag_t = 0.0; get_tree().create_timer(0.35).timeout.connect(func(): if is_instance_valid(self) and not S.dead and S.vomitT <= 0: vomit())
	else:
		gag_t = 2.4; S.walkPause = maxf(S.walkPause, 3.0); main.msg("Je mu zle z vlastního masa…"); say("vomit", true)
func eat_own_organ(self_rip := false) -> void:
	if S.dead or not belly_hole: return
	if eat_prop: return
	# vezme orgán z otevřeného bříška do pacek a musí ho sníst
	var pool: Array = []
	for k in ["spine", "hips"]:
		if insides.has(k) and insides[k].visible:
			for o in insides[k].get_children(): if o.visible: pool.append(o)
	if pool.is_empty(): main.msg("V bříšku už nic není…"); breakdown_n = 0; return
	var org: MeshInstance3D = pool[randi() % pool.size()]
	eaten_organs += 1
	main.sfx("squish", 2, 0.8); main.spray(belly_hole.global_position, global_basis.z, 12, "blood", 1.4)
	happy_t = 0.0; S.cryT = 10.0
	var i: int = 4 if eaten_organs >= 6 else randi() % 4
	if self_rip and i != 4: var ri := randi() % 5; _speak(LINES_COPPER.rip[ri], "pain", "rip%d" % ri)
	else: _speak(LINES_COPPER.eatself[i], "pain", "eatself%d" % i)
	var done := func():
		if not is_instance_valid(self) or S.dead: return
		_sick_own()
	if can_hold():
		var cp := MeshInstance3D.new(); cp.mesh = org.mesh; cp.material_override = org.material_override; main.add_child(cp)
		cp.global_transform = org.global_transform
		var ext: float = (cp.global_basis * cp.mesh.get_aabb().size).abs()[(cp.global_basis * cp.mesh.get_aabb().size).abs().max_axis_index()]
		cp.global_basis = cp.global_basis.scaled(Vector3.ONE * clampf(0.1 / maxf(ext, 0.001), 0.5, 3.0))
		hold_eat(cp, true, done)
	else: main.sfx("nom", 0, 0.9); done.call()
	org.visible = false
	if self_rip: main.msg("Sám si vyrval orgán a jí ho… (%d)" % eaten_organs)
	else: main.msg("Musí sníst vlastní orgán… (%d)" % eaten_organs); main.male("organ", true)
	stats.ate_own_organ = true
	if eaten_organs >= 9: get_tree().create_timer(4.0).timeout.connect(func(): if is_instance_valid(self) and not S.dead: S.dyingT = 4.0; say("dying", true))
func spread_belly() -> void:
	if not belly_hole: return
	hole_want = minf(1.0, hole_want + 0.22)
	if hole_want >= 0.55 and not gut_slipped:
		gut_slipped = true
		main.spawn_guts(attach[BN.spine], belly_hole.global_position - global_basis.z * 0.01, global_basis.z + Vector3.DOWN * 0.6, 12)
		main.msg("Z bříška vyklouzlo střevo – chyť ho rukou a tahej")
	main.sfx("squish", 2, 0.9); main.spray(belly_hole.global_position, global_basis.z, 10, "blood", 1.2)
	main.msg("Roztahuje bříško… (%d %%)" % int(hole_want * 100))
	stats.belly_spread = true
	if not S.dead: S.pain = minf(120.0, S.pain + 20.0); S.cryT = 8.0; say("pain", true)
func _update_hole(dt: float) -> void:
	if not belly_hole or not is_instance_valid(belly_hole):
		_msp("hole_c", Vector4(0, 0, 0, 0)); return
	hole_open = move_toward(hole_open, hole_want, dt * 0.8)
	var gb: Basis = attach[BN.spine].global_basis
	var c := belly_hole.global_position
	_msp("hole_c", Vector4(c.x, c.y, c.z, hole_open)); _msp("hole_n", (gb * hole_nl).normalized()); _msp("hole_u", (gb * hole_ul).normalized())
	_msp("hole_sz", Vector2(0.09, 0.08) * sc_fac())
func sc_fac() -> float:
	return 1.0
# trvalé vnitřnosti uvnitř těla (vidět v dírách a ranách)
var insides := {}
var omats: Array[ShaderMaterial] = []
const ORGAN_SH := preload("res://scripts/organ.gdshader")
var _lump: ArrayMesh
# jméno orgánu podle barvy -> vlastní model v res://assets/organs/<jméno>.glb (upravitelný v Blenderu)
const ORGAN_NAME := {"f2a7b6": "mozek", "e58a9c": "mozecek", "ef9aa8": "plice", "a0101f": "srdce", "d95a72": "zaludek", "6e1222": "jatra", "f08aa4": "strevo", "dc6e8c": "strevo", "6a1030": "slezina", "e7b08f": "slinivka", "8a1e2c": "ledvina", "e9c06a": "mechyr", "a8283a": "maso"}
var _organ_meshes := {}
func _organ_mesh(col: Color) -> Mesh:
	var nm: String = ORGAN_NAME.get(col.to_html(false), "")
	if nm != "":
		if _organ_meshes.has(nm): return _organ_meshes[nm]
		var path := "res://assets/organs/%s.glb" % nm
		if ResourceLoader.exists(path):
			var sc = load(path).instantiate()
			var mis: Array = sc.find_children("*", "MeshInstance3D", true, false)
			if not mis.is_empty(): _organ_meshes[nm] = mis[0].mesh; sc.free(); return _organ_meshes[nm]
			sc.free()
	if not _lump: _lump = main._lumpy_mesh()
	return _lump
func _organ(par: Node3D, pos: Vector3, sc: Vector3, col: Color, vein := 0.3, marble := 0.0) -> MeshInstance3D:
	var o := MeshInstance3D.new(); o.mesh = _organ_mesh(col)
	var custom := o.mesh != _lump
	if custom: vein *= 0.3; marble *= 0.3
	var m := ShaderMaterial.new(); m.shader = ORGAN_SH; m.set_shader_parameter("albedo", col); m.set_shader_parameter("vein", vein); m.set_shader_parameter("marble", marble); m.set_shader_parameter("use_vcol", 1.0 if custom else 0.0); omats.append(m)
	o.material_override = m; o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.position = pos; o.scale = sc; par.add_child(o); return o
func _gut_coil(par: Node3D, c: Vector3, r: float, n: int, col1: Color, col2: Color) -> void:
	# střevo jako hadice z kuliček: hadovitě se vine v kličkách vpředu v bříšku (ne uprostřed těla)
	if not _lump: _lump = main._lumpy_mesh()
	var rows := maxi(2, n / 4)
	var bead_r := r * 0.2
	var pts: Array = []
	for row in rows:
		var stp: float = r * 0.95 / maxf(1.0, rows - 1.0)
		var yo: float = r * 0.45 - row * stp
		var dirx := 1.0 if row % 2 == 0 else -1.0
		var steps := 9
		for j in steps:
			var u := float(j) / (steps - 1)
			var x := lerpf(-r * 0.75, r * 0.75, u) * dirx
			var bulge := cos(x / (r * 0.8) * 1.4) * r * 0.2          # vpředu víc, do stran se stáčí dozadu
			pts.append(c + L(x, yo + sin(u * TAU * 1.5 + row) * r * 0.07, r * 0.32 + bulge))
		# oblouk do další řady
		if row < rows - 1:
			var ex := r * 0.75 * dirx
			pts.append(c + L(ex + dirx * r * 0.12, yo - stp * 0.5, r * 0.3))
	for i in pts.size():
		var bead := MeshInstance3D.new(); bead.mesh = _lump
		var bm := ShaderMaterial.new(); bm.shader = ORGAN_SH; bm.set_shader_parameter("albedo", col1 if i % 2 == 0 else col2); bm.set_shader_parameter("vein", 0.15)
		bm.set_shader_parameter("wobble", 0.12); bm.set_shader_parameter("phase", float(i) * 0.6); omats.append(bm)
		var p: Vector3 = pts[i]
		bead.material_override = bm; bead.position = p; bead.scale = Vector3(bead_r * 1.25, bead_r, bead_r); par.add_child(bead)
var AX := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
func L(x: float, y: float, z: float) -> Vector3:
	return AX[0] * x + AX[1] * y + AX[2] * z
func _ensure_insides() -> void:
	if COPPER and insides.is_empty(): _build_insides()
func _build_insides() -> void:
	var meat := Color("a8283a")
	for k in ["head", "chest", "spine", "hips"]:
		if not BN.has(k) or not attach.has(BN[k]): continue
		var b: int = BN[k]; var r: float = seg_rad.get(b, 0.08) * 0.8; var mid: Vector3 = seg_dir[b] * seg_len[b] * 0.5
		var par := Node3D.new(); attach[b].add_child(par); insides[k] = par; par.visible = false   # schované, dokud se tělo neotevře
		var IB: Basis = attach[b].global_basis.inverse()
		AX = [(IB * global_basis.x).normalized(), (IB * Vector3.UP).normalized(), (IB * global_basis.z).normalized()]
		if k in ["spine", "hips"]: r *= 1.35; mid += AX[2] * r * 0.25
		match k:
			"head":
				_organ(par, mid + L(0, r * 0.15, 0), Vector3(r * 0.7, r * 0.55, r * 0.62), Color("f2a7b6"), 0.6)   # mozek
				_organ(par, mid + L(0, -r * 0.45, 0), Vector3(r * 0.3, r * 0.2, r * 0.3), Color("e58a9c"), 0.3)
			"chest":
				_organ(par, mid + L(-r * 0.42, r * 0.05, -r * 0.05), Vector3(r * 0.42, r * 0.62, r * 0.45), Color("ef9aa8"), 0.4)   # plíce
				_organ(par, mid + L(r * 0.42, r * 0.05, -r * 0.05), Vector3(r * 0.42, r * 0.62, r * 0.45), Color("ef9aa8"), 0.4)
				_organ(par, mid + L(r * 0.08, -r * 0.12, r * 0.25), Vector3(r * 0.3, r * 0.34, r * 0.28), Color("a0101f"), 0.5)   # srdce
			"spine":
				_organ(par, mid + L(-r * 0.35, r * 0.25, r * 0.05), Vector3(r * 0.42, r * 0.3, r * 0.32), Color("d95a72"), 0.3)   # žaludek
				_organ(par, mid + L(r * 0.38, r * 0.3, 0), Vector3(r * 0.5, r * 0.26, r * 0.35), Color("6e1222"), 0.2)   # játra
				_gut_coil(par, mid + L(0, -r * 0.45, 0), r * 0.55, 8, Color("f08aa4"), Color("dc6e8c"))
				_organ(par, mid + L(-r * 0.6, r * 0.05, -r * 0.1), Vector3(r * 0.16, r * 0.26, r * 0.14), Color("6a1030"), 0.3)   # slezina
				_organ(par, mid + L(r * 0.1, r * 0.05, -r * 0.2), Vector3(r * 0.4, r * 0.12, r * 0.14), Color("e7b08f"), 0.2)   # slinivka
				_organ(par, mid + L(r * 0.15, r * 0.55, -r * 0.1), Vector3(r * 0.24, r * 0.26, r * 0.22), Color("a0101f"), 0.5)   # srdce (malé, nahoře v bříšku)
				for sx2 in [-1.0, 1.0]: _organ(par, mid + L(sx2 * r * 0.45, r * 0.6, -r * 0.25), Vector3(r * 0.26, r * 0.3, r * 0.22), Color("ef9aa8"), 0.4)   # plíce
			"hips":
				_gut_coil(par, mid + L(0, r * 0.1, 0), r * 0.65, 16, Color("f08aa4"), Color("dc6e8c"))
				for sx in [-1.0, 1.0]: _organ(par, mid + L(sx * r * 0.55, r * 0.2, -r * 0.4), Vector3(r * 0.2, r * 0.28, r * 0.18), Color("8a1e2c"), 0.3)   # ledviny
				_organ(par, mid + L(0, -r * 0.55, r * 0.1), Vector3(r * 0.24, r * 0.2, r * 0.2), Color("e9c06a"), 0.2)   # močový měchýř
		# kousky masa vyplňují mezery
		for i in 2:
			var a2 := i * 3.1 + 0.6
			_organ(par, mid + L(cos(a2) * r * 0.45, sin(a2) * r * 0.4, -r * 0.15), Vector3.ONE * r * 0.18, meat, 0.0, 1.0)
func knock(time: float) -> void:
	S.knockT = time; stats.fell_down = true; main.msg("Spadl na zem!" if COPPER else "Spadla na zem!"); ragdoll_on()

func hit_stump(stump: Node3D, point: Vector3, dir: Vector3) -> void:
	stump.set_meta("spurt", 2.5)
	main.spray(point, -dir, 18, "blood", 2.5)
	if not S.dead:
		S.pain = min(110.0, S.pain + 25.0); S.hitT = 0.35; S.walkPause = 4.0; say("pain")
	kb += Vector3(dir.x, 0, dir.z).normalized() * 0.8

func hurt_seg(b: int, d: float) -> void:
	var inf := seg_info(b)
	if inf.is_empty() or is_severed(b): return
	if not seg_hp.has(b): seg_hp[b] = 6.0 if inf.k == "head" else (3.0 if inf.depth == 0 else 2.0)
	seg_hp[b] -= d
	if seg_hp[b] < 2.0 and inf.depth == 0 and inf.k in ["head", "chest", "spine", "hips"]: _ensure_insides()
	if seg_hp[b] < 2.0 and insides.has(inf.k) and is_instance_valid(insides[inf.k]) and inf.depth == 0: insides[inf.k].visible = true
	if seg_hp[b] <= 0: sever(b)

func vomit() -> void:
	S.vomitT = VOMIT_LEN; S.nausea = 30.0; stats.vomit = true; main.msg("Je mu špatně…"); hurt_spot_t = 0.0
	if not S.dead: say("vomit", true)
	get_tree().create_timer(GAG_T).timeout.connect(func(): if is_instance_valid(self): main.sfx("vomit"); main.msg("Zvrací!"))
	# 3 vlny proudu, mezi nimi krátká pauza, nakonec dokapávání
	for i in 70:
		var wave := i / 24
		var tt := GAG_T + 0.25 + i * 0.03 + wave * 0.25
		get_tree().create_timer(tt).timeout.connect(func():
			if not is_instance_valid(self): return
			var strength := 1.0 - float(i % 24) / 30.0
			var f := global_transform.basis * Vector3(0, -0.35, 1).normalized()
			if S.ragdoll: f = Vector3(f.x, 0.2, f.z).normalized()
			main.spray(mouth_world(), f, 4, "vomit", 1.2 + 1.2 * strength, 0.016)
			if randf() < 0.6: main.spray(mouth_world(), f, 1, "chunk", 1.0 + strength, 0.012))
	for i in 25:
		get_tree().create_timer(GAG_T + 2.6 + i * 0.05).timeout.connect(func():
			if is_instance_valid(self): main.spray(mouth_world(), Vector3.DOWN, 1, "vomit", 0.2, 0.012))

# ---------- 3D rány: promáčkliny a řezy ----------
const MAXW := 24
var wounds: Array = []
func _owner_bone(b: int) -> int:
	var o := b
	while o >= 0 and not attach.has(o): o = sk.get_bone_parent(o)
	return o

# přichytí bod zásahu (na kapsli hitboxu) k nejbližšímu viditelnému povrchu
func surface_snap(o: int, point: Vector3) -> Array:
	var best := 1e9; var bp := point; var bn := Vector3.ZERO; var bd := -1
	for mi in meshes.size():
		var vd: Dictionary = vdata[mi]
		var vx: PackedVector3Array = vd.arr[Mesh.ARRAY_VERTEX]; var nx: PackedVector3Array = vd.arr[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = vd.arr[Mesh.ARRAY_BONES]; var ws: PackedFloat32Array = vd.arr[Mesh.ARRAY_WEIGHTS]
		var step: int = max(1, vx.size() / 1500)
		for v in range(0, vx.size(), step):
			var xf := _skin_xf(meshes[mi], vd, bones, ws, v)
			var wp := xf * vx[v]
			var d := wp.distance_squared_to(point)
			if d < best: best = d; bp = wp; bn = (xf.basis * nx[v]).normalized(); bd = vd.dom[v]
	return [bp, bn, bd]

# hitbox trupu přesahuje přes stehna/paže -> zjistit, kam zásah opravdu padl
func real_bone(b: int, point: Vector3) -> int:
	if b != BN.hips and b != BN.spine and b != BN.chest: return b
	var d: int = surface_snap(b, point)[2]
	if d < 0 or limb_of(d) == "" or limb_of(d) == "head": return b
	while d >= 0 and (not hitbox.has(d) or is_severed(d)): d = sk.get_bone_parent(d)
	return d if d >= 0 else b

func add_wound(b: int, point: Vector3, normal: Vector3, dir: Vector3, cut: bool, r: float, depth: float, length := 0.0) -> void:
	if _no_marks: return
	var o := _owner_bone(b)
	if o < 0: return
	var snp := surface_snap(o, point)
	point = snp[0]
	if snp[1].length() > 0.5: normal = snp[1]
	var n := normal.normalized() if normal.length() > 0.1 else -dir.normalized()
	var node: Node3D = attach[o]
	if COPPER and not cut:
		if o == BN.head: depth *= 0.3; r *= 0.8    # obličej se nemačká do placky
		else: depth *= 1.4; r *= 1.15
	if not cut:
		# opakovaný úder do stejného místa promáčkne víc
		for w in wounds:
			if not w.cut and w.bone == o and is_instance_valid(w.a) and w.a.global_position.distance_to(point) < w.r * 0.7:
				w.d = min(w.d + depth * (0.8 if COPPER else 0.6), w.r * ((0.35 if o == BN.head else 0.9) if COPPER else 0.9)); w.r = min(w.r * 1.1, r * (2.0 if COPPER else 1.6)); w.t = 0.0
				return
	var na := Node3D.new(); node.add_child(na); na.global_position = point - n * 0.004
	var nb := na
	if cut:
		var tg := n.cross(dir.normalized()) if absf(n.dot(dir.normalized())) < 0.95 else n.cross(Vector3.UP)
		if tg.length() < 0.01: tg = n.cross(Vector3.RIGHT)
		tg = tg.normalized().rotated(n, randf_range(-0.5, 0.5))
		nb = Node3D.new(); node.add_child(nb)
		na.global_position = point - tg * length * 0.5; nb.global_position = point + tg * length * 0.5
	wounds.append({a = na, b = nb, r = r, d = depth, cut = cut, t = 0.0, bone = o, node = node, nl = node.global_basis.inverse() * (-n)})
	while wounds.size() > MAXW:
		var w: Dictionary = wounds.pop_front()
		if is_instance_valid(w.a): w.a.queue_free()
		if is_instance_valid(w.b): w.b.queue_free()

func _update_wounds(dt: float) -> void:
	if meshes.is_empty(): return
	var inv := Transform3D.IDENTITY
	var k := 1.0
	var A := PackedVector4Array(); var B := PackedVector4Array(); var N := PackedVector4Array()
	for w in wounds:
		if not is_instance_valid(w.a) or not is_instance_valid(w.node): continue
		w.t += dt
		# zhoupnutí po úderu: nejdřív hluboko, pak se vrátí na trvalou hloubku
		var sq: float = 1.0 + 1.3 * exp(-w.t * 7.0) * cos(w.t * 28.0) if not w.cut else min(1.0, w.t * 12.0)
		var pa: Vector3 = inv * w.a.global_position; var pb: Vector3 = inv * w.b.global_position
		var dn: Vector3 = (inv.basis * (w.node.global_basis * w.nl)).normalized()
		A.append(Vector4(pa.x, pa.y, pa.z, w.r * k)); B.append(Vector4(pb.x, pb.y, pb.z, 1.0 if w.cut else 0.0))
		N.append(Vector4(dn.x, dn.y, dn.z, w.d * k * sq))
	while A.size() < MAXW: A.append(Vector4.ZERO); B.append(Vector4.ZERO); N.append(Vector4.ZERO)
	_msp("w_a", A); _msp("w_b", B); _msp("w_n", N)
	_msp("wound_n", mini(wounds.size(), MAXW))
	_update_shave(dt)
	_update_specials(dt); _update_dynamite(dt)

# ---------- decaly (rány) ----------
var decals: Array[Decal] = []
var bleeders: Array[Decal] = []
func add_decal(b: int, point: Vector3, normal: Vector3, tex: String, size: float, bleed := 0.0) -> void:
	if _no_marks: return
	var o := b
	while o >= 0 and not attach.has(o): o = sk.get_bone_parent(o)
	if o < 0: return
	var d := Decal.new()
	d.texture_albedo = load("res://assets/tex/decals/%s.png" % tex)
	d.size = Vector3(size, size * 1.5, size)
	d.cull_mask = L_CHAR
	d.upper_fade = 0.1; d.lower_fade = 0.1
	attach[o].add_child(d)
	var n := normal.normalized() if normal.length() > 0.1 else Vector3.UP
	var x := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(n)
	var bs := Basis(x, n, z).rotated(n, randf() * TAU)
	d.global_transform = Transform3D(bs, point)
	d.set_meta("bone", o)
	decals.append(d)
	if bleed > 0: d.set_meta("bleed", bleed); bleeders.append(d)
	if decals.size() > 90:
		var old: Decal = decals.pop_front()
		bleeders.erase(old); old.queue_free()

# =====================================================================
# USEKNUTÍ
# =====================================================================
func sever(root: int) -> void:
	if is_severed(root) or S.dead and root == BN.head and is_severed(BN.head): return
	var inf := seg_info(root)
	if inf.is_empty(): return
	severed.append(root)
	var joint: Vector3 = (sk.global_transform * sk.get_bone_global_pose(root)).origin
	# 1) rozdělení geometrie
	var piece_v := PackedVector3Array(); var piece_n := PackedVector3Array(); var piece_uv := PackedVector2Array(); var piece_i := PackedInt32Array()
	for mi in meshes.size():
		var m := meshes[mi]; var vd: Dictionary = vdata[mi]
		var arr: Array = vd.arr
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array(); var take := PackedInt32Array()
		for q in range(0, idx.size(), 3):
			var inl := in_subtree(vd.dom[idx[q]], root) and in_subtree(vd.dom[idx[q + 1]], root) and in_subtree(vd.dom[idx[q + 2]], root)
			if inl: take.append_array([idx[q], idx[q + 1], idx[q + 2]])
			else: keep.append_array([idx[q], idx[q + 1], idx[q + 2]])
		if take.is_empty(): continue
		# zapečená (skinnovaná) poloha vrcholů kusu
		var vx: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var nx: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var remap := {}
		for v in take:
			if not remap.has(v):
				var xf := _skin_xf(m, vd, bones, ws, v)
				remap[v] = piece_v.size()
				piece_v.append(xf * vx[v]); piece_n.append((xf.basis * nx[v]).normalized()); piece_uv.append(uv[v])
			piece_i.append(remap[v])
		arr = arr.duplicate(); arr[Mesh.ARRAY_INDEX] = keep; vd.arr = arr
		var am := ArrayMesh.new()
		if keep.size() > 0: am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.mesh = am
	# 2) vypnout hitboxy a fyzické články kusu
	for b in hitbox.keys():
		if in_subtree(b, root):
			hitbox[b].queue_free(); hitbox.erase(b)
	for b in pbone:
		if in_subtree(b, root): pbone[b].collision_layer = 0; pbone[b].collision_mask = 0
	for w in wounds.duplicate():
		if in_subtree(w.bone, root):
			wounds.erase(w)
			if is_instance_valid(w.a): w.a.queue_free()
			if is_instance_valid(w.b): w.b.queue_free()
	for d in decals.duplicate():
		if in_subtree(d.get_meta("bone"), root): decals.erase(d); bleeders.erase(d); d.queue_free()
	# 3) kus jako RigidBody
	var r := 0.03
	if piece_v.size() > 3:
		var ds: Array[float] = []
		for p in piece_v: ds.append(p.distance_to(joint))
		ds.sort(); r = clamp(min(ds[int(ds.size() * 0.12)], seg_rad.get(root, 0.05) * 1.15), 0.01, 0.05 if inf.k.begins_with("ear") else 0.12)
		var dir_out := (joint - hips_pos()); dir_out.y = 0
		var pm: ShaderMaterial = mat.duplicate(); pm.set_shader_parameter("wound_n", 0)
		main.spawn_piece(piece_v, piece_n, piece_uv, piece_i, pm, joint, dir_out.normalized(), r, inf.name)
	# 4) pahýl na těle
	var parent := sk.get_bone_parent(root)
	while parent >= 0 and not attach.has(parent): parent = sk.get_bone_parent(parent)
	if parent >= 0:
		var st: StaticBody3D = main.make_stump(r)
		attach[parent].add_child(st)
		var along: Vector3 = ((sk.global_transform * sk.get_bone_global_pose(root)).origin - (sk.global_transform * sk.get_bone_global_pose(sk.get_bone_parent(root))).origin).normalized()
		st.global_position = joint
		if along.length() > 0.1: st.global_basis = Basis(Quaternion(Vector3.UP, along))
		st.set_meta("spurt", 4.0); st.set_meta("char", true)
		stumps.append(st)
	main.spray(joint, Vector3.UP, 40, "blood", 3.0)
	main.spray(joint, Vector3.UP, 12, "flesh", 2.0, 0.02)
	# brutální rozstřik: víc krve, kusy masa a louže
	main.spray(joint, Vector3.UP + Vector3(randf() - 0.5, 0, randf() - 0.5), 60, "blood", 4.0, 0.022)
	main.spray(joint, Vector3.UP, 10, "flesh", 3.0, 0.028)
	main.puddle(Vector3(joint.x, 0, joint.z), "blood", randf_range(0.35, 0.5))
	main.shake = maxf(main.shake, 0.6)
	if insides.has(inf.k) and is_instance_valid(insides[inf.k]): insides[inf.k].visible = false
	main.sfx("chop")
	S.pain = 100.0; S.fear = 100.0; S.hitT = 0.8; S.cryT = 9.0
	stats.severed = stats.get("severed", 0) + 1
	if inf.depth > 0: stats.partial = true
	stats["cut_" + inf.k.trim_suffix("R").trim_suffix("L")] = true
	if main.tool in ["pistol", "shotgun"]: stats.shot_sever = true
	if inf.k == "head" and inf.depth == 0:
		S.dead = true; main.msg("K.O. — stiskni „Uzdravit“"); ragdoll_on()
	else:
		main.msg("Useknuto: %s!" % inf.name); say_sever(inf.k)
	event.emit("sever")

func _skin_xf(m: MeshInstance3D, vd: Dictionary, bones: PackedInt32Array, ws: PackedFloat32Array, v: int) -> Transform3D:
	var acc := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	var per: int = vd.per; var tot := 0.0
	for c in per:
		var w := ws[v * per + c]
		if w <= 0.0: continue
		var bind := bones[v * per + c]
		var sb: int = vd.bindmap[bind]
		var xf := sk.get_bone_global_pose(sb) * m.skin.get_bind_pose(bind)
		acc.basis.x += xf.basis.x * w; acc.basis.y += xf.basis.y * w; acc.basis.z += xf.basis.z * w; acc.origin += xf.origin * w
		tot += w
	if tot <= 0: return sk.global_transform
	return sk.global_transform * acc

# =====================================================================
# PROCEDURÁLNÍ ANIMACE
# =====================================================================
func kick(b: int, s: float) -> void:
	if b < 0: return
	spring_v[b] += Vector3(randf() - 0.5, (randf() - 0.5) * 0.5, randf() - 0.5) * s

func kick_tree(b: int, s: float) -> void:
	kick(b, s)
	for c in sk.get_bone_children(b): kick_tree(c, s * 0.85)

func _pose(dt: float) -> Dictionary:
	var P := {}
	var sw := sin(t * 1.6); var br := sin(t * (2.0 + S.fear / 25.0))
	P[BN.armR] = Vector3(0, 0, 1.15 + br * 0.04); P[BN.armL] = Vector3(0, 0, -1.15 - br * 0.04)
	P[BN.head] = Vector3(0.03 * sw, 0, 0.06 * sin(t * 0.9)); P[BN.spine] = Vector3(0.02 * br, 0.05 * sw, 0)
	P[BN.tail] = Vector3(0, 0.5 * sin(t * (1.0 if S.fear > 40 else 7.0)), 0)
	var calm: bool = S.pain < 15 and S.fear < 25
	if calm and sin(t * 0.35) > 0.93: P[BN.armR] = Vector3(0, 0, -0.6 + 0.35 * sin(t * 10.0)); P[BN.head].z = 0.15
	if guard_t > 0 and not S.dead:
		# kryje si obličej rukama a couvá
		P[BN.armR] = Vector3(1.1, 0, -0.5); P[BN.armL] = Vector3(1.1, 0, 0.5); P[BN.spine].x = 0.3; P[BN.head].x = 0.35
		if BN.has("foreR"): P[BN.foreR] = Vector3(1.2, 0, 0); P[BN.foreL] = Vector3(1.2, 0, 0)
	elif S.fear > 45: P[BN.armR] = Vector3(0.5, 0, 0.5); P[BN.armL] = Vector3(0.5, 0, -0.5); P[BN.spine].x = 0.25; P[BN.head].x = 0.2
	if S.pain > 55: P[BN.armR] = Vector3(0.9, 0, 0.7); P[BN.armL] = Vector3(0.9, 0, -0.7); P[BN.spine].x = 0.3
	if S.hitT > 0: P[BN.spine].x = -0.25; P[BN.head].x = -0.25; P[BN.armR].z = 0.3; P[BN.armL].z = -0.3
	if S.dizzyT > 0: P[BN.head].z = 0.25 * sin(t * 5.0); P[BN.spine].z = 0.12 * sin(t * 5.0 + 1.0)
	hurt_spot_t -= dt; flinch_t -= dt; hit_streak = maxf(0.0, hit_streak - dt * 0.15)
	if eat_floor_t > 0:   # předklon k zemi a chroupání
		eat_floor_t -= dt
		P[BN.spine].x = 0.95; P[BN.head].x = 0.45 + 0.18 * absf(sin(t * 16.0)); P[BN.head].z = 0.06 * sin(t * 8.0)
		P[BN.armR] = Vector3(1.35, 0, 0.35); P[BN.armL] = Vector3(1.35, 0, -0.35)
		talking = maxf(talking, 0.1)
	if has_meta("surgery"):   # přivázaná na operačním stole, cuká sebou
		P[BN.armR] = Vector3(0.15, 0, 0.9 + 0.12 * sin(t * 8.0)); P[BN.armL] = Vector3(0.15, 0, -0.9 - 0.12 * sin(t * 8.0 + 1.0))
		P[BN.head] = Vector3(-0.25 if not S.dead else 0.0, (0.35 * sin(t * 2.5)) if not S.dead else 0.6, 0)
		P[BN.spine] = Vector3(0.06 * sin(t * 5.0) if not S.dead else 0.0, 0, 0)
		P[BN.legR] = Vector3(0.12 * sin(t * 9.0), 0, 0.12); P[BN.legL] = Vector3(-0.12 * sin(t * 9.0), 0, -0.12); P[BN.shinR] = Vector3.ZERO; P[BN.shinL] = Vector3.ZERO
		if S.dead:
			for k in [BN.armR, BN.armL, BN.legR, BN.legL]: P[k] = Vector3(0, 0, P[k].z)
		P[BN.tail] = Vector3.ZERO
		return P
	if has_meta("guillo"):   # leží na břiše na gilotině, hlava zvednutá k hráči
		P[BN.armR] = Vector3(0.1, 0, 0.25 + 0.15 * sin(t * 9.0)); P[BN.armL] = Vector3(0.1, 0, -0.25 - 0.15 * sin(t * 9.0))
		P[BN.head] = Vector3(-1.05, 0.12 * sin(t * 3.0), 0); P[BN.spine] = Vector3(-0.15, 0, 0)
		P[BN.legR] = Vector3(0.1 * sin(t * 11.0), 0, 0.06); P[BN.legL] = Vector3(-0.1 * sin(t * 11.0), 0, -0.06); P[BN.shinR] = Vector3.ZERO; P[BN.shinL] = Vector3.ZERO
		P[BN.tail] = Vector3(0.3 * sin(t * 7.0), 0, 0)
		return P
	if sleeping:
		P[BN.armR] = Vector3(0.2, 0, 1.3); P[BN.armL] = Vector3(0.2, 0, -1.3)
		P[BN.head] = Vector3(0.05, 0.25, 0.04 * sin(t * 0.6)); P[BN.spine] = Vector3(0.05 * sin(t * 1.3), 0, 0)
		P[BN.legR] = Vector3(0, 0, 0.08); P[BN.legL] = Vector3(0, 0, -0.08); P[BN.shinR] = Vector3.ZERO; P[BN.shinL] = Vector3.ZERO
		P[BN.tail] = Vector3.ZERO
		return P
	if kneel > 0.01:
		# plynulé kleknutí (prosí) nebo posazení na zem (povel Sedni)
		sit_w = lerpf(sit_w, 0.0 if begging else 1.0, 1.0 - exp(-6.0 * dt)); var kn := smoothstep(0.0, 1.0, kneel); var bow := sin(PI * kn) * 0.22
		P[BN.legR] = Vector3(0.45, 0, -0.1).lerp(Vector3(1.5, 0, -0.22), sit_w) * kn; P[BN.legL] = Vector3(0.45, 0, 0.1).lerp(Vector3(1.5, 0, 0.22), sit_w) * kn
		P[BN.shinR] = Vector3(-1.98, 0, 0).lerp(Vector3(-0.12, 0, 0), sit_w) * kn; P[BN.shinL] = P[BN.shinR]
		P[BN.spine] = P[BN.spine].lerp(Vector3(0.1 + 0.05 * sin(t * 2.4), 0, 0.045 * sin(t * 1.9)), kn); P[BN.spine].x += bow
		P[BN.head] = P[BN.head].lerp(Vector3(-0.2 + 0.05 * sin(t * 2.4 - 0.6), 0.1 * sin(t * 1.1), 0.13 * sin(t * 1.3)), kn)
		P[BN.tail] = P[BN.tail].lerp(Vector3(0.35, 0, 0.12 * sin(t * (12.0 if begging else 4.0))), kn)
		if begging: _ears(P, 0.05, 0.62 * kn, 0.03)
	if tied:
		P[BN.armR] = Vector3(-0.7, 0, 0.55); P[BN.armL] = Vector3(-0.7, 0, -0.55)
		P[BN.spine].z = 0.22 * sin(t * 6.0); P[BN.head].z = 0.15 * sin(t * 6.0 + 1.0)
	if caged and not tied:
		P[BN.armR] = Vector3(1.3, 0, 0.35 + 0.12 * sin(t * 9.0)); P[BN.armL] = Vector3(1.3, 0, -0.35 - 0.12 * sin(t * 9.0))
	if freeze > 0 and freeze < 1: P[BN.spine].z += 0.05 * sin(t * 40.0) * freeze; P[BN.head].z += 0.06 * sin(t * 43.0) * freeze
	var crying: bool = S.vomitT <= 0 and eat_floor_t <= 0 and (S.cryT > 0 or S.limp != "" or S.pain > 80)
	if crying:
		stats.cried = true
		P[BN.head].x += 0.12 * absf(sin(t * 7.0)); P[BN.spine].x += 0.06 * sin(t * 14.0)
		P[BN.armR] = Vector3(1.1, 0, 0.6); P[BN.armL] = Vector3(1.1, 0, -0.6)
		if randf() < 8.0 * dt: main.spray(mouth_world() + Vector3(0, 0.06, 0), Vector3.DOWN * 0.2, 1, "tear", 0.4, 0.008)
	# slepá: ruce natažené před sebe, šmátrá, otáčí hlavou a poslouchá
	var bl := blind()
	if bl == 1 and not S.dead: P[BN.head].z += 0.18; P[BN.head].y += 0.25 * sin(t * 0.8)
	if bl == 2 and not S.dead and S.vomitT <= 0 and S.hitT <= 0:
		P[BN.armR] = Vector3(1.25 + 0.18 * sin(t * 3.1), 0.2 * sin(t * 2.2), 0.15 + 0.2 * sin(t * 2.6))
		P[BN.armL] = Vector3(1.25 + 0.18 * sin(t * 2.7 + 1.0), -0.2 * sin(t * 2.0 + 0.5), -0.15 - 0.2 * sin(t * 2.4 + 1.3))
		if BN.has("foreR"): P[BN.foreR] = Vector3(0.25 + 0.2 * sin(t * 5.0), 0, 0)
		if BN.has("foreL"): P[BN.foreL] = Vector3(0.25 + 0.2 * sin(t * 4.6 + 1.0), 0, 0)
		var look: float = 0.7 * sin(t * 0.9) + 0.25 * sin(t * 2.3)
		if walk.speed < 0.05: look = 0.9 * sin(t * 1.4)   # při zastavení se rychleji rozhlíží / poslouchá
		P[BN.head] = Vector3(-0.18 + 0.06 * sin(t * 1.7), look, 0.22 * sin(t * 0.7))
		P[BN.spine] = Vector3(0.14, -look * 0.25, 0.04 * sin(t * 1.1))
		P[BN.tail] = Vector3(0, 0.25 * sin(t * 2.0), 0)
	if move_w > 0.01: _pose_walk(P, bl)
	if breakdown_n > 0 and paw_hold_t <= 0:
		var rr: float = 0.5 + 0.5 * sin(t * 5.0)
		P[BN.armR] = Vector3(0.8 + rr * 0.4, 0, 0.8); P[BN.armL] = Vector3(0.8 + (1.0 - rr) * 0.4, 0, -0.8)
		P[BN.foreR] = Vector3(1.0, 0, 0); P[BN.foreL] = Vector3(1.0, 0, 0); P[BN.head] = Vector3(0.35, 0, 0)
	if lead_side != "":
		P[BN["arm" + lead_side]] = Vector3(1.1, 0, 0.45 if lead_side == "R" else -0.45); P[BN["fore" + lead_side]] = Vector3(0.2, 0, 0)
	ik_key.R = ""; ik_key.L = ""; hop_y = 0.0
	if paw_hold_t > 0 or cut_phase >= 2: _pose_paws(P, dt)
	elif COPPER and breakdown_n > 0 and hole_open > 0.1:
		var rj := absf(sin(t * 5.0)) * 0.03
		touch("R", "at", _bpt("spine", Vector3(-0.035, 0.42 + rj, 0.13))); touch("L", "at", _bpt("spine", Vector3(0.035, 0.45 - rj, 0.13)))
	elif S.vomitT > 0 and not S.dead: _pose_vomit(P)
	elif gag_t > 0 and paw_hold_t <= 0 and not S.dead: _pose_gag(P, 2.4 - gag_t, dt)
	elif zap_a > 0: _pose_zap(P, dt)
	elif shock_a > 0 and not S.dead: _pose_shocked(P)
	elif COPPER and guard_t > 0 and not begging and not S.dead and (hurt_spot_t <= 0 or hurt_spot in ["head", "chest"]): touch("R", "face"); touch("L", "face")
	elif begging and kneel > 0.35 and not S.dead and hurt_spot_t <= 0 and not tied:
		# sepjaté packy před hrudníkem, prosebně jimi potřásá
		var pr := _bpt("chest", Vector3(0, 0.485, 0.17)) + Vector3.UP * (0.014 * sin(t * 8.5) + 0.02 * sin(t * 2.4))
		touch("R", "at", pr - global_basis.x * 0.036); touch("L", "at", pr + global_basis.x * 0.036)
	elif poop_t > 0 and not S.dead: _pose_poop(P)
	elif pee_t > 0 and not pee_big and not S.dead: _pose_pee(P)
	else:
		paw_raise = 0.0; paw_clock = 0.0
		if S.vomitT <= 0 and S.hitT <= 0.12 and breakdown_n <= 0 and lead_side == "": _pose_hurt(P)
		if COPPER and hurt_spot_t <= 0 and S.vomitT <= 0 and S.hitT <= 0 and lead_side == "" and not S.dead and not tied and not caged and kneel < 0.05 and not has_meta("surgery") and eat_floor_t <= 0 and rage_t <= 0 and move_w < 0.1: _pose_idle_touch(P, dt)
	if move_w < 0.6: _pose_look(P)
	if gut_dodge_w > 0.01 and not S.dead:
		# uhýbá hlavou i trupem pryč od střev, kryje si obličej packami
		var w := gut_dodge_w
		var local: Vector3 = global_basis.inverse() * (gut_threat_pos - global_position)
		var side := signf(local.x) if absf(local.x) > 0.03 else 1.0
		P[BN.head] = Vector3(0.38 * w, -side * 0.95 * w, side * 0.38 * w)
		P[BN.spine] = Vector3(0.34 * w, -side * 0.35 * w, side * 0.22 * w)
		P[BN.armR] = Vector3(1.15, 0, -0.45); P[BN.armL] = Vector3(1.15, 0, 0.45)
		if BN.has("foreR"): P[BN.foreR] = Vector3(1.25, 0, 0); P[BN.foreL] = Vector3(1.25, 0, 0)
	if has_meta("dbgP"):
		var dp: Dictionary = get_meta("dbgP")
		for k in dp: P[BN[k]] = dp[k]
	return P

var move_w := 0.0; var run_w := 0.0; var _pw := 7.0; var shock_a := 0.0; var zap_a := 0.0
const ZAP_CHARGE := 0.6; const ZAP_LEN := 1.5
func _pose_walk(P: Dictionary, bl: int) -> void:
	# plynulý krok: koleno se ohýbá dozadu při přenášení nohy, tělo se pohupuje, uši a ocas dobíhají se zpožděním
	var ph: float = walk.phase; var w := move_w; var r := run_w
	var ar := 0.25 if S.limp == "R" else 1.0; var al := 0.25 if S.limp == "L" else 1.0
	var amp := lerpf(0.42, 0.85, r) * (0.6 if bl == 2 else 1.0)
	var sR := sin(ph); var sL := -sR; var cR := cos(ph); var cL := -cR
	var bend := lerpf(0.55, 1.35, r)
	var legR := Vector3((sR * amp + 0.10 * r) * ar, 0, 0.03); var legL := Vector3((sL * amp + 0.10 * r) * al, 0, -0.03)
	var kR := -(0.08 + pow(maxf(0.0, cR), 1.4) * bend) * ar; var kL := -(0.08 + pow(maxf(0.0, cL), 1.4) * bend) * al
	P[BN.legR] = P.get(BN.legR, Vector3.ZERO).lerp(legR, w); P[BN.legL] = P.get(BN.legL, Vector3.ZERO).lerp(legL, w)
	P[BN.shinR] = P.get(BN.shinR, Vector3.ZERO).lerp(Vector3(kR, 0, 0), w); P[BN.shinL] = P.get(BN.shinL, Vector3.ZERO).lerp(Vector3(kL, 0, 0), w)
	# chodidlo: nahoru při došlapu, dolů při odrazu
	P[BN.footR] = Vector3((0.28 * sR - 0.18 * maxf(0.0, -sR)) * w * ar, 0, 0); P[BN.footL] = Vector3((0.28 * sL - 0.18 * maxf(0.0, -sL)) * w * al, 0, 0)
	P[BN.spine] += Vector3((0.05 + 0.2 * r) * w + 0.03 * cos(2.0 * ph) * w, 0.12 * sR * w, 0.055 * sR * w)
	P[BN.head] += Vector3((-0.03 - 0.12 * r) * w - 0.045 * cos(2.0 * ph - 0.6) * w, -0.08 * sR * w, -0.07 * sin(ph - 0.35) * w)
	P[BN.tail] = P[BN.tail].lerp(Vector3(0.18 * cos(2.0 * ph) - 0.15 * r, 0, 0.55 * sin(ph - 0.8)), w)
	var side := 0
	for e in ["R", "L"]:
		var g := 1.0 if e == "R" else -1.0
		var back := -(0.10 + 0.5 * r)
		P[BN["ear" + e]] = Vector3(back + 0.13 * sin(2.0 * ph - 0.9), 0, g * (0.05 * sin(2.0 * ph - 0.5))) * w
		P[BN["ear2" + e]] = Vector3(back * 0.5 + 0.17 * sin(2.0 * ph - 1.7), 0, g * 0.05 * sin(2.0 * ph - 1.3)) * w
		P[BN["ear3" + e]] = Vector3(back * 0.4 + 0.2 * sin(2.0 * ph - 2.5), 0, 0) * w
		# ruce proti nohám, při běhu pokrčené v lokti
		var sw := (sL if e == "R" else sR) * lerpf(0.5, 0.95, r)
		if bl < 2 and lead_side != e:
			P[BN["arm" + e]] = P[BN["arm" + e]].lerp(Vector3(0.12, g * sw, g * lerpf(1.14, 0.98, r)), w)
			P[BN["fore" + e]] = P.get(BN["fore" + e], Vector3.ZERO).lerp(Vector3(lerpf(0.22, 1.15, r) + 0.18 * sw, 0, 0), w)
func _ears(P: Dictionary, x: float, droop: float, wob := 0.0) -> void:
	for e in ["R", "L"]:
		var g := 1.0 if e == "R" else -1.0
		P[BN["ear" + e]] = Vector3(x + wob * sin(t * 9.0), 0, g * droop); P[BN["ear2" + e]] = Vector3(x * 0.4 + wob * sin(t * 9.0 - 0.8), 0, g * droop * 0.6); P[BN["ear3" + e]] = Vector3(wob * sin(t * 9.0 - 1.6), 0, g * droop * 0.4)
func _pose_zap(P: Dictionary, dt: float) -> void:
	# nabije se (přikrčí, uši dozadu, chvěje se) → výskok s rozpaženýma rukama a jiskrami → otřepe se
	var e := ZAP_LEN - zap_a
	if e < ZAP_CHARGE:
		var c := smoothstep(0.0, ZAP_CHARGE, e); var j := sin(t * 47.0) * 0.05 * c
		P[BN.spine] = Vector3(0.38 * c, 0, j); P[BN.head] = Vector3(0.32 * c, 0, -j)
		P[BN.legR] = Vector3(0.55 * c, 0, -0.1); P[BN.legL] = Vector3(0.55 * c, 0, 0.1); P[BN.shinR] = Vector3(-1.0 * c, 0, 0); P[BN.shinL] = Vector3(-1.0 * c, 0, 0)
		touch("R", "chest"); touch("L", "chest"); _ears(P, -0.75 * c, 0.1 * c, 0.05); hop_y = -0.05 * c
		if randf() < 26.0 * c * dt:
			var a := randf() * TAU; main.spray(global_position + Vector3(cos(a) * 0.28, randf_range(0.2, 1.0), sin(a) * 0.28), Vector3.UP * 0.5, 1, "spark", 0.8, 0.005)
		return
	var q := (e - ZAP_CHARGE) / (ZAP_LEN - ZAP_CHARGE)
	var o := 1.0 - smoothstep(0.35, 0.8, q)
	hop_y = sin(clampf(q / 0.45, 0.0, 1.0) * PI) * 0.14
	P[BN.armR] = Vector3(0.1, 0, lerpf(1.1, -0.45, o)); P[BN.armL] = Vector3(0.1, 0, lerpf(-1.1, 0.45, o))
	P[BN.legR] = Vector3(0, 0, -0.35 * o); P[BN.legL] = Vector3(0, 0, 0.35 * o); P[BN.spine] = Vector3(-0.22 * o, 0, 0)
	var sh := sin(t * 38.0) * 0.16 * smoothstep(0.5, 0.65, q) * (1.0 - smoothstep(0.85, 1.0, q))
	P[BN.head] = Vector3(-0.22 * o, sh, sh); _ears(P, 0.12 * o, -0.35 * o + absf(sh)); P[BN.tail] = Vector3(0.7 * o, 0, sh * 3.0)
func _pose_shocked(P: Dictionary) -> void:
	if shock_t > 0:   # křeč: tuhé roztažené končetiny, uši nahoru, rychlý třes
		var j := sin(t * 71.0); var j2 := sin(t * 83.0 + 1.0)
		P[BN.armR] = Vector3(0.15 + j * 0.12, 0, 0.1 + j2 * 0.14); P[BN.armL] = Vector3(0.15 - j2 * 0.12, 0, -0.1 + j * 0.14)
		P[BN.foreR] = Vector3(0.25 + j2 * 0.2, 0, 0); P[BN.foreL] = Vector3(0.25 + j * 0.2, 0, 0)
		P[BN.legR] = Vector3(j * 0.08, 0, -0.28); P[BN.legL] = Vector3(j2 * 0.08, 0, 0.28)
		P[BN.spine] = Vector3(-0.12, j * 0.05, j2 * 0.05); P[BN.head] = Vector3(-0.2 + j * 0.05, 0, j2 * 0.08)
		_ears(P, 0.05 + j * 0.06, -0.3 + j2 * 0.08); P[BN.tail] = Vector3(0.8 + j * 0.2, j2 * 0.2, 0); hop_y = absf(j) * 0.012
	else:   # dozvuk: motá se, uši svěšené, občas sebou cukne
		var w := clampf(shock_a / 1.2, 0.0, 1.0); var tw := pow(maxf(0.0, sin(t * 3.7)), 14.0)
		P[BN.spine] = Vector3(0.18, 0, 0.12 * sin(t * 3.0)) * w; P[BN.head] = Vector3(0.2, 0.1 * sin(t * 2.0), 0.24 * sin(t * 3.0 - 0.6)) * w
		_ears(P, 0.1, 0.75 * w); P[BN.armR] = Vector3(0.25 + tw * 0.5, 0, 1.2); P[BN.armL] = Vector3(0.25 + tw * 0.4, 0, -1.2)
		if randf() < 0.12: main.spray(bone_xf(BN.head).origin + Vector3.UP * 0.32, Vector3.UP, 1, "smoke", 0.25, 0.03)
func _pose_poop(P: Dictionary) -> void:
	# dřepne si, zvedne ocásek, tlačí a stydí se
	var e := 3.4 - poop_t; var w := smoothstep(0.0, 0.5, e) * smoothstep(0.0, 0.4, poop_t); var push := pow(absf(sin((e - 0.55) / 0.8 * PI)), 2.0) if e > 0.55 and e < 3.0 else 0.0
	P[BN.legR] = Vector3(1.0, 0, -0.16) * w; P[BN.legL] = Vector3(1.0, 0, 0.16) * w; P[BN.shinR] = Vector3(-1.45, 0, 0) * w; P[BN.shinL] = P[BN.shinR]
	P[BN.spine] = Vector3(0.42 + 0.08 * push, 0, 0.012 * sin(t * 40.0) * push) * w; P[BN.head] = Vector3(-0.12 + 0.12 * push, 0, 0.05 * sin(t * 1.7)) * w
	P[BN.tail] = Vector3(1.05, 0, 0.06 * sin(t * 15.0)) * w; _ears(P, -0.15, (0.45 + 0.2 * push) * w, 0.02); touch("R", "belly"); touch("L", "belly"); hop_y = -0.075 * w
func _pose_pee(P: Dictionary) -> void:
	# stydí se: kolínka k sobě, přešlapuje, packy na tvářích, uši dolů; nakonec se otřese
	var w := sin(t * 7.5)
	if pee_t < 0.55:
		var j := sin(t * 42.0) * 0.12; P[BN.spine] = Vector3(0, 0, j); P[BN.head] = Vector3(0.05, j, -j); P[BN.tail] = Vector3(0.3, 0, j * 4.0); _ears(P, 0.0, 0.2 + j); return
	P[BN.legR] = Vector3(0.18 + 0.1 * maxf(0.0, w), 0, 0.17); P[BN.legL] = Vector3(0.18 + 0.1 * maxf(0.0, -w), 0, -0.17)
	P[BN.shinR] = Vector3(-0.38 - 0.2 * maxf(0.0, w), 0, 0); P[BN.shinL] = Vector3(-0.38 - 0.2 * maxf(0.0, -w), 0, 0)
	P[BN.spine] = Vector3(0.14, 0, 0.05 * w); P[BN.head] = Vector3(0.24, 0.16 * sin(t * 1.3), 0.05 * w); P[BN.tail] = Vector3(0.45, 0, 0.12 * sin(t * 16.0))
	_ears(P, 0.12, 0.7, 0.04); touch("R", "cheek"); touch("L", "cheek"); hop_y = -0.012
const GAG_T := 1.2; const VOMIT_LEN := 5.4
func _pose_gag(P: Dictionary, e: float, dt: float) -> void:
	var g := pow(absf(sin(e * 5.4)), 6.0); _ears(P, 0.2, 0.55, 0.03)
	P[BN.spine] = Vector3(0.12 + 0.24 * g, 0, 0.04 * sin(t * 2.6)); P[BN.head] = Vector3(0.1 - 0.12 * g, 0, 0.05 * sin(t * 20.0) * g + 0.08 * sin(t * 2.6)); hop_y = 0.02 * g
	touch("R", "face"); touch("L", "belly")
	if randf() < 5.0 * dt: main.spray(mouth_world(), Vector3.DOWN, 1, "tear", 0.2, 0.008)
func _pose_vomit(P: Dictionary) -> void:
	# zarazí se a drží si pusu → tři vlny → otře si pusu
	var e := maxf(0.0, VOMIT_LEN - S.vomitT); _ears(P, 0.2, 0.55, 0.03)
	if e < GAG_T: _pose_gag(P, e, 0.0); return
	var we := (e - GAG_T - 0.25) / 0.97
	if we < 3.1:
		var h := exp(-3.2 * fposmod(we, 1.0)) if we > 0 else 0.0
		P[BN.spine] = Vector3(0.42 + 0.3 * h, 0, 0.03 * sin(t * 25.0) * h); P[BN.head] = Vector3(0.12 + 0.25 * h, 0, 0)
		P[BN.legR] = Vector3(0.25, 0, -0.08); P[BN.legL] = Vector3(0.25, 0, 0.08); P[BN.shinR] = Vector3(-0.5, 0, 0); P[BN.shinL] = Vector3(-0.5, 0, 0)
		touch("R", "belly"); touch("L", "belly"); hop_y = -0.02 - 0.015 * h; return
	P[BN.spine] = Vector3(0.16, 0, 0.03 * sin(t * 2.5)); P[BN.head] = Vector3(0.12, 0.12 * sin(t * 11.0), 0); touch("R", "face"); touch("L", "belly")

func _animate(dt: float) -> void:
	var P := _pose(dt)
	move_w = lerpf(move_w, smoothstep(0.03, 0.22, walk.speed), 1.0 - exp(-7.0 * dt)); run_w = lerpf(run_w, smoothstep(0.55, 1.05, walk.speed), 1.0 - exp(-5.0 * dt))
	if zap_a > 0: zap_a -= dt
	shock_a = 2.6 if shock_t > 0 else maxf(0.0, shock_a - dt)
	_pw = lerpf(_pw, 34.0 if S.hitT > 0 or shock_t > 0 or zap_a > 0 else (24.0 if move_w > 0.15 else 7.0), 1.0 - exp(-10.0 * dt))
	var k := 1.0 - exp(-_pw * dt)
	for i in sk.get_bone_count():
		cur[i] = cur[i].lerp(P.get(i, Vector3.ZERO), k)
		var soft := limb_of(i) != "" and limb_of(i) != "head"
		spring_v[i] += -spring_a[i] * (22.0 if soft else 60.0) * dt
		spring_v[i] *= 1.0 - (2.5 if soft else 6.0) * dt
		spring_a[i] += spring_v[i] * dt
		spring_a[i] = spring_a[i].limit_length(1.2)
		var o: Vector3 = cur[i] + spring_a[i]
		sk.set_bone_pose_rotation(i, rest_q[i] * Quaternion.from_euler(o))
	if false:
		# (přesunuto) (a na ní navázané vrcholy) následuje boky
		var hx: Transform3D = sk.global_transform.affine_inverse() * pbone[BN.hips].global_transform
		var rootx := hx * sk.get_bone_rest(BN.hips).affine_inverse()
		sk.set_bone_pose_position(0, rootx.origin); sk.set_bone_pose_rotation(0, rootx.basis.get_rotation_quaternion())
	else:
		sk.set_bone_pose_position(0, sk.get_bone_rest(0).origin)
	if COPPER: _ik_step(dt)

# =====================================================================
# HLAVNÍ SMYČKA
# =====================================================================
func _physics_process(dt: float) -> void:
	t += dt
	if still: return
	S.pain = max(0.0, S.pain - (0.0 if S.dead else 5.0) * dt)
	S.fear = max(0.0, S.fear - 3.0 * dt); S.nausea = max(0.0, S.nausea - (0.0 if gag_t > 0 else 1.6 if own_eaten > 0 else 4.0) * dt); gag_t -= dt
	for k in ["hitT", "vomitT", "dizzyT", "faintT", "blinkT", "cryT", "knockT"]: S[k] -= dt
	S.walkPause = max(0.0, S.walkPause - dt)
	talking -= dt
	if rage_t > 0:
		rage_t -= dt
		S.pain = min(S.pain, 20.0); S.fear = 0.0; S.walkPause = 0.0
		var sc: float = 1.0 + 0.18 * min(1.0, rage_t) * (1.0 + 0.04 * sin(t * 18.0))
		model.scale = base_scale * sc
		_msp("blush_on", 1.0)
		if COPPER: model.scale = base_scale   # Copper: žádné žíly ani zvětšení, vypadá pořád stejně
		else: _msp("rage_on", clamp(rage_t, 0.0, 1.0))
		if rage_t <= 0:
			model.scale = base_scale; chase_on = false; rage_target = null; main.msg("Účinek injekce vyprchal")
			_msp("rage_on", 0.0)
			if has_meta("ate_poop"):
				remove_meta("ate_poop"); remove_meta("ate_parts"); remove_meta("drank")
				_speak("Fuj! Bleee…", "vomit", "vomit0"); main.msg("Došlo jí, že jedla hovínka…")
				S.nausea = 100.0; get_tree().create_timer(1.0).timeout.connect(func(): if not S.dead: vomit())
			elif has_meta("ate_parts") or has_meta("drank"):
				remove_meta("ate_parts"); remove_meta("drank")
				_speak("Já jsem jedla… sama sebe?!", "pain", "c_ateself"); main.msg("Došlo jí, co snědla a vypila…")
				S.nausea = 100.0; S.cryT = 6.0; get_tree().create_timer(1.5).timeout.connect(func(): if not S.dead: vomit())
			if has_meta("ate_copy"):
				remove_meta("ate_copy")
				_speak("To jsem… já?!", "pain", "c_me"); main.msg("Došlo jí, že snědla svou kopii…")
				S.cryT = 8.0; S.fear = 100.0; S.nausea = 100.0
				get_tree().create_timer(1.6).timeout.connect(func(): if not S.dead: vomit())
	if S.ragdoll: _ragdoll_guard()
	if S.dead:
		if dead_t == 0.0 and _vplayer and _vplayer.playing and _vplayer.get_meta("kind", "") not in ["faint", "dying"]: stop_voice()
		dead_t += dt
	else: dead_t = 0.0
	S.nextBlink -= dt
	if S.nextBlink < 0: S.blinkT = 0.14; S.nextBlink = 2.0 + randf() * 3.5 - S.fear / 50.0
	_set_face_now()
	# nohy: chybí jedna -> kulhá, chybí obě -> plazí se (ragdoll + síly)
	var lr := _leg_lost("legR"); var ll := _leg_lost("legL")
	S.fell = lr >= 0 and ll >= 0
	S.limp = "" if S.fell else ("R" if lr >= 0 else ("L" if ll >= 0 else ""))
	S.limp_depth = lr if lr >= 0 else ll
	if S.dyingT > 0:
		S.dyingT -= dt
		for b in [BN.spine, BN.head, BN.armR, BN.armL]:
			if randf() < 10.0 * dt and pbone.has(b): pbone[b].apply_central_impulse(Vector3(randf() - 0.5, randf() * 0.5, randf() - 0.5) * 0.4)
		if randf() < 3.0 * dt: main.puddle(hips_pos() + Vector3(randf() - 0.5, 0, randf() - 0.5) * 0.4, "blood", 0.3 + randf() * 0.3)
		if S.dyingT <= 0: S.dead = true; main.msg("Zemřela — stiskni „Uzdravit“"); event.emit("dead")
	var want_rag: bool = S.dead or S.dyingT > 0 or S.faintT > 0 or S.knockT > 0 or S.fell or S.held or S.ragT < 0.6 and S.ragdoll
	if want_rag and not S.ragdoll and (S.fell or S.dead or S.dyingT > 0): ragdoll_on()
	if S.ragdoll:
		S.ragT += dt
		if S.held: _drive_held(dt)
		if (S.fell or (S.knockT > 0.4 and S.fear > 60 and not S.held)) and not S.dead and S.dyingT <= 0 and S.faintT <= 0: _crawl(dt)
		var slow := true
		for b in pbone:
			if pbone[b].collision_layer != 0 and pbone[b].linear_velocity.length() > 0.4: slow = false
		if not want_rag and (slow or S.ragT > 3.5): ragdoll_off()   # pojistka: vždy se zvedne
	else:
		_move(dt)
		_animate(dt)
	if S.ragdoll:
		# skeleton musí být „dirty“, aby ragdoll modifikátor běžel; pózu neměníme
		for i in sk.get_bone_count(): sk.set_bone_pose_rotation(i, rest_q[i])
		# kořenová kost (a na ní navázané vrcholy, např. bílá kulička) následuje boky
		var hx: Transform3D = sk.global_transform.affine_inverse() * pbone[BN.hips].global_transform
		var rootx := hx * sk.get_bone_rest(BN.hips).affine_inverse()
		sk.set_bone_pose_position(0, rootx.origin); sk.set_bone_pose_rotation(0, rootx.basis.get_rotation_quaternion())
	_update_wounds(dt)
	_update_poop(dt)
	_update_elements(dt)
	_update_self_eat(dt)
	# krvácení z ran a pahýlů
	for d in bleeders:
		var left: float = d.get_meta("bleed") - dt
		d.set_meta("bleed", left)
		if left > 0 and randf() < 6.0 * dt: main.spray(d.global_position, Vector3.DOWN, 1, "blood", 0.3, 0.01)
	if nose_t > 0 and not is_severed(BN.head):
		nose_t -= dt
		if randf() < min(1.0, nose_t / 6.0) * 14.0 * dt:
			main.spray(nose_world() + global_basis.z * 0.01, Vector3.DOWN + global_basis.z * 0.3, 1, "blood", 0.35, 0.011)
	for s in stumps:
		if not is_instance_valid(s): continue
		var sp: float = s.get_meta("spurt", 0.0)
		if sp > 0:
			s.set_meta("spurt", sp - dt)
			var beat: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.009)
			if randf() < (8.0 + 45.0 * beat * beat) * dt * min(1.0, sp): main.spray(s.global_position + s.global_basis.y * 0.01, s.global_basis.y, 1, "blood", 0.8 + 2.4 * beat, 0.012)
		elif randf() < 2.0 * dt: main.spray(s.global_position, Vector3.DOWN, 1, "blood", 0.2, 0.009)

func _leg_lost(k: String) -> int:
	var d := -1
	for b in severed:
		if in_subtree(b, LIMB_ROOTS[k]):
			var i: int = seg_info(b).depth
			d = i if d < 0 else min(d, i)
	return d

var turn_v := 0.0
func _move(dt: float) -> void:
	if lead_side != "" and (S.ragdoll or S.dead or is_severed(BN["fore" + lead_side])): lead_side = ""
	var can: bool = walk_on and S.vomitT <= 0 and S.dizzyT <= 0 and (S.walkPause <= 0 or chase_on or food_on or lead_side != "")
	var want := 0.0
	if gut_dodge_w > 0.25 and not S.dead and not tied and not caged and not has_meta("surgery"):
		can = true
		var away: Vector3 = global_position - gut_threat_pos; away.y = 0
		if away.length() < 0.05: away = -global_basis.z
		walk.target = Vector3(clamp(global_position.x + away.normalized().x * 1.4, -2.2, 2.2), 0, clamp(global_position.z + away.normalized().z * 1.4, -2.2, 1.7))
		walk.wait = 0.6
	var hopping: bool = S.limp != "" and S.limp_depth == 0
	var bl := blind()
	if bl == 2 and not S.dead:
		blind_t -= dt
		if blind_t <= 0 and walk_on and S.walkPause <= 0:
			blind_t = randf_range(5.0, 9.0)
			var L: Array = [["Kde to jsem?", "dizzy1"], ["Au, nevidím!", "eye1"], ["Pomoc…", "crawl0"], ["Bojím se!", "scared1"], ["Nechci… prosím…", "scared0"], ["Nevidím…", "n_blind"]]
			var pick: Array = L[randi() % L.size()]
			_speak(pick[0], "scared", pick[1])
		# občas zakopne
		if can and walk.speed > 0.1 and randf() < dt * 0.04 and not S.ragdoll: knock(1.6); main.msg("Zakopla – nevidí!")
	if can:
		if lead_side != "": walk.target = Vector3(clamp(grab_target.x, -2.0, 2.0), 0, clamp(grab_target.z, -2.0, 1.6)); walk.wait = 0.3
		elif chase_on: walk.target = chase; walk.wait = 0.3
		elif food_on: walk.target = food_pos; walk.wait = 0.3
		var to: Vector3 = walk.target - global_position; to.y = 0
		var stopd := 0.35 if lead_side != "" else 0.5 if chase_on else (0.3 if food_on else 0.1)
		if bl == 2:
			# naráží do okraje: otočí se jinam
			if absf(global_position.x) > 2.3 or global_position.z > 1.85 or global_position.z < -2.3: walk.target = Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 0.8))
		if to.length() < stopd:
			walk.wait -= dt
			if walk.wait < 0:
				if bl == 2:
					# slepá: jen kousek náhodným směrem, pak se zastaví a poslouchá
					var ang := rotation.y + randf_range(-2.2, 2.2)
					walk.target = global_position + Vector3(sin(ang), 0, cos(ang)) * randf_range(0.3, 0.7); walk.wait = 1.8 + randf() * 2.5
				else: walk.target = Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.2, 1.0)); walk.wait = 1.5 + randf() * 3.0
		else:
			var d := wrapf(atan2(to.x, to.z) - rotation.y, -PI, PI)
			turn_v = lerpf(turn_v, clampf(d * 4.5, -3.4, 3.4) * (0.35 if bl == 2 else 1.0), 1.0 - exp(-7.0 * dt)); rotation.y += turn_v * dt
			if bl == 2: want = 0.16 if absf(d) < 0.9 else 0.04
			elif lead_side != "":
				# nechce si hrát: jde neochotně, občas se zapře a stáhne zpátky
				resist_t -= dt
				if resist_t <= 0:
					resist_t = randf_range(4.0, 8.0)
					if obey_t <= 0 and randf() < 0.6:
						balk_t = randf_range(0.8, 1.6); say("lead", true)
						if randf() < 0.35: main.male_line("mh", [1])
				balk_t -= dt
				want = 0.0 if balk_t > 0 else (clampf(to.length() * 1.4, 0.2, 0.8) * (1.0 if obey_t > 0 else 0.55) if absf(d) < 0.9 else 0.1)
			elif chase_on: want = (0.25 if S.limp != "" else 0.75) * (1.7 if rage_t > 0 else 1.0)
			else: want = (0.22 if hopping else (0.3 if S.limp != "" else (0.9 if S.fear > 30 else 0.45))) if absf(d) < 0.6 else 0.1
	elif S.walkPause > 0 and bl < 2:
		var c: Vector3 = get_viewport().get_camera_3d().global_position - global_position
		rotation.y += wrapf(atan2(c.x, c.z) - rotation.y, -PI, PI) * min(1.0, 3.0 * dt)
	if gut_dodge_w > 0.25 and can: want = maxf(want, 0.95 * gut_dodge_w)
	walk.speed = lerpf(walk.speed, want, 1.0 - exp(-(3.2 if want > walk.speed else 5.5) * dt))
	# délka kroku roste s rychlostí, takže nohy nekloužou
	if walk.speed > 0.02: walk.phase += walk.speed * dt * (14.0 if S.limp != "" else PI / lerpf(0.21, 0.34, smoothstep(0.2, 1.1, walk.speed)))
	global_position += global_basis.z * walk.speed * dt + kb * dt
	kb *= exp(-4.0 * dt)
	global_position.x = clamp(global_position.x, -2.5, 2.5); global_position.z = clamp(global_position.z, -2.5, 2.0)
	var bob: float = absf(sin(walk.phase)) * 0.06 * min(1.0, walk.speed * 3.0) if hopping else (0.011 * (1.0 + cos(2.0 * walk.phase)) * (1.0 - run_w) + absf(sin(walk.phase)) * 0.05 * run_w) * move_w
	model.position.y = FOOT + bob + sleep_y - smoothstep(0.0, 1.0, kneel) * lerpf(0.092, 0.205, sit_w) + hop_y
	var lean := 0.0
	if S.limp != "": lean = (-1.0 if S.limp == "R" else 1.0) * (0.22 if hopping else 0.1) * (0.5 + 0.5 * sin(walk.phase)) * min(1.0, walk.speed * 3.0)
	model.rotation.z = lerp(model.rotation.z, sin(t * 6.0) * 0.08 if S.dizzyT > 0 else lean - turn_v * 0.045 * run_w, min(1.0, 8.0 * dt))
	model.position.x = (randf() - 0.5) * (S.fear - 50.0) / 50.0 * 0.01 if S.fear > 50 and not S.dead else 0.0
	if S.limp != "" and walk.speed > 0.1: stats.limped = true

var crawl_t := 0.0
var crawl_side := 1.0
func _crawl(dt: float) -> void:
	# plazení: packa střídavě ze strany na stranu, přitáhne se a snaží se utéct
	crawl_t -= dt
	if crawl_t > 0 or not walk_on: return
	crawl_t = 0.5 if S.fear > 50 else 0.7
	var hp: Vector3 = pbone[BN.chest].global_position
	if S.fear > 40:
		# utíká od hráče
		var cam := get_viewport().get_camera_3d()
		var away: Vector3 = hp - cam.global_position; away.y = 0
		walk.target = hp + away.normalized() * 1.2
		walk.target.x = clamp(walk.target.x, -2.0, 2.0); walk.target.z = clamp(walk.target.z, -2.0, 1.5)
	var to: Vector3 = walk.target - hp; to.y = 0
	if to.length() < 0.2: walk.target = Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.2, 1.0)); return
	var d := to.normalized(); var side := d.cross(Vector3.UP).normalized()
	crawl_side = -crawl_side
	var sd := "R" if crawl_side > 0 else "L"
	var arm_ok: bool = pbone.has(BN["fore" + sd]) and not is_severed(BN["fore" + sd])
	if not arm_ok: sd = "L" if sd == "R" else "R"; arm_ok = pbone.has(BN["fore" + sd]) and not is_severed(BN["fore" + sd])
	var cs := 1.0 if sd == "R" else -1.0
	# packa natáhne dopředu a do strany
	for k in ["arm" + sd, "fore" + sd, "hand" + sd]:
		if pbone.has(BN[k]) and not is_severed(BN[k]): pbone[BN[k]].apply_central_impulse(d * 0.35 + side * cs * 0.12 + Vector3.UP * 0.12)
	# tělo se přitáhne a zhoupne na tu stranu
	var pull := 0.75 if arm_ok else 0.35
	pbone[BN.chest].apply_central_impulse(d * pull + side * cs * 0.18 + Vector3.UP * 0.2)
	pbone[BN.chest].angular_velocity += d * cs * 1.5
	if pbone.has(BN.hips): pbone[BN.hips].apply_central_impulse(d * pull * 0.4 - side * cs * 0.1)
	pbone[BN.head].apply_central_impulse(Vector3.UP * 0.1)
	# nohy kopou dozadu (střídavě)
	var lg := "legL" if sd == "R" else "legR"
	if pbone.has(BN[lg]) and not is_severed(BN[lg]): pbone[BN[lg]].apply_central_impulse(d * 0.15 + Vector3.UP * 0.05)
	stats.crawled = true
	if randf() < 0.2: say("crawl")

# ---------- držení v ruce ----------
var grab_target := Vector3.ZERO
var grab_bone := -1
var hand_mode := false
var resist_t := 3.0
var balk_t := 0.0
var obey_t := 0.0
var tap_bone := -1
var lead_side := ""
var ear_pull := false
var ear_t := 0.0
var ear_strain := 0.0
func _arm_side(b: int) -> String:
	for sd in ["R", "L"]:
		if in_subtree(b, BN["arm" + sd]) and b != BN["arm" + sd]: return sd
	return ""
func grab_start(b: int, target: Vector3) -> void:
	# podání ruky: chytne za předloktí/ruku, když stojí -> jde s tebou
	tap_bone = b
	var sd := _arm_side(b) if hand_mode else ""
	var legs_ok: bool = not (is_severed(BN.legL) and is_severed(BN.legR))
	if sd != "" and not S.dead and not S.ragdoll and S.faintT <= 0 and S.dyingT <= 0 and legs_ok and not is_severed(b) and belly_hole == null:
		lead_side = sd; grab_target = target; S.walkPause = 0.0; cmd = ""
		happy_t = 4.0; S.fear = maxf(0.0, S.fear - 30.0)
		say("lead", true); main.male_line("mh", [0, 1]); return
	ear_pull = hand_mode and (in_subtree(b, BN.earR) or in_subtree(b, BN.earL))
	ear_t = 0.0; ear_strain = 0.0
	S.held = true; S.fear = 100.0; S.walkPause = 99.0
	while b >= 0 and (not pbone.has(b) or is_severed(b)): b = sk.get_bone_parent(b)
	grab_bone = b if b >= 0 else BN.chest
	grab_target = target
	ragdoll_on(); say("grab", true)

# Manipulace – krátké ťuknutí: pohlazení / zatahání za ouško ovlivní chování
func hand_tap() -> void:
	if S.dead or tap_bone < 0: return
	if in_subtree(tap_bone, BN.earR) or in_subtree(tap_bone, BN.earL):
		# trest: přestane zlobit, poslouchá
		pee_t = minf(pee_t, 0.3); naughty_t = maxf(naughty_t, 120.0); obey_t = 60.0
		S.pain = minf(110.0, S.pain + 15.0); S.cryT = maxf(S.cryT, 3.0); pain_sound()
		main.msg("Zatahal jsi ho za ouško – teď bude poslouchat")
		say("pun", true); main.male_line("mh", [2])
	elif in_subtree(tap_bone, BN.head) or tap_bone == BN.chest or tap_bone == BN.spine:
		# pohlazení: uklidní se
		S.fear = maxf(0.0, S.fear - 40.0); S.pain = maxf(0.0, S.pain - 10.0); happy_t = 5.0
		naughty_t += 30.0; obey_t = maxf(obey_t, 25.0)
		if belly_hole == null: S.cryT = 0.0
		main.msg("Pohladil jsi ho – uklidnil se")
		say("pet", true); if randf() < 0.5: main.male_line("mh", [3])
	S.held = false; S.knockT = 0.0
	if S.ragdoll and not S.dead and S.faintT <= 0: ragdoll_off()

func grab_end() -> void:
	if lead_side != "":
		lead_side = ""; walk.target = global_position; walk.wait = 2.0; return
	ear_pull = false
	if not S.held: return
	S.held = false; S.walkPause = 3.0; S.knockT = 2.0; stats.thrown = true

func _drive_held(_dt: float) -> void:
	if not pbone.has(grab_bone) or is_severed(grab_bone): return
	var pb: PhysicalBone3D = pbone[grab_bone]
	var v := (grab_target - pb.global_position) * 10.0
	pb.linear_velocity = v.limit_length(8.0)
	# zbytek těla jde s ní (méně „hadrový“), ale visí dolů
	var carry := pb.linear_velocity * 0.6
	for k in [BN.hips, BN.spine, BN.chest, BN.head]:
		if k != grab_bone and pbone.has(k) and pbone[k].collision_layer != 0:
			var o: PhysicalBone3D = pbone[k]
			o.linear_velocity = o.linear_velocity.lerp(carry + Vector3(0, o.linear_velocity.y * 0.4, 0), 0.25)
			o.angular_velocity *= 0.85
	if ear_pull:
		ear_t -= _dt
		var strain := (grab_target - pb.global_position).length()
		ear_strain = ear_strain + _dt if strain > 0.35 else maxf(0.0, ear_strain - _dt)
		S.pain = minf(110.0, S.pain + _dt * 12.0); S.cryT = maxf(S.cryT, 2.0); S.fear = 100.0
		if ear_t <= 0:
			ear_t = randf_range(1.6, 2.8)
			if randf() < 0.35: pain_sound()
			else: say("ear", true)
		if ear_strain > 2.5 and not is_severed(grab_bone) and randf() < _dt * 0.6:
			var sev := grab_bone
			ear_pull = false; S.held = false; main._release_grab()
			sever(sev); _speak("Moje ouško!", "pain", "eye1"); return
		return
	if randf() < 0.05: say("grab")

func land_check(speed: float) -> void:
	# volá se z main při dopadu po hodu (podle rychlosti)
	if S.dead: return
	S.pain = min(110.0, S.pain + speed * 9.0); S.cryT = 6.0
	if speed > 7.0:
		var segs := [BN.foreR, BN.foreL, BN.footR, BN.footL, BN.ear3R, BN.ear3L]
		hurt_seg(segs[randi() % segs.size()], 3.0)

# =====================================================================
# MLUVENÍ
# =====================================================================
# Copper (z Pretty Blood) – citlivější, k hráči silně připoutaný, snadno se rozpláče
const LINES_COPPER := {
	idle = ["Jsem rád, že jsi tady… sám se tu bojím.", "Zůstaneš se mnou chvíli?", "Ty mě neopustíš, že ne?", "Hoppy_Hopsy21… jsi jediný, komu věřím.", "Můžu se k tobě přitulit?", "Víš… tolik mi na tobě záleží.", "Hihi… s tebou je mi dobře."],
	hit = ["Au!… proč?", "To bolí…", "Já… myslel jsem, že mě máš rád…", "Hej… to jsem si nezasloužil…", "Ty mi ubližuješ?"],
	pain = ["Prosím… už ne… já jsem nic neudělal…", "To moc bolí… prosím…", "Proč mi to děláš? Já tě mám rád…", "Prosím, přestaň… věřil jsem ti…"],
	eye = ["Moje oko! Nevidím tě!", "Prosím, do oka ne…", "Kde jsi? Nevidím…"],
	dizzy = ["Točí se mi hlava…", "Jsi pořád tady? Všechno se točí…"],
	vomit = ["Je mi zle…", "Promiň… je mi tak špatně…", "Bleee… promiň… nechtěl jsem…"],
	faint = ["Já… už nemůžu…"], dying = ["Neodcházej… prosím…", "Nechci… zůstat sám…", "Mám tě… rád…"],
	scared = ["Prosím… nech mě…", "Bojím se tě…", "Neubližuj mi… prosím…", "Já… já budu hodný, slibuju…"],
	grab = ["Pusť mě! Prosím!", "Néé… polož mě, bojím se výšek!", "Kam mě neseš?!"],
	limp = ["Moje noha… nemůžu chodit…", "Pomoz mi… prosím…"], crawl = ["Nenechávej mě tu…", "Pomoc… prosím…", "Já… nemám nohy…"],
	cry = ["Proč… proč mi to děláš… já tě mám tak rád…", "Já nechci brečet… ale tolik to bolí…", "Prosím, obejmi mě… nebo mě aspoň nech být…", "Já myslel, že jsme kamarádi…"],
	nolimbs = ["Já… nemám ruce ani nohy… nemůžu se ani pohnout…", "Kde jsou moje ručičky… nemůžu tě obejmout…", "Prosím… nenechávej mě takhle ležet…"],
	bagfear = ["Dej ten sáček pryč… prosím, bojím se ho!", "Prosím… ne sáček… já se udusím!"],
	fallout = ["Jídlo… mi vypadává z bříška…", "Ne… ono to propadá skrz mě…", "Proč to ze mě padá ven? Bojím se…"],
	refuse = ["Nechci jíst… prosím… nemůžu…", "Nemám hlad… mám otevřené bříško…", "Nedávej mi to… stejně to vypadne…", "Nemůžu polykat… všechno mě bolí…"],
	bpain = ["Bolí to… tolik to bolí uvnitř…", "Au… nesahej… pálí to…", "Krvácí mi bříško… prosím, pomoz mi…", "Já nechci umřít… prosím…", "Tak strašně to bolí… nemůžu dýchat…"],
	bcry = ["Proč… proč jsi mi to udělal…", "Já brečím… a nemůžu přestat…", "Chci domů… chci, aby to přestalo…"],
	bfear = ["Bojím se… bojím se, co mi uděláš dál…", "Nechoď ke mně… prosím… se skalpelem ne…", "Třesu se… nemůžu přestat se třást…", "Prosím, nedívej se dovnitř… stydím se…", "Slyším své srdce… tluče tak rychle…"],
	belly = ["Moje bříško je otevřené… vidíš, co je uvnitř?", "Prosím, zavři mi to… fouká mi dovnitř…", "Nesahej tam… prosím… to jsou moje…", "Cítím, jak se mi to tam hýbe…"],
	eatself = ["Ne… já nechci jíst sám sebe…", "To je moje… prosím, nedávej mi to do pusy…", "Bleee… chutná to jako… já…", "Mňam? Ne… není to mňam… je to moje…", "Už ne… prosím… už nemám skoro nic uvnitř…"],
	surgpre = ["Ne, ne, ne… ne na ten stůl…", "Co to máš v ruce? Dej to pryč!"],
	surg = ["Cítím to… ty mě řežeš…", "Proč to děláš? Já jsem ti nic neudělal…", "Prosím, přestaň… už to nevydržím…", "Hoppy… prosím…", "Nedívej se dovnitř… to je moje…", "Bude to… bude to zase dobrý?", "Au! Pomalu! Prosím, pomalu!"],
	lead = ["Kam mě vedeš? Já nechci…", "Prosím, pusť mi ruku…", "Nechci si hrát… chci domů…", "Dobře… půjdu… ale nebude to bolet, že ne?"],
	ear = ["Au! Moje ouško! Pusť!", "Netahej mě za ucho! To bolí!", "Prosím, já už budu hodný!"],
	pun = ["Promiň… už nebudu zlobit…", "Dobře, dobře… poslechnu…"],
	pet = ["To je… příjemný…", "Ty mě hladíš? Děkuju.", "Už se tolik nebojím…"],
	gut = ["Nehraj si s tím… to je moje…", "Vrať mi to dovnitř… prosím…"],
	face = ["Ne! Nedávej mi to k obličeji!", "Nechci se na to dívat!"],
	swear = ["Ty vole, to bolelo!", "Do háje… nech mě bejt!", "Seš debil, víš to?", "Kurňa… zase?!", "Polib si… hihi, nic."],
	forcebeg = ["Ne… to po mně nechtěj…", "Prosím… nenuť mě…", "Já… já to nechci udělat…"],
	nohole = ["Co? Já… nemám otevřené bříško…"],
	rip = ["Já… už to nevydržím…", "Musím to… dostat ven…", "Bolí to… tak strašně…", "Proč mě to nutíš dělat…?", "Já nechci… ale musím…"],
	groin = ["Áááu! Tam ne…!", "Uííí… to… bolí…", "Proč… tam?!"],
	bag_m = ["Nemůžu dýchat! Sundej to!", "Prosím… vzduch… pomoc!", "Já… se dusím…"],
}
const WEAPON_COPPER := {
	"grab": "Chceš mě pochovat? …Nebo mi zase ublížit?",
	"fist": "Proč zatínáš pěst? Já jsem ti nic neudělal…",
	"slap": "Prosím, nefackuj mě… budu hodný.",
	"stretch": "Ne, netahej mě… to strašně bolí!",
	"clipper": "Moje kožíšek ne… prosím, nestříhej mě.",
	"hammer": "Kladivo?! Prosím, dej ho pryč…",
	"knife": "Nůž… ty mě chceš pořezat? Já ti věřil…",
	"scissors": "Nůžky ne… prosím, já se bojím.",
	"axe": "Sekera?! Ne, ne, ne… prosím!",
	"saw": "Pila?! To ne… prosím, to ne!",
	"grinder": "Co to je? To strašně řve… bojím se!",
	"pistol": "Nemiř na mě… prosím, nestřílej.",
	"shotgun": "Brokovnice… ne! Vím, co mi udělala… prosím, ne zase!",
	"akm": "Tolik nábojů… prosím, já chci žít!",
	"rocket": "Raketa?! To mě roztrhá na kousky!",
	"acid": "Co je v té lahvičce? To pálí… prosím ne.",
	"radiation": "Ten sud svítí… je mi z něj zle.",
	"pump": "Nenafukuj mě… prasknu!",
	"injection": "Jehla… bojím se jehel. Bude to bolet?",
	"food": "Jídlo? Pro mě? Děkuju… mám tě rád.",
	"dynamite": "To není jídlo… to je dynamit! Nedávej mi to!",
	"mincer": "Mlýnek… ne! Prosím, tam mě nedávej!",
	"clone": "Další já? Prosím, neubližuj mu taky…",
	"blood": "Krev… je to moje krev?",
	"fire": "Oheň! Prosím, nepal mě… pálí to!",
	"shock": "Ty jiskry… nechci, aby mě to kouslo!",
	"bath": "Vana? Já… neumím moc plavat.",
	"flood": "Voda stoupá! Pomoc, já se utopím!",
	"cage": "Klec?! Nezavírej mě… nechci být sám!",
	"rope": "Proč mě svazuješ? Já neuteču, slibuju…",
	"freezer": "Je mi zima… nedávej mě do mrazáku!",
	"press": "Ten lis… rozmačká mě! Prosím, ne!",
	"roller": "Ten válec… prosím, to mě zplacatí!",
	"microwave": "Mikrovlnka?! Tam ne, prosím!",
	"dog": "Hodný pejsku… prosím, nekousej mě!",
	"guillotine": "Gilotina… ne! Já nechci umřít!",
	"medkit": "Ošetříš mě? Děkuju… věděl jsem, že jsi hodný.",
	"surgery": "Operace? Uspíš mě aspoň?",
	"scalpel": "Skalpel… prosím, opatrně…",
	"dissolve": "Co je v té stříkačce? Prosím… ne…",
	"bag": "Sáček?! Ne… prosím, nedávej mi ho na hlavu… nebudu moct dýchat!"
}
var weap_said := {}
var weap_cd := 0.0
func _no_limbs() -> bool:
	for k in ["armL", "armR", "legL", "legR"]:
		if not is_severed(BN[k]): return false
	return true
func react_tool(k: String) -> void:
	if not COPPER or S.dead or sleeping or S.faintT > 0 or not WEAPON_COPPER.has(k): return
	var now := Time.get_ticks_msec() / 1000.0
	if now < weap_cd or (weap_said.has(k) and now - weap_said[k] < 25.0): return
	weap_said[k] = now; weap_cd = now + 2.5
	if k != "food" and k != "medkit": S.fear = minf(100.0, S.fear + 15.0)
	_speak(WEAPON_COPPER[k], "weapon", "w_" + k)

var talk_until := 0.0
var talk_next := 5.0
var voice_on := true
var _vplayer: AudioStreamPlayer3D
func stop_voice() -> void:
	if _vplayer: _vplayer.stop()
	DisplayServer.tts_stop()

func say(kind: String, force := false) -> void:
	if S.dead and not force: return
	if sleeping: return
	if kind == "idle" and (rage_t > 0 or burn > 0 or flood > 0.4 or get_meta("forced", 0.0) > 0 or S.cryT > 0): return
	var now := Time.get_ticks_msec() / 1000.0
	if not force and now < talk_until: return
	if COPPER and belly_hole and kind in ["hit", "pain"] and randf() < 0.6: kind = "bpain"
	if COPPER and kind in ["hit", "pain"] and randf() < 0.15:
		# občas je sprostý – hráč ho za to okřikne
		var si := randi() % 5
		_speak(LINES_COPPER.swear[si], kind, "swear%d" % si)
		var mi := randi() % 3
		get_tree().create_timer(talk_until - Time.get_ticks_msec() / 1000.0 + 0.3).timeout.connect(func(): main._male_play("msw%d" % mi); main.male_cd = Time.get_ticks_msec() + 3500; main.msg(["„Cos to řekl? Takhle se mnou mluvit nebudeš.“", "„Sprostý jazýček? Ten ti vymyju mýdlem.“", "„Ještě jednou… a uvidíš.“"][mi]))
		stats.swore = true
		return
	var arr: Array = LINES_COPPER.get(kind, [])
	if arr.is_empty(): return
	var i := randi() % arr.size()
	_speak(arr[i], kind, "%s%d" % [kind, i])

func say_sever(k: String) -> void:
	var txt: String = ({armR = "Moje ruka! Proč?!", armL = "Moje ruka! Proč?!", legR = "Moje noha… prosím, ne…", legL = "Moje noha… prosím, ne…", earR = "Moje ouško! Už tě neslyším…", earL = "Moje ouško! Už tě neslyším…", tail = "Můj ocásek… já ti věřil…"} if COPPER else {armR = "Moje ruka!", armL = "Moje ruka!", legR = "Moje noha!", legL = "Moje noha!", earR = "Moje ouško!", earL = "Moje ouško!", tail = "Můj ocásek!"}).get(k, "")
	var clip: String = {armR = "sev_arm", armL = "sev_arm", legR = "sev_leg", legL = "sev_leg", earR = "sev_ear", earL = "sev_ear", tail = "sev_tail"}.get(k, "")
	if txt != "": _speak(txt, "pain", clip)

var dead_t := 0.0
func _boyify(t: String) -> String:
	# Copper je kluk – opraví ženské tvary 
	for pr in [["jedla", "jedl"], ["holá", "holý"], ["spala", "spal"], ["ospalá", "ospalý"], ["počůrala", "počůral"], ["Spadla", "Spadl"], ["Poznala", "Poznal"], ["Došlo jí", "Došlo mu"], ["jí sama sebe", "jí sám sebe"], ["snědla", "snědl"], ["vypila", "vypil"], ["sama sebe", "sám sebe"]]:
		t = t.replace(pr[0], pr[1])
	return t
func _speak(txt: String, kind: String, clip := "") -> void:
	# mrtvá nemluví (jen poslední slova hned při smrti), v bezvědomí taky ne
	var last_words: bool = kind == "faint" or kind == "dying"
	if minced: return
	if S.dead and (not last_words or dead_t > 0.6): return
	if S.faintT > 0 and kind != "faint": return
	var dur := 0.6 + txt.length() * 0.06
	if COPPER:
		# Copper má vlastní hlas: hlášky podle druhu, jinak jen titulek
		# titulek musí sedět se zvukem: pokud klip patří k hlášce ze seznamu, ukaž přesně její text
		var rx := RegEx.create_from_string("^([a-z_]+?)(\\d+)$"); var mt := rx.search(clip)
		if mt and LINES_COPPER.has(mt.get_string(1)) and int(mt.get_string(2)) < LINES_COPPER[mt.get_string(1)].size():
			txt = LINES_COPPER[mt.get_string(1)][int(mt.get_string(2))]
		txt = _boyify(txt)
		var own := "co_" + clip
		if clip != "" and ResourceLoader.exists("res://assets/voice/%s.ogg" % own): clip = own
		else:
			# žádná nahraná věta → jen titulek + beze slov (vzlyk/bolest), ne cizí věta
			var SND := {pain = ["co_snd_pain0", "co_snd_pain2", "co_snd_pain3"], hit = ["co_snd_pain4", "co_snd_pain0"], scared = ["co_snd_sniff0", "co_snd_cry1"], vomit = ["co_snd_pain2"], dying = ["co_snd_cry3"], beg = ["co_snd_cry4", "co_snd_sniff1"], crawl = ["co_snd_sniff1"]}
			var pool: Array = SND.get(kind, ["co_snd_sniff0", "co_snd_sniff1"])
			clip = "" if kind in ["idle", "hello", "weapon"] else pool[randi() % pool.size()]
	var path := "res://assets/voice/%s.ogg" % clip
	var st: AudioStream = load(path) if clip != "" and ResourceLoader.exists(path) else null
	if st: dur = st.get_length() + 0.2
	talk_until = Time.get_ticks_msec() / 1000.0 + dur; talking = dur; talk_next = 6.0 + randf() * 6.0
	said.emit(txt)
	if not voice_on: return
	if st:
		if not _vplayer:
			_vplayer = AudioStreamPlayer3D.new(); _vplayer.unit_size = 6.0; _vplayer.max_db = 6.0; add_child(_vplayer)
			if is_clone: _vplayer.pitch_scale = 1.08
		DisplayServer.tts_stop()
		_vplayer.global_position = global_position + Vector3(0, 1, 0)
		_vplayer.stream = st; _vplayer.pitch_scale = randf_range(1.02, 1.1) + (0.08 if is_clone else 0.0); _vplayer.set_meta("kind", kind); _vplayer.volume_db = 3.0 if kind in ["pain", "grab", "eye"] else 0.0
		_vplayer.play()
	elif not COPPER and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		var vs := DisplayServer.tts_get_voices_for_language("cs")
		var voice: String = vs[0] if not vs.is_empty() else ""
		DisplayServer.tts_stop()
		DisplayServer.tts_speak(txt, voice, 70, 1.7, 1.1)

func _process(dt: float) -> void:
	_melt_tick(dt); _cmd_tick(dt); _cut_tick(dt); _eat_tick(dt); _breakdown_tick(dt); obey_t -= dt; guard_t -= dt; happy_t -= dt; punch_combo = maxf(0.0, punch_combo - dt * 0.8)
	talk_next -= dt
	if talk_next < 0 and not S.dead and S.dyingT <= 0:
		talk_next = 5.0 if belly_hole else 7.0
		if COPPER and (S.cryT > 0 or _no_limbs() or belly_hole or main.tool in ["shotgun", "bag"]):
			if _no_limbs(): say("nolimbs")
			elif belly_hole: say(["belly", "bpain", "bcry", "bfear"][randi() % 4])
			elif main.tool in ["shotgun", "bag"] and not get_meta("bagged", false):
				S.fear = minf(100.0, S.fear + 20.0); S.cryT = maxf(S.cryT, 3.0)
				if main.tool == "bag": say("bagfear")
				else: say("scared")
			else: say("cry")
			return
		say("crawl" if S.fell else ("limp" if S.limp != "" else ("scared" if S.fear > 40 else ("pain" if S.pain > 30 else "idle"))))


# =====================================================================
# NAFUKOVÁNÍ (pumpa, přejedení), RADIACE, KYSELINA
# =====================================================================
var infl := {}          # key -> {node, r, amt, bone}
var rad := 0.0
var full := 0.0
var acid_t := {}
var _rad_stage := 0
var _sp_t := 0.0

func _infl_entry(key: String, o: int, center: Vector3, r: float) -> Dictionary:
	if infl.has(key) and is_instance_valid(infl[key].node): return infl[key]
	var n := Node3D.new(); attach[o].add_child(n); n.global_position = center
	infl[key] = {node = n, r = r, amt = 0.0, bone = o}
	return infl[key]

func _drop_infl(key: String) -> void:
	if infl.has(key):
		if is_instance_valid(infl[key].node): infl[key].node.queue_free()
		infl.erase(key)

func _update_specials(dt: float) -> void:
	_update_hole(dt)
	# Copper má tlustší, kulaté bříško
	if COPPER and not infl.has("fat") and attach.has(BN.spine):
		var fw: Vector3 = global_basis.z
		var e := _infl_entry("fat", BN.spine, bone_xf(BN.spine).origin + fw * 0.03 + Vector3.DOWN * 0.04, 0.21)
		e.amt = 0.05
	var A := PackedVector4Array(); var M := PackedFloat32Array()
	for k in infl.keys():
		var e: Dictionary = infl[k]
		if not is_instance_valid(e.node) or is_severed(e.bone): _drop_infl(k); continue
		var c: Vector3 = e.node.global_position
		A.append(Vector4(c.x, c.y, c.z, e.r)); M.append(e.amt)
	while A.size() < 8: A.append(Vector4.ZERO); M.append(0.0)
	_msp("inf_a", A); _msp("inf_amt", M); _msp("infl_n", mini(infl.size(), 8))
	# přejedení pomalu ustupuje
	if full > 0:
		full = max(0.0, full - dt * 1.5)
		if infl.has("belly"): infl.belly.amt = full * 0.0011 if (belly_cuts <= 0 and guts_out <= 0) else 0.0
	# radiace
	rad = max(0.0, rad - dt * 0.3)
	_msp("rad_on", clamp((rad - 20.0) / 40.0, 0.0, 1.0))
	_sp_t -= dt
	if rad > 30 and not S.dead and _sp_t <= 0:
		_sp_t = randf_range(1.0, 2.5)
		S.nausea = min(100.0, S.nausea + rad * 0.15); S.fear = min(100.0, S.fear + 6.0)
		if rad > 45 and S.nausea >= 100.0 and S.vomitT <= 0: vomit()
		if rad > 55:
			var bones := [BN.chest, BN.hips, BN.head, BN.spine]
			var b: int = bones[randi() % bones.size()]
			var pt: Vector3 = bone_xf(b).origin + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.15
			var snp := surface_snap(_owner_bone(b), pt)
			add_decal(b, snp[0], snp[1], "bleed_%d" % randi_range(0, 3), 0.07, 3.0)
			add_wound(b, snp[0], snp[1], -snp[1], false, 0.035, 0.008)
		if rad > 80:
			for k in ["earL", "earR", "tail"]:
				var lb: int = LIMB_ROOTS[k]
				if not is_severed(lb) and randf() < 0.3:
					sever(lb); main.msg("Odpadlo jí to radiací!"); break
		if rad > 115 and S.dyingT <= 0: S.dyingT = 4.0; say("dying", true); ragdoll_on(); main.msg("Smrtelná dávka radiace")
	for k in acid_t.keys():
		acid_t[k] = max(0.0, acid_t[k] - dt * 0.2)

func irradiate(d: float) -> void:
	rad += d
	stats.irradiated = rad > 30.0
	var st := 0
	for th in [20.0, 45.0, 80.0]:
		if rad > th: st += 1
	if st > _rad_stage:
		_rad_stage = st
		main.msg(["", "Je jí špatně z radiace", "Radiační nemoc!", "Rozpadá se…"][st])
		say("vomit" if st == 1 else "pain", true)

# ---------- pumpa (nafukovač) ----------
func pump(b: int, point: Vector3, dt: float) -> void:
	var o := _owner_bone(b)
	if o < 0 or is_severed(o): return
	var center: Vector3 = hitbox[o].global_position if hitbox.has(o) else attach[o].global_position
	var limb := limb_of(o)
	var r: float = clamp(seg_rad.get(o, 0.06) * 3.0, 0.07, 0.2)
	if o == BN.head: r = 0.28
	if o == BN.hips or o == BN.spine or o == BN.chest: r = 0.24
	if (o == BN.hips or o == BN.spine or o == BN.chest) and (belly_cuts > 0 or guts_out > 0):
		S.pain = min(110.0, S.pain + dt * 12.0); kick(o, dt * 6.0); return
	var e := _infl_entry("p%d" % o, o, center, r)
	e.amt += dt * r * 0.32
	S.pain = min(110.0, S.pain + dt * 12.0); S.fear = min(100.0, S.fear + dt * 25.0)
	kick(o, dt * 6.0)
	if randf() < dt * 1.2: say("scared")
	if e.amt > r * 0.85: _pop(o, "p%d" % o)

func _pop(o: int, key: String) -> void:
	var c: Vector3 = infl[key].node.global_position if is_instance_valid(infl[key].node) else bone_xf(o).origin
	_drop_infl(key)
	main.sfx("pop", 4); main.spray(c, Vector3.UP, 50, "blood", 3.5, 0.02); main.spray(c, Vector3.UP, 20, "flesh", 2.5, 0.015)
	stats.popped = true
	if o == BN.hips or o == BN.spine or o == BN.chest:
		_burst_belly(c); return
	main.msg("PRASK!")
	sever(o)

func _burst_belly(c: Vector3) -> void:
	main.msg("Bříško prasklo!")
	_drop_infl("belly"); full = 0.0
	guts_out = 0; belly_cuts = 3
	var fwd := (c - bone_xf(BN.hips).origin); if fwd.length() < 0.01: fwd = global_basis.z
	_belly_cut(c, fwd.normalized(), 0)
	main.spray(c, fwd.normalized(), 60, "blood", 3.0, 0.02); main.spray(c, fwd.normalized(), 25, "flesh", 2.2, 0.016)
	# nezemře hned: spadne, svíjí se bolestí, brečí a krvácí – žije dál s otevřeným bříškem
	if not S.dead and S.dyingT <= 0:
		S.pain = 105.0; S.fear = 100.0; S.cryT = 12.0; S.walkPause = 8.0
		hole_want = maxf(hole_want, 0.7); hurt_spot = "belly"; hurt_spot_t = 8.0; hit_streak = maxf(hit_streak, 5.0)
		knock(3.0); say("bpain", true)
		get_tree().create_timer(4.0).timeout.connect(func(): if is_instance_valid(self) and not S.dead: say("bcry", true))

# ---------- přejedení ----------
var gut_slipped := false
func feed(ate := false) -> void:
	happy_t = 1.6
	if S.dead: return
	if COPPER and belly_hole:
		happy_t = 0.0
		# s otevřeným bříškem se mu nechce jíst
		if not ate and randf() < 0.45:
			var ri := randi() % 4
			_speak(LINES_COPPER.refuse[ri], "scared", "refuse%d" % ri); main.msg("Nechce jíst…"); S.cryT = 6.0
			return
		# jí, ale jídlo mu vypadává z otevřeného bříška
		main.sfx("nom", 0, 0.9); stats.fed = true; hunger = maxf(0.0, hunger - 10.0)
		get_tree().create_timer(1.2).timeout.connect(func():
			if not is_instance_valid(self) or not belly_hole: return
			var hpos: Vector3 = belly_hole.global_position
			main.spray(hpos, global_basis.z + Vector3.DOWN * 0.5, 14, "chunk", 1.0, 0.016)
			main.spray(hpos, global_basis.z, 8, "blood", 1.0)
			main.sfx("squish", 0, 0.8)
			if not gut_slipped:
				gut_slipped = true
				main.spawn_guts(attach[BN.spine], hpos - global_basis.z * 0.01, global_basis.z + Vector3.DOWN * 0.6, 10)
				main.msg("Z bříška mu vypadlo střevo!")
			else: main.msg("Jídlo mu vypadává z bříška…")
			var fi := randi() % 3
			_speak(LINES_COPPER.fallout[fi], "pain", "fallout%d" % fi); S.cryT = 10.0; S.pain = minf(120.0, S.pain + 15.0))
		return
	full += 16.0; stats.fed = true; hunger = maxf(0.0, hunger - 35.0); thirst = maxf(0.0, thirst - 8.0)
	var hp := bone_xf(BN.hips)
	if belly_cuts > 0 or guts_out > 0:   # bříško už je rozervané – jídlo vypadává ven, nenafukuje se znovu
		full = minf(full, 30.0)
		main.spray(hp.origin + global_basis.z * 0.1, global_basis.z, 8, "flesh", 1.2, 0.012)
		main.sfx("nom", 0, randf_range(0.9, 1.2)); main.sfx("squish", -6, 1.0)
		return
	var e := _infl_entry("belly", _owner_bone(BN.hips), hp.origin + Vector3.UP * 0.06 + global_basis.z * 0.06, 0.22)
	e.amt = full * 0.0011
	main.sfx("nom", 0, randf_range(0.9, 1.2))
	if full < 60: _speak("Mňam!", "idle", "n_yum")
	else:
		# přecpaná – pokaždé něco jiného
		var r := randf()
		if full >= 110: S.nausea = 100.0; S.pain = min(110.0, S.pain + 15.0)
		else: S.nausea = min(100.0, S.nausea + 18.0)
		if r < 0.25: burp()
		elif r < 0.55: poop()
		elif r < 0.75 and S.vomitT <= 0: vomit(); full -= 20.0
		elif full < 110: _speak("Už… nemůžu…", "pain", "vomit1")
		else: _speak("Prosím, už ne!", "pain", "pain0")
	if full > 50: stats.overfed = true
	if full > 175: _burst_belly(e.node.global_position)

func burp() -> void:
	main.sfx("burp", 2, randf_range(0.85, 1.15)); talking = 0.5
	main.spray(mouth_world(), global_basis.z + Vector3.UP * 0.3, 4, "smoke", 0.4, 0.03)
	full = max(0.0, full - 8.0); main.msg("Říhla si!"); stats.burped = true

var poop_t := 0.0
func poop() -> void:
	if poop_t > 0: return
	poop_t = 3.4 if not S.ragdoll else 1.6; full = max(0.0, full - 30.0); stats.pooped = true
	S.cryT = 3.0; S.walkPause = 4.0
	_speak("Ups… promiň…", "pain", "")
	main.msg("Přecpaný… kaká!")
	get_tree().create_timer(1.2).timeout.connect(func(): main.male("poop", true))
	main.sfx("fart", 0, randf_range(0.85, 1.1))

# čůrání + samovolné uvolnění, když má plné bříško
var pee_t := 0.0
# stroje: klec, provaz, mrazák, lis, pila
var still := false
# potřeby a chování
var hunger := 15.0
var thirst := 15.0
var tired := 10.0
var sleeping := false
var begging := false
var sleep_y := 0.0
var kneel := 0.0; var sit_w := 1.0
var saw_cut := false
var saw_t := 0.0
var caged := false
var cage_c := Vector3.ZERO
var tied := false
var freeze := 0.0
var bald_n := 0
func vanish() -> void:
	minced = true; S.dead = true; visible = false
	for b in pbone: pbone[b].collision_layer = 0; pbone[b].collision_mask = 0
	for h in hitbox.values(): h.collision_layer = 0
func flatten() -> void:
	if still: return
	if S.ragdoll: ragdoll_off()
	S.dead = true; still = true; stats.flattened = true
	model.visible = false
	for h in hitbox.values(): h.collision_layer = 0
	_pancake()
	for b in pbone: pbone[b].collision_layer = 0; pbone[b].collision_mask = 0
	var c := global_position
	main.spray(c + Vector3.UP * 0.05, Vector3.UP, 60, "blood", 3.0, 0.02); main.spray(c + Vector3.UP * 0.05, Vector3.UP, 25, "flesh", 2.4, 0.016)
	for i in 7: main.puddle(c + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5)), "blood", randf_range(0.2, 0.45))
	main.sfx("squish", 6, 0.6); main.sfx("hammer", 4, 0.5)
	main.msg("Rozplácnutá na placku!")
# ---------- oholení strojkem ----------
var shave: Array = []
var bald_amt := 0.0
const SHAVE_FULL := 34
func shave_at(b: int, p: Vector3) -> bool:
	if bald_amt >= 1.0: return false
	var o := b
	while o >= 0 and not attach.has(o): o = sk.get_bone_parent(o)
	if o < 0: return false
	for s0 in shave:
		if is_instance_valid(s0) and s0.global_position.distance_to(p) < 0.06: return false
	var n := Node3D.new(); attach[o].add_child(n); n.global_position = p
	shave.append(n)
	if shave.size() >= SHAVE_FULL and not stats.get("shaved", false):
		stats.shaved = true; stats.bald = true; main.msg("Celá holá!")
		_speak("Jsem… úplně holá…", "pain", "scared0"); main._check_tasks()
	return true
func _update_shave(dt: float) -> void:
	if shave.is_empty(): return
	if shave.size() >= SHAVE_FULL: bald_amt = minf(1.0, bald_amt + dt * 0.8)
	var A := PackedVector4Array()
	for n in shave:
		if is_instance_valid(n) and n.is_inside_tree() and A.size() < 48:
			var q: Vector3 = n.global_position; A.append(Vector4(q.x, q.y, q.z, 0.17))
	var cnt := A.size()
	while A.size() < 48: A.append(Vector4.ZERO)
	_msp("sh_p", A); _msp("shave_n", cnt); _msp("bald_all", bald_amt)
func _pancake() -> void:
	# placka místo těla: srst, rozmáčknuté oči, krev, ouška a ocásek do stran
	var pk := Node3D.new(); main.add_child(pk); pk.global_position = Vector3(global_position.x, 0.012, global_position.z)
	pk.rotation.y = rotation.y
	var fur := StandardMaterial3D.new(); fur.albedo_color = Color("a8622e"); fur.roughness = 0.85
	var lite := StandardMaterial3D.new(); lite.albedo_color = Color("e8b48a"); lite.roughness = 0.85
	var red := StandardMaterial3D.new(); red.albedo_color = Color("8f0d12"); red.roughness = 0.25
	var blk := StandardMaterial3D.new(); blk.albedo_color = Color(0.03, 0.02, 0.02); blk.roughness = 0.2
	var wht := StandardMaterial3D.new(); wht.albedo_color = Color.WHITE
	var add := func(r: float, h: float, m: Material, p: Vector3, sx := 1.0, sz := 1.0):
		var c := CylinderMesh.new(); c.top_radius = r; c.bottom_radius = r * 1.04; c.height = h; c.radial_segments = 18
		var mi := MeshInstance3D.new(); mi.mesh = c; mi.material_override = m; pk.add_child(mi); mi.position = p; mi.scale = Vector3(sx, 1, sz)
	add.call(0.52, 0.02, red, Vector3(0, -0.004, 0), 1.25, 1.1)          # krvavý okraj
	add.call(0.42, 0.024, fur, Vector3(0, 0, 0), 1.0, 1.25)               # tělo
	add.call(0.26, 0.026, fur, Vector3(0, 0, 0.5), 1.15, 1.0)             # hlava
	add.call(0.16, 0.028, lite, Vector3(0, 0, 0.06), 1.0, 1.3)            # bříško
	add.call(0.075, 0.032, wht, Vector3(-0.1, 0.0, 0.55)); add.call(0.075, 0.032, wht, Vector3(0.1, 0.0, 0.55))
	add.call(0.05, 0.036, blk, Vector3(-0.1, 0.0, 0.56)); add.call(0.05, 0.036, blk, Vector3(0.1, 0.0, 0.56))
	add.call(0.12, 0.022, fur, Vector3(-0.36, 0, 0.62), 0.6, 1.8); add.call(0.12, 0.022, fur, Vector3(0.36, 0, 0.62), 0.6, 1.8)   # ouška
	for sx in [-1.0, 1.0]:
		add.call(0.08, 0.022, fur, Vector3(0.48 * sx, 0, 0.12), 2.0, 0.8)   # ručičky
		add.call(0.09, 0.022, fur, Vector3(0.22 * sx, 0, -0.55), 0.9, 2.0)  # nožky
	add.call(0.07, 0.022, fur, Vector3(0, 0, -0.62), 0.7, 1.6)            # ocásek
	for i in 6: add.call(randf_range(0.04, 0.09), 0.03, red, Vector3(randf_range(-0.3, 0.3), 0.001, randf_range(-0.4, 0.4)))
	add_to_group("pancake"); set_meta("pancake", pk)
func saw_half() -> void:
	if is_severed(BN.spine): return
	var j: Vector3 = bone_xf(BN.spine).origin
	var n0: int = main.pieces.size()
	saw_cut = true; sever(BN.spine); saw_cut = false
	stats.sawn = true
	S.dead = true; ragdoll_on()
	if attach.has(BN.hips): main.spawn_guts(attach[BN.hips], j, Vector3.UP, 16)
	if main.pieces.size() > n0:
		var pc: RigidBody3D = main.pieces[main.pieces.size() - 1]
		main.spawn_guts(pc, j + Vector3.UP * 0.04, Vector3.DOWN, 12)
	main.spill_organs(j, global_basis.z, false)
	main.msg("Rozřezaná napůl!")
var eat_floor_t := 0.0
var paw_hold_t := 0.0; var paw_raise := 0.0; var paw_clock := 0.0
func has_arms() -> bool: return not (is_severed(BN.armR) and is_severed(BN.armL))
func can_hold() -> bool:
	return COPPER and has_arms() and not S.dead and not S.ragdoll and not S.held and S.faintT <= 0 and not tied and not caged and not sleeping and not has_meta("surgery") and lead_side == "" and cut_phase == 0
func _pose_paws(P: Dictionary, dt: float) -> void:
	if S.held or S.ragdoll or S.dead: return
	if cut_phase >= 2:
		# skalpel v pacce: míří na bříško, druhou packu má u hrudníku, dívá se dolů
		var shake := sin(t * 31.0) * (0.03 if cut_phase == 2 else 0.012)
		var sxx := -1.0 if cut_side == "R" else 1.0
		touch(cut_side, "at", cut_tip + global_basis.x * sxx * 0.085 + global_basis.z * 0.06 + Vector3.DOWN * 0.01)
		touch("L" if cut_side == "R" else "R", "side")
		P[BN.spine] = Vector3(0.05, 0, shake); P[BN.head] = Vector3(0.22, 0, shake * 1.5)
		return
	# drží jídlo / orgán v packách, zvedá si ho k puse a kouše
	paw_hold_t -= dt; paw_clock += dt
	var ph := fmod(paw_clock, PAW_PERIOD) / PAW_PERIOD
	paw_raise = smoothstep(0.15, 0.45, ph) * (1.0 - smoothstep(0.75, 1.0, ph))
	var pp := paw_point()
	touch("R", "at", pp - global_basis.x * 0.06 + Vector3.DOWN * 0.015); touch("L", "at", pp + global_basis.x * 0.06 + Vector3.DOWN * 0.015)
	P[BN.spine] = Vector3(0.08, 0, 0); P[BN.head] = Vector3(0.1 + paw_raise * 0.12, 0, 0)
	if paw_raise > 0.6: talking = maxf(talking, 0.1)

# ---------- věc v packách: donese k puse, ukusuje, až zmizí ----------
const PAW_PERIOD := 1.1
var eat_prop: Node3D; var eat_clock := 0.0; var eat_bites := 0; var eat_cb := Callable(); var eat_basis := Basis(); var eat_gore := false
func hold_eat(node: Node3D, gore: bool, cb: Callable) -> void:
	if eat_prop: _finish_eat(true)
	eat_prop = node; eat_basis = node.global_basis; eat_gore = gore; eat_cb = cb
	eat_clock = 0.0; eat_bites = 0; paw_clock = 0.0; paw_hold_t = 0.3
func _finish_eat(done: bool) -> void:
	var cb := eat_cb; eat_cb = Callable()
	if is_instance_valid(eat_prop): eat_prop.queue_free()
	eat_prop = null; paw_hold_t = 0.0
	if done and cb.is_valid(): cb.call()
func _eat_tick(dt: float) -> void:
	if eat_prop == null: return
	if not is_instance_valid(eat_prop) or S.dead or S.ragdoll or S.held or S.faintT > 0 or S.vomitT > 0 or not has_arms():
		if is_instance_valid(eat_prop): main.spray(eat_prop.global_position, Vector3.DOWN, 6, "flesh" if eat_gore else "chunk", 0.6, 0.014)
		_finish_eat(false); return   # vypadlo mu to z pacek
	eat_clock += dt; paw_hold_t = 0.3; S.walkPause = maxf(S.walkPause, 0.6)
	eat_prop.global_position = eat_prop.global_position.lerp(paw_point(), 1.0 - exp(-16.0 * dt))
	var left := 1.0 - 0.27 * eat_bites
	eat_prop.global_basis = Basis(Vector3.UP, rotation.y) * eat_basis.scaled(Vector3.ONE * left)
	if eat_clock > PAW_PERIOD * (eat_bites + 0.62):
		eat_bites += 1; main.sfx("nom", 0, randf_range(0.85, 1.15))
		main.spray(mouth_world(), global_basis.z + Vector3.DOWN * 0.5, 5, "blood" if eat_gore else "chunk", 0.6, 0.01)
		if eat_bites >= 3: _finish_eat(true)
func _exit_tree() -> void:
	if is_instance_valid(eat_prop): eat_prop.queue_free()
	if is_instance_valid(scal_node): scal_node.queue_free()

# ---------- vezme si skalpel a sám si otevře bříško ----------
# fáze: 0 nic, 1 zdráhá se, 2 skalpel v pacce (třese se), 3 řeže
var cut_phase := 0; var cut_t := 0.0; var cut_sweep := 0.0; var cut_side := "R"; var scal_node: Node3D; var cut_drip := 0.0; var cut_tip := Vector3.ZERO
func _make_scalpel() -> Node3D:
	# špička je v počátku, rukojeť míří do -Z
	var n := Node3D.new()
	var steel := StandardMaterial3D.new(); steel.albedo_color = Color("c9d1d8"); steel.metallic = 0.7; steel.roughness = 0.25
	var grip := StandardMaterial3D.new(); grip.albedo_color = Color("2f7f8f"); grip.roughness = 0.5
	var blade := MeshInstance3D.new(); var pm := PrismMesh.new(); pm.size = Vector3(0.022, 0.05, 0.004); pm.left_to_right = 0.0
	blade.mesh = pm; blade.material_override = steel; blade.rotation.x = PI / 2; blade.position.z = -0.025; n.add_child(blade)
	var neck := MeshInstance3D.new(); var nb := BoxMesh.new(); nb.size = Vector3(0.012, 0.007, 0.03); neck.mesh = nb; neck.material_override = steel; neck.position.z = -0.062; n.add_child(neck)
	var hnd := MeshInstance3D.new(); var hb := BoxMesh.new(); hb.size = Vector3(0.017, 0.011, 0.09); hnd.mesh = hb; hnd.material_override = grip; hnd.position.z = -0.12; n.add_child(hnd)
	n.scale = Vector3.ONE * 1.3
	return n
func _belly_front() -> Vector3:
	return bone_xf(BN.hips).origin + Vector3.UP * 0.07 + global_basis.z * 0.13
func start_self_cut() -> void:
	if cut_phase > 0 or not has_arms(): return
	cut_side = "L" if is_severed(BN.armR) else "R"
	cut_phase = 1; cut_t = 0.0; cut_sweep = 0.0; S.walkPause = 14.0; S.fear = 100.0
	_speak(LINES_COPPER.nohole[0], "scared", "nohole0")
func _drop_scalpel() -> void:
	if not is_instance_valid(scal_node): scal_node = null; return
	var n := scal_node; scal_node = null
	var to := Vector3(n.global_position.x, 0.012, n.global_position.z) + global_basis.z * 0.12
	var tw := n.create_tween(); tw.set_parallel()
	tw.tween_property(n, "global_position", to, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(n, "rotation", Vector3(0, randf() * TAU, 0), 0.35)
	tw.chain().tween_interval(12.0); tw.chain().tween_callback(n.queue_free)
func _stop_cut() -> void:
	cut_phase = 0; cut_sweep = 0.0; _drop_scalpel()
func _cut_tick(dt: float) -> void:
	if cut_phase == 0: return
	if S.dead or S.ragdoll or S.held or S.faintT > 0 or has_meta("surgery") or caged or tied or is_severed(BN["arm" + cut_side]): _stop_cut(); return
	if belly_hole: _stop_cut(); return
	cut_t += dt; S.walkPause = maxf(S.walkPause, 1.0); S.cryT = maxf(S.cryT, 3.0)
	if cut_phase == 1:
		if cut_t > 3.3:
			cut_phase = 2; cut_t = 0.0; cut_tip = _belly_front() + global_basis.z * 0.07
			scal_node = _make_scalpel(); main.add_child(scal_node); main.sfx("grab", 0, 1.4)
			main.msg("Copper si vzal do packy skalpel…")
			var fi := randi() % 3; _speak(LINES_COPPER.forcebeg[fi], "beg", "forcebeg%d" % fi)
		return
	var bf := _belly_front(); var right := global_basis.x
	var tip := bf + global_basis.z * 0.07 + Vector3.UP * 0.02 + right * sin(t * 31.0) * 0.004
	if cut_phase == 2:
		if cut_t > 2.8: cut_phase = 3; cut_t = 0.0; main.sfx("slash", -4, 1.4); pain_sound()
	else:
		var sg := -1.0 if cut_side == "R" else 1.0
		cut_sweep = clampf(cut_t / 1.5, 0.0, 1.0)
		tip = bf + right * sg * lerpf(-0.06, 0.05, cut_sweep)
		S.pain = minf(105.0, S.pain + 45.0 * dt); cut_drip -= dt
		if cut_drip <= 0:
			cut_drip = 0.12; main.spray(tip, global_basis.z + Vector3.DOWN * 0.4, 4, "blood", 0.9, 0.012)
			add_decal(BN.hips, tip, global_basis.z, "scratch_%d" % randi_range(0, 3), 0.045)
	cut_tip = tip
	# rukojeť drží packa, špička míří na bříško
	var hand := _paw_tip("fore" + cut_side)
	var d := tip - hand
	if d.length() < 0.03: d = -global_basis.z
	scal_node.global_transform = Transform3D(Basis.looking_at(-d.normalized(), Vector3.UP).scaled(Vector3.ONE * 1.3), scal_node.global_position.lerp(tip, 1.0 - exp(-14.0 * dt)) if cut_t > 0.05 or cut_phase == 3 else tip)
	if cut_phase == 3 and cut_t >= 1.6:
		cut_phase = 0; _drop_scalpel()
		guts_out = mini(guts_out, 1); _belly_cut(bf, global_basis.z, 3); hole_want = maxf(hole_want, 0.75)
		main.sfx("squish", 2, 0.8); main.spray(bf, global_basis.z, 24, "blood", 1.8); stats.self_cut = true
		breakdown_n = randi_range(2, 3); breakdown_step = 3.2
# ---------- dotyky: packa dosáhne přesně na povrch těla (IK dvou kostí) a neprochází tělem ----------
const PAW_R := 0.04
# místa dotyku v souřadnicích postavy (levá strana, pravá se zrcadlí): [kost, bod]
const TOUCH := {
	cheek = ["head", Vector3(0.18, 0.69, 0.15)], head = ["head", Vector3(0.2, 0.75, 0.13)], face = ["head", Vector3(0.075, 0.67, 0.21)],
	chest = ["chest", Vector3(0.035, 0.50, 0.12)], belly = ["spine", Vector3(0.05, 0.41, 0.13)], side = ["spine", Vector3(0.12, 0.40, 0.07)],
	groin = ["hips", Vector3(0.028, 0.30, 0.11)], back = ["hips", Vector3(0.04, 0.37, -0.13)]}
var ik_key := {R = "", L = ""}; var ik_w := {R = 0.0, L = 0.0}; var ik_pos := {R = Vector3.ZERO, L = Vector3.ZERO}; var ik_goal := {R = Vector3.ZERO, L = Vector3.ZERO}
var _tl := {}
func _tlocal(b: int, p: Vector3) -> Vector3:
	return sk.get_bone_global_rest(b).affine_inverse() * (sk.global_transform.affine_inverse() * (global_transform * p))
func _bpt(k: String, p: Vector3) -> Vector3:
	# bod pevně spojený s kostí (počítá se z klidové pózy)
	var id := k + str(p)
	if not _tl.has(id): _tl[id] = _tlocal(BN[k], p)
	return bone_xf(BN[k]) * (_tl[id] as Vector3)
func touch(sd: String, key: String, world := Vector3.ZERO) -> void:
	ik_key[sd] = key; ik_goal[sd] = world
func _touch_world(sd: String, key: String) -> Vector3:
	var sx := -1.0 if sd == "R" else 1.0
	if key == "at": return ik_goal[sd]
	if key == "ear":
		var a := bone_xf(BN["ear" + sd]).origin; var b := bone_xf(BN["ear2" + sd]).origin
		return a.lerp(b, 0.45) + Vector3.DOWN * 0.03 + global_basis.z * 0.1
	if key == "arm":   # drží si druhou (bolavou) ruku
		var o := "L" if sd == "R" else "R"
		return bone_xf(BN["fore" + o]).origin + global_basis.z * 0.075 - global_basis.x * sx * -0.0
	if key == "knee":
		var kb2: int = BN["leg" + sd]; var kc: int = BN["shin" + sd]
		return bone_xf(kb2).origin.lerp(bone_xf(kc).origin, 0.55) + global_basis.z * 0.085
	var d: Array = TOUCH[key]; var p: Vector3 = d[1]; p.x *= sx
	return _bpt(d[0], p)
func _push_out(p: Vector3, r: float) -> Vector3:
	# hlava = koule, trup = kapsle; vytlačí bod ven na povrch
	for n in 2:
		var hc := _bpt("head", Vector3(0, 0.735, 0)); var d := p - hc
		if d.length() < 0.2 + r: p = hc + (d.normalized() if d.length() > 0.001 else global_basis.z) * (0.2 + r)
		var a := _bpt("hips", Vector3(0, 0.34, 0)); var b := _bpt("chest", Vector3(0, 0.53, 0))
		var q := Geometry3D.get_closest_point_to_segment(p, a, b); d = p - q
		if d.length() < 0.095 + r: p = q + (d.normalized() if d.length() > 0.001 else global_basis.z) * (0.095 + r)
	return p
func _set_world_rot(b: int, q: Quaternion) -> void:
	var par := sk.get_bone_parent(b)
	var pq := (sk.global_transform.basis * sk.get_bone_global_pose(par).basis).get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, (pq.inverse() * q).normalized())
func _ik_step(dt: float) -> void:
	for sd in ["R", "L"]:
		var arm: int = BN["arm" + sd]; var fore: int = BN["fore" + sd]; var fing: int = BN["fing" + sd]
		var on: bool = ik_key[sd] != "" and not is_severed(arm) and not is_severed(fore)
		ik_w[sd] = move_toward(ik_w[sd], 1.0 if on else 0.0, dt * 4.5)
		if ik_w[sd] <= 0.0: continue
		var gi := global_transform.affine_inverse()
		if on:
			var g := gi * _touch_world(sd, ik_key[sd])
			ik_pos[sd] = g if ik_w[sd] < 0.25 else (ik_pos[sd] as Vector3).lerp(g, 1.0 - exp(-14.0 * dt))
		var S0 := bone_xf(arm).origin; var E0 := bone_xf(fore).origin; var H0 := bone_xf(fing).origin
		var w: float = smoothstep(0.0, 1.0, ik_w[sd])
		var tg := _push_out(H0.lerp(global_transform * (ik_pos[sd] as Vector3), w), PAW_R)
		var l1 := S0.distance_to(E0); var l2 := E0.distance_to(H0)
		var v := tg - S0; var dl := clampf(v.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.995); var dir := v.normalized()
		var sx := -1.0 if sd == "R" else 1.0
		# loket ven, dolů a trochu dopředu
		var pole := (global_basis.x * sx * 1.0 + Vector3.DOWN * 0.55 + global_basis.z * (0.25 if v.dot(global_basis.z) > 0 else -0.6)).normalized()
		var side := (pole - dir * pole.dot(dir)).normalized()
		var ca := clampf((l1 * l1 + dl * dl - l2 * l2) / (2.0 * l1 * dl), -1.0, 1.0)
		var E1 := S0 + dir * (l1 * ca) + side * (l1 * sqrt(1.0 - ca * ca)); var H1 := S0 + dir * dl
		var qa := Quaternion((E0 - S0).normalized(), (S0 + (E0 - S0).slerp(E1 - S0, w) - S0).normalized())
		_set_world_rot(arm, qa * bone_xf(arm).basis.get_rotation_quaternion())
		var E2 := bone_xf(fore).origin; var H2 := bone_xf(fing).origin
		if (H2 - E2).normalized().dot((H1 - E2).normalized()) < 0.9999:
			_set_world_rot(fore, Quaternion((H2 - E2).normalized(), (H1 - E2).normalized()) * bone_xf(fore).basis.get_rotation_quaternion())
# občas se sám dotkne: ouško, tvář, hlava, bříško
var idle_touch := ""; var idle_side := "R"; var idle_tt := 6.0
func _pose_idle_touch(P: Dictionary, dt: float) -> void:
	idle_tt -= dt
	if idle_touch == "":
		if idle_tt <= 0:
			idle_tt = 2.8; idle_side = "R" if randf() < 0.5 else "L"
			idle_touch = "belly" if belly_hole or hunger > 65.0 else ["ear", "ear", "cheek", "belly", "head"][randi() % 5]
			if idle_touch == "ear" and is_severed(BN["ear" + idle_side]): idle_touch = "head"
		return
	if idle_tt <= 0 or walk.speed > 0.05 or S.fear > 70: idle_touch = ""; idle_tt = randf_range(6.0, 13.0); return
	touch(idle_side, idle_touch)
	if idle_touch == "belly" and belly_hole: touch("L" if idle_side == "R" else "R", "belly")
	if idle_touch == "ear": _ear_reach(P, idle_side, 0.8)
	elif idle_touch in ["cheek", "head"]: P[BN.head] = Vector3(0.08, 0, (0.14 if idle_side == "R" else -0.14) + sin(t * 7.0) * 0.03)
func _ear_reach(P: Dictionary, sd: String, amt: float) -> void:
	# nakloní hlavu a sklopí ouško k pacce, aby na něj krátkou rukou dosáhl
	var g := 1.0 if sd == "R" else -1.0
	P[BN.head] = Vector3(0.1, 0, g * 0.42 * amt + sin(t * 8.0) * 0.02)
	P[BN["ear" + sd]] = Vector3(0.45 * amt, 0, g * 0.85 * amt)
func _paw_tip(k: String) -> Vector3:
	var b: int = BN[k]
	for j in sk.get_bone_count():
		if sk.get_bone_parent(j) == b: return bone_xf(j).origin
	return bone_xf(b).origin
func paw_point() -> Vector3:
	# místo mezi packami, kde drží jídlo; se zvednutými packami je u pusy
	if not has_arms(): return mouth_world() + global_basis.z * 0.05
	return _bpt("chest", Vector3(0, 0.45, 0.165)).lerp(mouth_world() + global_basis.z * 0.05 + Vector3.DOWN * 0.01, paw_raise)
var pee_pd: Decal = null
var relief_t := 0.0
var pee_big := false
func _pain_accident() -> void:
	# od bolesti se hodně počůrá (bez hlášky, brečí a skáče)
	if not is_instance_valid(self) or S.dead or minced or pee_t > 0 or S.ragdoll: return
	pee_t = 6.0; pee_big = true; full = maxf(0.0, full - 20.0); stats.peed = true
	pee_pd = main.puddle_pee(global_position); main.sfx("splash", -12, 1.8); main.msg("Bolestí se počůral…")
func pee(naughty := false) -> void:
	if pee_t > 0: return
	pee_t = randf_range(9.0, 15.0) if naughty else 3.2; full = max(0.0, full - 15.0); stats.peed = true
	S.walkPause = pee_t + 0.5; S.cryT = 0.0 if naughty else 2.0
	if naughty: _speak(NAUGHTY[2], "idle", "nau2"); get_tree().create_timer(5.0).timeout.connect(func(): if pee_t > 0: _speak(NAUGHTY[3], "idle", "nau3"))
	elif COPPER: _speak("Ups… počůral jsem se…", "pain", "")
	else: _speak("Ups… počůrala jsem se…", "pain", "c_pee")
	main.msg("Čůrá na zem!")
	get_tree().create_timer(1.0).timeout.connect(func(): main.male("pee", true))
	pee_pd = main.puddle_pee(global_position + global_basis.z * -0.05)
	main.sfx("splash", -14, 1.8)

func _update_relief(dt: float) -> void:
	if pee_t > 0:
		pee_t -= dt
		if pee_big:
			if is_instance_valid(pee_pd): pee_pd.size = pee_pd.size.lerp(Vector3(2.7, 0.1, 2.4), dt * 0.55)
			if randf() < 38.0 * dt: main.spray(bone_xf(BN.hips).origin + Vector3.DOWN * 0.06, Vector3.DOWN, 1, "pee", 0.6, 0.009)
			if pee_t <= 0: pee_big = false
		if not pee_big and is_instance_valid(pee_pd): pee_pd.size = pee_pd.size.lerp(Vector3(1.1, 0.1, 0.9) if pee_t > 3.5 else Vector3(0.55, 0.1, 0.45), dt * 0.25)
		if randf() < 6.0 * dt:
			var hx := bone_xf(BN.hips).origin + Vector3.DOWN * 0.05
			main.spray(hx, Vector3.DOWN * 0.3 - global_basis.z * 0.2, 1, "pee", 0.6, 0.008)
		if randf() < 1.5 * dt: main.sfx("splash", -20, 2.2)
	if S.dead or S.ragdoll or minced or rage_t > 0 or poop_t > 0 or pee_t > 0 or flood > 0.4: return
	relief_t -= dt
	if relief_t > 0: return
	relief_t = 1.0
	var ch := 0.0
	if full > 35: ch = 0.08 + (full - 35.0) * 0.003
	elif randf() < 0.004: ch = 1.0   # občas jen tak
	if randf() < ch:
		if full > 60 and randf() < 0.55: poop()
		else: pee()

var poop_blob: MeshInstance3D; var poop_n := 0
func _update_poop(dt: float) -> void:
	_update_relief(dt)
	if poop_t <= 0: return
	poop_t -= dt
	var hx := bone_xf(BN.hips)
	var back := -global_basis.z
	var at := hx.origin + back * 0.09 + Vector3.DOWN * 0.03
	if S.ragdoll: at = hx.origin + Vector3.DOWN * 0.05
	if randf() < 3.0 * dt: main.spray(at, back * 0.3, 1, "smoke", 0.2, 0.025)
	if S.ragdoll:
		if is_instance_valid(poop_blob): poop_blob.queue_free()
		if poop_t < 1.2 and int(poop_t * 10.0) % 4 == 0 and randf() < 0.5: main.spawn_poop(at, back)
	else:
		# vylézá zpod zvednutého ocásku, roste a pak odpadne (3×)
		at = _bpt("hips", Vector3(0, 0.272, -0.088)); var e := 3.4 - poop_t
		if e > 0.55 and e < 3.0:
			var cyc := fposmod((e - 0.55) / 0.8, 1.0); var n := int((e - 0.55) / 0.8)
			if not is_instance_valid(poop_blob):
				poop_blob = MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.024; sm.height = 0.075; poop_blob.mesh = sm; var mt := StandardMaterial3D.new(); mt.albedo_color = Color("6b3f1f"); mt.roughness = 0.45; poop_blob.material_override = mt; main.add_child(poop_blob)
			var g := smoothstep(0.0, 0.85, cyc); poop_blob.visible = cyc < 0.86; poop_blob.scale = Vector3.ONE * maxf(0.05, g); poop_blob.global_position = at + Vector3.DOWN * 0.03 * g + back * 0.012 * g
			if cyc >= 0.86 and poop_n <= n: poop_n = n + 1; main.spawn_poop(at + Vector3.DOWN * 0.045, back * 0.2); main.sfx("pop", -12, 0.6)
		elif is_instance_valid(poop_blob): poop_blob.queue_free()
	if poop_t <= 0: poop_n = 0
	if randf() < 2.0 * dt: main.sfx("squish", -10, 0.6)

# ---------- kyselina ----------
func acid(b: int, point: Vector3, normal: Vector3, dt: float) -> void:
	var o := _owner_bone(b)
	if o < 0 or is_severed(o): return
	acid_t[o] = acid_t.get(o, 0.0) + dt
	stats.acid = true
	if randf() < dt * 8.0:
		add_wound(o, point, normal, -normal, false, 0.045, 0.006)
		if randf() < 0.4: add_decal(o, point, normal, "bleed_%d" % randi_range(0, 3), 0.07, 2.0)
		S.pain = min(110.0, S.pain + 6.0); S.hitT = 0.25; S.walkPause = 3.0; kick(o, 1.5)
		if randf() < 0.3: say("pain")
	var limb := limb_of(o)
	if limb != "" and limb != "head" and acid_t[o] > 2.4:
		acid_t[o] = 0.0; main.msg("Rozpuštěno kyselinou!"); sever(o)


# ---------- zničené oči ----------
var eye_state := [0, 0]
var eyeball := [null, null]
var eye_rope := [null, null]
# střed a normála oka podle UV oblasti oka v textuře (přesnější než jeden vrchol)
func eye_frame(i: int) -> Array:
	if COPPER:
		var hx := bone_xf(BN.head)
		var fwd: Vector3 = (hx.basis * (sk.get_bone_global_rest(BN.head).basis.inverse() * Vector3.BACK)).normalized()
		return [eye_world(i), fwd, eye_r * 0.55]
	var hm := 0
	for k in meshes.size():
		if vdata[k].arr[Mesh.ARRAY_VERTEX].size() > vdata[hm].arr[Mesh.ARRAY_VERTEX].size(): hm = k
	var vd: Dictionary = vdata[hm]
	var uv: PackedVector2Array = vd.arr[Mesh.ARRAY_TEX_UV]; var vx: PackedVector3Array = vd.arr[Mesh.ARRAY_VERTEX]
	var nx: PackedVector3Array = vd.arr[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = vd.arr[Mesh.ARRAY_BONES]; var ws: PackedFloat32Array = vd.arr[Mesh.ARRAY_WEIGHTS]
	var ctr := (Vector2(575, 216) if i == 0 else Vector2(831, 216)) / 1024.0
	var sum := Vector3.ZERO; var nsum := Vector3.ZERO; var cnt := 0; var far := 0.0
	var pts: Array[Vector3] = []
	for v in uv.size():
		if uv[v].distance_to(ctr) < 0.105:
			var xf := _skin_xf(meshes[hm], vd, bones, ws, v)
			var wp := xf * vx[v]; pts.append(wp)
			sum += wp; nsum += xf.basis * nx[v]; cnt += 1
	if cnt == 0: return [eye_world(i), (eye_world(i) - bone_xf(BN.head).origin).normalized(), eye_r * 0.6]
	var c := sum / cnt
	for p in pts: far = max(far, p.distance_to(c))
	return [c, nsum.normalized(), far]

func _eye_out_dir(i: int) -> Vector3:
	return eye_frame(i)[1]

func make_eyeball(r: float) -> Node3D:
	var n := Node3D.new()
	if ResourceLoader.exists("res://assets/organs/oko.glb"):
		# vlastní model oka (zornice v modelu je na +Z, tady má být na -Z)
		var sc = load("res://assets/organs/oko.glb").instantiate()
		var mis: Array = sc.find_children("*", "MeshInstance3D", true, false)
		if not mis.is_empty():
			var mi := MeshInstance3D.new(); mi.mesh = mis[0].mesh; mi.scale = Vector3.ONE * r; mi.rotation.y = PI; n.add_child(mi)
			sc.free(); return n
		sc.free()
	var ol: Material = main._outline()
	# bělmo
	var w := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = r; sm.height = r * 2.0; sm.radial_segments = 24; sm.rings = 12; w.mesh = sm
	var wm := StandardMaterial3D.new(); wm.albedo_color = Color("fffaf6"); wm.roughness = 0.15; wm.clearcoat_enabled = true; wm.clearcoat = 1.0
	wm.rim_enabled = true; wm.rim = 0.3; wm.rim_tint = 1.0; wm.next_pass = ol; w.material_override = wm; n.add_child(w)
	# žilky
	var vm := StandardMaterial3D.new(); vm.albedo_color = Color("e04a5a"); vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for k in 5:
		var vein := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = r * 0.02; cm.bottom_radius = r * 0.035; cm.height = r * 0.55; vein.mesh = cm
		vein.material_override = vm; n.add_child(vein)
		var ang := TAU * k / 5.0 + 0.4
		var dirv := Vector3(cos(ang), sin(ang), 0.55).normalized()
		vein.position = dirv * r * 0.99; vein.look_at_from_position(vein.position, vein.position * 2.0, Vector3.UP)
		vein.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	# velká černá panenka (jako její kreslené oči)
	var p := MeshInstance3D.new(); var pm := SphereMesh.new(); pm.radius = r; pm.height = r * 2.0; p.mesh = pm
	var pmm := StandardMaterial3D.new(); pmm.albedo_color = Color("0b0b0e"); pmm.roughness = 0.05; pmm.clearcoat_enabled = true; p.material_override = pmm
	p.scale = Vector3(0.66, 0.66, 0.3); p.position = Vector3(0, 0, -r * 0.8); n.add_child(p)
	# odlesky
	for hl in [[Vector3(0.24, 0.26, -1.04), 0.17], [Vector3(-0.2, -0.18, -1.03), 0.08]]:
		var h := MeshInstance3D.new(); var hm2 := SphereMesh.new(); hm2.radius = r * hl[1]; hm2.height = r * hl[1] * 2.0; h.mesh = hm2
		var hmm := StandardMaterial3D.new(); hmm.albedo_color = Color.WHITE; hmm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		h.material_override = hmm; h.position = hl[0] * r; n.add_child(h)
	return n

func damage_eye(i: int, dir: Vector3) -> void:
	var fr := eye_frame(i)
	var ec: Vector3 = fr[0]; var out: Vector3 = fr[1]
	var r: float = clamp(fr[2] * 1.0, 0.015, eye_r * 1.4)
	match eye_state[i]:
		0:
			eye_state[i] = 1
			if COPPER: head_mat.set_shader_parameter("sock_l" if i == 0 else "sock_r", 1.0)
			else: _msp("sock_l" if i == 0 else "sock_r", 1.0)
			var b := make_eyeball(r)
			attach[BN.head].add_child(b)
			b.global_position = ec - out * r * 0.35
			b.look_at(b.global_position + out, Vector3.UP if absf(out.y) < 0.95 else Vector3.FORWARD)
			eyeball[i] = b
			main.spray(eye_world(i), out, 20, "blood", 1.5, 0.012)
			main.msg("Oko je rozbité!"); stats.eye_broken = true
		1:
			eye_state[i] = 2
			if is_instance_valid(eyeball[i]): eyeball[i].queue_free()
			var ball := make_eyeball(r)
			eye_rope[i] = main.spawn_rope(attach[BN.head], ec - out * 0.005, out + Vector3.DOWN * 0.5, 5, 0.035, 0.006, [main._gut_mat(Color("c2203a"))], ball)
			eye_rope[i].end_r = r
			main.spray(eye_world(i), out, 30, "blood", 2.0, 0.014); main.sfx("squish", 2)
			main.msg("Oko vypadlo!"); stats.eye_out = true
			S.pain = 110.0; S.cryT = 10.0
		2:
			eye_state[i] = 3
			var rp = eye_rope[i]
			if rp != null and is_instance_valid(rp.anchor): rp.anchor.queue_free()
			main.spray(eye_world(i), out, 12, "blood", 1.5, 0.012)
			main.msg("Oko utrženo!")


# Copper: krvavý důlek přes namalované oko
func _copper_socket(i: int, ec: Vector3, out: Vector3) -> void:
	var sc: float = cpi.get("sc", 1.0)
	var so := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 1.0; sm.height = 2.0; so.mesh = sm
	var mt := StandardMaterial3D.new(); mt.albedo_color = Color(0.22, 0.0, 0.02); mt.roughness = 0.15; mt.clearcoat_enabled = true; mt.clearcoat = 1.0
	so.material_override = mt
	var rim := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.82; tm.outer_radius = 1.0; rim.mesh = tm
	var rm := StandardMaterial3D.new(); rm.albedo_color = Color(0.6, 0.03, 0.06); rim.material_override = rm; rim.rotation.x = PI / 2; so.add_child(rim)
	attach[BN.head].add_child(so)
	var up: Vector3 = bone_xf(BN.head).basis * (sk.get_bone_global_rest(BN.head).basis.inverse() * Vector3.UP)
	var x := up.cross(out).normalized(); var y := out.cross(x).normalized()
	so.global_basis = Basis(x * 0.05 * sc, y * 0.095 * sc, out * 0.014 * sc)
	so.global_position = ec + out * 0.024 * sc
	sockets.append(so)

var sockets: Array = []
var blind_t := 3.0
func blind() -> int:
	var n := 0
	for e in eye_state:
		if e >= 2: n += 1
	return n


# ---------- jedení (vlastní vnitřnosti, kusy) ----------
var bite_t := 0.0
var _last_eaten := ""
func eat_bite(what: String, first := false) -> void:
	if S.dead: return
	main.sfx("nom", 0, randf_range(0.8, 1.1)); talking = 0.4
	main.spray(mouth_world(), global_basis.z, 3, "blood", 0.6, 0.009)
	stats.ate_self = true
	# pozná, co jí – je jí z toho zle
	if first or what != _last_eaten:
		_last_eaten = what
		var OWN := {"guts": ["To jsou… moje střeva?!", "n_guts"], "ručička": ["To je… moje ručička?!", "n_hand"], "tlapka": ["To je… moje tlapka?!", "n_paw"],
			"prstíky": ["To jsou… moje prstíky?!", "n_fingers"], "nožka": ["To je… moje nožka?!", "n_leg"], "ouško": ["To je… moje ouško?!", "n_ear"],
			"ocásek": ["To je… můj ocásek?!", "n_tail"], "střevo": ["To je… moje střevo?!", "n_gut"], "žaludek": ["To je… můj žaludek?!", "n_stomach"],
			"játra": ["To jsou… moje játra?!", "n_liver"], "ledvinka": ["To je… moje ledvinka?!", "n_kidney"], "srdíčko": ["To je… moje srdíčko?!", "n_heart"],
			"plíce": ["To jsou… moje plíce?!", "n_lungs"], "kopie": ["To jsem… já?!", "c_me"], "hovínko": ["Fuj! Bleee…", "vomit0"], "krev": ["To je… moje krev?!", "c_myblood"], "zvratky": ["Fuj! Bleee…", "vomit0"]}
		var ln: Array = OWN.get(what, ["To je… moje… " + what + "?!", "n_mine"])
		_speak(ln[0], "pain", ln[1])
		main.msg("Poznala, že jí sám sebe…" if what == "kopie" else "Poznala, co jí…")
		if what == "kopie": S.nausea += 30.0; stats.ate_clone = true
		if what == "hovínko" or what == "zvratky": S.nausea = 100.0; stats.ate_gross = true
		if what == "krev": stats.drank_blood = true; main.spray(mouth_world(), Vector3.DOWN, 6, "blood", 0.5, 0.01)
		S.fear = 100.0; S.cryT = 8.0
		bite_t = 3.0
	else:
		bite_t -= 1.0
		if bite_t <= 0:
			bite_t = 3.0
			var L := [["Je mi zle…", "vomit1"], ["Prosím, už ne!", "pain0"], ["Bleeee…", "vomit0"], ["Mňam…?", "n_yumq"], ["Já jsem jedla… sama sebe?!", "c_ateself"]]
			var pk: Array = L[randi() % L.size()]
			_speak(pk[0], "pain", pk[1])
	if gag_t < -5.0 and S.vomitT <= 0: _sick_own()
	S.nausea = min(100.0, S.nausea + 22.0); full += 5.0; hunger = maxf(0.0, hunger - 12.0)
	if main.food_rb != null and not is_clone: S.nausea = min(S.nausea, 99.0)   # dojí to, zvrací až potom
	if S.nausea >= 100.0 and S.vomitT <= 0: vomit()

# ---------- dynamit ----------
var dyn_t := 0.0
func eat_dynamite() -> void:
	if S.dead: return
	dyn_t = 3.2; stats.dynamite = true
	main.sfx("nom"); main.msg("Spolkla dynamit!")
	S.fear = 100.0; S.walkPause = 0.0
	_speak("Co to bylo?!", "scared", "n_what")

func _update_dynamite(dt: float) -> void:
	if dyn_t <= 0: return
	dyn_t -= dt
	# doutnák syčí z pusy, panika
	if randf() < 30.0 * dt: main.spray(mouth_world(), Vector3.UP, 1, "spark", 1.2, 0.005)
	if randf() < 8.0 * dt: main.spray(mouth_world(), Vector3.UP, 1, "smoke", 0.3, 0.015)
	S.fear = 100.0; kick(BN.head, dt * 6.0); kick(BN.spine, dt * 4.0)
	if int(dyn_t * 4.0) != int((dyn_t + dt) * 4.0): main.sfx("sizzle", -6, 1.4)
	if dyn_t < 2.0 and dyn_t + dt >= 2.0: _speak("Néé! Pomoc!", "grab", "n_help")
	if dyn_t <= 0:
		var c: Vector3 = bone_xf(BN.hips).origin + Vector3.UP * 0.08
		main.explode(c)
		if not is_severed(BN.head) and randf() < 0.5: sever(BN.head)
		_burst_belly(c)
		S.dead = true; ragdoll_on(); main.msg("BUM! Dynamit v bříšku")

# ---------- ošetřování ----------
func treat(b: int, point: Vector3, normal: Vector3) -> void:
	happy_t = 1.2
	var o := _owner_bone(b)
	if o < 0: return
	var eye := which_eye(point) if b == BN.head else -1
	var done := false
	if eye >= 0 and eye_state[eye] >= 2:
		var fr := eye_frame(eye)
		_no_marks = false
		add_decal(BN.head, fr[0], fr[1], "eyepatch", fr[2] * 2.4)
		eye_state[eye] = 4; done = true
		main.msg("Páska přes oko")
	else:
		# zastaví krvácení blízkých ran a obváže
		if b == BN.head and point.distance_to(nose_world()) < eye_r * 2.0: nose_t = 0.0
		for d in bleeders.duplicate():
			if is_instance_valid(d) and d.global_position.distance_to(point) < 0.12: d.set_meta("bleed", 0.0); bleeders.erase(d)
		var snp := surface_snap(o, point)
		add_decal(o, snp[0], snp[1], "bandage", 0.11)
		# rány se zatáhnou (zmenší)
		for w in wounds:
			if is_instance_valid(w.a) and w.a.global_position.distance_to(point) < 0.1: w.d *= 0.4
		done = true
		main.msg("Obvázáno")
	if done:
		stats.treated = true
		S.pain = max(0.0, S.pain - 30.0); S.fear = max(0.0, S.fear - 25.0); S.cryT = 0.0
		if not S.dead: _speak("Děkuju…", "idle", "n_thanks")

func treat_stump(st: Node3D) -> void:
	if st.has_meta("bandaged"): return
	st.set_meta("bandaged", true); st.set_meta("spurt", 0.0)
	var r := 0.04
	for ch in st.get_children():
		if ch is MeshInstance3D and ch.mesh is CylinderMesh: r = max(r, (ch.mesh as CylinderMesh).top_radius)
	var cap := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = r * 1.25; sm.height = r * 1.6; cap.mesh = sm
	var m := StandardMaterial3D.new(); m.albedo_texture = load("res://assets/tex/decals/bandage.png"); m.albedo_color = Color(1, 0.97, 0.92)
	m.uv1_scale = Vector3(3, 2, 1); cap.material_override = m; cap.position.y = r * 0.35; st.add_child(cap)
	stats.treated = true
	S.pain = max(0.0, S.pain - 35.0); S.cryT = 0.0
	main.msg("Pahýl obvázán")
	if not S.dead: _speak("Děkuju…", "idle", "n_thanks")

# ---------- mlýnek ----------
var minced := false
var grind_order := ["footL", "footR", "shinL", "shinR", "legL", "legR", "tail", "handL", "handR", "foreL", "foreR", "armL", "armR", "ear3L", "ear3R", "earL", "earR"]
var mince_t := 0.0
func mince_step(hopper: Vector3, dt: float) -> bool:
	# vrací true, když je hotovo (z postavy je kaše)
	if minced: return true
	stats.minced = true
	if not S.ragdoll: ragdoll_on()
	S.pain = 110.0; S.fear = 100.0
	# vtahuje ji do násypky
	for b in [BN.hips, BN.spine]:
		if pbone.has(b) and pbone[b].collision_layer != 0:
			var pb: PhysicalBone3D = pbone[b]
			pb.linear_velocity = pb.linear_velocity.lerp((hopper - pb.global_position) * 4.0, 0.2)
	mince_t -= dt
	if mince_t > 0: return false
	mince_t = 0.35
	for k in grind_order:
		if BN.has(k) and not is_severed(BN[k]):
			sever(BN[k])
			if randf() < 0.5: say("pain", true)
			return false
	# zbytek těla
	minced = true; S.dead = true
	visible = false
	for b in pbone: pbone[b].collision_layer = 0; pbone[b].collision_mask = 0
	for h in hitbox.values(): h.collision_layer = 0
	main.msg("Je z ní kaše!")
	return true

# ---------- injekce (zesílení) ----------
func inject() -> void:
	if S.dead: return
	# zraněná + injekce = začne jíst sama sebe
	if S.pain > 25.0 or wounds.size() > 0 or belly_cuts > 0 or guts_out > 0 or stumps.size() > 0:
		self_eat = true; se_t = 0.0; se_bites = 0; se_open = false
		main.msg("Injekce u zraněné… začíná jíst sama sebe!")
	rage_t = 20.0; S.pain = 0.0; S.fear = 0.0; S.faintT = 0.0
	if S.ragdoll and not S.held: ragdoll_off()
	stats.injected = true
	main.msg("Injekce! Copper je zesílený a zuří")
	_speak("Hej! Nech toho!", "hit", "hit3")

# =====================================================================
# ŽIVLY: oheň, elektřina, voda
# =====================================================================
var burn := 0.0
var char_amt := 0.0
var shock_t := 0.0
var shock_acc := 0.0
var in_water := false
var flood := 0.0
var _swim_t := 0.0
var water_level := 0.0
var air := 10.0
var drowned := false
var _fire_snd: AudioStreamPlayer3D
var _panic_t := 0.0
var _scream_t := 0.0

func ignite() -> void:
	if burn > 0 or char_amt >= 1.0 or minced: return
	burn = 0.01; stats.burned = true
	main.msg("Hoří!!")
	if not S.dead: _speak("Aaaa!", "grab", "grab2")
	if not _fire_snd:
		_fire_snd = AudioStreamPlayer3D.new(); var st: AudioStreamWAV = load("res://assets/sfx/fire.wav")
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD; st.loop_end = int(st.get_length() * st.mix_rate); _fire_snd.stream = st; add_child(_fire_snd)
	_fire_snd.play()

func extinguish() -> void:
	if burn <= 0: return
	burn = 0.0
	if _fire_snd: _fire_snd.stop()
	main.spray(hips_pos(), Vector3.UP, 25, "smoke", 0.8, 0.05); main.sfx("sizzle", 0, 0.7)
	main.msg("Uhašeno")

func shock(dt: float, mult := 1.0) -> void:
	if minced: return
	shock_t = 0.15; shock_acc += dt * mult
	char_amt = min(1.0, char_amt + dt * 0.035 * mult)
	stats.shocked = true
	if not S.dead:
		S.pain = min(110.0, S.pain + dt * 60.0 * mult); S.fear = 100.0; S.walkPause = 2.0
		_scream_t -= dt
		if _scream_t <= 0: _scream_t = 1.4; _speak("Aaaa!", "grab", "grab2")
	# křeče
	for b in pbone:
		if randf() < 0.5:
			if S.ragdoll: pbone[b].apply_central_impulse(Vector3(randf() - 0.5, randf() * 0.8, randf() - 0.5) * 0.35 * pbone[b].mass * mult)
			else: kick(b, randf_range(-1.0, 1.0) * 9.0)
	if randf() < 0.6:
		var bs: Array = pbone.keys(); var p: Vector3 = pbone[bs[randi() % bs.size()]].global_position
		main.spray(p, Vector3(randf() - 0.5, 1, randf() - 0.5), 2, "spark", 2.5, 0.005)
	if randf() < dt * 4.0 * mult: main.spray(head_point(Vector3.ZERO) + Vector3.UP * 0.1, Vector3.UP, 1, "smoke", 0.3, 0.03)
	if not S.dead and shock_acc > 3.5:
		S.dead = true; ragdoll_on(); stats.electrocuted = true
		if mult > 1.5: stats.fried = true; main.msg("Usmažila se v elektrické vodě!")
		else: main.msg("Zabil ji proud!")
	elif not S.dead and not S.ragdoll and shock_acc > 1.2: knock(3.0)

func _update_elements(dt: float) -> void:
	shock_t -= dt
	# oheň
	if burn > 0:
		burn += dt
		char_amt = min(1.0, char_amt + dt / 18.0)
		var bs: Array = pbone.keys()
		for i in 3:
			var p: Vector3 = (pbone[bs[randi() % bs.size()]] as Node3D).global_position if S.ragdoll else bone_xf(bs[randi() % bs.size()]).origin
			main.spray(p + Vector3(randf() - 0.5, 0, randf() - 0.5) * 0.06, Vector3.UP, 1, "fire", 0.8, randf_range(0.03, 0.05))
		if randf() < dt * 10.0: main.spray(head_point(Vector3.ZERO) + Vector3.UP * 0.15, Vector3.UP, 1, "smoke", 0.5, 0.05)
		if not S.dead:
			S.pain = min(110.0, S.pain + dt * 25.0); S.fear = 100.0; S.walkPause = 0.0; S.cryT = 2.0
			# panika: běhá sem a tam
			_panic_t -= dt
			if _panic_t <= 0: _panic_t = 0.7; walk.target = Vector3(randf_range(-2.0, 2.0), 0, randf_range(-1.8, 1.5)); walk.wait = 0.0
			_scream_t -= dt
			if _scream_t <= 0: _scream_t = randf_range(1.5, 2.5); say("pain" if randf() < 0.5 else "hit", true)
			if burn > 6.0 and not S.ragdoll: knock(99.0)
			if burn > 9.0: S.dead = true; ragdoll_on(); main.msg("Uhořela…"); stats.burn_dead = true
		if char_amt >= 1.0:
			burn = 0.0; if _fire_snd: _fire_snd.stop()
			main.msg("Shořela na uhel"); stats.burned_down = true
			main.spray(hips_pos(), Vector3.UP, 30, "smoke", 0.6, 0.06)
	# plavání v zatopeném pokoji
	var swim_y: float = flood - 0.46
	if not S.ragdoll and not S.dead and flood > 0.4:
		global_position.y = lerp(global_position.y, min(swim_y, 2.4 - 0.62), min(1.0, dt * 3.0))
		_swim_t += dt
		kick(BN.armL, sin(_swim_t * 7.0) * 5.0); kick(BN.armR, -sin(_swim_t * 7.0) * 5.0)
		kick(BN.legL, sin(_swim_t * 6.0) * 3.0); kick(BN.legR, -sin(_swim_t * 6.0) * 3.0)
		S.fear = 100.0; S.walkPause = 0.0
		if randf() < dt * 3.0: main.spray(hips_pos() + Vector3.UP * 0.25, Vector3.UP, 1, "tear", 0.5, 0.012)
		_scream_t -= dt
		if _scream_t <= 0:
			_scream_t = randf_range(2.5, 4.0)
			var L: Array = [["Pomoc…", "crawl0"], ["Néé! Pomoc!", "n_help"], ["Bojím se!", "scared1"], ["Nechci… prosím…", "scared0"]]
			var pk: Array = L[randi() % L.size()]; _speak(pk[0], "scared", pk[1])
		stats.swam = true
		# pokoj je plný -> nemá kde dýchat
		if flood >= 2.3:
			air -= dt * 1.5
			if randf() < dt * 8.0: main.spray(mouth_world(), Vector3.UP, 2, "tear", 0.6, 0.012)
			if randf() < dt * 6.0:
				for b in [BN.armL, BN.armR, BN.head]: kick(b, randf_range(-12.0, 12.0))
			if air <= 0:
				S.dead = true; drowned = true; stats.drowned = true; main.msg("Utopila se v zatopeném pokoji…")
	elif not S.ragdoll and flood <= 0.4 and global_position.y > 0.0:
		global_position.y = lerp(global_position.y, 0.0, min(1.0, dt * 4.0))
	# mrtvá / ragdoll v zatopeném pokoji plave (vztlak)
	if S.ragdoll and flood > 0.3 and not S.held:
		for b in pbone:
			var pb: PhysicalBone3D = pbone[b]
			if pb.collision_layer != 0 and pb.global_position.y < flood - 0.05 and pb.global_position.y < 2.3:
				pb.linear_velocity.y += dt * (3.0 if S.dead else 6.0); pb.linear_velocity *= 0.96
	# voda
	if in_water:
		if burn > 0: extinguish()
		if S.ragdoll and not S.held:
			for b in pbone: pbone[b].linear_velocity *= 0.93
		var hp: Vector3 = head_point(Vector3.ZERO)
		var under: bool = hp.y < water_level + 0.03
		if under and not S.dead:
			air -= dt
			S.knockT = max(S.knockT, 1.0); S.fear = 100.0
			if randf() < dt * 8.0: main.spray(mouth_world(), Vector3.UP, 2, "tear", 0.6, 0.012)
			if randf() < dt * 1.5: main.sfx("bubbles", -6, randf_range(0.9, 1.2))
			# zmítá se
			if randf() < dt * 6.0:
				for b in [BN.armL, BN.armR, BN.legL, BN.legR, BN.foreL, BN.foreR]:
					if pbone.has(b) and pbone[b].collision_layer != 0: pbone[b].apply_central_impulse(Vector3(randf() - 0.5, randf() * 0.9, randf() - 0.5) * 0.5)
			if air <= 0:
				S.dead = true; drowned = true; stats.drowned = true; main.msg("Utopila se…")
		elif not under: air = min(10.0, air + dt * 2.5)
		if under and S.dead and randf() < dt * 2.0: main.spray(mouth_world(), Vector3.UP, 1, "tear", 0.3, 0.008)
	else: air = min(10.0, air + dt * 2.5)
	var dr: float = 1.0 if drowned else clamp(1.0 - air / 10.0, 0.0, 1.0) * 0.8
	_msp("drown_on", dr)
	_msp("char_amt", char_amt)
	_msp("burn_on", 1.0 if burn > 0 else 0.0)
	_msp("shock_on", 1.0 if shock_t > 0 else 0.0)

# ---------- sebepožírání (zraněná + injekce) ----------
var self_eat := false
var se_t := 0.0
var se_bites := 0
var se_open := false
const SELF_ORDER := ["handL", "handR", "foreL", "earL", "earR", "tail", "foreR"]
func _update_self_eat(dt: float) -> void:
	if not self_eat: return
	if S.dead or minced: self_eat = false; return
	rage_t = max(rage_t, 2.0); chase_on = false; S.walkPause = 99.0
	S.dyingT = 0.0; S.faintT = 0.0; S.knockT = 0.0   # žije, dokud se nedojí
	if S.ragdoll and not S.held and S.ragT > 0.5: ragdoll_off()
	se_t += dt
	var belly: Vector3 = bone_xf(BN.hips).origin + Vector3.UP * 0.08 + global_basis.z * 0.09
	# rve si bříško drápky
	if not se_open:
		kick(BN.armL, randf_range(-10.0, 10.0)); kick(BN.armR, randf_range(-10.0, 10.0)); kick(BN.head, 4.0)
		if randf() < dt * 10.0: main.spray(belly, global_basis.z, 3, "blood", 1.2, 0.012)
		if se_t > 1.6:
			se_open = true; se_t = 0.0
			_burst_belly(belly)
			main.spill_organs(belly, global_basis.z, false)
			_speak("Aaaa!", "grab", "grab2"); main.sfx("squish", 2, 0.7)
			main.msg("Vytrhla si celé bříško…")
		return
	if se_t < 0.85: return
	se_t = 0.0; se_bites += 1
	kick(BN.head, 9.0); kick(BN.spine, 5.0); kick(BN.armL, 6.0); kick(BN.armR, 6.0); talking = 0.5
	main.sfx("nom", 2, randf_range(0.65, 0.85)); main.sfx("squish", -4, 0.8)
	main.spray(mouth_world(), global_basis.z + Vector3.DOWN, 6, "blood", 1.0, 0.012)
	main.spray(belly, Vector3.UP, 4, "flesh", 1.2, 0.012)
	S.pain = 110.0
	# nejdřív sní vyhřezlé orgány, pak vlastní ručičky a ouška
	var best: RigidBody3D = null; var bd := 1.2
	for rb in main.pieces:
		if not is_instance_valid(rb) or rb == main.held_piece or rb.has_meta("barrel") or rb.has_meta("ingr"): continue
		var d: float = rb.global_position.distance_to(belly)
		if d < bd: bd = d; best = rb
	if best:
		main.spray(best.global_position, Vector3.UP, 6, "blood", 0.8, 0.01)
		main.pieces.erase(best); best.queue_free()
	else:
		for k in SELF_ORDER:
			if BN.has(k) and BN[k] >= 0 and not is_severed(BN[k]):
				var n0: int = main.pieces.size()
				sever(BN[k])
				while main.pieces.size() > n0:
					var p: RigidBody3D = main.pieces.pop_back()
					if is_instance_valid(p): p.queue_free()
				break
	if randf() < 0.3: _speak("Mňam!", "idle", "n_yum")
	if se_bites >= 11:
		self_eat = false; rage_t = 0.0; model.scale = base_scale; _msp("rage_on", 0.0)
		S.dead = true; ragdoll_on(); stats.self_eaten = true
		main.msg("Snědla se zaživa…")
