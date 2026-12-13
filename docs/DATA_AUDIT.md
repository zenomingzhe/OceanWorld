# DATA_AUDIT — 74 物种数据校验报告

> 本文保留早期版本的校验结果。后续的陆蟹栖息地、捕食关系、中文名等修订见[生态分布检查](ECOLOGY.md)。当前 1,000 个动物条目见[物种清单](SPECIES_MANIFEST.md)，深海条目见[深海观察手册](DEEP_SEA.md)，外海记录见[外海观测点](OUTER_REEFS.md)。

校验方式：`CreatureDatabase`（Godot 运行时校验器）+ 独立 PowerShell/UTF-8 审计脚本。
所有 `data/species/*.json` 均已通过 Godot 的 22 字段 schema 校验（`--headless` 启动日志
`Loaded 74 species across 9 groups`）。

## 1. 规模

| 指标 | 目标 | 实际 |
|---|---|---|
| 物种条目 | ≥ 60 | **74** |
| 独特基础形态网格 | ≥ 20 | **33** |
| 门类覆盖 | 9 | **9** |

### 按门类

| group | 数量 | 要求 |
|---|---|---|
| `osteichthyes` 硬骨鱼 | 28 | ≥ 25 ✅ |
| `chondrichthyes` 软骨鱼 | 7 | ≥ 6 ✅ |
| `mammalia` 海洋哺乳 | 8 | ≥ 7 ✅ |
| `cephalopoda` 头足类 | 6 | ≥ 5 ✅ |
| `cnidaria` 刺胞动物 | 6 | ≥ 5 ✅ |
| `crustacea` 甲壳类 | 6 | ≥ 5 ✅ |
| `echinodermata` 棘皮动物 | 5 | ≥ 4 ✅ |
| `reptilia` 爬行类 | 4 | ≥ 3 ✅ |
| `other_invertebrata` 其他无脊椎 | 4 | ≥ 4 ✅ |

## 2. 基础形态使用分布（33 个网格）

```
fish_fusiform            13    fish_disc                 3    nautilus            1
shark                     4    fish_elongate             3    fish_puffer         1
whale                     4    squid_cuttlefish          3    coral_brain         1
shrimp_lobster            4    crab                      2    brittle_star        1
fish_lateral_compressed   4    pinniped                  2    sea_snake           1
jellyfish                 3    fish_seahorse             2    fish_box            1
sea_turtle                3    sea_slug                  2    fish_eel            1
ray                       2    dolphin                   2    brachiopod          1
octopus                   2    sea_anemone 1 · sea_urchin 1 · coral_branching 1
manta_ray 1 · sea_cucumber 1 · sand_dollar 1 · ctenophore 1 · starfish 1
```

## 3. IUCN 等级分布

| 等级 | 数量 |
|---|---|
| LC 无危 | 35 |
| NE 未评估 | 15 |
| EN 濒危 | 7 |
| VU 易危 | 7 |
| CR 极危 | 4 |
| DD 数据缺乏 | 3 |
| NT 近危 | 3 |
| **合计** | **74** |

`NE` 占 15 条是**正确**的：多数礁区鱼类与无脊椎动物确实尚未被 IUCN 评估，按规格要求不得
凭空填成 `LC` 或受威胁等级。

## 4. 已修正项（相对初始清单）

| 物种 | 初稿 | 采用 | 依据 |
|---|---|---|---|
| `swordfish` | LC | **NT** | FishBase / IUCN 2021 评估 |
| `electric_ray` | DD | **VU** | FishBase / IUCN 2020 评估 |
| `blue_spotted_stingray` | NT | **LC** | FishBase / IUCN 2020 评估 |
| `crown_of_thorns` | LC | **NE** | SeaLifeBase 与 GBIF 的 IUCN 镜像均为 Not Evaluated |
| `brain_coral` | NT | **CR** | IUCN 2021 评估（A3c） |

## 5. 待人工复核（已在 SOURCES.md §4 记录）

以下条目**本轮未改数据**，只在 `docs/SOURCES.md` §4.2 留下疑点与复核方法；按 DATA_QA 的
"中 / 低 / 待核" 处理原则，不凭一次离线审查就改写成"事实"：

- `grouper`（*Epinephelus coioides*）—— 中文名"青石斑鱼"更常指 *E. awoara*，本种或应作
  "斜带石斑鱼（青斑）"；需对照 FishBase 中文名。
- `parrotfish`（*Scarus ghobban*）—— "隆头鹦嘴鱼"通常指 *Bolbometopon muricatum*；本种
  通行中文名需对照 FishBase。
- `blue_dragon_nudibranch` —— 背/腹面颜色与倒浮方向疑似写反。
- `sand_dollar` —— "压碎沙粒、磨细沉积物"的说法不严谨（实际是吞沙筛食有机质）。
- `ocean_sunfish` —— "最大硬骨鱼 / 1.3 吨"是属级纪录且 2018 年 *Mola* 属已拆分。
- `coconut_crab` —— "爬上椰子树剥椰壳"是否为常见行为存在争议。
- `sailfish` —— "25 m/s（90 km/h）"冲刺速度的实测依据有争议。
- `blue_whale` —— 心脏 180 kg 是长期流传的估计值，2015 年实测约 136 kg。
- `manta_ray` —— `diet=planktivore` 但 `prey` 含小型鱼类。
- `nautilus` —— `habitat` 含 `coral_reef`，实际主要在 100–500 m 礁坡，夜间上浮。
- `blue_ringed_octopus` / `nautilus` —— 把陆生的 `hermit_crab` 当作水下猎物；因为
  `hermit_crab` 的陆生设定本轮已确认（F-01），这条关系更可疑，建议改为水下小型蟹类/虾类。
- `red_seabream` —— 捕食者 `blacktip_reef_shark` 与真鲷分布重叠有限。
- `brittle_star` —— `depth_range_m` 上限 1244 m 与浅水礁/沙生境标签不匹配（可能来自深水 OBIS 记录）。
- `dugong` —— "母子相伴数年"偏长（通常约 1–2 年）。
- `nautilus` / `box_jellyfish` —— IUCN 等级来源冲突（沿用既有 EN / LC）。

> 另：`brain_coral`、`staghorn_coral`、`sea_anemone` 的 `taxonomy.class` 已按 WoRMS 改为
> **Anthozoa**（Hexacorallia 是亚纲，不是纲）；同门的水母/箱水母仍用 Scyphozoa / Cubozoa。

## 6. 结构校验

- 每条 JSON 含 22 个必填字段 + `taxonomy` 的 7 个阶元。
- `id` 与文件名一致（74/74）。
- `sources` 非空且仅来自 `WoRMS` / `FishBase` / `SeaLifeBase` / `IUCN` / `OBIS`。
- `base_mesh` 全部存在于 `docs/ASSET_CONTRACT.md` §1（33 个名称，无越界引用）。
- 枚举合法：`group` / `iucn` / `activity` / `diet` / `social`。
- 数值区间合法：`depth_range_m` 升序、`size_cm` 正且升序、`variant.scale` 0.7–1.4、
  `hue_shift` ±0.12、`flee_speed_mult` 1.0–4.0。
- 文件为严格 UTF-8 无 BOM、LF 换行、2 空格缩进。74 个文件存在两种既有（法律上等价）的
  数组排版：`features` / `fun_facts` 展开成多行（60 个文件）或单行内联（14 个文件）；
  本轮编辑保留每个文件原有布局，未做无意义的全文件重排。

> 注意：本机 PowerShell 5.1 的 `Get-Content` 默认按 ANSI/GBK 解码，直接用它做 JSON 校验会把
> 所有无 BOM 的 UTF-8 中文 JSON 误报为 INVALID。审计脚本必须显式 `-Encoding UTF8`
> 或使用 `[System.IO.File]::ReadAllText(path, [Text.Encoding]::UTF8)`。

---

## 7. 本轮 QA 修复记录（2026-12-06）

> 对应 `docs/qa/DATA_QA.md`（M-01…M-06、F-01…F-16、C-01…C-10、G-01…G-09）与
> `docs/qa/CODE_QA.md` 中与生物数据/生成相关的条目。所有改动均已通过
> `tools/selfcheck.ps1 -SkipImport`（`SELFCHECK PASS`、`Loaded 74 species`、无 `SCRIPT ERROR`）。

### 7.1 predators / prey 本地化（M-01 / M-02）

- 引用总量 **332 处、116 个不同 token**：其中 40 个是目录内物种 id，76 个是原先直接
  以英文显示的 free-text token（`prey` 124 处 + `predators` 47 处，共影响 62/74 个条目）。
- 修订后：332 处引用 = **161 处目录物种 id**（40 个不同 id）+ **171 处中文类群名**
  （66 个不同词，全部在词表内）；无断引用、无表外 token。
- 规则：**目录内物种只写物种 id**（图鉴经 `CreatureDatabase.display_name()` 显示中文名）；
  **目录外用受控中文词表**（单数、单一拼写，不再出现 `crab/crabs`、`molluscs/mollusks`、
  `shrimp/shrimps`、`salp/salps`、`tunicate/tunicates` 混用）。例：`moray_eel` 统一为
  “海鳝”（不硬映射到 `giant_moray`——3 m 的巨型裸胸鳝不可能是小型海蛇的常规猎物）。
- 新增 `data/prey_glossary.json`：英文 canonical token → 中文对照表，既是词表白名单，
  也是 UI/数据校验的兜底表。**当前物种 JSON 直接存中文 token**，所以中文图鉴不需要改代码
  就能正确显示；若未来数据回填英文 token（例如从 FishBase / SeaLifeBase 重新导出），
  只需让 `codex_screen._names_from_ids()` 的 fallback 查询本表（diff 见交付报告）。
- 目录中确实没有对应物种的类群（`diatoms`、`phytoplankton`、`zooplankton`、`wading_birds`、
  `large_sharks` 等）保留为自由文本，但统一为受控中文名。

### 7.2 事实修订（DATA_QA 置信度 = 高）

| 物种 | 字段 | 修订 |
|---|---|---|
| `hermit_crab` | `habitat` / `fun_facts` | `sandy_flat, rocky_reef, shallow_lagoon` → **`shallow_lagoon`**（陆生 *Coenobita clypeatus* 不再被投放到数十米深的沙底/岩礁）；fun_fact 增加“原型展示注记：本作以浅水区展示这一陆生物种”。 |
| `coconut_crab` | `habitat` / `fun_facts` | `sandy_flat, rocky_reef` → **`shallow_lagoon`**；同样加原型展示注记。 |
| `flounder` | `habitat` | 删除 `shallow_lagoon`（0–8 m），只保留 `sandy_flat`；`depth_range_m` 10–200 m 不动，消除“生境 0–8 m / 深度 10–200 m”矛盾。 |
| `staghorn_coral` | `name_zh` | 鹿角杯形珊瑚（= *Pocillopora damicornis*）→ **鹿角轴孔珊瑚**（*Acropora cervicornis*）。 |
| `lionfish` | `name_zh` | 魔鬼**簑**鲉 → 魔鬼**蓑**鲉（“簑”是异体字）。 |
| `pufferfish` | `fun_facts` | “河**豚**毒素” → “河**鲀**毒素”。 |
| `blue_ringed_octopus` | `fun_facts` | “河**豚**毒素（TTX）” → “河**鲀**毒素（TTX）”。 |
| `brain_coral` / `staghorn_coral` / `sea_anemone` | `taxonomy.class` | `Hexacorallia` → **`Anthozoa`**（WoRMS：Hexacorallia 是 Anthozoa 的亚纲）。 |

### 7.3 中文文案改写（C-01…C-10）

- **9 条 IUCN 占位 fun_facts** 全部替换为行为/生态事实（`brain_coral`、`common_octopus`、
  `cuttlefish`、`hawksbill_turtle`、`lion_mane_jelly`、`moon_jelly`、`sea_anemone`、`squid`、
  `staghorn_coral`）；DATA_QA §3.2 的 5 条改写样例（`brain_coral`、`staghorn_coral`、
  `moon_jelly`、`lanternfish`、`sardine`）按样例原文采用。
- **3 组模板句去重**：脑珊瑚/鹿角轴孔珊瑚的“固着”句、刺冠海胆/黄高鳍刺尾鱼的“啃食藻类
  防覆盖”句、大西洋鲱/鹦鹉螺的“夜间上浮”句——每组只保留一条，另一条改成物种特有内容。
- **6 处 features/fun_facts 条内复述**（`giant_squid` 眼径、`nautilus` 90 条触手、
  `red_seabream` 幼鱼蓝点、`box_jellyfish` 3 m 触手、`pufferfish` 喙状齿板、`manta_ray` 翼展）
  已改为互补信息：features 只写可观察形态，fun_facts 写机制/生态作用。
- **13 条过短 features** 全部扩写为 10–20 字的可观察识别点（`atlantic_herring`、`boxfish`、
  `grouper`、`lanternfish`、`leafy_seadragon`、`red_seabream`、`sardine`、`swordfish`），
  并修掉跨文件逐字重复（“尾鳍深叉形”×3、“背部蓝绿色，体侧银白”×2、“尾鳍圆形”×2）。
- **别名风格统一（C-09）**：`name_zh` 只保留标准中文名，10 个常用俗名移到 `features` 第 1 条
  的“俗称…；”前缀（可被图鉴搜索命中），不再出现“标准名（俗名）”与裸名混用：
  `黑鳍礁鲨`、`蓝魔`、`蓝吊`、`小丑鱼`、`铜带蝴蝶鱼`、`皇帝神仙`、`比目鱼`、`苏眉`、
  `狮子鱼`、`白鳍礁鲨`。
- **数字排版（M-05）**：features / fun_facts 内数字与汉字/单位之间统一加半角空格，
  区间统一用 `–`（如“30 至 4000 赫兹”→“30–4000 赫兹”）。

### 7.4 玩法数据与生成口径（G-01…G-07）

- `data/tasks.json`：`task_invertebrate_lab` 文案/标题改为“解锁 3 种棘皮动物”（实现只统计
  `group=echinodermata`）；`task_cetacean_survey` 标题改为“海洋哺乳动物调查”
  （实现统计 `group=mammalia`，含海豹/海狮/儒艮）；`task_reef_census` 描述写明
  “凡生境列表含珊瑚礁的物种都计入”；`task_night_shift` 保留“在夜间”，并注明夜行物种白天
  不出现（`learning_system` 已记录发现时刻并按 `night_only` 统计）。
- `scripts/managers/marine_life_manager.gd`（本仓库数据侧渲染/生成）：
  - 独居/群居头数反演：`solitary` 1–2 只/群，`pair_or_small_group` 2–6 只/群，
    `school` ≈200 只/群，`large_herd` ≈200 只/群；大型生物按社会结构生成 1/2–3/3–5/4–6 只。
    总实例数 **9093**（144 个群组 + 37 只大型生物；≥ 8000 验收线），与修改前 8806 同量级；
    启动日志 `[MarineLife] 144 clusters, 9093 instances, 37 large creatures`。
  - 体型：≥1 m 的物种按真实体长绘制（不再统一 ×2），<1 m 才给可读性放大（1.6×，下限 0.35 m）。
    例：大王乌贼 11.4 m（原来按 22.8 m 绘制）、蓝鲸 26.8 m，长度关系恢复可信。
  - 深海展示区：新增物理 `deep_sea` 分区（约 −62 m，海床基准面 −70 m，位于珊瑚礁与海藻林两块地形
    之间的空隙），`giant_squid` 等深海物种不再落在 25 m 浅水；游泳物种的出生深度按物种
    `depth_range_m`∩分区深度带取值，浅海种不会再被丢到分区最深端。
  - 底栖物种落在该物种所列举的最浅生境地表；0–10 m 的极浅种在礁顶附近采样，避免被种到
    砂底平原的深处。
  - `behavior.school_radius / alert_distance / flee_speed_mult` 全部接入生成逻辑
    （群半径、惊散触发距离、逃逸速度），不再是死数据。
  - 昼夜可见性在 `setup()` 末尾强制应用一次，修掉开局白天显示全部夜行物种的问题；
    扫描目标循环改为只遍历渲染中的实例（C-03），CPU 位移镜像补上实例 yaw 与 Y 项（C-04）；
    `body_length` 改传归一化网格长度，世界里的条纹图案恢复可见（C-05）。

### 7.5 原型展示限制（已在 SOURCES.md §4.3 记录）

- 世界最深物理海床为 y = −70 m，因此深海物种只能在约 −60 m 的展示区代表真实 200–1000 m
  的栖息深度；`giant_squid` 条目已带“原型展示注记”。
- 极地物种（`polar`）由开阔大洋代表，没有冰盖/冰下地形。
- `activity` 只有 day / night 两个状态，`crepuscular` 暂按白天可见处理；固着生物仍标
  `cathemeral`（DATA_QA G-06 需要 `sessile` 语义或测验排除，本轮未改 schema）。
- `size_cm` 的量纲（体长/翼展/伞径/群体直径）尚未拆分（M-04），图鉴统一显示“体长”。
- `hermit_crab` / `coconut_crab` 是陆生蟹，但没有海滩地形，只能在浅海礁区展示（出生深度
  ≤ 7 m，且条目内已注明“本原型以浅水区展示”）；`mudskipper` 同理。

### 7.6 验收记录

```text
$ tools/selfcheck.ps1 -SkipImport          （Windows PowerShell 5.1 下执行）
[CreatureDatabase] Loaded 74 species across 9 groups in 64 ms.
[MarineLife] 144 clusters, 9093 instances, 37 large creatures
[Terrain] 3 habitat tiles, 16 props groups, base floor at y=-70
SELFCHECK PASS
```

- `[CreatureDatabase] Loaded 74 species` ✅（仍为 74，无 schema 报错、无 `SCRIPT ERROR`）
- `[MarineLife] 9093 instances` ✅（≥ 8000 验收线；修改前 8806）
- 图鉴截图 `docs/qa/fix_content.png`：知识卡“捕食者 / 猎物”两栏已显示
  “蓝鲸、座头鲸、斑点灯笼鱼、剑尖枪乌贼”与“硅藻、浮游植物、浮游动物”，
  不再出现英文 raw token；features/fun_facts 为中文可读文案。
- 世界截图 `docs/qa/fix_world.png`：鱼群/珊瑚/大型生物正常工作；大型生物已由
  `scripts/creatures/large_creature.gd` 的 `_apply_species_material()` 改用物种配色
  （由 fix-visual 负责人并发完成，本轮数据侧未再改）。
- 数据逐文件复检：74/74 严格 UTF-8、无 BOM、LF、`id` == 文件名、22 个必填字段齐全、
  `taxonomy` 7 阶、`predators/prey` 引用全部可解析（161 个 id 均存在 + 171 个中文 token
  均在 `prey_glossary.json` 词表内）。
- 任务可达性（数据侧）：`echinodermata` 5 种 ≥ 3；`mammalia` 8 种 ≥ 4；夜行性 23 种 ≥ 4；
  IUCN VU/EN/CR 18 种 ≥ 5；生境含 `coral_reef` 38 种 ≥ 8；目录 74 种 ≥ 40。
