# OceanWorld 开发与回归测试

在项目根目录执行以下命令。Windows PowerShell 5.1 和 PowerShell 7 都可以运行工具。使用 Windows PowerShell 时将 `pwsh` 换成 `powershell`。

## 改完代码后怎么验证

```powershell
# 首次克隆或模型有变化时，导入资源并检查主场景
pwsh -NoProfile -File tools/selfcheck.ps1

# 只改了脚本时，可以跳过导入并指定测试
pwsh -NoProfile -File tools/selfcheck.ps1 -SkipImport -Tests save,quiz,period

# 在实际渲染窗口中模拟按 B 从风暴切到雾，再切回晴天
pwsh -NoProfile -File tools/selfcheck.ps1 -SkipImport -RenderWeather

# 导入、启动和全部回归测试（含植物、全图收集）
pwsh -NoProfile -File tools/selfcheck.ps1 -Full
```

自检为每项测试单独启动 Godot，使用临时进度、默认设置和默认键位。启动检查等待世界完成装配，后续测试默认无窗口，按固定 60 Hz 推进游戏时间。`-RenderWeather` 会把天气测试加入本次检查，并用 1280×720 窗口按真实时间运行这一项，验证雨粒子在雾天停止发射并隐藏。每个进程默认超时 240 秒，可用 `-TimeoutSeconds` 调整。脚本错误、引擎错误、数据校验失败、地形回退、超时或缺少通过标记都会导致非零退出码。成功时最后一行为 `SELFCHECK PASS`。

| 修改范围 | 建议的 `-Tests` | 重点检查 |
|---|---|---|
| 物种动作 | `habits` | 核对每种生物的模型与观察要点、宿主接触、换气、退避与恢复、图鉴完成条件 |
| 生物行为、扫描 | `logic,creature,boids,roam` | 切换目标、避让、实例与扫描坐标、鱼群间距、巡游 |
| 图鉴、任务、测验 | `ui,period,quiz` | 菜单暂停、搜索与重开、昼夜任务、每个题型和小样本题库 |
| 进度 | `save` | 首次扫描、备份恢复、临时文件恢复、旧版数据迁移 |
| 海面和玩家 | `dive,surface,hover` | 下潜、水面静止、中性浮力和海底碰撞 |
| 海床布置 | `boids,sites` | 海床占地、贴地高度、视线和可扫描性 |
| 物种识别与导览 | `survey` | 检查模型尺寸、全物种随堂题、16 个导览目标、持续按键仅记录一次、复习存档、喷口生境说明 |
| 图鉴与换点 | `navigation` | 逐个访问全部物种的所有观察点，核对间距、准星目标、切换时段、快捷键、单击记录、点选地图和潜点传送。设置 `OW_ECOLOGY_AUDIT=1` 可输出每种生物的 `NAV` 点位数 |
| 潜点与图鉴 | `sites` | 以 F6 走完十二个潜点，检查落点和扫描坐标，收录外海 12 种生物并完成三项任务 |
| 海岸植物 | `flora` | 逐个检查植物地点，扫描、答题并核对成就和读档 |
| 整本图鉴 | `completion` | 实景锁定 1,012 种动植物，逐条触发准星扫描和自动存档，再读档验证 18 项任务 |
| 灯塔岛与海图 | `island` | 按 I 登岛、按 M 切换范围、检查方位和界面布局，验证下水、返岸、塔身碰撞和海域边界 |
| 地形与渲染 | `terrain,uv,cloud,quality` | 主路线坡度、接缝两侧和外缘的碰撞高度、外海潜点、模型 UV、云层显隐和画质切换 |
| 分布与栖息环境 | `ecology` | 逐项核对出生位置、陆栖和潮间带高度、双髻鲨昼夜巡游与离底距离、环岛坡度。设置 `OW_ECOLOGY_AUDIT=1` 时引擎输出 `ECO` 明细 |
| 天气 | `weather` | 中断风暴、雨量和音频同步、手动与自动切换时长、鱼群受惊后的回位、实按 B 切到雾天后仍能切回晴天 |

## 实机检查

无窗口测试不会验证最终像素。下面的命令会运行图形窗口并自动退出。截图路径相对项目根目录，已有截图仅在新图成功生成后才会替换。

```powershell
pwsh -NoProfile -File tools/capture.ps1 -Out exports/reef.png -Spawn "0,-9,0" -Hold
pwsh -NoProfile -File tools/capture.ps1 -Out exports/trench.png -Spawn "0,-60,215" -Pitch -11 -Yaw -90 -Hold -HideHud
pwsh -NoProfile -File tools/capture.ps1 -Out exports/codex.png -Open codex -Discover 12
pwsh -NoProfile -File tools/benchmark.ps1 -Isolated -Resolution 1920x1080 -Seconds 12
pwsh -NoProfile -File tools/benchmark.ps1 -Stress -Spawn "0,3,0" -Seconds 12
```

对照检查时可以用 `OW_TIME` 固定一天中的时刻，用 `OW_WEATHER` 指定 `clear`、`breeze`、`drizzle`、`cloudy`、`storm` 或 `fog`。下面的命令在子进程里设置这两个值，避免影响后续启动。

```powershell
pwsh -NoProfile -Command '$env:OW_TIME="0.4"; $env:OW_WEATHER="storm"; ./tools/capture.ps1 -Out exports/storm.png -Spawn "0,3,0" -Pitch 7 -Yaw 24 -Hold -HideHud'
pwsh -NoProfile -File tools/capture.ps1 -Out exports/shelf.png -Spawn "25,-36,183" -Pitch -16 -Yaw 31 -Hold -HideHud
```

使用 `-Discover` 预览图鉴时，工具会创建临时存档，结束后自动清理。如果显式指定 `OW_SAVE_PATH`，则使用指定的测试存档。

普通基准保留玩家物理。压力模式固定视点、开启风暴并显示完整鱼群。比较两次结果时，应保持分辨率、画质、出生位置和模式一致。`visible_instances` 统计已启用的生物群实例数，不代表最终屏幕上的像素覆盖或 GPU 遮挡剔除结果。

测试默认沿用玩家的显示设置，全屏时以输出的实际分辨率为准。加上 `-Isolated` 可以跳过本机画质配置，使用默认高画质窗口。测试期间会暂时关闭垂直同步。读 `BENCHMARK_TIMING` 时，若 `p99_ms` 为 16.7，表示约 99% 的帧耗时不超过 16.7 毫秒。`render_cpu_ms` 和 `render_gpu_ms` 是视口渲染的平均耗时，CPU 项不含全部游戏逻辑。

### Windows 渲染问题记录

本机在 Godot 4.7.2、Vulkan 和 RTX 4060 Laptop 上曾出现 `Malformed smolv input`。本项目用 `shader_compiler/shader_cache/enabled.windows=false` 关闭了 Windows 的着色器磁盘缓存，启动时可能需要更多编译时间。该设置只作用于本项目。

反复启动时还出现过原生进程异常退出，以及风暴压力测试中的 `particles_get_instance_buffer_motion_vectors_offsets` 报错。改用 CPU 粒子后依然观察到后者。将测试进程限制到本机逻辑处理器 16–31 后，完整自检和风暴压力测试各通过一次。此设置只用于排查，启动脚本未固定处理器。引擎错误仍会使测试失败，排查时请保留报错原文、测试模式和硬件信息。

### 连续切换海域时的帧率

```powershell
pwsh -NoProfile -File tools/benchmark.ps1 -Isolated -Route -Seconds 60 -Resolution 1920x1080
```

`-Route` 让摄影机依次移动经过珊瑚礁、灯塔岛岸边、风暴、雾、红树和环礁。用时至少 36 秒。每段显示平均帧率、P95、P99 和最长帧时。大于 1/30 秒的帧记录所在路段、时间、CPU/GPU 及累计管线编译数。结果包含跨区域移动与天气过渡。单独使用 `-Stress` 会开启全量实例并切换风暴，两个选项各自运行。

## 检查模型

从项目根目录执行。将 Blender 加入 PATH 后，前两条命令检查生物和环境模型。最后两行调用游戏的图鉴材质，渲染包含全部物种和中文名称的 `exports/qa/models.png`。图中每个物种按格子单独缩放，不能据此比较实际体长。截图目录不纳入版本控制。

```powershell
blender --background --factory-startup --python-exit-code 1 --python blender/export_scripts/verify_creatures.py
blender --background --factory-startup --python-exit-code 1 --python blender/export_scripts/verify_environment.py
. ./tools/godot.ps1
Invoke-OceanGodot -Project . -Arguments @("res://scripts/dev/model_sheet.tscn") -Environment @{OW_ISOLATED="1"}
```

## 复现一段实机观察

下面的脚本会启动图形窗口，模拟打开任务、前往第一条线索、单击记录和进入复习。截图与序列帧写在 JSON 计划旁的同名目录，进度保存在临时文件中。正常游戏存档和设置保持不变。

```powershell
$plan = @'
[
  {"freeze":false,"tap":"T","save":"tasks"},
  {"button":"Go_task_first_contact","save":"subject"},
  {"tap":"E","settle":60,"known":1,"save":"record"},
  {"tap":"R","save":"review"},
  {"close":true,"hud":false,"freeze":true,"hour":10,"species":"green_sea_turtle","point":1,"arc":12,"fov":28,"frames":90,"film":true}
]
'@
$plan | Set-Content -Encoding utf8 exports/dive.json
pwsh -NoProfile -File tools/expedition.ps1 -Plan exports/dive.json -Resolution 1920x1080
# 回放试玩报告里的 41 步路线
Copy-Item tools/plans/field_trip.json exports/field_trip.json
pwsh -NoProfile -File tools/expedition.ps1 -Plan exports/field_trip.json -Resolution 1600x900
```

每一步先执行输入，等 `settle` 帧后再取景。默认固定步长为 30 帧每秒。`tap` 为点按，`press` 在本步内持续按下，`button` 匹配可见按钮，`search` 修改图鉴搜索框。`expect` 校验准星物种 ID，`known` 校验发现总数。`species` 与 `site` 分别走游戏中的物种和潜点导览，`point` 从 0 开始。测量实时帧率请使用 `tools/benchmark.ps1`，序列帧录制会额外占用时间。

### 从任务页自动完成收集

```powershell
# 首次运行可用 20 次收集检查本地窗口与操作
pwsh -NoProfile -File tools/playthrough.ps1 -Limit 20
# 完整运行使用解压出的 Windows 游戏。也可以省略 -Executable，用编辑器运行。
pwsh -NoProfile -File tools/playthrough.ps1 -Executable '路径/OceanWorld.exe'
```

这项测试使用正常的图形窗口。脚本创建独立存档并反复打开任务页，点击「完整海洋图鉴」的前往按钮，按 E 后等待游戏中的扫描时间走完。每一步都核对累计收录数量，每 50 次截屏。最后从磁盘读取每种生物的扫描次数和已完成的任务数。游戏按 30 Hz 的固定步长推进，实际运行时间随机器变化。请留出窗口运行，手动输入可能影响结果。

计划、存档、日志和截图放在脚本输出的 `exports/qa/playthrough-*` 目录中。它们与个人存档互相独立。若累计收录不符，脚本会在第一个出错的步骤停止。查看 `play.log` 的 `TRIP_STOP` 和 `journey/interrupted.png`，任务按钮未能前往时另保存 `journey/visit-missed.png`。快速验证仍可使用 `tools/selfcheck.ps1 -Tests completion`。

## 美术与独立版

- 修改动物网格后运行 `tools/selfcheck.ps1` 导入，再运行 `tools/render_guide.ps1` 重绘物种图谱与潜点实景，最后重新导入。图谱顺序由 `assets/species_plates.tres` 记录。
- 安装与 Godot 编辑器匹配的 Windows 导出模板。将引擎提供的 `LICENSE.txt` 和 `COPYRIGHT.txt` 保存在 Godot 可执行文件旁。运行 `pwsh -NoProfile -File tools/package_windows.ps1`，压缩包会写到 `exports/OceanWorld-Windows-x64.zip`。
- 安装 Blender 后，从根目录分别运行 `blender --background --factory-startup --python-exit-code 1 --python blender/export_scripts/verify_creatures.py` 和 `blender --background --factory-startup --python-exit-code 1 --python blender/export_scripts/verify_environment.py`，可独立回读 GLB 和源文件。

## 制作离线图鉴

运行 `py -3.12 tools/catalogue/guide.py`。生成器按 `assets/species_plates.tres` 中的 ID 读取图谱位置，核对所有观察卡与图像的位置一一对应。输出的 `exports/OceanWorld-Guide.html` 内嵌四岛截图、动物和植物资料、缩略图与交互脚本。使用浏览器打开文件即可搜索、筛选和对照，无需服务器。重绘游戏图谱或修改资料后请重新生成。

## 重制宣传片

从仓库根目录运行。先导入游戏，安装带 libass 和 libx264 的 FFmpeg，以及 Python 3.12 和 NumPy。字幕使用微软雅黑与 Segoe UI，其他平台可在 `tools/trailer/titles.ass` 中改用当地的中文字体。序列帧加上影片需要约 2 GB 临时空间。

```powershell
New-Item -ItemType Directory -Force exports/qa | Out-Null
Copy-Item tools/trailer/shots.json exports/qa/cinema.json
pwsh -NoProfile -File tools/expedition.ps1 -Plan exports/qa/cinema.json -Resolution 1920x1080
. ./tools/godot.ps1
Invoke-OceanGodot -Project . -Arguments @('--headless','--script','res://tools/trailer/soundtrack.gd') -Environment @{OW_ISOLATED='1'}
py -3.12 tools/trailer/edit.py
ffprobe -v error -show_entries stream=codec_name,width,height,duration,nb_frames exports/OceanWorld.mp4
```

镜头清单驱动 22 次游戏操作，按 30 Hz 录制 1,980 帧。动作的等待时间不计入成片。改变片长时需同步调整字幕及配乐中的时间点。声音来自游戏四条配乐分轨和 11 段合成声音。脚本使用 48 kHz 立体声混音和响度归一化，单独运行 `py -3.12 tools/trailer/edit.py --mix-only` 可试听 `exports/qa/trailer-audio/mix.wav`。

## 离线图鉴的浏览器检查

生成 HTML 后，在安装了 Python Playwright 和 Chrome 的环境执行 `py -3.12 tools/catalogue/test_guide.py --channel chrome`。也可使用 Playwright 自带的 Chromium 并省略 `--channel chrome`。检查在断网的 1440×970 与 390×844 窗口运行，覆盖未核实栖深、搜索、跨页对照、筛选、模拟存档、坏文件和刷新清除。脚本不读取玩家存档。

## 模块分工

- `scripts/main.gd` 创建场景节点。地形完成碰撞构建、散布道具并发出 `terrain_ready` 后，主场景再生成生物并连接感知、HUD 和天气信号。
- `scripts/world/outer_reefs.gd` 定义五处外海潜点及鱼群位置。四片礁盘的网格为 129×129，`scripts/world/lighthouse_island.gd` 生成 241×241 的岛屿地形和岛上景物。
- `scripts/ui/sea_chart.gd` 和海面共用水深图。增加地块时要同步调整 `shaders/seabed.gdshaderinc` 与 `TerrainBuilder.bind_depth_map` 的容量，当前容量为 12 块，已使用 11 块。
- `scripts/world/shelf_terrain.gd` 将主海域的 321×321 高度场扩展到 385×385，在相邻地块中线共用相同的世界坐标高度。外海礁盘也使用同一套网格生成方法。
- `scripts/world/terrain_builder.gd` 从最终地形顶点生成高度场碰撞和水深图，按实际海床高度放置岩石、热液喷口和沉船。
- `scripts/managers/weather_time_system.gd` 统一计算风、降雨、光照、雾和浪高。天气名称只在切换时通知界面，云层、雨丝、海面和音频则持续读取变化中的数值。
- `scripts/world/seabed_layout.gd` 用 5 米网格筛选附近物件。沉船、热液喷口、岩石、碎石、珊瑚、水草与底栖生物共用占地记录。螃蟹等动物额外预留爬行范围，植物彼此只检查根部，允许叶片交错。布置完成后释放索引。
- `SELFTEST_SEABED` 对已放置的占地圆按左边界排序，独立于网格复核是否有重叠。它不模拟逐帧的叶片摆动，也不判断镜头视角造成的前后遮挡。
- `scripts/world/habitat_layout.gd` 按固定种子分组布置珊瑚、岩石和水草。地形材质读取覆盖图，让物件与海床交接处自然变暗。
- `scripts/creatures/creature_assets.gd` 负责 GLB、静态网格、UV 方向和材质。图鉴和场景共享网格，每个鱼群和预览单独持有材质。添加形态时同步更新 `assets/creatures/manifest.json`。
- `scripts/managers/creature_database.gd` 检查物种、栖息地、任务和测验模板。图鉴和其他查询共用 `search()`，任务可达性校验和实际计数共用 `task_matches()`。
- `scripts/managers/learning_system.gd` 管理进度并发出信号。题目由 `scripts/learning/quiz_generator.gd` 生成，文件读写和恢复由 `scripts/learning/save_store.gd` 处理。存档保持 v3，读取顺序为主文件、`.tmp`、`.bak`。损坏的主文件会尝试另存为 `.corrupt`。
- `scripts/dev/` 包含场景回归测试、截图、基准和目录监听。开发时可设置 `$env:OW_HOTRELOAD = "1"` 再启动游戏。编辑数据后，校验成功会刷新图鉴和任务，校验失败会保留上次的目录。已生成的生物需要重启游戏才会重新布置。

如需单独渲染一组模型，将环境变量 `OW_SHEET_SPECIES` 设为逗号隔开的物种 ID，例如 `garden_eel,giant_clam,christmas_worm,banggai_cardinalfish`。运行相同的模型对照图场景，结果保存至 `exports/qa/selection.png`。不设置该变量时仍生成完整图谱。
