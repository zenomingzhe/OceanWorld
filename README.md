# <img src="icon.svg" alt="" width="54" height="54" valign="middle"> OceanWorld · 群岛自然观察

**第一人称海洋探索游戏**　｜　Godot 4.8 · Windows x64 · 单人离线

[![日出前的灯塔岛，游戏实景](docs/media/landfall.jpg)](https://github.com/zenomingzhe/OceanWorld/releases/download/v1.1.0/OceanWorld.mp4)

[下载 Windows 版](https://github.com/zenomingzhe/OceanWorld/releases/download/v1.1.1/OceanWorld-Windows-x64.zip)　·　[观看实机宣传片](https://github.com/zenomingzhe/OceanWorld/releases/download/v1.1.0/OceanWorld.mp4)　·　[离线图鉴](https://github.com/zenomingzhe/OceanWorld/releases/download/v1.1.1/OceanWorld-Guide.html)　·　[项目介绍](docs/PROJECT.md)　·　[试玩与实测](docs/PLAYTEST.md)

从海葵间探头的小丑鱼，到海床喷口旁的管虫，再到低潮时露出水面的红树根。你可以自己游过去，也可以在图鉴上点选一处观察点，等动物靠近，给它留一条野外记录。

| 可记录的动物 | 海岸植物 | 潜点 | 观察任务 |
| ---: | ---: | ---: | ---: |
| [1,000 种](docs/SPECIES_MANIFEST.md) | 12 种 | 12 处 | 18 项 |

若只想认识物种，下载 [OceanWorld-Guide.html](https://github.com/zenomingzhe/OceanWorld/releases/download/v1.1.1/OceanWorld-Guide.html)，用浏览器打开即可离线检索全部 1,012 张观察卡。点击卡片上的加号，可并排比较任意两种生物。展开「我的观察进度」，选择本机的 `oceanworld_save.json`，还可以筛出未收录或待复习的记录。存档只在当前页面读取，刷新后清除。

## 第一次下潜

1. 解压整个 [Windows 版压缩包](https://github.com/zenomingzhe/OceanWorld/releases/download/v1.1.1/OceanWorld-Windows-x64.zip)，保持 `OceanWorld.exe` 和 `OceanWorld.pck` 在同一目录，运行 `OceanWorld.exe`。等待出现海面和小地图。
2. 按 **T**，选「初次接触」的前往观察按钮。先看小丑鱼的白色条纹，再看它躲在哪种生物的触手之间。
3. 点一下 **左键** 或 **E**，让准星对准目标直到进度环走完。按 **R** 旋转模型、回答随堂题。答错可以看线索再试。
4. 按 **G** 找附近的生物，用 **Shift + G** 在不同地点看同一种生物，或按 **Ctrl + G** 走全图导览。按 **Tab**，可以按名称搜索、筛出未收录物种，选「自己找」只前往目标附近，或在「潜点」中选一座岛。寻找时看左下角的方向和距离，按 **G** 原地对准，按 **Shift + G** 返回观察点，按 **Ctrl + G** 结束寻找。进度自动保存在本机。

![浅水珊瑚礁上的绿海龟](docs/media/turtle.jpg)

[键位速查](docs/QUICKSTART.txt)　·　按 **H** 查看帮助，按 **Esc** 调整画质、音量和动态效果。

## 想去哪里

| 路线 | 在现场找什么 |
| --- | --- |
| 珊瑚礁 → 海草床 | 小丑鱼和海葵、能用卷尾固定自己的海马 |
| 岩礁 → 海绵花园 → 海藻林 | 用头灯看岩缝，在海藻间找靠小鳍游动的叶海龙 |
| 深海沟 | 沿冷暗的沟底寻找热液喷口，观察红色羽冠伸出白管的巨型管虫 |
| 灯塔岛 → 红树潮汐岛 | 按 I 去灯塔岛，抬头看步道右侧的椰果，走到塔门再按 I 登台。去红树潮汐岛对比支柱根和呼吸根 |
| 玄岩火山岛 → 日环礁 | 比较破口火山、柱状岩岸、内湖与环礁浅潟湖 |

[动物与植物的分布](docs/ECOLOGY.md)覆盖 3,207 处动物观察点和 73 处植物观察点。图鉴会提示哪些生物需要在夜间或晨昏时寻找。

## 操作

| 按键 | 功能 |
|---|---|
| `W A S D` | 游动或步行 |
| `Space` / `C` | 上浮 / 下潜 |
| `Shift` | 冲刺 |
| `I` | 前往灯塔岛南岸。走到塔门再按一次登塔，在观景台用 A、D 环绕，按 I 下楼 |
| `M` | 切换小地图范围 |
| `F6` | 前往下一潜点，可在设置中改键 |
| 鼠标 | 视角 |
| `G` | 导览附近未记录的生物，找完后会停下。「自己找」期间原地对准 |
| `Ctrl + G` | 跨区域导览，从深海观察路线开始。「自己找」期间结束寻找 |
| `Q` | 放大观察并将生物动作放慢到平时的 28%，再按一次退出。导览遇到小型生物时会自动开启 |
| `R` | 复习最近记录的物种，已收录物种也可以从图鉴选择 |
| `Shift + G` | 换到同种生物的另一处观察点。「自己找」期间返回本次观察点 |
| `左键` / `E` | 点一下开始记录。保持对准，切换物种或打开菜单会取消记录 |
| `Tab` | 打开或关闭探索面板，可切换图鉴、潜点、任务和测验 |
| `T` | 观测任务 |
| `K` | 只考已收录的物种，或切换到全图鉴挑战。答错后可直接查图鉴 |
| `Esc` | 设置 / 暂停 |
| `F3` | 性能 HUD |
| `L` | 开关头灯，左上角显示当前按键和开关状态。开灯后，光束随下潜逐渐增强 |
| `F11` | 全屏 |
| `H` | 帮助 |
| `B` | 切换晴、海风、细雨、多云、风暴和雾 |

## 从源码运行

公开仓库包含 Blender 源模型、可直接导入的 GLB、游戏数据和音乐。使用 **Godot 4.8 stable** 的 Forward+ 渲染器。首次导入需要处理千余个模型和图鉴缩略图，请等编辑器完成导入。

```powershell
git clone https://github.com/zenomingzhe/OceanWorld.git
cd OceanWorld
pwsh -NoProfile -File tools/selfcheck.ps1
pwsh -NoProfile -File tools/launch.ps1
```

如需编辑项目，用 Godot 打开 `project.godot`，或运行 `pwsh -NoProfile -File tools/launch.ps1 -Editor`。工具会查找 `GODOT_BIN`、PATH 和常见 Steam 安装位置。多显卡电脑可在 `tools/gpu-index.local` 中填写本机 Vulkan 设备编号，或临时设置 `OW_GPU_INDEX`。

```powershell
# 无头运行完整测试
pwsh -NoProfile -File tools/selfcheck.ps1 -SkipImport -Full -TimeoutSeconds 440
# 用实际显卡检查天气切换
pwsh -NoProfile -File tools/selfcheck.ps1 -SkipImport -Tests weather -RenderWeather
```

[开发与回归测试](docs/DEVELOPMENT.md)　·　[模型约定](docs/ASSET_CONTRACT.md)　·　[深海观察手册](docs/DEEP_SEA.md)

## 资料和使用范围

动物总数含海洋、潮间带和海岸动物。四座岛和不同海域构成一张虚拟地图。深度压缩至约 70 米，图鉴另列自然栖深。生境组合、群体数量、游速和部分体色为游戏设计。模型由程序化建模、分物种参数和重点物种专门造型组成，适合观察与学习。涉及野外鉴定、保护等级或自然分布时请核对原始资料。

引用或再分发请阅读[来源与授权](docs/SOURCES.md)和[鸣谢](CREDITS.md)。FishBase 与 SeaLifeBase 数据含非商业使用条件。请保留作者、许可和修改说明。

_OceanWorld is an offline field guide and first-person exploration game. Dive, survey marine life and coastal plants, and revisit discoveries in a rotating 3D collection. The primary language is Simplified Chinese._
