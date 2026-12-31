@tool
class_name ProceduralPBRLibrary
extends RefCounted
## Procedural 256x256 PBR texture & sky material library for PROJECT VANGUARD: ZERO PROTOCOL.
## Target: Godot 4.8 Forward Mobile (Intel UHD iGPU + Android arm64, 60 FPS baseline).
## - Caches generated 256x256 ImageTextures in static `_tex_cache` (built at most once per session).
## - Returns plain fallback StandardMaterial3D with 0 texture generation under --headless.

const TEX_SIZE: int = 256
const PIXEL_COUNT: int = TEX_SIZE * TEX_SIZE
const SKY_SHADER_PATH: String = "res://assets/shaders/realistic_sky.gdshader"

static var _tex_cache: Dictionary = {}
static var _sky_shader: Shader = null
static var _noise_ready: bool = false
static var _noise_coarse: PackedByteArray = PackedByteArray()
static var _noise_med: PackedByteArray = PackedByteArray()
static var _noise_fine: PackedByteArray = PackedByteArray()
static var _noise_hstreak: PackedByteArray = PackedByteArray()


static func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func clear_cache() -> void:
	_tex_cache.clear()
	_sky_shader = null
	_noise_ready = false
	_noise_coarse = PackedByteArray()
	_noise_med = PackedByteArray()
	_noise_fine = PackedByteArray()
	_noise_hstreak = PackedByteArray()


## Creates a configured ShaderMaterial using `realistic_sky.gdshader`.
## Supported presets: "day_aetheris", "sunset_oxide", "zenith_dawn".
static func create_sky_material(preset: String = "day_aetheris") -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	if _sky_shader == null and ResourceLoader.exists(SKY_SHADER_PATH):
		var res: Resource = ResourceLoader.load(SKY_SHADER_PATH)
		if res is Shader:
			_sky_shader = res as Shader
	if _sky_shader != null:
		mat.shader = _sky_shader

	match preset:
		"sunset_oxide":
			mat.set_shader_parameter("sky_top_color", Color(0.14, 0.16, 0.32))
			mat.set_shader_parameter("sky_horizon_color", Color(0.92, 0.48, 0.22))
			mat.set_shader_parameter("ground_bottom_color", Color(0.10, 0.08, 0.09))
			mat.set_shader_parameter("ground_horizon_color", Color(0.44, 0.26, 0.18))
			mat.set_shader_parameter("sun_color", Color(1.0, 0.68, 0.30))
			mat.set_shader_parameter("cloud_color", Color(1.0, 0.66, 0.36))
			mat.set_shader_parameter("cloud_shadow_color", Color(0.28, 0.20, 0.24))
			mat.set_shader_parameter("cloud_coverage", 0.56)
			mat.set_shader_parameter("cloud_speed", 0.015)
			mat.set_shader_parameter("sun_disc_size", 0.032)
			mat.set_shader_parameter("exposure", 1.15)
		"zenith_dawn":
			mat.set_shader_parameter("sky_top_color", Color(0.06, 0.26, 0.48))
			mat.set_shader_parameter("sky_horizon_color", Color(0.76, 0.84, 0.78))
			mat.set_shader_parameter("ground_bottom_color", Color(0.09, 0.13, 0.18))
			mat.set_shader_parameter("ground_horizon_color", Color(0.38, 0.46, 0.50))
			mat.set_shader_parameter("sun_color", Color(1.0, 0.90, 0.66))
			mat.set_shader_parameter("cloud_color", Color(1.0, 0.96, 0.88))
			mat.set_shader_parameter("cloud_shadow_color", Color(0.42, 0.56, 0.68))
			mat.set_shader_parameter("cloud_coverage", 0.42)
			mat.set_shader_parameter("cloud_speed", 0.010)
			mat.set_shader_parameter("sun_disc_size", 0.026)
			mat.set_shader_parameter("exposure", 1.14)
		_:
			# "day_aetheris" default
			mat.set_shader_parameter("sky_top_color", Color(0.08, 0.28, 0.62))
			mat.set_shader_parameter("sky_horizon_color", Color(0.58, 0.78, 0.94))
			mat.set_shader_parameter("ground_bottom_color", Color(0.11, 0.15, 0.21))
			mat.set_shader_parameter("ground_horizon_color", Color(0.36, 0.46, 0.58))
			mat.set_shader_parameter("sun_color", Color(1.0, 0.95, 0.84))
			mat.set_shader_parameter("cloud_color", Color(0.98, 0.99, 1.0))
			mat.set_shader_parameter("cloud_shadow_color", Color(0.48, 0.60, 0.76))
			mat.set_shader_parameter("cloud_coverage", 0.46)
			mat.set_shader_parameter("cloud_speed", 0.012)
			mat.set_shader_parameter("sun_disc_size", 0.022)
			mat.set_shader_parameter("exposure", 1.12)

	return mat


## Returns a PBR StandardMaterial3D for `mat_id` using cached 256x256 procedural textures.
## In --headless mode, returns a plain untextured StandardMaterial3D with 0 texture allocations.
static func get_material(mat_id: String, uv_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var resolved_id: String = mat_id
	if not _is_supported_mat(resolved_id):
		resolved_id = "concrete"

	if _is_headless():
		return _create_headless_fallback(resolved_id, uv_scale)

	_ensure_textures(resolved_id)

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.uv1_scale = uv_scale

	var use_triplanar: bool = _uses_triplanar(resolved_id)
	mat.uv1_triplanar = use_triplanar
	if use_triplanar:
		mat.uv1_triplanar_sharpness = 2.0

	var albedo_key: String = resolved_id + "_albedo"
	var rough_key: String = resolved_id + "_rough"
	var normal_key: String = resolved_id + "_normal"
	var emission_key: String = resolved_id + "_emission"

	if _tex_cache.has(albedo_key):
		mat.albedo_texture = _tex_cache[albedo_key] as ImageTexture
	if _tex_cache.has(rough_key):
		mat.roughness = 1.0
		mat.roughness_texture = _tex_cache[rough_key] as ImageTexture
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if _tex_cache.has(normal_key):
		mat.normal_enabled = true
		mat.normal_texture = _tex_cache[normal_key] as ImageTexture
		mat.normal_scale = _get_normal_scale(resolved_id)

	mat.metallic = _get_metallic(resolved_id)

	if _tex_cache.has(emission_key):
		mat.emission_enabled = true
		mat.emission = Color(0.0, 0.0, 0.0, 1.0)
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		mat.emission_texture = _tex_cache[emission_key] as ImageTexture
		mat.emission_energy_multiplier = _get_emission_energy(resolved_id)

	return mat


static func _is_supported_mat(mat_id: String) -> bool:
	match mat_id:
		"asphalt", "concrete", "concrete_aetheris", "metal_dark", "metal_panel":
			return true
		"oxide_rust", "hazard_stripe", "container_blue", "container_orange", "container_olive":
			return true
		"wallrun_cyan", "wallrun_amber", "helipad_deck", "glass_facade":
			return true
		_:
			return false


static func _uses_triplanar(mat_id: String) -> bool:
	return mat_id != "wallrun_cyan" and mat_id != "wallrun_amber"


static func _get_metallic(mat_id: String) -> float:
	match mat_id:
		"metal_dark":
			return 0.74
		"metal_panel":
			return 0.80
		"oxide_rust":
			return 0.42
		"container_blue", "container_orange", "container_olive":
			return 0.48
		"glass_facade":
			return 0.45
		"helipad_deck":
			return 0.14
		"hazard_stripe":
			return 0.12
		"concrete_aetheris":
			return 0.08
		"wallrun_cyan", "wallrun_amber":
			return 0.15
		_:
			return 0.0


static func _get_normal_scale(mat_id: String) -> float:
	match mat_id:
		"asphalt":
			return 0.65
		"concrete":
			return 0.60
		"concrete_aetheris":
			return 0.48
		"metal_dark":
			return 0.58
		"metal_panel":
			return 0.50
		"oxide_rust":
			return 0.78
		"hazard_stripe":
			return 0.36
		"container_blue", "container_orange", "container_olive":
			return 0.95
		"wallrun_cyan", "wallrun_amber":
			return 0.55
		"helipad_deck":
			return 0.58
		"glass_facade":
			return 0.40
		_:
			return 0.55


static func _get_emission_energy(mat_id: String) -> float:
	match mat_id:
		"wallrun_cyan", "wallrun_amber":
			return 2.4
		"glass_facade":
			return 1.4
		_:
			return 1.0


static func _create_headless_fallback(mat_id: String, uv_scale: Vector3) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = _uses_triplanar(mat_id)
	mat.metallic = _get_metallic(mat_id)

	match mat_id:
		"asphalt":
			mat.albedo_color = Color(0.16, 0.18, 0.20)
			mat.roughness = 0.92
		"concrete":
			mat.albedo_color = Color(0.50, 0.51, 0.53)
			mat.roughness = 0.88
		"concrete_aetheris":
			mat.albedo_color = Color(0.82, 0.85, 0.89)
			mat.roughness = 0.56
		"metal_dark":
			mat.albedo_color = Color(0.21, 0.24, 0.27)
			mat.roughness = 0.46
		"metal_panel":
			mat.albedo_color = Color(0.55, 0.59, 0.64)
			mat.roughness = 0.38
		"oxide_rust":
			mat.albedo_color = Color(0.45, 0.27, 0.18)
			mat.roughness = 0.78
		"hazard_stripe":
			mat.albedo_color = Color(0.85, 0.62, 0.10)
			mat.roughness = 0.62
		"container_blue":
			mat.albedo_color = Color(0.13, 0.32, 0.52)
			mat.roughness = 0.56
		"container_orange":
			mat.albedo_color = Color(0.76, 0.37, 0.13)
			mat.roughness = 0.58
		"container_olive":
			mat.albedo_color = Color(0.31, 0.37, 0.27)
			mat.roughness = 0.62
		"wallrun_cyan":
			mat.albedo_color = Color(0.10, 0.13, 0.16)
			mat.roughness = 0.78
			mat.emission_enabled = true
			mat.emission = Color(0.09, 0.89, 1.0)
			mat.emission_energy_multiplier = 1.6
		"wallrun_amber":
			mat.albedo_color = Color(0.10, 0.13, 0.16)
			mat.roughness = 0.78
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.66, 0.09)
			mat.emission_energy_multiplier = 1.6
		"helipad_deck":
			mat.albedo_color = Color(0.24, 0.26, 0.28)
			mat.roughness = 0.80
		"glass_facade":
			mat.albedo_color = Color(0.09, 0.14, 0.21)
			mat.roughness = 0.20
			mat.emission_enabled = true
			mat.emission = Color(0.18, 0.20, 0.24)
			mat.emission_energy_multiplier = 0.5
		_:
			mat.albedo_color = Color(0.50, 0.51, 0.53)
			mat.roughness = 0.85

	return mat


# ------------------------------------------------------------------------------
# Seamlessly tileable noise field cache (generated once via C++ bilinear resize)
# ------------------------------------------------------------------------------

static func _hash_u8(x: int, y: int, seed_val: int) -> int:
	var h: int = (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return (h ^ (h >> 16)) & 255


static func _build_tiled_noise(grid_w: int, grid_h: int, seed_val: int) -> PackedByteArray:
	var step_x: int = int(float(TEX_SIZE) / float(grid_w))
	var step_y: int = int(float(TEX_SIZE) / float(grid_h))
	var pad_w: int = grid_w + 2
	var pad_h: int = grid_h + 2
	var src: PackedByteArray = PackedByteArray()
	src.resize(pad_w * pad_h)

	for py: int in range(pad_h):
		var gy: int = (py - 1 + grid_h) % grid_h
		var row_off: int = py * pad_w
		for px: int in range(pad_w):
			var gx: int = (px - 1 + grid_w) % grid_w
			src[row_off + px] = _hash_u8(gx, gy, seed_val)

	var img: Image = Image.create_from_data(pad_w, pad_h, false, Image.FORMAT_L8, src)
	img.resize(TEX_SIZE + step_x * 2, TEX_SIZE + step_y * 2, Image.INTERPOLATE_BILINEAR)
	var cropped: Image = img.get_region(Rect2i(step_x, step_y, TEX_SIZE, TEX_SIZE))
	return cropped.get_data()


static func _ensure_noise_fields() -> void:
	if _noise_ready:
		return
	_noise_coarse = _build_tiled_noise(16, 16, 101)
	_noise_med = _build_tiled_noise(32, 32, 277)
	_noise_fine = _build_tiled_noise(128, 128, 541)
	_noise_hstreak = _build_tiled_noise(8, 128, 823)
	_noise_ready = true


static func _make_rgb_tex(bytes: PackedByteArray) -> ImageTexture:
	var img: Image = Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_l8_tex(bytes: PackedByteArray) -> ImageTexture:
	var img: Image = Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_L8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_normal_tex(height_bytes: PackedByteArray, bump_scale: float) -> ImageTexture:
	var img: Image = Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_L8, height_bytes)
	img.convert(Image.FORMAT_RGB8)
	img.bump_map_to_normal_map(bump_scale)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _ensure_textures(mat_id: String) -> void:
	if _tex_cache.has(mat_id + "_albedo"):
		return
	_ensure_noise_fields()

	match mat_id:
		"asphalt":
			_gen_asphalt()
		"concrete":
			_gen_concrete()
		"concrete_aetheris":
			_gen_concrete_aetheris()
		"metal_dark":
			_gen_metal_dark()
		"metal_panel":
			_gen_metal_panel()
		"oxide_rust":
			_gen_oxide_rust()
		"hazard_stripe":
			_gen_hazard_stripe()
		"container_blue":
			_gen_container("container_blue", 34, 82, 132)
		"container_orange":
			_gen_container("container_orange", 196, 94, 34)
		"container_olive":
			_gen_container("container_olive", 78, 94, 68)
		"wallrun_cyan":
			_gen_wallrun("wallrun_cyan", 24, 228, 255)
		"wallrun_amber":
			_gen_wallrun("wallrun_amber", 255, 168, 24)
		"helipad_deck":
			_gen_helipad_deck()
		"glass_facade":
			_gen_glass_facade()


# ------------------------------------------------------------------------------
# Material Generators (256x256 Albedo + Roughness + Normal [+ Emission])
# ------------------------------------------------------------------------------

static func _gen_asphalt() -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var nc: int = _noise_coarse[idx] - 128
			var nm: int = _noise_med[idx] - 128
			var nf: int = _noise_fine[idx] - 128
			var fleck: int = _hash_u8(x, y, 17) - 128

			var shade: int = (nc >> 4) + (nm >> 4) + (nf >> 4) + (fleck >> 4)
			var r: int = 44 + shade
			var g: int = 47 + shade
			var b: int = 53 + shade
			var rv: int = 232 - (nc >> 4) + (fleck >> 5)
			var hv: int = 128 + (nf >> 2) + (fleck >> 3)

			# Faint slightly organic tarmac expansion seams near x=128 and y=128
			var wobble: int = nc >> 6
			var dx: int = absi(x - (128 + wobble))
			var dy: int = absi(y - (128 - wobble))
			if dx <= 1 or dy <= 1:
				r -= 16
				g -= 16
				b -= 15
				rv = 138
				hv -= 42
			elif dx == 2 or dy == 2:
				r -= 6
				g -= 6
				b -= 6
				hv -= 16

			var c3: int = idx * 3
			alb[c3] = clampi(r, 0, 255)
			alb[c3 + 1] = clampi(g, 0, 255)
			alb[c3 + 2] = clampi(b, 0, 255)
			rgh[idx] = clampi(rv, 110, 250)
			hgt[idx] = clampi(hv, 0, 255)

	_tex_cache["asphalt_albedo"] = _make_rgb_tex(alb)
	_tex_cache["asphalt_rough"] = _make_l8_tex(rgh)
	_tex_cache["asphalt_normal"] = _make_normal_tex(hgt, 2.2)


static func _gen_concrete() -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		var ly: int = y & 127
		var sy: int = y >> 7
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var lx: int = x & 127
			var sx: int = x >> 7

			var nc: int = _noise_coarse[idx] - 128
			var nm: int = _noise_med[idx] - 128
			var nf: int = _noise_fine[idx] - 128

			# Subtle per-slab pour variation
			var slab_bias: int = ((sx * 7 + sy * 13) & 3) * 3 - 5
			var grain: int = (nc >> 3) + (nm >> 4) + (nf >> 4) + slab_bias
			var r: int = 128 + grain
			var g: int = 131 + grain
			var b: int = 135 + grain
			var rv: int = 224 - (nc >> 4) + (nf >> 5)
			var hv: int = 138 + (nm >> 4) + (nf >> 4)

			# Recessed concrete slab seams
			if lx < 3 or ly < 3:
				r -= 44
				g -= 44
				b -= 42
				rv = 242
				hv = 48
			elif lx == 3 or ly == 3:
				r += 10
				g += 10
				b += 10
				hv += 18
			else:
				# Formwork tie-holes near slab corners (20, 108)
				var tx: int = lx - 20 if lx < 64 else lx - 108
				var ty: int = ly - 20 if ly < 64 else ly - 108
				var d2: int = tx * tx + ty * ty
				if d2 <= 9:
					r -= 36
					g -= 36
					b -= 34
					hv = 56
				elif d2 <= 16:
					r -= 12
					g -= 12
					b -= 12
					hv -= 20

			var c3: int = idx * 3
			alb[c3] = clampi(r, 0, 255)
			alb[c3 + 1] = clampi(g, 0, 255)
			alb[c3 + 2] = clampi(b, 0, 255)
			rgh[idx] = clampi(rv, 160, 252)
			hgt[idx] = clampi(hv, 0, 255)

	_tex_cache["concrete_albedo"] = _make_rgb_tex(alb)
	_tex_cache["concrete_rough"] = _make_l8_tex(rgh)
	_tex_cache["concrete_normal"] = _make_normal_tex(hgt, 2.0)


static func _gen_concrete_aetheris() -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		var band_row: int = y >> 6
		var ly: int = y & 63
		var x_shift: int = (band_row & 1) * 64
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var lx: int = (x + x_shift) & 127
			var nc: int = _noise_coarse[idx] - 128
			var nf: int = _noise_fine[idx] - 128

			var subtle: int = (nc >> 5) + (nf >> 5)
			var panel_tone: int = (((x + x_shift) >> 7) ^ (band_row & 1)) * 4 - 2
			var r: int = 208 + subtle + panel_tone
			var g: int = 216 + subtle + panel_tone
			var b: int = 226 + subtle + panel_tone
			var rv: int = 142 + (nf >> 5)
			var hv: int = 160 + (nf >> 5)

			# Precision recessed architectural seams
			if lx < 3 or ly < 3:
				r = 122 + (nf >> 5)
				g = 136 + (nf >> 5)
				b = 152 + (nf >> 5)
				rv = 215
				hv = 44
			elif lx == 3 or ly == 3:
				r += 12
				g += 12
				b += 10
				hv = 178
			elif lx >= 8 and lx <= 18 and ly >= 8 and ly <= 10:
				# Crisp futuristic panel micro-notch accent
				r = 156
				g = 174
				b = 192
				hv = 124

			var c3: int = idx * 3
			alb[c3] = clampi(r, 0, 255)
			alb[c3 + 1] = clampi(g, 0, 255)
			alb[c3 + 2] = clampi(b, 0, 255)
			rgh[idx] = clampi(rv, 110, 235)
			hgt[idx] = clampi(hv, 0, 255)

	_tex_cache["concrete_aetheris_albedo"] = _make_rgb_tex(alb)
	_tex_cache["concrete_aetheris_rough"] = _make_l8_tex(rgh)
	_tex_cache["concrete_aetheris_normal"] = _make_normal_tex(hgt, 1.8)


static func _gen_metal_dark() -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		var ly: int = y & 127
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var lx: int = x & 127
			var nc: int = _noise_coarse[idx] - 128
			var nh: int = _noise_hstreak[idx] - 128
			var nf: int = _noise_fine[idx] - 128

			var grain: int = (nh >> 4) + (nc >> 4) + (nf >> 5)
			var r: int = 54 + grain
			var g: int = 60 + grain
			var b: int = 68 + grain
			var rv: int = 118 - (nh >> 4) + (nc >> 4)
			var hv: int = 136 + (nh >> 4)

			# Armor plate seams
			if lx < 3 or ly < 3:
				r -= 28
				g -= 28
				b -= 28
				rv = 186
				hv = 42
			elif lx == 3 or ly == 3:
				r += 14
				g += 15
				b += 16
				rv = 92
				hv = 162
			else:
				# Recessed corner bolts (inset 12px from plate edges)
				var bx: int = lx - 12 if lx < 64 else lx - 116
				var by: int = ly - 12 if ly < 64 else ly - 116
				var d2: int = bx * bx + by * by
				if d2 <= 9:
					r += 16
					g += 18
					b += 20
					rv = 88
					hv = 198
				elif d2 <= 18:
					r -= 18
					g -= 18
					b -= 18
					rv = 164
					hv = 82

			var c3: int = idx * 3
			alb[c3] = clampi(r, 0, 255)
			alb[c3 + 1] = clampi(g, 0, 255)
			alb[c3 + 2] = clampi(b, 0, 255)
			rgh[idx] = clampi(rv, 72, 220)
			hgt[idx] = clampi(hv, 0, 255)

	_tex_cache["metal_dark_albedo"] = _make_rgb_tex(alb)
	_tex_cache["metal_dark_rough"] = _make_l8_tex(rgh)
	_tex_cache["metal_dark_normal"] = _make_normal_tex(hgt, 2.0)


static func _gen_metal_panel() -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		var ly: int = y & 63
		var py: int = y >> 6
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var lx: int = x & 127
			var px: int = x >> 7
			var nh: int = _noise_hstreak[idx] - 128
			var nf: int = _noise_fine[idx] - 128

			var panel_var: int = ((px + py * 3) & 3) * 4 - 6
			var brush: int = (nh >> 3) + (nf >> 5) + panel_var
			var r: int = 140 + brush
			var g: int = 150 + brush
			var b: int = 162 + brush
			var rv: int = 96 - (nh >> 4)
			var hv: int = 144 + (nh >> 4)

			# Brushed titanium panel seams & chamfer
			if lx < 2 or ly < 2:
				r -= 54
				g -= 56
				b -= 58
				rv = 172
				hv = 48
			elif lx == 2 or ly == 2:
				r += 18
				g += 19
				b += 20
				rv = 74
				hv = 168
			else:
				# Small corner micro-fasteners (inset 10px)
				var bx: int = lx - 10 if lx < 64 else lx - 118
				var by: int = ly - 10 if ly < 32 else ly - 54
				var d2: int = bx * bx + by * by
				if d2 <= 4:
					r -= 24
					g -= 24
					b -= 24
					hv = 96
				elif d2 <= 9:
					r += 10
					g += 10
					b += 10
					hv = 160

			var c3: int = idx * 3
			alb[c3] = clampi(r, 0, 255)
			alb[c3 + 1] = clampi(g, 0, 255)
			alb[c3 + 2] = clampi(b, 0, 255)
			rgh[idx] = clampi(rv, 64, 210)
			hgt[idx] = clampi(hv, 0, 255)

	_tex_cache["metal_panel_albedo"] = _make_rgb_tex(alb)
	_tex_cache["metal_panel_rough"] = _make_l8_tex(rgh)
	_tex_cache["metal_panel_normal"] = _make_normal_tex(hgt, 1.8)


static func _gen_oxide_rust() -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		var ly: int = y & 127
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var lx: int = x & 127
			var nc: int = _noise_coarse[idx]
			var nm: int = _noise_med[idx]
			var nf: int = _noise_fine[idx]

			# Heavier rust accumulation near panel seams + organic noise patches
			var seam_boost: int = 0
			if lx < 14 or ly < 14 or lx > 118 or ly > 118:
				seam_boost = 34
			var rust_val: float = float(nc * 5 + nm * 3 + nf * 2) * 0.1 + float(seam_boost)
			var rust_t: float = clampf((rust_val - 118.0) / 72.0, 0.0, 1.0)
			var deep_t: float = clampf((rust_val - 165.0) / 55.0, 0.0, 1.0)

			var grain: float = float(nf - 128) * 0.12
			var sr: float = 76.0 + grain
			var sg: float = 74.0 + grain
			var sb: float = 74.0 + grain

			var rr: float = lerpf(148.0, 98.0, deep_t) + grain
			var rg: float = lerpf(70.0, 40.0, deep_t) + grain * 0.6
			var rb: float = lerpf(34.0, 22.0, deep_t) + grain * 0.4

			var r: int = int(lerpf(sr, rr, rust_t))
			var g: int = int(lerpf(sg, rg, rust_t))
			var b: int = int(lerpf(sb, rb, rust_t))
			var rv: int = int(lerpf(118.0, 242.0, rust_t))
			var hv: int = int(140.0 - rust_t * 28.0 + float(nf - 128) * (0.12 + rust_t * 0.25))

			if lx < 3 or ly < 3:
				r -= 34
				g -= 26
				b -= 22
				rv = 246
				hv = 38

			var c3: int = idx * 3
			alb[c3] = clampi(r, 0, 255)
			alb[c3 + 1] = clampi(g, 0, 255)
			alb[c3 + 2] = clampi(b, 0, 255)
			rgh[idx] = clampi(rv, 96, 252)
			hgt[idx] = clampi(hv, 0, 255)

	_tex_cache["oxide_rust_albedo"] = _make_rgb_tex(alb)
	_tex_cache["oxide_rust_rough"] = _make_l8_tex(rgh)
	_tex_cache["oxide_rust_normal"] = _make_normal_tex(hgt, 2.4)


static func _gen_hazard_stripe() -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var nc: int = _noise_coarse[idx] - 128
			var nm: int = _noise_med[idx]
			var nf: int = _noise_fine[idx] - 128

			var band: int = (x + y) & 63
			var is_amber: bool = band < 32
			var grit: int = (nc >> 4) + (nf >> 4)

			var r: int = (228 if is_amber else 26) + grit
			var g: int = (164 if is_amber else 28) + grit
			var b: int = (24 if is_amber else 32) + grit
			var rv: int = (148 if is_amber else 174) + (nf >> 5)
			var hv: int = (138 if is_amber else 128) + (nf >> 4)

			# Subtle painted wear/scuff along stripe edges
			if (band <= 1 or band == 31 or band == 32) and nm > 165:
				r = 88 + (nf >> 4)
				g = 86 + (nf >> 4)
				b = 84 + (nf >> 4)
				rv = 128
				hv = 114

			var c3: int = idx * 3
			alb[c3] = clampi(r, 0, 255)
			alb[c3 + 1] = clampi(g, 0, 255)
			alb[c3 + 2] = clampi(b, 0, 255)
			rgh[idx] = clampi(rv, 110, 230)
			hgt[idx] = clampi(hv, 0, 255)

	_tex_cache["hazard_stripe_albedo"] = _make_rgb_tex(alb)
	_tex_cache["hazard_stripe_rough"] = _make_l8_tex(rgh)
	_tex_cache["hazard_stripe_normal"] = _make_normal_tex(hgt, 1.5)


static func _gen_container(mat_id: String, base_r: int, base_g: int, base_b: int) -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		var is_rail: bool = y < 14 or y >= 242
		var is_rail_seam: bool = y == 14 or y == 241
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var nc: int = _noise_coarse[idx] - 128
			var nf: int = _noise_fine[idx] - 128
			var wear: int = (nc >> 4) + (nf >> 5)

			var shade: int = 0
			var hv: int = 128
			var rv: int = 148 + (nc >> 4)

			if is_rail:
				shade = -8
				hv = 204
				rv = 136
			elif is_rail_seam:
				shade = -34
				hv = 42
				rv = 196
			else:
				# 16px trapezoidal corrugated vertical steel ribs
				var rx: int = x & 15
				if rx <= 2 or rx >= 14:
					# Deep trough with ambient occlusion
					shade = -26
					hv = 46
					rv = 178
				elif rx == 3:
					shade = -8
					hv = 104
				elif rx == 4:
					shade = 6
					hv = 166
				elif rx >= 5 and rx <= 10:
					# Raised rib crest
					shade = 14
					hv = 218
					rv = 132
				elif rx == 11:
					shade = 2
					hv = 166
				else:
					shade = -14
					hv = 104

			var c3: int = idx * 3
			alb[c3] = clampi(base_r + shade + wear, 0, 255)
			alb[c3 + 1] = clampi(base_g + shade + wear, 0, 255)
			alb[c3 + 2] = clampi(base_b + shade + wear, 0, 255)
			rgh[idx] = clampi(rv, 100, 224)
			hgt[idx] = clampi(hv + (nf >> 5), 0, 255)

	_tex_cache[mat_id + "_albedo"] = _make_rgb_tex(alb)
	_tex_cache[mat_id + "_rough"] = _make_l8_tex(rgh)
	_tex_cache[mat_id + "_normal"] = _make_normal_tex(hgt, 2.8)


static func _gen_wallrun(mat_id: String, glow_r: int, glow_g: int, glow_b: int) -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	var emi: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)
	emi.resize(PIXEL_COUNT * 3)

	var chevron_period: float = float(TEX_SIZE) / 3.0

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		var fy: float = float(y)
		var dy: float = absf(fy - 128.0)

		# Top & bottom glowing guide rails + subtle inner tech pinstripe
		var rail_dist: float = minf(absf(fy - 18.0), absf(fy - 238.0))
		var rail_glow: float = 0.0
		if rail_dist <= 5.0:
			rail_glow = 1.0
		elif rail_dist <= 9.0:
			rail_glow = 1.0 - (rail_dist - 5.0) / 4.0

		var sub_dist: float = minf(absf(fy - 31.0), absf(fy - 225.0))
		if sub_dist <= 1.2:
			rail_glow = maxf(rail_glow, 0.55)

		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var nf: int = _noise_fine[idx] - 128

			# Dark rubberized diamond-grip surface
			var grip_ridge: bool = (((x + y) & 7) == 0) or (((x - y) & 7) == 0)
			var base_r: int = (36 if grip_ridge else 24) + (nf >> 5)
			var base_g: int = (42 if grip_ridge else 28) + (nf >> 5)
			var base_b: int = (50 if grip_ridge else 35) + (nf >> 5)
			var rv: int = 196 if grip_ridge else 218
			var hv: int = 158 if grip_ridge else 116

			# Three bold glowing `>>>` directional chevrons across the center band
			var chev_glow: float = 0.0
			if dy <= 62.0:
				var cx: float = fposmod(float(x), chevron_period)
				var spine_x: float = 58.0 - dy * 0.72
				var dx_raw: float = absf(cx - spine_x)
				var d_chev: float = minf(dx_raw, chevron_period - dx_raw)

				if d_chev <= 8.5:
					chev_glow = 1.0
				elif d_chev <= 12.0:
					chev_glow = 1.0 - (d_chev - 8.5) / 3.5
				elif d_chev <= 16.5:
					chev_glow = (1.0 - (d_chev - 12.0) / 4.5) * 0.28

				# Crisp top/bottom caps on chevron tips
				if dy > 58.0:
					chev_glow *= clampf((62.0 - dy) / 4.0, 0.0, 1.0)

			var glow: float = clampf(maxf(rail_glow, chev_glow), 0.0, 1.0)
			var ar: int = int(lerpf(float(base_r), float(glow_r), glow))
			var ag: int = int(lerpf(float(base_g), float(glow_g), glow))
			var ab: int = int(lerpf(float(base_b), float(glow_b), glow))
			if glow > 0.2:
				rv = int(lerpf(float(rv), 58.0, glow))
				hv = int(lerpf(float(hv), 212.0, glow))

			var c3: int = idx * 3
			alb[c3] = clampi(ar, 0, 255)
			alb[c3 + 1] = clampi(ag, 0, 255)
			alb[c3 + 2] = clampi(ab, 0, 255)
			rgh[idx] = clampi(rv, 48, 236)
			hgt[idx] = clampi(hv, 0, 255)

			emi[c3] = clampi(int(float(glow_r) * glow), 0, 255)
			emi[c3 + 1] = clampi(int(float(glow_g) * glow), 0, 255)
			emi[c3 + 2] = clampi(int(float(glow_b) * glow), 0, 255)

	_tex_cache[mat_id + "_albedo"] = _make_rgb_tex(alb)
	_tex_cache[mat_id + "_rough"] = _make_l8_tex(rgh)
	_tex_cache[mat_id + "_normal"] = _make_normal_tex(hgt, 2.0)
	_tex_cache[mat_id + "_emission"] = _make_rgb_tex(emi)


static func _gen_helipad_deck() -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)

	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		var ly: int = y & 127
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var lx: int = x & 127
			var nc: int = _noise_coarse[idx] - 128
			var nm: int = _noise_med[idx] - 128
			var nf: int = _noise_fine[idx] - 128

			var grain: int = (nc >> 4) + (nm >> 4) + (nf >> 4)
			var r: int = 58 + grain
			var g: int = 62 + grain
			var b: int = 68 + grain
			var rv: int = 216 - (nc >> 4)
			var hv: int = 132 + (nf >> 4)

			# Heavy dark slab expansion joints
			if lx < 3 or ly < 3:
				r = 26
				g = 28
				b = 32
				rv = 238
				hv = 40
			else:
				# Crisp tactical white grid guide lines (dashed segments inset 10px)
				var on_white_h: bool = (ly >= 10 and ly <= 13) and (lx >= 28 and lx <= 104)
				var on_white_v: bool = (lx >= 10 and lx <= 13) and (ly >= 28 and ly <= 104)
				# Tactical yellow corner alignment L-brackets on all 4 slab corners
				var on_yellow_corner: bool = (
					((ly >= 10 and ly <= 14) or (ly >= 114 and ly <= 118)) and ((lx >= 10 and lx <= 24) or (lx >= 104 and lx <= 118))
				) or (
					((lx >= 10 and lx <= 14) or (lx >= 114 and lx <= 118)) and ((ly >= 10 and ly <= 24) or (ly >= 104 and ly <= 118))
				)

				if on_yellow_corner:
					var wear_y: int = (nf >> 4)
					r = 230 + wear_y
					g = 182 + wear_y
					b = 34 + (wear_y >> 1)
					rv = 162
					hv = 142
				elif on_white_h or on_white_v:
					var wear_w: int = (nf >> 4)
					r = 212 + wear_w
					g = 216 + wear_w
					b = 220 + wear_w
					rv = 166
					hv = 140

				# Metallic tie-down deck anchor bolt plates at slab corners (64,64) & (18,18)
				var bx: int = lx - 64
				var by: int = ly - 64
				var d2: int = bx * bx + by * by
				if d2 <= 25:
					r = 92 + (nf >> 5)
					g = 98 + (nf >> 5)
					b = 106 + (nf >> 5)
					rv = 96
					hv = 192
				elif d2 <= 49:
					r = 40
					g = 44
					b = 48
					rv = 142
					hv = 88

			var c3: int = idx * 3
			alb[c3] = clampi(r, 0, 255)
			alb[c3 + 1] = clampi(g, 0, 255)
			alb[c3 + 2] = clampi(b, 0, 255)
			rgh[idx] = clampi(rv, 80, 246)
			hgt[idx] = clampi(hv, 0, 255)

	_tex_cache["helipad_deck_albedo"] = _make_rgb_tex(alb)
	_tex_cache["helipad_deck_rough"] = _make_l8_tex(rgh)
	_tex_cache["helipad_deck_normal"] = _make_normal_tex(hgt, 2.1)


static func _gen_glass_facade() -> void:
	var alb: PackedByteArray = PackedByteArray()
	var rgh: PackedByteArray = PackedByteArray()
	var hgt: PackedByteArray = PackedByteArray()
	var emi: PackedByteArray = PackedByteArray()
	alb.resize(PIXEL_COUNT * 3)
	rgh.resize(PIXEL_COUNT)
	hgt.resize(PIXEL_COUNT)
	emi.resize(PIXEL_COUNT * 3)

	# 8 window columns (32px wide) x 4 stories (64px tall) per 256x256 tile
	for y: int in range(TEX_SIZE):
		var row: int = y * TEX_SIZE
		var floor_idx: int = y >> 6
		var ly: int = y & 63
		for x: int in range(TEX_SIZE):
			var idx: int = row + x
			var col_idx: int = x >> 5
			var lx: int = x & 31
			var nf: int = _noise_fine[idx] - 128

			var r: int = 22
			var g: int = 32
			var b: int = 46
			var er: int = 0
			var eg: int = 0
			var eb: int = 0
			var rv: int = 40
			var hv: int = 112

			# Vertical aluminum mullion frame
			if lx < 4:
				r = 30 + (nf >> 5)
				g = 36 + (nf >> 5)
				b = 44 + (nf >> 5)
				rv = 148
				hv = 202
			# Horizontal spandrel floor beam between stories
			elif ly < 16:
				var seam: int = -10 if (ly == 7 or ly == 8) else 0
				r = 22 + seam + (nf >> 5)
				g = 28 + seam + (nf >> 5)
				b = 38 + seam + (nf >> 5)
				rv = 92
				hv = 166 if seam == 0 else 118
			else:
				# Reflective glass pane with deterministic lit skyscraper offices
				var win_hash: int = _hash_u8(col_idx + 11, floor_idx + 29, 907)
				var pane_v: float = float(ly - 16) / 48.0
				if win_hash > 168:
					# Bright lit office (mix of warm tungsten and cool tech white)
					var is_cool: bool = (win_hash & 1) == 0
					var grad: float = lerpf(1.0, 0.58, pane_v)
					if ly > 52:
						grad *= 0.45
					var lr: float = (182.0 if is_cool else 252.0) * grad
					var lg: float = (224.0 if is_cool else 216.0) * grad
					var lb: float = (255.0 if is_cool else 156.0) * grad
					r = int(lr)
					g = int(lg)
					b = int(lb)
					er = int(lr * 0.85)
					eg = int(lg * 0.85)
					eb = int(lb * 0.85)
					rv = 36
					hv = 104
				elif win_hash > 128:
					# Dim ambiently lit interior
					var grad_dim: float = lerpf(0.45, 0.22, pane_v)
					r = int(120.0 * grad_dim) + 16
					g = int(146.0 * grad_dim) + 22
					b = int(172.0 * grad_dim) + 30
					er = int(95.0 * grad_dim)
					eg = int(115.0 * grad_dim)
					eb = int(140.0 * grad_dim)
					rv = 38
					hv = 104
				else:
					# Dark reflective curtain-wall glass with subtle sky reflection gradient
					var sky_ref: int = int(lerpf(18.0, 0.0, pane_v))
					r = 18 + sky_ref + (nf >> 6)
					g = 30 + sky_ref + (nf >> 6)
					b = 46 + sky_ref + (nf >> 5)
					rv = 34
					hv = 104

			var c3: int = idx * 3
			alb[c3] = clampi(r, 0, 255)
			alb[c3 + 1] = clampi(g, 0, 255)
			alb[c3 + 2] = clampi(b, 0, 255)
			rgh[idx] = clampi(rv, 28, 190)
			hgt[idx] = clampi(hv, 0, 255)
			emi[c3] = clampi(er, 0, 255)
			emi[c3 + 1] = clampi(eg, 0, 255)
			emi[c3 + 2] = clampi(eb, 0, 255)

	_tex_cache["glass_facade_albedo"] = _make_rgb_tex(alb)
	_tex_cache["glass_facade_rough"] = _make_l8_tex(rgh)
	_tex_cache["glass_facade_normal"] = _make_normal_tex(hgt, 1.8)
	_tex_cache["glass_facade_emission"] = _make_rgb_tex(emi)
