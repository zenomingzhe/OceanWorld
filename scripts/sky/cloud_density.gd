extends RefCounted
## 体积云密度场（CPU 烘焙）——M3
##
## 设计说明：
## 规格原方案是「计算着色器每帧写 3D 纹理」，在 Godot 4.7 里需要手动管理
## RenderingDevice / 纹理格式 / 同步，而且 headless 自检下没有 RenderingDevice。
## 这里改用等价且更稳的替代：启动时在 CPU 用 FastNoiseLite 烘焙一张
## `ImageTexture3D`（Layered），之后每帧只做采样；漂移/呼吸由 raymarch 着色器
## 里的解析 curl 噪声完成，因此纹理永不重传。详见 docs/PROGRESS.md M3 章节。
##
## 纹理通道（RGBA8）：
##   R = 基础云密度（FBM + 域扭曲，去归一化）
##   G = 高频侵蚀噪声（用于蚀刻云缘，避免「棉花糖」）
##   B = 大尺度天气团簇（只调制分布，不改变总覆盖度）
##   A = 保留（255）
##
## 世界映射：着色器里 `uv = p * volume_scale + drift`，其中
## `volume_scale = 1.0 / VOLUME_WORLD_SIZE`，即整张纹理覆盖
## VOLUME_WORLD_SIZE 米并沿三轴平铺（repeat）。

# --- 常量 -------------------------------------------------------------------

## 纹理在世界空间覆盖的边长（米）。着色器的 volume_scale 必须与之一致。
const VOLUME_WORLD_SIZE := 2400.0

## 频率/域扭曲振幅按分辨率换算的基准分辨率（保持世界尺度与分辨率无关）。
const NOMINAL_RESOLUTION := 64

const SEED_BASE := 20240517
const SEED_DETAIL := 77031
const SEED_CLUSTER := 60513

# --- 结果 -------------------------------------------------------------------

var resolution := 0
var texture: ImageTexture3D
## 生成失败的诊断信息（空 = 成功）。
var error := ""

# --- 内部 -------------------------------------------------------------------

var _n := 0
var _rgba: PackedByteArray = PackedByteArray()


# ---------------------------------------------------------------------------
# 构建
# ---------------------------------------------------------------------------

## 按分辨率烘焙纹理。分辨率由 SettingsManager.quality_preset()["cloud_resolution"] 决定。
func build(res: int) -> bool:
	error = ""
	texture = null
	_rgba = PackedByteArray()
	_n = 0
	resolution = 0
	if res < 8:
		error = "分辨率过小: %d" % res
		return false
	var n := res
	# 频率以「体素坐标」为单位；分辨率变化时换算，保证同样的世界尺度。
	var voxel_scale := float(n) / float(NOMINAL_RESOLUTION)
	var freq_scale := float(NOMINAL_RESOLUTION) / float(n)

	var base_layers: Array = _bake_base(n, freq_scale, voxel_scale)
	var detail_layers: Array = _bake_detail(n, freq_scale)
	var cluster_layers: Array = _bake_cluster(n, freq_scale)
	if base_layers.is_empty() or detail_layers.is_empty() or cluster_layers.is_empty():
		error = "FastNoiseLite.get_image_3d 返回空数据"
		return false

	# --- 三通道打包成 RGBA8（一次顺序遍历，O(n^3)） ------------------------
	var layer_voxels := n * n
	var total := layer_voxels * n
	_rgba.resize(total * 4)
	var o := 0
	for z in n:
		var a: PackedByteArray = (base_layers[z] as Image).get_data()
		var b: PackedByteArray = (detail_layers[z] as Image).get_data()
		var c: PackedByteArray = (cluster_layers[z] as Image).get_data()
		var count: int = mini(mini(a.size(), b.size()), c.size())
		if count < layer_voxels:
			error = "噪声层数据长度异常（%d/%d）" % [count, layer_voxels]
			return false
		for i in layer_voxels:
			_rgba[o] = a[i]
			_rgba[o + 1] = b[i]
			_rgba[o + 2] = c[i]
			_rgba[o + 3] = 255
			o += 4

	# --- 组装 ImageTexture3D ------------------------------------------------
	var images: Array[Image] = []
	images.resize(n)
	var layer_bytes := layer_voxels * 4
	for z in n:
		var begin := z * layer_bytes
		var slice := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8,
			_rgba.slice(begin, begin + layer_bytes))
		images[z] = slice
	var tex := ImageTexture3D.new()
	var err := tex.create(Image.FORMAT_RGBA8, n, n, n, false, images)
	if err != OK:
		error = "ImageTexture3D.create 失败 (%d)" % err
		return false
	texture = tex
	_n = n
	resolution = n
	return true


func _make_noise(seed_value: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.5
	return noise


## 基础密度：低频 FBM + 域扭曲，决定大团簇与云团形状。
## 视觉 QA：域扭曲振幅 6.5→3.0 体素（≈240 m→110 m）。旧值把云拉成细长丝状
## 噪声（截图里"天上飘着一条条模糊的毛"），3.0 体素只够把球形噪声搓成
## 花椰菜状的积云团，保留成团的体块。
func _bake_base(n: int, freq_scale: float, voxel_scale: float) -> Array:
	var noise := _make_noise(SEED_BASE, 0.062 * freq_scale, 4)
	noise.fractal_gain = 0.52
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 3.0 * voxel_scale
	noise.domain_warp_frequency = 0.022 * freq_scale
	noise.domain_warp_type = FastNoiseLite.DOMAIN_WARP_SIMPLEX
	noise.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_PROGRESSIVE
	noise.domain_warp_fractal_octaves = 2
	noise.domain_warp_fractal_gain = 0.5
	return noise.get_image_3d(n, n, n, false, true)


## 高频侵蚀：只用于云缘的细节镂空。
## 视觉 QA：频率 0.42→0.20（世界波长 ~89 m→~190 m）。ray march 的步长在低仰角
## 会到 30–80 m，比 89 m 的细节还粗 -> 采样混叠成规则"鱼鳞/布纹"条纹；
## 190 m 的侵蚀尺度既能咬出花椰菜边，又不会被步长混叠。
func _bake_detail(n: int, freq_scale: float) -> Array:
	var noise := _make_noise(SEED_DETAIL, 0.20 * freq_scale, 2)
	return noise.get_image_3d(n, n, n, false, true)


## 大尺度团簇：让云在天空里成团，而不是均匀铺满。
func _bake_cluster(n: int, freq_scale: float) -> Array:
	var noise := _make_noise(SEED_CLUSTER, 0.042 * freq_scale, 2)
	return noise.get_image_3d(n, n, n, false, true)


# ---------------------------------------------------------------------------
# CPU 采样（只用于出生点 / 调试，不需要快）
# ---------------------------------------------------------------------------

## 三线性采样基础密度通道（R），坐标单位：米，世界空间，沿三轴平铺。
func sample_base(position: Vector3) -> float:
	if _n <= 0:
		return 0.0
	var u := position.x / VOLUME_WORLD_SIZE
	var v := position.y / VOLUME_WORLD_SIZE
	var w := position.z / VOLUME_WORLD_SIZE
	return _trilinear_r(u, v, w)


func _wrap_index(value: float) -> int:
	var i := int(floorf(value))
	i %= _n
	if i < 0:
		i += _n
	return i


func _channel_r(x: int, y: int, z: int) -> float:
	var index := ((z * _n + y) * _n + x) * 4
	return float(_rgba[index]) / 255.0


func _trilinear_r(u: float, v: float, w: float) -> float:
	var xf := u * float(_n) - 0.5
	var yf := v * float(_n) - 0.5
	var zf := w * float(_n) - 0.5
	var x0 := _wrap_index(xf)
	var y0 := _wrap_index(yf)
	var z0 := _wrap_index(zf)
	var x1 := (x0 + 1) % _n
	var y1 := (y0 + 1) % _n
	var z1 := (z0 + 1) % _n
	var tx := xf - floorf(xf)
	var ty := yf - floorf(yf)
	var tz := zf - floorf(zf)
	var c000 := _channel_r(x0, y0, z0)
	var c100 := _channel_r(x1, y0, z0)
	var c010 := _channel_r(x0, y1, z0)
	var c110 := _channel_r(x1, y1, z0)
	var c001 := _channel_r(x0, y0, z1)
	var c101 := _channel_r(x1, y0, z1)
	var c011 := _channel_r(x0, y1, z1)
	var c111 := _channel_r(x1, y1, z1)
	var c00 := lerpf(c000, c100, tx)
	var c10 := lerpf(c010, c110, tx)
	var c01 := lerpf(c001, c101, tx)
	var c11 := lerpf(c011, c111, tx)
	return lerpf(lerpf(c00, c10, ty), lerpf(c01, c11, ty), tz)
