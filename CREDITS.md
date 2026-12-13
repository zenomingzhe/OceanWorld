# Credits / 鸣谢与资产来源

## 1. 本项目自制资产（CC0）

以下内容由本项目仓库内的生成脚本**程序化原创生成**，以 CC0 1.0 Universal 公有领域贡献条款
发布，可自由使用、修改与再分发：

| 资产 | 生成方式 | 文件 |
|---|---|---|
| 1,000 个物种独立网格（glTF） | `blender/export_scripts/build_creatures.py`、`species_models.py`、`reef_and_trench.py`、`deep_models.py`、`atlas_models.py`、`pelagic_models.py` | `assets/creatures/*.glb` |
| 15 个环境模型（地形、珊瑚、海藻、海草、岩石、热液喷口、沉船和云层载体） | `blender/export_scripts/build_environment.py` | `assets/environment/*.glb` |
| 外海礁盘与四座岛屿 | 运行时生成地形与碰撞 | `scripts/world/outer_reefs.gd` |
| 全部着色器 | 手写 | `shaders/*.gdshader`、`shaders/*.gdshaderinc` |
| 全部环境音 / 生物音 / UI 音 | `GDScript` 实时合成（无采样素材） | `scripts/managers/audio_manager.gd` |
| 原创配乐《潮汐记忆》 | Python 合成四条同拍分轨，运行时分层混音 | `tools/compose_score.py`、`assets/music/` |
| 12 种海岸植物 | 运行时按形态生成并复用网格 | `scripts/world/island_flora.gd` |
| 图鉴与潜点插图 | 游戏内模型和场景渲染 | `tools/render_guide.ps1` |

沙滩、草地、树皮与岩石采用 Poly Haven 提供的 [CC0 材质](https://polyhaven.com/license)。项目使用 1K 漫反射和法线贴图，并调整了采样比例、颜色和混合方式。原始资源为 [Coast Sand 03](https://polyhaven.com/a/coast_sand_03)、[Rocky Terrain 03](https://polyhaven.com/a/rocky_terrain_03)、[Mossy Rock](https://polyhaven.com/a/mossy_rock)、[Rock Face 03](https://polyhaven.com/a/rock_face_03)、[Leafy Grass](https://polyhaven.com/a/leafy_grass) 和 [Bark Brown 01](https://polyhaven.com/a/bark_brown_01)。

资料库字段的来源和授权另见第 3 节。

## 2. 引擎与运行库

| 组件 | 版本 | 许可 | 链接 |
|---|---|---|---|
| Godot Engine | 4.8 stable (Steam) | MIT | https://godotengine.org |
| Blender | 5.3.1 | GPL-2.0-or-later（仅用于离线生成资产，不随产品分发） | https://www.blender.org |

Godot 默认主题使用 **Open Sans** 字体（Apache License 2.0），由引擎内置，本项目未修改。
CJK 字形回退使用操作系统中文字体（Windows: Microsoft YaHei），由 `Theme` 的
`font_fallbacks` 提供，不随项目分发字体文件。

## 3. 知识数据来源

两次扩充合计 887 个条目参考 [FishBase](https://www.fishbase.se/) 和 [SeaLifeBase](https://www.sealifebase.org/) 的 2024.07 快照。资料采用 CC BY-NC 许可，详见[来源和整理方法](docs/SOURCES.md)。物种数据包含的外部资料不适用第 1 节的 CC0 声明。

物种资料参考以下数据库和研究机构。单条记录的来源见 JSON 的 `sources` 字段。
[深海观察手册](docs/DEEP_SEA.md) 逐条列出资料链接，并说明如何区分模型尺寸、活动安排和野外观测数据。
新增的 `NA` 为本地标记，表示尚未核实该条目的保护等级。

- **MBARI** — Monterey Bay Aquarium Research Institute（深海生物、形态与行为，见[逐条来源](docs/DEEP_SEA.md)）
- **WoRMS** — World Register of Marine Species（分类学） https://www.marinespecies.org
- **IUCN Red List of Threatened Species**（保护等级） https://www.iucnredlist.org
- **FishBase**（鱼类生态与生活史） https://www.fishbase.se
- **SeaLifeBase**（非鱼类海洋生物） https://www.sealifebase.org
- **OBIS** — Ocean Biodiversity Information System（分布记录） https://obis.org

数据为教学用途整理，精度与时效性以各数据库当前版本为准。标注为 `DD`（Data Deficient）
或 `NE`（Not Evaluated）的字段表示来源本身即为数据缺乏或未评估，本项目不做推断。

## 4. 致谢

感谢 WoRMS、IUCN、FishBase、SeaLifeBase、OBIS 等开放 / 半开放科学数据库长期维护海洋生物
基础数据，使这样的教学原型成为可能。
