extends Node
## Interactive Universal 2D-Pixel-to-3D Studio Pipeline (Godot 4.7.2)
## Drop ANY 3D GLB (from Tripo Studio MCP, Blender, etc.) into this 3-switch zero-blur 60 FPS pixelizer!
## Controls:
##   1 / 2 / 3 = Switch Object (Mecha / RPG Chest / Rally Car)   4 = All 3 Trio Stage
##   R = Toggle Raw Smooth 3D vs Pixel-Art 3D
##   Q = Switch 1 (Exact 480x270 Integer Grid + Subpixel Snap)
##   W = Switch 2 (Pure NEAREST Quantized Tex + 3-Band Cel Light)
##   E = Switch 3 (Binary 1px Outer Contour + Depth Crease)
##   Space = Pause/Resume 60 FPS Turntable Spin

const NATIVE_W := 480
const NATIVE_H := 270

var vp_col: SubViewport
var vp_nd: SubViewport
var vp_raw: SubViewport
var cam_col: Camera3D
var cam_nd: Camera3D
var cam_raw: Camera3D
var mat_post: ShaderMaterial
var mat_nd: ShaderMaterial
var hud_label: Label

var asset_names: Array[String] = ["mecha", "chest", "rally_car"]
var asset_accents: Array[Color] = [Color(0.24, 0.84, 1.0), Color(1.0, 0.78, 0.28), Color(0.28, 0.68, 1.0)]
var rigs_col: Array[Node3D] = []
var rigs_nd: Array[Node3D] = []
var rigs_raw: Array[Node3D] = []
var obj_mats_col: Array[ShaderMaterial] = []

var active_idx := 0
var trio_mode := false
var raw_mode := false
var sw1_grid := true
var sw2_nearest_cel := true
var sw3_outlines := true
var spinning := true
var spin_angle := -0.35
var elapsed := 0.0


func _load_tex(p: String, mip: bool) -> ImageTexture:
	var img := Image.load_from_file(ProjectSettings.globalize_path(p))
	if mip:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _load_glb(p: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(p), st)
	return doc.generate_scene(st) as Node3D


func _apply_mat(n: Node, m: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = m
	for c in n.get_children():
		_apply_mat(c, m)


func _build_vp(sz: Vector2i, msaa: Viewport.MSAA) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = sz
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = msaa
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	add_child(vp)
	return vp


func _setup_cam(vp: SubViewport) -> Camera3D:
	var w := Node3D.new()
	vp.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	env.environment = e
	w.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.85
	cam.near = 0.5
	cam.far = 45.0
	w.add_child(cam)
	cam.current = true
	return cam


func _ready() -> void:
	var sh_obj := load("res://shaders/universal_pixel_object.gdshader") as Shader
	var sh_nd := load("res://shaders/normal_depth_encode.gdshader") as Shader
	var sh_post := load("res://shaders/pixel_studio_composite.gdshader") as Shader

	mat_nd = ShaderMaterial.new()
	mat_nd.shader = sh_nd

	vp_col = _build_vp(Vector2i(NATIVE_W, NATIVE_H), Viewport.MSAA_DISABLED)
	vp_nd = _build_vp(Vector2i(NATIVE_W, NATIVE_H), Viewport.MSAA_DISABLED)
	vp_raw = _build_vp(Vector2i(1920, 1080), Viewport.MSAA_4X)
	cam_col = _setup_cam(vp_col)
	cam_nd = _setup_cam(vp_nd)
	cam_raw = _setup_cam(vp_raw)

	for name_s in asset_names:
		var t_raw := _load_tex("res://assets/%s_raw_tex.png" % name_s, true)
		var t_px := _load_tex("res://assets/%s_pixel_tex.png" % name_s, false)

		var mc := ShaderMaterial.new()
		mc.shader = sh_obj
		mc.set_shader_parameter("raw_tex", t_raw)
		mc.set_shader_parameter("pixel_tex", t_px)
		obj_mats_col.append(mc)

		var mr := ShaderMaterial.new()
		mr.shader = sh_obj
		mr.set_shader_parameter("raw_tex", t_raw)
		mr.set_shader_parameter("pixel_tex", t_px)
		mr.set_shader_parameter("use_nearest_quant", false)
		mr.set_shader_parameter("use_cel_lighting", false)

		var g_col := _load_glb("res://assets/%s.glb" % name_s)
		_apply_mat(g_col, mc)
		cam_col.get_parent().add_child(g_col)
		rigs_col.append(g_col)

		var g_nd := _load_glb("res://assets/%s.glb" % name_s)
		_apply_mat(g_nd, mat_nd)
		cam_nd.get_parent().add_child(g_nd)
		rigs_nd.append(g_nd)

		var g_raw := _load_glb("res://assets/%s.glb" % name_s)
		_apply_mat(g_raw, mr)
		cam_raw.get_parent().add_child(g_raw)
		rigs_raw.append(g_raw)

	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	mat_post = ShaderMaterial.new()
	mat_post.shader = sh_post
	mat_post.set_shader_parameter("color_tex", vp_col.get_texture())
	mat_post.set_shader_parameter("raw_full_tex", vp_raw.get_texture())
	mat_post.set_shader_parameter("norm_depth_tex", vp_nd.get_texture())
	mat_post.set_shader_parameter("native_res", Vector2(NATIVE_W, NATIVE_H))
	rect.material = mat_post
	add_child(rect)

	var cl := CanvasLayer.new()
	add_child(cl)
	hud_label = Label.new()
	hud_label.position = Vector2(22, 18)
	hud_label.add_theme_font_size_override("font_size", 21)
	cl.add_child(hud_label)
	_apply_state()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1: trio_mode = false; active_idx = 0
		KEY_2: trio_mode = false; active_idx = 1
		KEY_3: trio_mode = false; active_idx = 2
		KEY_4: trio_mode = true
		KEY_R: raw_mode = not raw_mode
		KEY_Q: sw1_grid = not sw1_grid
		KEY_W: sw2_nearest_cel = not sw2_nearest_cel
		KEY_E: sw3_outlines = not sw3_outlines
		KEY_SPACE: spinning = not spinning
	_apply_state()


func _apply_state() -> void:
	var ortho_sz := 5.4 if trio_mode else 3.85
	cam_col.size = ortho_sz; cam_nd.size = ortho_sz; cam_raw.size = ortho_sz
	vp_col.msaa_3d = Viewport.MSAA_DISABLED if sw2_nearest_cel else Viewport.MSAA_4X
	for m in obj_mats_col:
		m.set_shader_parameter("use_nearest_quant", sw2_nearest_cel)
		m.set_shader_parameter("use_cel_lighting", sw2_nearest_cel)
	mat_post.set_shader_parameter("raw_smooth_mode", raw_mode)
	mat_post.set_shader_parameter("enable_pixel_grid", sw1_grid)
	mat_post.set_shader_parameter("enable_outlines", sw3_outlines)
	mat_post.set_shader_parameter("trio_mode", trio_mode)
	mat_post.set_shader_parameter("accent_col", Color(0.24, 0.84, 1.0) if trio_mode else asset_accents[active_idx])
	mat_post.set_shader_parameter("stage_center_uv", Vector2(0.5, 0.77))
	mat_post.set_shader_parameter("ring_radius_px", 72.0)

	# Position models cleanly (single turntable or 3-pedestal hero trio!)
	var trio_pos: Array[Vector3] = [Vector3(0.0, 0.0, 0.05), Vector3(-2.75, 0.0, -0.25), Vector3(2.75, 0.0, -0.25)]
	for i in range(3):
		var vis := trio_mode or (i == active_idx)
		var pos: Vector3 = trio_pos[i] if trio_mode else Vector3.ZERO
		rigs_col[i].visible = vis; rigs_col[i].position = pos
		rigs_nd[i].visible = vis; rigs_nd[i].position = pos
		rigs_raw[i].visible = vis; rigs_raw[i].position = pos

	var obj_lbl: String = "ALL 3 TRIO" if trio_mode else asset_names[active_idx].to_upper()
	hud_label.text = "[1-4] Asset:%s  [R] Raw3D:%s  [Q] Grid:%s  [W] Nearest+Cel:%s  [E] 1pxEdge:%s  [Space] Spin" % [
		obj_lbl, "ON" if raw_mode else "OFF",
		"ON" if sw1_grid else "OFF", "ON" if sw2_nearest_cel else "OFF", "ON" if sw3_outlines else "OFF"
	]


func _process(delta: float) -> void:
	elapsed += delta
	if spinning:
		spin_angle += delta * 1.15

	var cam_target := Vector3(0.0, 1.05, 0.0)
	var cam_dir := Vector3(0.0, 0.41, 0.91).normalized()
	var raw_cam := cam_target + cam_dir * 12.0 + Vector3(sin(elapsed * 0.9) * 0.14, cos(elapsed * 0.7) * 0.06, 0.0)
	var cam_basis := Transform3D().looking_at(-cam_dir, Vector3.UP).basis
	var final_cam := raw_cam
	var sub_uv := Vector2.ZERO

	if sw1_grid and not raw_mode:
		var tw := cam_col.size / float(NATIVE_H)
		var px := raw_cam.dot(cam_basis.x)
		var py := raw_cam.dot(cam_basis.y)
		var pz := raw_cam.dot(cam_basis.z)
		var sx := roundf(px / tw) * tw
		var sy := roundf(py / tw) * tw
		final_cam = cam_basis.x * sx + cam_basis.y * sy + cam_basis.z * pz
		sub_uv = Vector2((px - sx) / tw / float(NATIVE_W), -(py - sy) / tw / float(NATIVE_H))

	var cxf := Transform3D(cam_basis, final_cam)
	cam_col.global_transform = cxf
	cam_nd.global_transform = cxf
	cam_raw.global_transform = Transform3D(cam_basis, raw_cam)
	mat_post.set_shader_parameter("subpixel_shift_uv", sub_uv)
	mat_post.set_shader_parameter("time_sec", elapsed)

	for i in range(3):
		var a := spin_angle + float(i) * 0.55
		rigs_col[i].rotation.y = a
		rigs_nd[i].rotation.y = a
		rigs_raw[i].rotation.y = a
