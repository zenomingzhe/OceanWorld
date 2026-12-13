class_name WaveModel
extends RefCounted
## Single source of truth for the Gerstner wave field.
##
## The very same numbers are pushed into `shaders/ocean_gerstner.gdshader` as a
## uniform array, so the CPU-side buoyancy sampling and the GPU displacement can
## never drift apart.

const GRAVITY := 9.81
const MAX_WAVES := 6
const WAVE_COUNT := 6

## (direction.x, direction.z, steepness, wavelength in metres).
## Leave headroom for gusts. The sum of steepness at 2.5x stays below 1.
const WAVES: Array[Vector4] = [
	Vector4(0.94, 0.34, 0.063, 58.0),
	Vector4(0.72, -0.69, 0.055, 31.5),
	Vector4(-0.44, 0.90, 0.044, 19.0),
	Vector4(0.98, -0.17, 0.051, 11.6),
	Vector4(0.37, 0.96, 0.038, 6.7),
	Vector4(0.90, 0.43, 0.046, 3.9),
]

## Global multiplier the weather system animates for storms / calm spells.
static var amplitude_scale := 1.0


## Pack the wave table for `set_shader_parameter("wave_data", ...)`.
static func packed_waves() -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(MAX_WAVES)
	for index in range(MAX_WAVES):
		if index < WAVES.size():
			out[index] = WAVES[index]
		else:
			out[index] = Vector4(1.0, 0.0, 0.0, 1000.0)
	return out


## Vertical displacement of the water surface at a world XZ position and time.
static func height_at(x: float, z: float, time: float) -> float:
	var y := 0.0
	for wave: Vector4 in WAVES:
		var k := TAU / wave.w
		var phase_speed := sqrt(GRAVITY / k)
		var dir := Vector2(wave.x, wave.y).normalized()
		var f := k * (dir.x * x + dir.y * z - phase_speed * time)
		y += (wave.z * amplitude_scale / k) * sin(f)
	return y
