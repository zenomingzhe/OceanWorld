# SOURCES — 知识来源清单

每个 `data/species/<id>.json` 的 `sources` 字段记录来源。本页区分资料记录和游戏展示设置，列出数据版本与使用限制。

早期新增物种逐条列在[外海物种资料](OUTER_REEFS.md)与[深海观察手册](DEEP_SEA.md)。后者汇总了 MBARI 的观测资料。尚未核实的保护等级使用本地标记 `NA`，不计入保护等级测验。

## 千种版与海岸植物

动物条目共 1,000 个，按学名去重。第二次扩充的 500 个条目标有 `edition: shelf-1000`。其中 400 种鱼类参考 Froese, R. 与 D. Pauly 主编的 [FishBase](https://www.fishbase.se/)，100 种其他海洋动物参考 Palomares, M.L.D. 与 D. Pauly 主编的 [SeaLifeBase](https://www.sealifebase.org/)。取自两库 [2024.07 快照](https://source.coop/cboettig/fishbase)，[数据集授权说明](https://huggingface.co/datasets/cboettig/fishbase/blob/main/README.md)与 [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) 适用。转载时请保留作者、版本、许可、链接和修改说明。未经相应授权，勿将这些数据用于商业用途。

整理过程包括筛选海洋记录、统一字段、整理简体中文名、换算单位并撰写中文观察提示。每个新条目保留数据库链接。144 个新条目用形态测量辅助生成轮廓。栖深取自快照。鱼群规模、活跃时段、模型参考尺寸、色型、食性和路线含同类群推定或展示设计。部分中文名有地方差异。请以学名核对原始记录，勿用学校测验或此游戏判断野外安全和物种现状。

大型动物近景造型参考 NOAA Fisheries 的[蝠鲼](https://www.fisheries.noaa.gov/species/giant-manta-ray)、[绿海龟](https://www.fisheries.noaa.gov/species/green-turtle)、[玳瑁](https://www.fisheries.noaa.gov/species/hawksbill-turtle)、[棱皮龟](https://www.fisheries.noaa.gov/species/leatherback-turtle)、[宽吻海豚](https://www.fisheries.noaa.gov/species/common-bottlenose-dolphin)、[虎鲸](https://www.fisheries.noaa.gov/species/killer-whale)、[蓝鲸](https://www.fisheries.noaa.gov/species/blue-whale)和[座头鲸](https://www.fisheries.noaa.gov/species/humpback-whale)。双髻鲨参考 [Florida Museum](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/great-hammerhead/)和 [FAO 双髻鲨形态图谱](https://www.fao.org/4/i3178e/i3178e.pdf#page=285)。

鲸鲨的口部、五对鳃裂和背部斑纹参考 [Florida Museum 鲸鲨资料](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/whale-shark/)、[FAO 鲸鲨图谱](https://www.fao.org/4/ad468e/ad468ePD.pdf#page=2)及 [CMFRI 第 1066 号记录](https://eprints.cmfri.org.in/8167/1/Marine_Fisheries_Information_Service_Vol_180.pdf#page=16)。魔鬼蓑鲉的鳍条数、眼上须和颌须参考[史密森热带研究所图鉴](https://biogeodb.stri.si.edu/caribbean/en/thefishes/species/4640)，软鳍斑点和体色参考 [Florida Museum 蓑鲉资料](https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/red-lionfish/)。每种鱼选取一套代表性造型。个体间的斑点位置和体形差异有简化。

12 种植物独立计数。根系和叶形参考 [Florida DEP 红树鉴别资料](https://floridadep.gov/water/submerged-lands-environmental-resources-coordination/content/what-mangrove)、佛罗里达大学 IFAS 的[海岸植被指南](https://edis.ifas.ufl.edu/publication/SG156/pdf)、[银叶钮扣树](https://edis.ifas.ufl.edu/publication/ST180/pdf)、[海葡萄](https://edis.ifas.ufl.edu/publication/ST175/pdf)和[锯棕榈](https://gardeningsolutions.ifas.ufl.edu/plants/trees-and-shrubs/palms-and-cycads/saw-palmetto/)。株高、分布岛屿及混生密度按场景设置。

### 专项造型与现场观察

- 礁区鱼类参考 Animal Diversity Web 的[眼斑双锯鱼](https://animaldiversity.org/accounts/Amphiprion_ocellaris/)、[蓝吊](https://animaldiversity.org/accounts/Paracanthurus_hepatus/)、[黄高鳍刺尾鱼](https://animaldiversity.org/accounts/Zebrasoma_flavescens/)和澳大利亚博物馆的[钻嘴鱼](https://australian.museum/learn/animals/fishes/beaked-coralfish-chelmon-rostratus/)。
- 固着生物参考 [MBARI 巨型管虫](https://www.mbari.org/animal/giant-tubeworm/)、[鹿角珊瑚](https://www.fisheries.noaa.gov/species/staghorn-coral)、[桌状珊瑚](https://www.coralsoftheworld.org/species_factsheets/species_factsheet_summary/acropora-hyacinthus/?version=0.01)、[海扇](https://repository.si.edu/server/api/core/bitstreams/a89e14fc-2a3f-40d0-b0e5-04bd9a4f0d4f/content#page=72)和[管状海绵](https://coralpedia.bio.warwick.ac.uk/en/sponges/aplysina_fistularis)。
- [海月水母](https://ns-zooplankton.linnaeus.naturalis.nl/linnaeus_ng/app/views/species/taxon.php?epi=210&id=131594)、[日本海刺水母](https://pmc.ncbi.nlm.nih.gov/articles/PMC6517748/)和[狮鬃水母](https://inverts.wallawalla.edu/Cnidaria/Class-Scyphozoa/Order-Semaeostomeae/Family-Cyaneidae/Cyanea_capillata.html)分别设计伞缘、口腕和触手排列。密集的细丝做了简化。
- [普通章鱼](https://www.marlin.ac.uk/species/detail/1117)、[蓝环章鱼](https://museum.wa.gov.au/online-collections/names/Hapalochlaena-cf.-lunulata/)和[鹦鹉螺](https://www.montereybayaquarium.org/animals-the-ocean/animals-a-to-z/chambered-nautilus)主要展示腕、吸盘、触须和外壳。吸盘数量按实时渲染预算缩减。
- [吻海马](https://biogeodb.stri.si.edu/caribbean/en/thefishes/species/3388)与[线纹海马](https://biogeodb.stri.si.edu/caribbean/en/thefishes/species/3387)参考史密森热带研究所的鱼类资料。叶海龙的[叶状皮瓣与体形](https://fishesofaustralia.net.au/Home/species/3126)、[尾部特征](https://www.aquariumofpacific.org/onlinelearningcenter/species/leafy_seadragon)和[尾腹面育卵区](https://www.montereybayaquarium.org/animals-the-ocean/animals-a-to-z/leafy-sea-dragon)用来区分两类近亲。另见 [Rouse 等，2017](https://link.springer.com/article/10.1186/s41200-016-0102-x)。

- 豆丁海马的栖深、成对附着与拟态参考 [Fishes of Australia](https://fishesofaustralia.net.au/Home/species/1540) 和[澳大利亚博物馆](https://australian.museum/learn/animals/fishes/pygmy-seahorse-hippocampus-bargibanti-whitley-1970/)。该条的栖深已用专项资料校订，柳珊瑚为栖息环境模型。

## 500 种版本

本次添加的 387 个条目在 [物种清单](SPECIES_MANIFEST.md)中使用拉丁双名作为文件名，两个词以 `_` 相连。学名、英文名、分类、部分尺寸和水深来自 2024.07 数据快照，可通过 [rfishbase](https://github.com/ropensci/rfishbase) 所用的 [Source Cooperative 数据集](https://source.coop/cboettig/fishbase) 查阅。条目中的 `source_url` 指向数据库记录，在线记录可能随版本修订。

- 207 种鱼类取自 Froese, R. 和 D. Pauly 主编的 [FishBase](https://www.fishbase.se/)，使用 [CC BY-NC 数据](https://huggingface.co/datasets/cboettig/fishbase/blob/main/README.md)。条纹豆娘鱼的中文名另参考[台湾鱼类资料库](https://fishdb.sinica.edu.tw/eng/species.php?gen=Abudefduf&spe=vaigiensis)。
- 180 种其他动物取自 Palomares, M.L.D. 和 D. Pauly 主编的 [SeaLifeBase](https://www.sealifebase.org/)，采用 [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) 许可。
- 337 条有明确测量口径的记录在知识栏标注数据库的最大值，按全长、叉长、标准体长、外套膜长、背甲尺寸或其他原始度量分别显示。展示模型按常见尺寸或估算值缩放。鳍、触角和腕的计入方式会影响可见长度。
- 63 条缺乏可靠水深范围或数值容易与海域水深混淆，标有 `depth_estimate`，范围只用于布置游戏地点。新增条目的保护等级均暂标 `NA`。栖深、模型尺寸、未核实等级及模拟的作息和群居方式不作为新增条目的测验答案。
- 配色、观察提示、类群知识、食性归类及游动策略由项目整理。部分中文名采用描述性译名，查阅资料时请优先使用学名。图鉴采用数据库快照中的分类，未逐项对照最新异名表。巡游、群居、换气和摄食采用简化规则，真实海洋哺乳动物和海龟的自然史可参阅 NOAA 的[海洋哺乳动物](https://www.noaa.gov/education/resource-collections/marine-life/marine-mammals)与[海龟](https://www.noaa.gov/education/resource-collections/marine-life/sea-turtles)资料。

## 1. 权威数据库

### WoRMS — World Register of Marine Species
- 网址：https://www.marinespecies.org
- 提供：`taxonomy`（kingdom → species 的接受名与分类地位）
- 使用方式：完全比对接受名；若某条目属名/科名在 WoRMS 中已变更，以接受名为准并在该条目
  `sources` 中保留 `WoRMS`。
- 许可：WoRMS 数据以 CC BY 4.0 提供（引用要求见其 Citation 页面）。本项目引用为：
  *WoRMS Editorial Board (2026). World Register of Marine Species. Accessed at
  https://www.marinespecies.org*

### IUCN Red List of Threatened Species
- 网址：https://www.iucnredlist.org
- 提供：`iucn`（EX / EW / CR / EN / VU / NT / LC / DD / NE）
- 规则：
  - 只使用 IUCN 已发布的评估结果；
  - 数据库中没有评估的物种一律写 `NE`（Not Evaluated），**不得**为了"好看"写成 `LC`；
  - 评估为数据缺乏的写 `DD`；
  - 若物种的保护等级随种群/亚种不同而不同，以该条目所指的全球评估为准。
- 许可：IUCN Red List 数据的使用受其 Terms of Use 约束；本项目仅做教学性引用，未整体再分发。

### FishBase
- 网址：https://www.fishbase.se
- 提供（硬骨鱼 / 软骨鱼）：`depth_range_m`、`diet`、`size_cm`、`social`、
  `predators`/`prey`、`activity`、`habitat`
- 许可：FishBase 为 CC BY-NC 授权，仅非商业使用。本项目为非商业教学原型；如用于商业用途需
  另行取得授权。

### SeaLifeBase
- 网址：https://www.sealifebase.se
- 提供（非鱼类海洋生物：头足类、甲壳类、棘皮动物、刺胞动物、海龟等）：
  与 FishBase 相同的一套生态字段。
- 许可：同 FishBase（CC BY-NC）。

### OBIS — Ocean Biodiversity Information System
- 网址：https://obis.org
- 提供：分布记录与出现深度，用于交叉核对 `depth_range_m` 与 `habitat`。
- 许可：各数据集许可不同，OBIS 门户聚合；本项目仅作参考核对。

## 2. 字段 → 来源映射

| JSON 字段 | 首选来源 | 备用来源 |
|---|---|---|
| `taxonomy` | WoRMS | — |
| `iucn` | IUCN Red List | — |
| `name_latin` | WoRMS 接受名 | FishBase / SeaLifeBase |
| `depth_range_m` | FishBase / SeaLifeBase | OBIS |
| `diet`, `social`, `activity` | FishBase / SeaLifeBase | 同行评议文献（不单独列源则标记为常识性描述） |
| `size_cm` | FishBase / SeaLifeBase | — |
| `predators`, `prey` | FishBase / SeaLifeBase | — |
| `habitat` | FishBase / SeaLifeBase | OBIS |
| `features`（野外识别特征） | 项目编写，基于上述来源的形态描述 | — |
| `fun_facts` | 项目编写，基于上述来源的行为/生态记录 | — |

`features` 与 `fun_facts` 是**面向教学的转写**，不是数据库原文；每条都可通过该物种的
`sources` 所列数据库条目核验。

## 3. "DD / NE" 处理政策

- `iucn: "DD"` — IUCN 明确评估为数据缺乏。
- `iucn: "NE"` — 该物种尚未被 IUCN 评估。
- `taxonomy.*: "DD"` — 该分类阶元在 WoRMS 中存在争议或未能确认；出现时一定伴随 `sources`
  中包含 `WoRMS`。
- 任何字段若无法确认，宁可填 `DD` 也不推断。构建时的数据校验器会拒绝缺少 `sources` 的条目。

## 4. 已知不确定项 / 数据缺口

以下条目在整理时存在分类或保护等级上的常见分歧，已在条目内保守处理，后续可复核：

- `brain_coral`（*Pseudodiploria strigosa*）—— 属级归属在 Faviidae / Mussidae 之间有过调整，
  以 WoRMS 当前接受归类（Faviidae）为准；IUCN 采用 2021 年的 `CR` 评估（A3c）。
- `nautilus`（*Nautilus pompilius*）—— 保护等级存在来源冲突：SeaLifeBase 的 IUCN 列为 `NE`，
  iNaturalist（转引 IUCN）显示 `VU`。本条目暂采用 `EN`，**待人工复核 IUCN 官网**。
- `box_jellyfish`（*Chironex fleckeri*）—— SeaLifeBase 的 IUCN 列为 `NE`，本项目暂采用 `LC`，
  **待人工复核**。
- `blue_ringed_octopus`（*Hapalochlaena lunulata*）—— 未评估（`NE`），毒性描述来自毒理学文献。
- `comb_jelly`（*Mnemiopsis leidyi*）—— 属栉水母动物门（Ctenophora），**不是**刺胞动物；
  条目内 `phylum` 已正确标注。
- `cuttlefish`（*Sepia esculenta*）—— WoRMS 现以 *Acanthosepion esculentum* 为接受名；
  条目保留 `name_latin` 为清单指定的 *Sepia esculenta*（科 Sepiidae 不变），分类阶元用 `Sepia/esculenta`。
- `sea_anemone`（*Entacmaea quadricolor*）—— 科为 **Actiniidae**（非 Stichodactylidae）。
- 部分深海/远洋物种的 `depth_range_m` 基于有限采样，实际范围可能更大。

### 4.1 相对初始清单已修正的 IUCN 等级

初稿中若于保护等级，经与 FishBase / SeaLifeBase 的 IUCN 列（Red List 2025-2）核对后修正如下：

| 物种 | 初稿 | 采用值 | 说明 |
|---|---|---|---|
| `swordfish`（*Xiphias gladius*） | LC | **NT** | 2021 年评估为 Near Threatened |
| `electric_ray`（*Torpedo marmorata*） | DD | **VU** | 2020 年评估为 Vulnerable |
| `blue_spotted_stingray`（*Taeniura lymma*） | NT | **LC** | 2020 年评估为 Least Concern |

> 数据表见 `docs/DATA_AUDIT.md`。

### 4.2 生态复核与待查条目

海神海蛞蝓的体色、两种陆蟹的栖息地、蓝环章鱼和鹦鹉螺的猎物、橘点石斑鱼与青点鹦嘴鱼的中文名已复核。对应的资料链接、范围与落点在[生态分布检查](ECOLOGY.md)中。

以下条目尚待对照来源。历史校验记录见[早期物种数据校验报告](DATA_AUDIT.md)。

| 物种 / 字段 | 疑点 | 建议核对 |
|---|---|---|
| `sand_dollar` `fun_facts` | “把沙粒压碎后吞食、磨细沉积物”不严谨：海钱吞沙筛食其中的有机碎屑，再把沙粒排出 | SeaLifeBase 摄食描述 |
| `ocean_sunfish` `fun_facts` | “体重最大的硬骨鱼、最大记录约 1.3 吨”：2018 年 *Mola* 属拆分后最重的是 *M. alexandrini*（约 2.3 t），本种约 1 吨级 | FishBase + 2018 年 *Mola* 属修订文献 |
| `sailfish` `fun_facts` / `behavior.max_speed` | “25 m/s（≈90 km/h）”流传很广但实测依据有争议；`max_speed: 26` 保留为冲刺上限 | 近年游泳速度实测论文 |
| `blue_whale` `fun_facts` | “心脏重约 180 kg”是估计值；2015 年搁浅个体实测约 136 kg | 2015 年 *Proc. R. Soc. B* 蓝鲸心脏实测 |
| `manta_ray` `diet` / `prey` | `diet=planktivore` 但 `prey` 含小型鱼类；大洋蝠鲼以浮游动物为主 | FishBase / SeaLifeBase 食性 |
| `nautilus` `depth_range_m` | 游戏已把鹦鹉螺放在礁坡。图鉴仍沿用原有栖深范围 | 进一步核对自然栖深上下限 |
| `red_seabream` `predators` | `blacktip_reef_shark` 是热带珊瑚礁种，真鲷是西北太平洋温带/亚热带岩礁-沙底种，同域重叠有限 | FishBase predator 记录 |
| `brittle_star` `depth_range_m` | 上限 1244 m 与 `rocky_reef, sandy_flat` 浅水生境标签不匹配（可能来自深水 OBIS 记录） | OBIS 出现深度 |
| `dugong` `fun_facts` | “母子相伴数年”偏长（通常约 1–2 年） | SeaLifeBase / IUCN 物种资料 |
| `nautilus` / `box_jellyfish` `iucn` | 沿用既有 EN / LC，来源存在冲突（见本文开头） | IUCN Red List 官网 |
| `brain_coral` 科名 | Faviidae / Mussidae 之争既有处理（见 §4 开头） | WoRMS 最新接受分类 |

### 4.3 原型展示限制（如实记录的偏差，不是数据事实）

游戏内的距离、尺寸和活动安排有以下限制。

- **水深**　海床最深约 70 米。深海沟和外缘岩床用于压缩展示，图鉴的 `depth_range_m` 保留自然观测深度。
- **深海展示**　新增 14 种生物全天可观察。活动时间、群体数量和位置仅用于游戏展示，参考各物种的资料时请查看[逐条来源](DEEP_SEA.md)。
- **极地**　当前以开阔大洋代替极地环境，未制作冰盖、冰下地形与极地光照。
- **活动节律**　导览按白天、夜晚与晨昏时段显示物种。固着生物的全天可见标记指玩家随时可以观察，不代表它们没有昼夜节律。
- **尺寸**　鱼类体长、鳐类翼展、水母伞径和珊瑚群体跨度代表不同的测量方式，图鉴统一称为“尺寸”。新增深海物种的 `size_basis` 为 `model`，用“展示参考”标记建模参考尺寸。侧栏近似值取网格最长边，可能包含触手或鳍。

## 5. 近景模型的形态参考

| 物种与资料 | 模型中保留的区别 |
| --- | --- |
| [绒球海葵 · MBARI](https://www.mbari.org/animal/pom-pom-anemone/) | 五圈短触手围着口盘，呈圆团状。 |
| [陆寄居蟹 · 史密森尼国家动物园](https://nationalzoo.si.edu/animals/land-hermit-crab) | 螺壳保护柔软的腹部，左右螯大小不同。 |
| [椰子蟹 · 圣诞岛国家公园](https://christmasislandnationalpark.gov.au/discover/nature/animals/crabs/robber-crab/) | 展示已经脱离借用螺壳的成体，步足粗壮。 |
| [棘冠海星 · Animal Diversity Web](https://animaldiversity.org/accounts/Acanthaster_planci/) | 多腕、长棘，模型选择 13 腕个体。 |
| [赭色海星 · 瓦拉瓦拉大学](https://inverts.wallawalla.edu/Echinodermata/Class%20Asteroidea/Pisaster_ochraceus.html) | 五条粗腕，背部有对比鲜明的浅色短棘。 |

触手、棘和管足的具体数量受实时渲染面数限制。游戏中的几何数量只描述这个模型，不能作为物种的鉴定标准。

## 6. 引用格式

如果要在教学材料中引用本项目的知识数据，请同时引用底层数据库，例如：

> *Amphiprion ocellaris* Cuvier, 1830. In: WoRMS Editorial Board (2026), World Register of
> Marine Species; FishBase (2026); IUCN Red List (2026). Compiled by OceanWorld.
