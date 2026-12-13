#[compute]
#version 450

// 云内 boid GPU 计算着色器 —— M3
//
// 仅在 boid 数量 > 5000（画质预设 ULTRA = 20000）时由
// scripts/sky/cloud_gpu_boids.gd 编译并 dispatch：
//   cloud_manager → cloud_gpu_boids.try_initialize()
//     → RenderingDevice.shader_compile_spirv_from_source(RDShaderSource)
//     → compute_pipeline_create() / uniform_set_create() / compute_list_dispatch()
// 任一步失败时调用方记录一次日志并回退 CPU boid（见 cloud_boids.gd）。
//
// 该文件是可直接被 Godot 计算管线接受的 GLSL：set/binding 布局必须与
// cloud_gpu_boids.gd 中的 RDUniform(binding 0=uniform buffer, 1=storage buffer)
// 一一对应。
//
// 物理：解析 curl 噪声（无散度）+ 风平流 + 层高约束 + XZ 环绕。
// 只更新位置，不改变任何覆盖度 —— 覆盖度是 shader uniforms 的事。

layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

const float TAU_F = 6.28318530718;

// set 0 / binding 0 —— 每帧参数（std140，16 字节对齐）
layout(set = 0, binding = 0, std140) uniform BoidParams {
	// xyz = 风速向量(米/秒)，w = 累计时间(秒)
	vec4 wind_time;
	// x = 云层底高, y = 云层顶高, z = delta, w = boid 数量
	vec4 layer_delta;
	// x = 族群半径(米), 其余保留
	vec4 bounds;
	vec4 reserved;
} boid_params;

// set 0 / binding 1 —— boid 位置缓冲（std430）
// xyz = 位置(米，本地空间)，w = 备用
layout(set = 0, binding = 1, std430) restrict buffer BoidBuffer {
	vec4 boids[];
} boid_buffer;

// 与渲染 shader 中同源的解析 curl 场：两个正弦势场的旋度。
// 返回单位约等于 1（幅度由调用处缩放）。
vec3 curl_flow(vec3 p, float t) {
	float f = 0.0042;
	vec3 k1 = vec3(0.94, 0.22, 0.61) * (f * TAU_F);
	vec3 k2 = vec3(-0.57, 0.31, 1.05) * (f * TAU_F);
	float theta1 = dot(k1, p) + t * 0.052;
	float theta2 = dot(k2, p) - t * 0.043;
	float c1 = cos(theta1);
	float c2 = cos(theta2);
	vec3 curl = vec3(-k2.z * c2, k1.z * c1, k2.x * c2 - k1.y * c1);
	return curl / (f * TAU_F);
}

void main() {
	uint index = gl_GlobalInvocationID.x;
	uint count = uint(boid_params.layer_delta.w);
	if (index >= count) {
		return;
	}

	vec3 position = boid_buffer.boids[index].xyz;
	float time_value = boid_params.wind_time.w;
	float delta = boid_params.layer_delta.z;
	float layer_base = boid_params.layer_delta.x;
	float layer_top = boid_params.layer_delta.y;
	vec3 wind = boid_params.wind_time.xyz;

	// 无散度流场 + 风平流：保持在云层内缓慢漂移。
	vec3 flow = curl_flow(position, time_value) * 9.0 + wind * 0.55;
	float center_height = mix(layer_base, layer_top, 0.52);
	flow.y += (center_height - position.y) * 0.008;

	position += flow * delta;

	// 垂直夹紧，避免 boid 穿出云层。
	float margin = max((layer_top - layer_base) * 0.06, 3.0);
	position.y = clamp(position.y, layer_base + margin, layer_top - margin);

	// XZ 环绕，使族群始终围绕相机（本地空间中心在原点）。
	float radius = boid_params.bounds.x;
	if (position.x > radius) {
		position.x -= radius * 2.0;
	} else if (position.x < -radius) {
		position.x += radius * 2.0;
	}
	if (position.z > radius) {
		position.z -= radius * 2.0;
	} else if (position.z < -radius) {
		position.z += radius * 2.0;
	}

	boid_buffer.boids[index] = vec4(position, time_value);
}
