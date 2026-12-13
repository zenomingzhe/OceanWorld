# SPECIES MANIFEST — 1,000 种动物和 12 种海岸植物

Each animal has its own file under `data/species/`. The unique `base_mesh` selects its GLB.
An optional `body_plan` selects the underlying animation rules in [the asset contract](ASSET_CONTRACT.md).

## Required JSON schema (every file, no exceptions)

```json
{
  "id": "clownfish",
  "name_zh": "眼斑双锯鱼（小丑鱼）",
  "name_en": "Ocellaris clownfish",
  "name_latin": "Amphiprion ocellaris",
  "group": "osteichthyes",
  "taxonomy": {"kingdom":"Animalia","phylum":"Chordata","class":"Actinopterygii","order":"Perciformes","family":"Pomacentridae","genus":"Amphiprion","species":"ocellaris"},
  "base_mesh": "fish_lateral_compressed",
  "variant": {"scale":[0.8,1.1],"hue_shift":[-0.05,0.05],"tail_type":"rounded","body_ratio":1.0,"fin_scale":1.0},
  "colors": {"primary":"#F26B21","secondary":"#FFFFFF","accent":"#111111"},
  "habitat": ["coral_reef"],
  "depth_range_m": [1,15],
  "activity": "diurnal",
  "diet": "omnivore",
  "social": "pair_or_small_group",
  "predators": ["grouper","giant_moray"],
  "prey": ["zooplankton"],
  "iucn": "LC",
  "size_cm": [7,11],
  "observation_zh": "游戏里靠近它，再退开，看看它从哪里游出。",
  "features": ["橙白相间条纹","与海葵共生","雌雄同体可性转变"],
  "fun_facts": ["与海葵形成互利共生，对海葵触手的刺细胞毒液有免疫"],
  "behavior": {"school_radius":1.5,"max_speed":0.8,"alert_distance":3.0,"flee_speed_mult":2.0},
  "sources": ["WoRMS","FishBase","IUCN"]
}
```

### Field rules
* `id` — exactly the manifest id, lowercase snake_case.
* `group` — one of: `osteichthyes`, `chondrichthyes`, `mammalia`, `cephalopoda`, `cnidaria`,
  `crustacea`, `echinodermata`, `reptilia`, `other_invertebrata`.
* `taxonomy` — kingdom/phylum/class/order/family/genus/species from the listed taxonomic source. `species` is the
  specific epithet only. If a rank is genuinely uncertain, write `"DD"` and add `"WoRMS"` to
  `sources`. **Never invent a family.**
* `habitat` — array from: `coral_reef`, `kelp_forest`, `open_ocean`, `deep_sea`, `sandy_flat`,
  `rocky_reef`, `seagrass_meadow`, `polar`, `estuary`, `shallow_lagoon`, `sponge_garden`, `coastal_land`, `intertidal`.
* `depth_range_m` — `[min, max]` integers, best published range. `[0,0]` is invalid; use `[0,1]`.
* `depth_estimate` marks a placement range used only in the simulation. The guide displays an unverified depth label for these records.
* `atlas_profile` selects a geometry and behavior profile. `atlas_pattern` selects its pigment pattern, including numbered bars (`v`) and stripes (`h`). See [data provenance](SOURCES.md).
* `activity` — `diurnal` | `nocturnal` | `crepuscular` | `cathemeral`.
* `diet` — `herbivore` | `carnivore` | `omnivore` | `planktivore` | `detritivore` | `filter_feeder` | `symbiotic` | `unknown`.
* `social` — `solitary` | `pair_or_small_group` | `school` | `large_herd` | `colony`.
* `iucn` — one of `LC`, `NT`, `VU`, `EN`, `CR`, `EW`, `EX`, `DD`, `NE`. Use the real published
  Red List category when available. `NE` means not evaluated and `DD` means data deficient.
  The local marker `NA` means the status has not been verified for the entry.
* `size_cm` — `[typical_min, typical_max]` reference range in cm. Entries with `size_basis: "model"` repeat a single model reference.
  See [deep-sea notes and references](DEEP_SEA.md) for measurements, presentation conventions and `source_url`.
* `features` — 1–5 short Chinese bullet strings, observable field marks.
* `fun_facts` — 1–3 short Chinese facts, each a complete sentence.
* `behavior` — numeric gameplay parameters, realistic order of magnitude:
  `school_radius` m, `max_speed` m/s, `alert_distance` m, `flee_speed_mult` 1.0–4.0.
* `variant.scale` — `[min,max]` uniform scale multipliers, 0.7–1.4 typical.
* `variant.hue_shift` — `[min,max]` in −0.12..0.12.
* `sources` — non-empty list of sources. See [sources](SOURCES.md) and [offshore profiles](OUTER_REEFS.md).
* Files must be **valid UTF-8 JSON with 2-space indent**, no comments, no trailing commas.

---

## A. 硬骨鱼 (osteichthyes) — 592

| id | name_zh | name_latin | base_mesh | body_plan |
|---|---|---|---|---|
| `abalistes_stellatus` | 宽尾鳞鲀 | Abalistes stellatus | abalistes_stellatus | fish_lateral_compressed |
| `abudefduf_abdominalis` | 夏威夷豆娘鱼 | Abudefduf abdominalis | abudefduf_abdominalis | fish_lateral_compressed |
| `abudefduf_natalensis` | 南非豆娘鱼 | Abudefduf natalensis | abudefduf_natalensis | fish_lateral_compressed |
| `abudefduf_notatus` | 少带金翅雀鲷 | Abudefduf notatus | abudefduf_notatus | fish_lateral_compressed |
| `abudefduf_saxatilis` | 大西洋豆娘鱼 | Abudefduf saxatilis | abudefduf_saxatilis | fish_lateral_compressed |
| `abudefduf_septemfasciatus` | 七带豆娘鱼 | Abudefduf septemfasciatus | abudefduf_septemfasciatus | fish_lateral_compressed |
| `abudefduf_sexfasciatus` | 六带豆娘鱼 | Abudefduf sexfasciatus | abudefduf_sexfasciatus | fish_lateral_compressed |
| `abudefduf_troschelii` | 屈氏豆娘鱼 | Abudefduf troschelii | abudefduf_troschelii | fish_lateral_compressed |
| `abudefduf_vaigiensis` | 条纹豆娘鱼 | Abudefduf vaigiensis | abudefduf_vaigiensis | fish_lateral_compressed |
| `acanthochromis_polyacanthus` | 多刺棘光鳃鲷 | Acanthochromis polyacanthus | acanthochromis_polyacanthus | fish_lateral_compressed |
| `acanthocybium_solandri` | 沙氏刺鮁 | Acanthocybium solandri | acanthocybium_solandri | fish_fusiform |
| `acanthurus_achilles` | 阿基里斯刺尾鱼 | Acanthurus achilles | acanthurus_achilles | fish_lateral_compressed |
| `acanthurus_albipectoralis` | 白胸鳍刺尾鱼 | Acanthurus albipectoralis | acanthurus_albipectoralis | fish_lateral_compressed |
| `acanthurus_blochii` | 布氏刺尾鱼 | Acanthurus blochii | acanthurus_blochii | fish_lateral_compressed |
| `acanthurus_chirurgus` | 小带刺尾鱼 | Acanthurus chirurgus | acanthurus_chirurgus | fish_lateral_compressed |
| `acanthurus_coeruleus` | 蓝刺尾鱼 | Acanthurus coeruleus | acanthurus_coeruleus | fish_lateral_compressed |
| `acanthurus_dussumieri` | 杜氏刺尾鲷 | Acanthurus dussumieri | acanthurus_dussumieri | fish_lateral_compressed |
| `acanthurus_japonicus` | 日本刺尾鱼 | Acanthurus japonicus | acanthurus_japonicus | fish_lateral_compressed |
| `acanthurus_leucopareius` | 白斑刺尾鲷 | Acanthurus leucopareius | acanthurus_leucopareius | fish_lateral_compressed |
| `acanthurus_leucosternon` | 粉蓝刺尾鱼 | Acanthurus leucosternon | acanthurus_leucosternon | fish_lateral_compressed |
| `acanthurus_lineatus` | 纵纹刺尾鱼 | Acanthurus lineatus | acanthurus_lineatus | fish_lateral_compressed |
| `acanthurus_maculiceps` | 头斑刺尾鲷 | Acanthurus maculiceps | acanthurus_maculiceps | fish_lateral_compressed |
| `acanthurus_mata` | 蓝线刺尾鱼 | Acanthurus mata | acanthurus_mata | fish_lateral_compressed |
| `acanthurus_monroviae` | 尾斑刺尾鱼 | Acanthurus monroviae | acanthurus_monroviae | fish_lateral_compressed |
| `acanthurus_nigricans` | 白颊刺尾鱼 | Acanthurus nigricans | acanthurus_nigricans | fish_lateral_compressed |
| `acanthurus_nigricauda` | 黑尾刺尾鱼 | Acanthurus nigricauda | acanthurus_nigricauda | fish_lateral_compressed |
| `acanthurus_nigrofuscus` | 褐斑刺尾鱼 | Acanthurus nigrofuscus | acanthurus_nigrofuscus | fish_lateral_compressed |
| `acanthurus_nigroris` | 暗刺尾鱼 | Acanthurus nigroris | acanthurus_nigroris | fish_lateral_compressed |
| `acanthurus_olivaceus` | 橙斑刺尾鱼 | Acanthurus olivaceus | acanthurus_olivaceus | fish_lateral_compressed |
| `acanthurus_pyroferus` | 巧克力倒吊 | Acanthurus pyroferus | acanthurus_pyroferus | fish_lateral_compressed |
| `acanthurus_sohal` | 索氏刺尾鱼 | Acanthurus sohal | acanthurus_sohal | fish_lateral_compressed |
| `acanthurus_tennentii` | 坦氏刺尾鱼 | Acanthurus tennentii | acanthurus_tennentii | fish_lateral_compressed |
| `acanthurus_thompsoni` | 黄尾刺尾鱼 | Acanthurus thompsoni | acanthurus_thompsoni | fish_lateral_compressed |
| `acanthurus_triostegus` | 横带刺尾鱼 | Acanthurus triostegus | acanthurus_triostegus | fish_lateral_compressed |
| `acanthurus_xanthopterus` | 黄鳍刺尾鱼 | Acanthurus xanthopterus | acanthurus_xanthopterus | fish_lateral_compressed |
| `acentronura_tentaculata` | 南非细尾海马 | Acentronura tentaculata | acentronura_tentaculata | fish_elongate |
| `alphestes_immaculatus` | 无斑鸳鸳鮨 | Alphestes immaculatus | alphestes_immaculatus | fish_fusiform |
| `amblyglyphidodon_aureus` | 黄背宽刻齿雀鲷 | Amblyglyphidodon aureus | amblyglyphidodon_aureus | fish_lateral_compressed |
| `amblyglyphidodon_curacao` | 库拉索凹牙豆娘鱼 | Amblyglyphidodon curacao | amblyglyphidodon_curacao | fish_lateral_compressed |
| `amblyglyphidodon_leucogaster` | 白腹凹牙豆娘鱼 | Amblyglyphidodon leucogaster | amblyglyphidodon_leucogaster | fish_lateral_compressed |
| `amblygobius_decussatus` | 华丽钝鰕虎鱼 | Amblygobius decussatus | amblygobius_decussatus | fish_elongate |
| `amphiprion_biaculeatus` | 棘颊雀鲷 | Amphiprion biaculeatus | amphiprion_biaculeatus | fish_lateral_compressed |
| `anampses_caeruleopunctatus` | 荧斑阿南鱼 | Anampses caeruleopunctatus | anampses_caeruleopunctatus | fish_fusiform |
| `anampses_geographicus` | 虫纹阿南鱼 | Anampses geographicus | anampses_geographicus | fish_fusiform |
| `anampses_meleagrides` | 北斗阿南鱼 | Anampses meleagrides | anampses_meleagrides | fish_fusiform |
| `anampses_neoguinaicus` | 新几内亚阿南鱼 | Anampses neoguinaicus | anampses_neoguinaicus | fish_fusiform |
| `anampses_twistii` | 双斑阿南鱼 | Anampses twistii | anampses_twistii | fish_fusiform |
| `anchoa_argentivittata` | 黎氏小鳀 | Anchoa argentivittata | anchoa_argentivittata | fish_fusiform |
| `anchoa_colonensis` | 窄带小鳀 | Anchoa colonensis | anchoa_colonensis | fish_fusiform |
| `anchoa_cubana` | 古巴小鳀 | Anchoa cubana | anchoa_cubana | fish_fusiform |
| `anchoa_delicatissima` | 绿小鳀 | Anchoa delicatissima | anchoa_delicatissima | fish_fusiform |
| `anchoa_eigenmannia` | 艾氏小鳀 | Anchoa eigenmannia | anchoa_eigenmannia | fish_fusiform |
| `anchoa_hepsetus` | 宽带小鳀 | Anchoa hepsetus | anchoa_hepsetus | fish_fusiform |
| `anchoa_ischana` | 墨西哥小鳀 | Anchoa ischana | anchoa_ischana | fish_fusiform |
| `anchoa_januaria` | 巴西小鳀 | Anchoa januaria | anchoa_januaria | fish_fusiform |
| `anchoa_lamprotaenia` | 大眼小鳀 | Anchoa lamprotaenia | anchoa_lamprotaenia | fish_fusiform |
| `anchoa_lyolepis` | 尖吻小鳀 | Anchoa lyolepis | anchoa_lyolepis | fish_fusiform |
| `anchoa_nasus` | 长吻小鳀 | Anchoa nasus | anchoa_nasus | fish_fusiform |
| `anchoa_tricolor` | 阿根廷小鳀 | Anchoa tricolor | anchoa_tricolor | fish_fusiform |
| `anchovia_clupeoides` | 似鲱多耙鳀 | Anchovia clupeoides | anchovia_clupeoides | fish_fusiform |
| `anchovia_macrolepidota` | 大鳞多耙鳀 | Anchovia macrolepidota | anchovia_macrolepidota | fish_fusiform |
| `anisotremus_interruptus` | 间裂异孔石鲈 | Anisotremus interruptus | anisotremus_interruptus | fish_fusiform |
| `anisotremus_surinamensis` | 黑异孔石鲈 | Anisotremus surinamensis | anisotremus_surinamensis | fish_fusiform |
| `anisotremus_virginicus` | 枝异孔石鲈 | Anisotremus virginicus | anisotremus_virginicus | fish_fusiform |
| `anoplogaster_brachycera` | 短角高体金眼鲷 | Anoplogaster brachycera | anoplogaster_brachycera | fish_fusiform |
| `aphareus_furca` | 榄色细齿笛鲷 | Aphareus furca | aphareus_furca | fish_fusiform |
| `apolemichthys_trimaculatus` | 三斑刺蝶鱼 | Apolemichthys trimaculatus | apolemichthys_trimaculatus | fish_disc |
| `apolemichthys_xanthurus` | 黄褐阿波鱼 | Apolemichthys xanthurus | apolemichthys_xanthurus | fish_disc |
| `aprion_virescens` | 绿短鳍笛鲷 | Aprion virescens | aprion_virescens | fish_fusiform |
| `argyropelecus_aculeatus` | 刺褶胸鱼 | Argyropelecus aculeatus | argyropelecus_aculeatus | fish_fusiform |
| `argyropelecus_hemigymnus` | 半裸褶胸鱼 | Argyropelecus hemigymnus | argyropelecus_hemigymnus | fish_fusiform |
| `arnoglossus_polyspilus` | 南洋羊舌鲆 | Arnoglossus polyspilus | arnoglossus_polyspilus | fish_disc |
| `arothron_hispidus` | 白点叉鼻鲀 | Arothron hispidus | arothron_hispidus | fish_puffer |
| `arothron_immaculatus` | 无斑叉鼻鲀 | Arothron immaculatus | arothron_immaculatus | fish_puffer |
| `arothron_manilensis` | 条纹叉鼻鲀 | Arothron manilensis | arothron_manilensis | fish_puffer |
| `arothron_mappa` | 地图叉鼻鲀 | Arothron mappa | arothron_mappa | fish_puffer |
| `arothron_meleagris` | 珍珠叉鼻鲀 | Arothron meleagris | arothron_meleagris | fish_puffer |
| `arothron_stellatus` | 星斑叉鼻鲀 | Arothron stellatus | arothron_stellatus | fish_puffer |
| `asterorhombus_intermedius` | 中间羊舌鲆 | Asterorhombus intermedius | asterorhombus_intermedius | fish_disc |
| `asterropteryx_ensifera` | 野生星塘鳢 | Asterropteryx ensifera | asterropteryx_ensifera | fish_elongate |
| `asterropteryx_semipunctata` | 星塘鳢 | Asterropteryx semipunctata | asterropteryx_semipunctata | fish_elongate |
| `atlantic_herring` | 大西洋鲱 | Clupea harengus | atlantic_herring | fish_fusiform |
| `atropus_armatus` | 甲裸胸鲹 | Atropus armatus | atropus_armatus | fish_fusiform |
| `azurina_cyanea` | 蓝光鳃鱼 | Azurina cyanea | azurina_cyanea | fish_lateral_compressed |
| `azurina_multilineata` | 多线光鳃鱼 | Azurina multilineata | azurina_multilineata | fish_lateral_compressed |
| `baldwinella_aureorubens` | 金色银花鮨 | Baldwinella aureorubens | baldwinella_aureorubens | fish_lateral_compressed |
| `balistapus_undulatus` | 波纹鳞鲀 | Balistapus undulatus | balistapus_undulatus | fish_lateral_compressed |
| `balistes_capriscus` | 灰鳞鲀 | Balistes capriscus | balistes_capriscus | fish_lateral_compressed |
| `balistes_polylepis` | 细鳞鳞鲀 | Balistes polylepis | balistes_polylepis | fish_lateral_compressed |
| `balistes_punctatus` | 蓝点鳞鲀 | Balistes punctatus | balistes_punctatus | fish_lateral_compressed |
| `balistes_vetula` | 女王鳞鲀 | Balistes vetula | balistes_vetula | fish_lateral_compressed |
| `balistoides_conspicillum` | 白斑拟鳞鲀 | Balistoides conspicillum | balistoides_conspicillum | fish_lateral_compressed |
| `balistoides_viridescens` | 褐拟鳞鲀 | Balistoides viridescens | balistoides_viridescens | fish_lateral_compressed |
| `banggai_cardinalfish` | 邦盖天竺鲷 | Pterapogon kauderni | banggai_cardinalfish | fish_lateral_compressed |
| `barreleye` | 小口后肛鱼（管眼鱼） | Macropinna microstoma | barreleye | fish_fusiform |
| `benthosema_fibulatum` | 带底灯鱼 | Benthosema fibulatum | benthosema_fibulatum | fish_fusiform |
| `benthosema_glaciale` | 冰底灯鱼 | Benthosema glaciale | benthosema_glaciale | fish_fusiform |
| `bluefin_tuna` | 大西洋蓝鳍金枪鱼 | Thunnus thynnus | bluefin_tuna | fish_fusiform |
| `blue_green_chromis` | 绿光鳃鱼 | Chromis viridis | blue_green_chromis | fish_fusiform |
| `blue_tang` | 黄尾副刺尾鱼 | Paracanthurus hepatus | blue_tang | fish_lateral_compressed |
| `bodianus_anthioides` | 似花普提鱼 | Bodianus anthioides | bodianus_anthioides | fish_fusiform |
| `bodianus_axillaris` | 腋斑普提鱼 | Bodianus axillaris | bodianus_axillaris | fish_fusiform |
| `bodianus_loxozonus` | 斜带普提鱼 | Bodianus loxozonus | bodianus_loxozonus | fish_fusiform |
| `bodianus_mesothorax` | 中胸普提鱼 | Bodianus mesothorax | bodianus_mesothorax | fish_fusiform |
| `bodianus_rufus` | 红普提鱼 | Bodianus rufus | bodianus_rufus | fish_fusiform |
| `bolbometopon_muricatum` | 驼峰大鹦嘴鱼 | Bolbometopon muricatum | bolbometopon_muricatum | fish_fusiform |
| `bothus_lunatus` | 孔雀鲆 | Bothus lunatus | bothus_lunatus | fish_disc |
| `bothus_mancus` | 豹纹鲆 | Bothus mancus | bothus_mancus | fish_disc |
| `bothus_ocellatus` | 睛斑鲆 | Bothus ocellatus | bothus_ocellatus | fish_disc |
| `bothus_pantherinus` | 豹鲆 | Bothus pantherinus | bothus_pantherinus | fish_disc |
| `bothus_robinsi` | 双点鲆 | Bothus robinsi | bothus_robinsi | fish_disc |
| `boxfish` | 角箱鲀 | Lactoria cornuta | fish_box | fish_box |
| `brachygenys_chrysargyreum` | 小口短颏鲈 | Brachygenys chrysargyreum | brachygenys_chrysargyreum | fish_fusiform |
| `bryaninops_nexus` | 单鼻珊瑚鰕虎鱼 | Bryaninops nexus | bryaninops_nexus | fish_elongate |
| `buenia_jeffreysii` | 冰岛鰕虎鱼 | Buenia jeffreysii | buenia_jeffreysii | fish_elongate |
| `california_sheephead` | 加州羊头隆头鱼 | Bodianus pulcher | california_sheephead | fish_fusiform |
| `callogobius_okinawae` | 冲绳硬皮鰕虎 | Callogobius okinawae | callogobius_okinawae | fish_elongate |
| `calotomus_carolinus` | 星眼绚鹦嘴鱼 | Calotomus carolinus | calotomus_carolinus | fish_fusiform |
| `calotomus_spinidens` | 凹尾绚鹦嘴鱼 | Calotomus spinidens | calotomus_spinidens | fish_fusiform |
| `canthidermis_maculata` | 疣鳞鲀 | Canthidermis maculata | canthidermis_maculata | fish_lateral_compressed |
| `canthidermis_sufflamen` | 大洋疣鳞鲀 | Canthidermis sufflamen | canthidermis_sufflamen | fish_lateral_compressed |
| `canthigaster_amboinensis` | 安邦尖鼻鲀 | Canthigaster amboinensis | canthigaster_amboinensis | fish_puffer |
| `canthigaster_bennetti` | 点线扁背鲀 | Canthigaster bennetti | canthigaster_bennetti | fish_puffer |
| `canthigaster_compressa` | 扁背尖鼻鲀 | Canthigaster compressa | canthigaster_compressa | fish_puffer |
| `canthigaster_coronata` | 花冠扁背鲀 | Canthigaster coronata | canthigaster_coronata | fish_puffer |
| `canthigaster_jactator` | 圆点扁背鲀 | Canthigaster jactator | canthigaster_jactator | fish_puffer |
| `canthigaster_janthinoptera` | 圆斑扁背鲀 | Canthigaster janthinoptera | canthigaster_janthinoptera | fish_puffer |
| `canthigaster_rivulata` | 尾纹扁背鲀 | Canthigaster rivulata | canthigaster_rivulata | fish_puffer |
| `canthigaster_rostrata` | 尖吻扁背鲀 | Canthigaster rostrata | canthigaster_rostrata | fish_puffer |
| `canthigaster_valentini` | 横带扁背鲀 | Canthigaster valentini | canthigaster_valentini | fish_puffer |
| `caprodon_longimanus` | 长鳍菱牙鮨 | Caprodon longimanus | caprodon_longimanus | fish_lateral_compressed |
| `caranx_bartholomaei` | 巴托洛若鲹 | Caranx bartholomaei | caranx_bartholomaei | fish_fusiform |
| `caranx_crysos` | 蓝圆鲹 | Caranx crysos | caranx_crysos | fish_fusiform |
| `caranx_ignobilis` | 浪人鲹 | Caranx ignobilis | caranx_ignobilis | fish_fusiform |
| `caranx_lugubris` | 阔步鲹 | Caranx lugubris | caranx_lugubris | fish_fusiform |
| `caranx_melampygus` | 蓝鳍鲹 | Caranx melampygus | caranx_melampygus | fish_fusiform |
| `centropyge_acanthops` | 荆眼刺尻鱼 | Centropyge acanthops | centropyge_acanthops | fish_lateral_compressed |
| `centropyge_argi` | 阿氏刺尻鱼 | Centropyge argi | centropyge_argi | fish_lateral_compressed |
| `centropyge_aurantia` | 橘色刺尻鱼 | Centropyge aurantia | centropyge_aurantia | fish_lateral_compressed |
| `centropyge_aurantonotus` | 金背刺尻鱼 | Centropyge aurantonotus | centropyge_aurantonotus | fish_lateral_compressed |
| `centropyge_bicolor` | 双色刺尻鱼 | Centropyge bicolor | centropyge_bicolor | fish_lateral_compressed |
| `centropyge_bispinosa` | 双棘刺尻鱼 | Centropyge bispinosa | centropyge_bispinosa | fish_lateral_compressed |
| `centropyge_eibli` | 虎纹刺尻鱼 | Centropyge eibli | centropyge_eibli | fish_lateral_compressed |
| `centropyge_ferrugata` | 红奇刺尻鱼 | Centropyge ferrugata | centropyge_ferrugata | fish_lateral_compressed |
| `centropyge_fisheri` | 条尾刺尻鱼 | Centropyge fisheri | centropyge_fisheri | fish_lateral_compressed |
| `centropyge_flavissima` | 柠檬刺尻鱼 | Centropyge flavissima | centropyge_flavissima | fish_lateral_compressed |
| `centropyge_heraldi` | 海尔刺尻鱼 | Centropyge heraldi | centropyge_heraldi | fish_lateral_compressed |
| `centropyge_interrupta` | 断线刺尻鱼 | Centropyge interrupta | centropyge_interrupta | fish_lateral_compressed |
| `centropyge_loriculus` | 火焰刺尻鱼 | Centropyge loriculus | centropyge_loriculus | fish_lateral_compressed |
| `centropyge_multispinis` | 多棘刺尻鱼 | Centropyge multispinis | centropyge_multispinis | fish_lateral_compressed |
| `centropyge_nigriocellus` | 黑睛刺尻鱼 | Centropyge nigriocellus | centropyge_nigriocellus | fish_lateral_compressed |
| `centropyge_nox` | 黑刺尻鱼 | Centropyge nox | centropyge_nox | fish_lateral_compressed |
| `centropyge_potteri` | 波氏刺尻鱼 | Centropyge potteri | centropyge_potteri | fish_lateral_compressed |
| `centropyge_shepardi` | 施巴德刺尻鱼 | Centropyge shepardi | centropyge_shepardi | fish_lateral_compressed |
| `centropyge_tibicen` | 白斑刺尻鱼 | Centropyge tibicen | centropyge_tibicen | fish_lateral_compressed |
| `centropyge_vrolikii` | 珠点刺尻鱼 | Centropyge vrolikii | centropyge_vrolikii | fish_lateral_compressed |
| `cephalopholis_argus` | 青星九棘鲈 | Cephalopholis argus | cephalopholis_argus | fish_fusiform |
| `cephalopholis_cruentata` | 加勒比九棘鲈 | Cephalopholis cruentata | cephalopholis_cruentata | fish_fusiform |
| `cephalopholis_fulva` | 变色九棘鲈 | Cephalopholis fulva | cephalopholis_fulva | fish_fusiform |
| `cephalopholis_hemistiktos` | 半斑九棘鲈 | Cephalopholis hemistiktos | cephalopholis_hemistiktos | fish_fusiform |
| `cephalopholis_miniata` | 蓝星九棘鲈 | Cephalopholis miniata | cephalopholis_miniata | fish_fusiform |
| `cephalopholis_sonnerati` | 宋氏九刺鮨 | Cephalopholis sonnerati | cephalopholis_sonnerati | fish_fusiform |
| `ceratoscopelus_maderensis` | 马德拉灯鱼 | Ceratoscopelus maderensis | ceratoscopelus_maderensis | fish_fusiform |
| `ceratoscopelus_townsendi` | 汤氏角灯鱼 | Ceratoscopelus townsendi | ceratoscopelus_townsendi | fish_fusiform |
| `ceratoscopelus_warmingii` | 暖灯鱼 | Ceratoscopelus warmingii | ceratoscopelus_warmingii | fish_fusiform |
| `cetengraulis_mysticetus` | 太平洋鲸鳀 | Cetengraulis mysticetus | cetengraulis_mysticetus | fish_fusiform |
| `chaetodontoplus_conspicillatus` | 点荷包鱼 | Chaetodontoplus conspicillatus | chaetodontoplus_conspicillatus | fish_disc |
| `chaetodontoplus_duboulayi` | 杜宝荷包鱼 | Chaetodontoplus duboulayi | chaetodontoplus_duboulayi | fish_disc |
| `chaetodontoplus_melanosoma` | 黑身荷包鱼 | Chaetodontoplus melanosoma | chaetodontoplus_melanosoma | fish_disc |
| `chaetodontoplus_mesoleucus` | 中白荷包鱼 | Chaetodontoplus mesoleucus | chaetodontoplus_mesoleucus | fish_disc |
| `chaetodontoplus_septentrionalis` | 蓝带荷包鱼 | Chaetodontoplus septentrionalis | chaetodontoplus_septentrionalis | fish_disc |
| `chaetodon_adiergastos` | 乌顶蝴蝶鱼 | Chaetodon adiergastos | chaetodon_adiergastos | fish_disc |
| `chaetodon_argentatus` | 银身蝴蝶鱼 | Chaetodon argentatus | chaetodon_argentatus | fish_disc |
| `chaetodon_assarius` | 点列蝴蝶鱼 | Chaetodon assarius | chaetodon_assarius | fish_disc |
| `chaetodon_aureofasciatus` | 金带蝴蝶鱼 | Chaetodon aureofasciatus | chaetodon_aureofasciatus | fish_disc |
| `chaetodon_auriga` | 丝蝶鱼 | Chaetodon auriga | chaetodon_auriga | fish_disc |
| `chaetodon_auripes` | 叉纹蝴蝶鱼 | Chaetodon auripes | chaetodon_auripes | fish_disc |
| `chaetodon_austriacus` | 红海蝴蝶鱼 | Chaetodon austriacus | chaetodon_austriacus | fish_disc |
| `chaetodon_capistratus` | 四眼蝴蝶鱼 | Chaetodon capistratus | chaetodon_capistratus | fish_disc |
| `chaetodon_collare` | 红尾蝴蝶鱼 | Chaetodon collare | chaetodon_collare | fish_disc |
| `chaetodon_ephippium` | 鞍斑蝴蝶鱼 | Chaetodon ephippium | chaetodon_ephippium | fish_disc |
| `chaetodon_gardineri` | 加氏蝴蝶鱼 | Chaetodon gardineri | chaetodon_gardineri | fish_disc |
| `chaetodon_humeralis` | 肩带蝴蝶鱼 | Chaetodon humeralis | chaetodon_humeralis | fish_disc |
| `chaetodon_larvatus` | 怪蝴蝶鱼 | Chaetodon larvatus | chaetodon_larvatus | fish_disc |
| `chaetodon_lunula` | 月眉蝶鱼 | Chaetodon lunula | chaetodon_lunula | fish_disc |
| `chaetodon_meyeri` | 梅氏蝴蝶鱼 | Chaetodon meyeri | chaetodon_meyeri | fish_disc |
| `chaetodon_nigropunctatus` | 黑斑蝴蝶鱼 | Chaetodon nigropunctatus | chaetodon_nigropunctatus | fish_disc |
| `chaetodon_nippon` | 日本蝴蝶鱼 | Chaetodon nippon | chaetodon_nippon | fish_disc |
| `chaetodon_octofasciatus` | 八带蝴蝶鱼 | Chaetodon octofasciatus | chaetodon_octofasciatus | fish_disc |
| `chaetodon_ornatissimus` | 华丽蝴蝶鱼 | Chaetodon ornatissimus | chaetodon_ornatissimus | fish_disc |
| `chaetodon_pelewensis` | 夕阳蝴蝶鱼 | Chaetodon pelewensis | chaetodon_pelewensis | fish_disc |
| `chaetodon_rafflesii` | 莱氏蝴蝶鱼 | Chaetodon rafflesii | chaetodon_rafflesii | fish_disc |
| `chaetodon_reticulatus` | 网纹蝴蝶鱼 | Chaetodon reticulatus | chaetodon_reticulatus | fish_disc |
| `chaetodon_semilarvatus` | 蓝颊蝴蝶鱼 | Chaetodon semilarvatus | chaetodon_semilarvatus | fish_disc |
| `chaetodon_trifascialis` | 三纹蝴蝶鱼 | Chaetodon trifascialis | chaetodon_trifascialis | fish_disc |
| `chaetodon_unimaculatus` | 一点蝴蝶鱼 | Chaetodon unimaculatus | chaetodon_unimaculatus | fish_disc |
| `chaetodon_vagabundus` | 流浪蝴蝶鱼 | Chaetodon vagabundus | chaetodon_vagabundus | fish_disc |
| `channomuraena_vittata` | 宽带鳢鳝宽口鯙 | Channomuraena vittata | channomuraena_vittata | fish_eel |
| `cheilinus_chlorourus` | 绿尾唇鱼 | Cheilinus chlorourus | cheilinus_chlorourus | fish_fusiform |
| `cheilio_inermis` | 管唇鱼 | Cheilio inermis | cheilio_inermis | fish_fusiform |
| `chilomycterus_antennatus` | 触角圆刺鲀 | Chilomycterus antennatus | chilomycterus_antennatus | fish_puffer |
| `chilomycterus_antillarum` | 网纹圆刺鲀 | Chilomycterus antillarum | chilomycterus_antillarum | fish_puffer |
| `chloroscombrus_chrysurus` | 绿鲭鲹 | Chloroscombrus chrysurus | chloroscombrus_chrysurus | fish_fusiform |
| `chlorurus_frontalis` | 高额绿鹦嘴鱼 | Chlorurus frontalis | chlorurus_frontalis | fish_fusiform |
| `chlorurus_microrhinos` | 大头绿鹦嘴鱼 | Chlorurus microrhinos | chlorurus_microrhinos | fish_fusiform |
| `chlorurus_sordidus` | 暗色绿鹦嘴鱼 | Chlorurus sordidus | chlorurus_sordidus | fish_fusiform |
| `choerodon_anchorago` | 楔斑猪齿鱼 | Choerodon anchorago | choerodon_anchorago | fish_fusiform |
| `choeroichthys_brachysoma` | 短体猪海龙 | Choeroichthys brachysoma | choeroichthys_brachysoma | fish_elongate |
| `chromis_chromis` | 光鳃鱼 | Chromis chromis | chromis_chromis | fish_lateral_compressed |
| `chrysiptera_cyanea` | 蓝刻齿雀鲷 | Chrysiptera cyanea | chrysiptera_cyanea | fish_lateral_compressed |
| `chrysiptera_hemicyanea` | 双色刻齿雀鲷 | Chrysiptera hemicyanea | chrysiptera_hemicyanea | fish_lateral_compressed |
| `chrysiptera_parasema` | 黄尾蓝雀鲷 | Chrysiptera parasema | chrysiptera_parasema | fish_lateral_compressed |
| `clownfish` | 眼斑双锯鱼 | Amphiprion ocellaris | fish_lateral_compressed | fish_lateral_compressed |
| `copperband_butterflyfish` | 钻嘴鱼 | Chelmon rostratus | copperband_butterflyfish | fish_disc |
| `coris_gaimard` | 红尾盔鱼 | Coris gaimard | coris_gaimard | fish_fusiform |
| `coris_julis` | 彩虹盔鱼 | Coris julis | coris_julis | fish_fusiform |
| `coryphaena_equiselis` | 小鲯鳅 | Coryphaena equiselis | coryphaena_equiselis | fish_fusiform |
| `coryphaena_hippurus` | 鲯鳅 | Coryphaena hippurus | coryphaena_hippurus | fish_fusiform |
| `coryphopterus_personatus` | 环肛鲯塘鳢 | Coryphopterus personatus | coryphopterus_personatus | fish_elongate |
| `corythoichthys_amplexus` | 环纹冠海龙 | Corythoichthys amplexus | corythoichthys_amplexus | fish_elongate |
| `corythoichthys_haematopterus` | 红鳍冠海龙 | Corythoichthys haematopterus | corythoichthys_haematopterus | fish_elongate |
| `corythoichthys_schultzi` | 舒氏冠海龙 | Corythoichthys schultzi | corythoichthys_schultzi | fish_elongate |
| `cosmocampus_banneri` | 斑氏环宇海龙 | Cosmocampus banneri | cosmocampus_banneri | fish_elongate |
| `cryptocentrus_cinctus` | 黄带丝虾虎鱼 | Cryptocentrus cinctus | cryptocentrus_cinctus | fish_elongate |
| `ctenochaetus_striatus` | 涟纹栉齿刺尾鲷 | Ctenochaetus striatus | ctenochaetus_striatus | fish_lateral_compressed |
| `ctenochaetus_strigosus` | 黄眼栉齿刺尾鱼 | Ctenochaetus strigosus | ctenochaetus_strigosus | fish_lateral_compressed |
| `cyclichthys_orbicularis` | 圆点短刺鲀 | Cyclichthys orbicularis | cyclichthys_orbicularis | fish_puffer |
| `cyclichthys_spilostylus` | 黄斑圆刺鲀 | Cyclichthys spilostylus | cyclichthys_spilostylus | fish_puffer |
| `dascyllus_aruanus` | 三带宅泥鱼 | Dascyllus aruanus | dascyllus_aruanus | fish_lateral_compressed |
| `dascyllus_trimaculatus` | 三斑宅泥鱼 | Dascyllus trimaculatus | dascyllus_trimaculatus | fish_lateral_compressed |
| `dasyscopelus_asper` | 暗色灯笼鱼 | Dasyscopelus asper | dasyscopelus_asper | fish_fusiform |
| `dasyscopelus_obtusirostris` | 钝吻灯笼鱼 | Dasyscopelus obtusirostris | dasyscopelus_obtusirostris | fish_fusiform |
| `dasyscopelus_spinosus` | 栉刺灯笼鱼 | Dasyscopelus spinosus | dasyscopelus_spinosus | fish_fusiform |
| `decapterus_punctatus` | 桑氏圆鲹 | Decapterus punctatus | decapterus_punctatus | fish_fusiform |
| `dermatolepis_inermis` | 石纹石斑鱼 | Dermatolepis inermis | dermatolepis_inermis | fish_fusiform |
| `diagramma_pictum` | 少棘胡椒鲷 | Diagramma pictum | diagramma_pictum | fish_fusiform |
| `diaphus_theta` | 加州灯笼鱼 | Diaphus theta | diaphus_theta | fish_fusiform |
| `diodon_holocanthus` | 长刺鲀 | Diodon holocanthus | diodon_holocanthus | fish_puffer |
| `diodon_hystrix` | 六斑刺鲀 | Diodon hystrix | diodon_hystrix | fish_puffer |
| `diodon_liturosus` | 布氏刺鲀 | Diodon liturosus | diodon_liturosus | fish_puffer |
| `diodon_nicthemerus` | 球刺鲀 | Diodon nicthemerus | diodon_nicthemerus | fish_puffer |
| `doryrhamphus_excisus` | 蓝纹多环海龙 | Doryrhamphus excisus | doryrhamphus_excisus | fish_elongate |
| `doryrhamphus_janssi` | 强氏矛吻海龙 | Doryrhamphus janssi | doryrhamphus_janssi | fish_elongate |
| `doryrhamphus_japonicus` | 日本矛吻海龙 | Doryrhamphus japonicus | doryrhamphus_japonicus | fish_elongate |
| `dunckerocampus_dactyliophorus` | 带纹矛吻海龙 | Dunckerocampus dactyliophorus | dunckerocampus_dactyliophorus | fish_elongate |
| `dunckerocampus_multiannulatus` | 多带矛吻海龙 | Dunckerocampus multiannulatus | dunckerocampus_multiannulatus | fish_elongate |
| `echidna_catenata` | 链蛇鳝 | Echidna catenata | echidna_catenata | fish_eel |
| `echidna_nebulosa` | 云纹蝮鳝 | Echidna nebulosa | echidna_nebulosa | fish_eel |
| `echidna_polyzona` | 多环蝮鯙 | Echidna polyzona | echidna_polyzona | fish_eel |
| `elagatis_bipinnulata` | 双带鲹 | Elagatis bipinnulata | elagatis_bipinnulata | fish_fusiform |
| `emperor_angelfish` | 主刺盖鱼 | Pomacanthus imperator | emperor_angelfish | fish_lateral_compressed |
| `enchelycore_bayeri` | 贝氏泽鳝 | Enchelycore bayeri | enchelycore_bayeri | fish_eel |
| `engraulis_encrasicolus` | 欧洲鳀 | Engraulis encrasicolus | engraulis_encrasicolus | fish_fusiform |
| `engraulis_japonicus` | 日本鳀 | Engraulis japonicus | engraulis_japonicus | fish_fusiform |
| `engraulis_ringens` | 秘鲁鳀 | Engraulis ringens | engraulis_ringens | fish_fusiform |
| `engyprosopon_grandisquama` | 伟大短额鲆 | Engyprosopon grandisquama | engyprosopon_grandisquama | fish_disc |
| `entelurus_aequoreus` | 金海龙 | Entelurus aequoreus | entelurus_aequoreus | fish_elongate |
| `eopsetta_jordani` | 乔氏虫鲽 | Eopsetta jordani | eopsetta_jordani | fish_disc |
| `ephippion_guttifer` | 白点鞍鼻鲀 | Ephippion guttifer | ephippion_guttifer | fish_puffer |
| `epinephelus_areolatus` | 宝石石斑鱼 | Epinephelus areolatus | epinephelus_areolatus | fish_fusiform |
| `epinephelus_chlorostigma` | 密点石斑鱼 | Epinephelus chlorostigma | epinephelus_chlorostigma | fish_fusiform |
| `epinephelus_epistictus` | 小纹石斑鱼 | Epinephelus epistictus | epinephelus_epistictus | fish_fusiform |
| `epinephelus_fasciatus` | 纵纹石斑鱼 | Epinephelus fasciatus | epinephelus_fasciatus | fish_fusiform |
| `epinephelus_flavocaeruleus` | 黄鳍石斑鱼 | Epinephelus flavocaeruleus | epinephelus_flavocaeruleus | fish_fusiform |
| `epinephelus_fuscoguttatus` | 棕点石斑鱼 | Epinephelus fuscoguttatus | epinephelus_fuscoguttatus | fish_fusiform |
| `epinephelus_itajara` | 伊氏石斑鱼 | Epinephelus itajara | epinephelus_itajara | fish_fusiform |
| `epinephelus_lanceolatus` | 鞍带石斑鱼 | Epinephelus lanceolatus | epinephelus_lanceolatus | fish_fusiform |
| `epinephelus_malabaricus` | 马拉巴石斑鱼 | Epinephelus malabaricus | epinephelus_malabaricus | fish_fusiform |
| `epinephelus_marginatus` | 褐石斑鱼 | Epinephelus marginatus | epinephelus_marginatus | fish_fusiform |
| `epinephelus_melanostigma` | 黑点石斑鱼 | Epinephelus melanostigma | epinephelus_melanostigma | fish_fusiform |
| `epinephelus_merra` | 蜂巢石斑鱼 | Epinephelus merra | epinephelus_merra | fish_fusiform |
| `epinephelus_morio` | 黑缘石斑鱼 | Epinephelus morio | epinephelus_morio | fish_fusiform |
| `epinephelus_multinotatus` | 淡点石斑鱼 | Epinephelus multinotatus | epinephelus_multinotatus | fish_fusiform |
| `epinephelus_polyphekadion` | 小牙石斑鱼 | Epinephelus polyphekadion | epinephelus_polyphekadion | fish_fusiform |
| `epinephelus_tukula` | 土斑石斑鱼 | Epinephelus tukula | epinephelus_tukula | fish_fusiform |
| `euthynnus_affinis` | 巴鲣 | Euthynnus affinis | euthynnus_affinis | fish_fusiform |
| `exyrias_belissimus` | 黑点鹦鰕虎鱼 | Exyrias belissimus | exyrias_belissimus | fish_elongate |
| `fangtooth` | 角高体金眼鲷 | Anoplogaster cornuta | fangtooth | fish_fusiform |
| `flavocaranx_bajad` | 橙点若鲹 | Flavocaranx bajad | flavocaranx_bajad | fish_fusiform |
| `flounder` | 褐牙鲆 | Paralichthys olivaceus | flounder | fish_lateral_compressed |
| `flying_fish` | 翱翔飞鱼 | Exocoetus volitans | flying_fish | fish_fusiform |
| `forcipiger_flavissimus` | 黄镊口鱼 | Forcipiger flavissimus | forcipiger_flavissimus | fish_disc |
| `forcipiger_longirostris` | 长吻镊口鱼 | Forcipiger longirostris | forcipiger_longirostris | fish_disc |
| `french_angelfish` | 法国神仙鱼 | Pomacanthus paru | french_angelfish | fish_lateral_compressed |
| `gadus_macrocephalus` | 太平洋鳕 | Gadus macrocephalus | gadus_macrocephalus | fish_fusiform |
| `gadus_morhua` | 大西洋鳕 | Gadus morhua | gadus_morhua | fish_fusiform |
| `garden_eel` | 斑点花园鳗 | Heteroconger hassi | garden_eel | fish_eel |
| `garibaldi` | 加州金色雀鲷 | Hypsypops rubicundus | garibaldi | fish_lateral_compressed |
| `genicanthus_caudovittatus` | 纹尾月蝶鱼 | Genicanthus caudovittatus | genicanthus_caudovittatus | fish_disc |
| `giant_moray` | 巨型裸胸鳝 | Gymnothorax javanicus | fish_eel | fish_eel |
| `glyptocephalus_stelleri` | 斯氏美首鲽 | Glyptocephalus stelleri | glyptocephalus_stelleri | fish_disc |
| `glyptocephalus_zachirus` | 美洲美首鲽 | Glyptocephalus zachirus | glyptocephalus_zachirus | fish_disc |
| `gnathanodon_speciosus` | 黄鹂无齿鲹 | Gnathanodon speciosus | gnathanodon_speciosus | fish_fusiform |
| `gnatholepis_cauerensis` | 肩斑颌鳞鰕虎鱼 | Gnatholepis cauerensis | gnatholepis_cauerensis | fish_elongate |
| `gnatholepis_thompsoni` | 汤氏颌鳞鰕虎鱼 | Gnatholepis thompsoni | gnatholepis_thompsoni | fish_elongate |
| `gobiodon_citrinus` | 柠檬珊瑚虾虎鱼 | Gobiodon citrinus | gobiodon_citrinus | fish_elongate |
| `gobiodon_okinawae` | 冲绳珊瑚虾虎鱼 | Gobiodon okinawae | gobiodon_okinawae | fish_elongate |
| `goby` | 白条钝虾虎鱼 | Amblygobius phalaena | fish_elongate | fish_elongate |
| `grammatobothus_polyophthalmus` | 三斑双线鲆 | Grammatobothus polyophthalmus | grammatobothus_polyophthalmus | fish_disc |
| `grouper` | 橘点石斑鱼 | Epinephelus coioides | grouper | fish_fusiform |
| `gulf_pipefish` | 墨西哥湾海龙 | Syngnathus scovelli | gulf_pipefish | fish_elongate |
| `gymnomuraena_zebra` | 斑马蝮鳝 | Gymnomuraena zebra | gymnomuraena_zebra | fish_eel |
| `gymnosarda_unicolor` | 裸狐鲣 | Gymnosarda unicolor | gymnosarda_unicolor | fish_fusiform |
| `gymnothorax_favagineus` | 蜂巢裸胸鳝 | Gymnothorax favagineus | gymnothorax_favagineus | fish_eel |
| `gymnothorax_fimbriatus` | 细斑裸胸鳝 | Gymnothorax fimbriatus | gymnothorax_fimbriatus | fish_eel |
| `gymnothorax_flavimarginatus` | 黄边鳍裸胸鯙 | Gymnothorax flavimarginatus | gymnothorax_flavimarginatus | fish_eel |
| `gymnothorax_funebris` | 绿裸胸鳝 | Gymnothorax funebris | gymnothorax_funebris | fish_eel |
| `gymnothorax_margaritophorus` | 斑颈裸胸鯙 | Gymnothorax margaritophorus | gymnothorax_margaritophorus | fish_eel |
| `gymnothorax_meleagris` | 白点裸胸鳝 | Gymnothorax meleagris | gymnothorax_meleagris | fish_eel |
| `gymnothorax_miliaris` | 稷裸胸鳝 | Gymnothorax miliaris | gymnothorax_miliaris | fish_eel |
| `gymnothorax_moringa` | 斑点裸胸鳝 | Gymnothorax moringa | gymnothorax_moringa | fish_eel |
| `gymnothorax_ocellatus` | 乔氏裸胸鳝 | Gymnothorax ocellatus | gymnothorax_ocellatus | fish_eel |
| `gymnothorax_pseudothyrsoideus` | 淡网纹裸胸鳝 | Gymnothorax pseudothyrsoideus | gymnothorax_pseudothyrsoideus | fish_eel |
| `gymnothorax_rueppelliae` | 宽带裸胸鯙 | Gymnothorax rueppelliae | gymnothorax_rueppelliae | fish_eel |
| `gymnothorax_thyrsoideus` | 澳洲双犁海鳝 | Gymnothorax thyrsoideus | gymnothorax_thyrsoideus | fish_eel |
| `gymnothorax_undulatus` | 波纹裸胸鳝 | Gymnothorax undulatus | gymnothorax_undulatus | fish_eel |
| `gymnothorax_zonipectis` | 带尾裸胸鯙 | Gymnothorax zonipectis | gymnothorax_zonipectis | fish_eel |
| `haemulon_boschmae` | 博氏仿石鲈 | Haemulon boschmae | haemulon_boschmae | fish_fusiform |
| `haemulon_carbonarium` | 凯撤仿石鲈 | Haemulon carbonarium | haemulon_carbonarium | fish_fusiform |
| `haemulon_flavolineatum` | 黄仿石鲈 | Haemulon flavolineatum | haemulon_flavolineatum | fish_fusiform |
| `haemulon_macrostomum` | 大口仿石鲈 | Haemulon macrostomum | haemulon_macrostomum | fish_fusiform |
| `haemulon_melanurum` | 黑尾仿石鲈 | Haemulon melanurum | haemulon_melanurum | fish_fusiform |
| `haemulon_plumierii` | 普氏仿石鲈 | Haemulon plumierii | haemulon_plumierii | fish_fusiform |
| `haemulon_scudderii` | 短吻仿石鲈 | Haemulon scudderii | haemulon_scudderii | fish_fusiform |
| `haemulon_steindachneri` | 斯氏仿石鲈 | Haemulon steindachneri | haemulon_steindachneri | fish_fusiform |
| `halicampus_macrorhynchus` | 大吻海蠋鱼 | Halicampus macrorhynchus | halicampus_macrorhynchus | fish_elongate |
| `halicampus_nitidus` | 横带海蠋鱼 | Halicampus nitidus | halicampus_nitidus | fish_elongate |
| `halicampus_spinirostris` | 短吻海蠋海龙 | Halicampus spinirostris | halicampus_spinirostris | fish_elongate |
| `halichoeres_bivittatus` | 双带海猪鱼 | Halichoeres bivittatus | halichoeres_bivittatus | fish_fusiform |
| `halichoeres_chrysus` | 金黄海猪鱼 | Halichoeres chrysus | halichoeres_chrysus | fish_fusiform |
| `halichoeres_hortulanus` | 方斑海猪鱼 | Halichoeres hortulanus | halichoeres_hortulanus | fish_fusiform |
| `heniochus_acuminatus` | 马夫鱼 | Heniochus acuminatus | heniochus_acuminatus | fish_disc |
| `heniochus_chrysostomus` | 三带立旗鲷 | Heniochus chrysostomus | heniochus_chrysostomus | fish_disc |
| `heniochus_diphreutes` | 群游马夫鱼 | Heniochus diphreutes | heniochus_diphreutes | fish_disc |
| `heniochus_intermedius` | 红海马夫鱼 | Heniochus intermedius | heniochus_intermedius | fish_disc |
| `heniochus_monoceros` | 乌面立旗鲷 | Heniochus monoceros | heniochus_monoceros | fish_disc |
| `heniochus_pleurotaenia` | 印度洋马夫鱼 | Heniochus pleurotaenia | heniochus_pleurotaenia | fish_disc |
| `heniochus_singularius` | 单棘立旗鲷 | Heniochus singularius | heniochus_singularius | fish_disc |
| `heniochus_varius` | 白带马夫鱼 | Heniochus varius | heniochus_varius | fish_disc |
| `hippocampus_angustus` | 西澳海马 | Hippocampus angustus | hippocampus_angustus | fish_seahorse |
| `hippocampus_bargibanti` | 豆丁海马 | Hippocampus bargibanti | hippocampus_bargibanti | fish_seahorse |
| `hippocampus_breviceps` | 短头海马 | Hippocampus breviceps | hippocampus_breviceps | fish_seahorse |
| `hippocampus_camelopardalis` | 驼背海马 | Hippocampus camelopardalis | hippocampus_camelopardalis | fish_seahorse |
| `hippocampus_coronatus` | 冠海马 | Hippocampus coronatus | hippocampus_coronatus | fish_seahorse |
| `hippocampus_guttulatus` | 斑点海马 | Hippocampus guttulatus | hippocampus_guttulatus | fish_seahorse |
| `hippocampus_hippocampus` | 短吻海马 | Hippocampus hippocampus | hippocampus_hippocampus | fish_seahorse |
| `hippocampus_histrix` | 长棘海马 | Hippocampus histrix | hippocampus_histrix | fish_seahorse |
| `hippocampus_ingens` | 太平洋海马 | Hippocampus ingens | hippocampus_ingens | fish_seahorse |
| `hippocampus_kuda` | 大海马 | Hippocampus kuda | hippocampus_kuda | fish_seahorse |
| `hippocampus_sindonis` | 苔海马 | Hippocampus sindonis | hippocampus_sindonis | fish_seahorse |
| `hippocampus_trimaculatus` | 三斑海马 | Hippocampus trimaculatus | hippocampus_trimaculatus | fish_seahorse |
| `hippocampus_zosterae` | 侏儒海马 | Hippocampus zosterae | hippocampus_zosterae | fish_seahorse |
| `hipposcarus_longiceps` | 长头马鹦嘴鱼 | Hipposcarus longiceps | hipposcarus_longiceps | fish_fusiform |
| `holacanthus_africanus` | 非洲刺蝶鱼 | Holacanthus africanus | holacanthus_africanus | fish_disc |
| `holacanthus_bermudensis` | 蓝神仙鱼 | Holacanthus bermudensis | holacanthus_bermudensis | fish_disc |
| `holacanthus_passer` | 雀点刺蝶鱼 | Holacanthus passer | holacanthus_passer | fish_disc |
| `holacanthus_tricolor` | 三色刺蝶鱼 | Holacanthus tricolor | holacanthus_tricolor | fish_disc |
| `hologymnosus_doliatus` | 清尾全裸鹦鲷 | Hologymnosus doliatus | hologymnosus_doliatus | fish_fusiform |
| `hoplopagrus_guentherii` | 墨西哥管鼻鲷 | Hoplopagrus guentherii | hoplopagrus_guentherii | fish_fusiform |
| `humphead_wrasse` | 波纹唇鱼 | Cheilinus undulatus | humphead_wrasse | fish_elongate |
| `hygophum_proximum` | 近壮灯鱼 | Hygophum proximum | hygophum_proximum | fish_fusiform |
| `hygophum_reinhardtii` | 润哈壮灯鱼 | Hygophum reinhardtii | hygophum_reinhardtii | fish_fusiform |
| `hypoplectrodes_maccullochi` | 马氏穴鮨 | Hypoplectrodes maccullochi | hypoplectrodes_maccullochi | fish_lateral_compressed |
| `istigobius_spence` | 珠点细棘鰕虎鱼 | Istigobius spence | istigobius_spence | fish_elongate |
| `johnrandallia_nigrirostris` | 约翰兰德蝴蝶鱼 | Johnrandallia nigrirostris | johnrandallia_nigrirostris | fish_disc |
| `katsuwonus_pelamis` | 鲣鱼 | Katsuwonus pelamis | katsuwonus_pelamis | fish_fusiform |
| `labroides_bicolor` | 双色裂唇鱼 | Labroides bicolor | labroides_bicolor | fish_elongate |
| `labroides_dimidiatus` | 裂唇鱼 | Labroides dimidiatus | labroides_dimidiatus | fish_elongate |
| `labroides_pectoralis` | 胸斑裂唇鱼 | Labroides pectoralis | labroides_pectoralis | fish_elongate |
| `labroides_phthirophagus` | 食虫裂唇鱼 | Labroides phthirophagus | labroides_phthirophagus | fish_elongate |
| `labroides_rubrolabiatus` | 红唇裂唇鱼 | Labroides rubrolabiatus | labroides_rubrolabiatus | fish_elongate |
| `labropsis_micronesica` | 密克罗尼西亚褶唇鱼 | Labropsis micronesica | labropsis_micronesica | fish_fusiform |
| `lagocephalus_laevigatus` | 肥壮兔头鲀 | Lagocephalus laevigatus | lagocephalus_laevigatus | fish_puffer |
| `lampanyctus_crocodilus` | 鱼噩珍灯鱼 | Lampanyctus crocodilus | lampanyctus_crocodilus | fish_fusiform |
| `lampanyctus_niger` | 黑体珍灯鱼 | Lampanyctus niger | lampanyctus_niger | fish_fusiform |
| `lampanyctus_nobilis` | 有名珍灯鱼 | Lampanyctus nobilis | lampanyctus_nobilis | fish_fusiform |
| `lampanyctus_regalis` | 短鳍珍灯鱼 | Lampanyctus regalis | lampanyctus_regalis | fish_fusiform |
| `lampichthys_procerus` | 直角颊光鱼 | Lampichthys procerus | lampichthys_procerus | fish_fusiform |
| `lanternfish` | 斑点灯笼鱼 | Myctophum punctatum | lanternfish | fish_fusiform |
| `leafy_seadragon` | 叶海龙 | Phycodurus eques | leafy_seadragon | fish_seahorse |
| `leptoscarus_vaigiensis` | 纤鹦嘴鱼 | Leptoscarus vaigiensis | leptoscarus_vaigiensis | fish_fusiform |
| `limanda_aspera` | 糙黄盖鲽 | Limanda aspera | limanda_aspera | fish_disc |
| `lined_seahorse` | 线纹海马 | Hippocampus erectus | lined_seahorse | fish_seahorse |
| `lionfish` | 魔鬼蓑鲉 | Pterois volitans | lionfish | lionfish |
| `lobianchia_dofleini` | 道士叶灯鱼 | Lobianchia dofleini | lobianchia_dofleini | fish_fusiform |
| `lutjanus_apodus` | 八带笛鲷 | Lutjanus apodus | lutjanus_apodus | fish_fusiform |
| `lutjanus_aratus` | 似鲻笛鲷 | Lutjanus aratus | lutjanus_aratus | fish_fusiform |
| `lutjanus_argentimaculatus` | 紫红笛鲷 | Lutjanus argentimaculatus | lutjanus_argentimaculatus | fish_fusiform |
| `lutjanus_bohar` | 双斑笛鲷 | Lutjanus bohar | lutjanus_bohar | fish_fusiform |
| `lutjanus_boutton` | 蓝带笛鲷 | Lutjanus boutton | lutjanus_boutton | fish_fusiform |
| `lutjanus_carponotatus` | 纵带笛鲷 | Lutjanus carponotatus | lutjanus_carponotatus | fish_fusiform |
| `lutjanus_decussatus` | 交叉笛鲷 | Lutjanus decussatus | lutjanus_decussatus | fish_fusiform |
| `lutjanus_erythropterus` | 红鳍笛鲷 | Lutjanus erythropterus | lutjanus_erythropterus | fish_fusiform |
| `lutjanus_fulviflamma` | 火斑笛鲷 | Lutjanus fulviflamma | lutjanus_fulviflamma | fish_fusiform |
| `lutjanus_fulvus` | 黄鳍笛鲷 | Lutjanus fulvus | lutjanus_fulvus | fish_fusiform |
| `lutjanus_gibbus` | 隆背笛鲷 | Lutjanus gibbus | lutjanus_gibbus | fish_fusiform |
| `lutjanus_johnii` | 约翰笛鲷 | Lutjanus johnii | lutjanus_johnii | fish_fusiform |
| `lutjanus_kasmira` | 四线笛鲷 | Lutjanus kasmira | lutjanus_kasmira | fish_fusiform |
| `lutjanus_lemniscatus` | 褶尾笛鲷 | Lutjanus lemniscatus | lutjanus_lemniscatus | fish_fusiform |
| `lutjanus_rivulatus` | 海鸡母笛鲷 | Lutjanus rivulatus | lutjanus_rivulatus | fish_fusiform |
| `lutjanus_sebae` | 千年笛鲷 | Lutjanus sebae | lutjanus_sebae | fish_fusiform |
| `lutjanus_vitta` | 黑带笛鲷 | Lutjanus vitta | lutjanus_vitta | fish_fusiform |
| `luzonichthys_waitei` | 双鳍吕宋花鮨 | Luzonichthys waitei | luzonichthys_waitei | fish_lateral_compressed |
| `luzonichthys_whitleyi` | 惠氏吕宋花鮨 | Luzonichthys whitleyi | luzonichthys_whitleyi | fish_lateral_compressed |
| `macrodontogobius_wilburi` | 威氏壮牙鰕虎鱼 | Macrodontogobius wilburi | macrodontogobius_wilburi | fish_elongate |
| `mandarin_fish` | 花斑连鳍䲗 | Synchiropus splendidus | mandarin_fish | fish_fusiform |
| `melanocetus_johnsonii` | 约氏黑角鮟鱇 | Melanocetus johnsonii | melanocetus_johnsonii | fish_fusiform |
| `melichthys_indicus` | 印度角鳞鲀 | Melichthys indicus | melichthys_indicus | fish_lateral_compressed |
| `melichthys_niger` | 黑角鳞鲀 | Melichthys niger | melichthys_niger | fish_lateral_compressed |
| `melichthys_vidua` | 黑边角鳞鲀 | Melichthys vidua | melichthys_vidua | fish_lateral_compressed |
| `microspathodon_chrysurus` | 金色小叶齿鲷 | Microspathodon chrysurus | microspathodon_chrysurus | fish_lateral_compressed |
| `mirolabrichthys_evansi` | 黄尾拟花鮨 | Mirolabrichthys evansi | mirolabrichthys_evansi | fish_lateral_compressed |
| `mirolabrichthys_pascalus` | 叉尾异唇鱼 | Mirolabrichthys pascalus | mirolabrichthys_pascalus | fish_lateral_compressed |
| `mirolabrichthys_tuka` | 紫拟花鮨 | Mirolabrichthys tuka | mirolabrichthys_tuka | fish_lateral_compressed |
| `moorish_idol` | 镰鱼 | Zanclus cornutus | moorish_idol | fish_disc |
| `mudskipper` | 弹涂鱼 | Periophthalmus modestus | mudskipper | fish_elongate |
| `muraena_helena` | 地中海海鳝 | Muraena helena | muraena_helena | fish_eel |
| `muraena_lentiginosa` | 雀斑海鳝 | Muraena lentiginosa | muraena_lentiginosa | fish_eel |
| `myctophum_nitidulum` | 闪光灯笼鱼 | Myctophum nitidulum | myctophum_nitidulum | fish_fusiform |
| `myzopsetta_proboscidea` | 细鳞黄盖鲽 | Myzopsetta proboscidea | myzopsetta_proboscidea | fish_disc |
| `naso_annulatus` | 剑角鼻鱼 | Naso annulatus | naso_annulatus | fish_lateral_compressed |
| `naso_brachycentron` | 短棘鼻鱼 | Naso brachycentron | naso_brachycentron | fish_lateral_compressed |
| `naso_brevirostris` | 短吻鼻鱼 | Naso brevirostris | naso_brevirostris | fish_lateral_compressed |
| `naso_fageni` | 马面鼻鱼 | Naso fageni | naso_fageni | fish_lateral_compressed |
| `naso_hexacanthus` | 小齿双板盾尾鱼 | Naso hexacanthus | naso_hexacanthus | fish_lateral_compressed |
| `naso_lituratus` | 橙棘鼻鱼 | Naso lituratus | naso_lituratus | fish_lateral_compressed |
| `naso_minor` | 小鼻鱼 | Naso minor | naso_minor | fish_lateral_compressed |
| `naso_thynnoides` | 单板盾尾鱼 | Naso thynnoides | naso_thynnoides | fish_lateral_compressed |
| `naso_unicornis` | 单角鼻鱼 | Naso unicornis | naso_unicornis | fish_lateral_compressed |
| `naso_vlamingii` | 丝尾鼻鱼 | Naso vlamingii | naso_vlamingii | fish_lateral_compressed |
| `nemanthias_bartlettorum` | 香拟花鮨 | Nemanthias bartlettorum | nemanthias_bartlettorum | fish_lateral_compressed |
| `nemanthias_bicolor` | 双色奇唇鱼 | Nemanthias bicolor | nemanthias_bicolor | fish_lateral_compressed |
| `nemanthias_carberryi` | 卡氏丝鳍花鮨 | Nemanthias carberryi | nemanthias_carberryi | fish_lateral_compressed |
| `nemateleotris_decora` | 紫雷达鱼 | Nemateleotris decora | nemateleotris_decora | fish_elongate |
| `nemateleotris_magnifica` | 火焰虾虎鱼 | Nemateleotris magnifica | nemateleotris_magnifica | fish_elongate |
| `nicholsina_usta` | 尤斯尼氏鹦嘴鱼 | Nicholsina usta | nicholsina_usta | fish_fusiform |
| `ocean_sunfish` | 翻车鲀 | Mola mola | ocean_sunfish | fish_disc |
| `odonus_niger` | 黑牙鳞鲀 | Odonus niger | odonus_niger | fish_lateral_compressed |
| `orthopristis_rubra` | 红锯鳃石鲈 | Orthopristis rubra | orthopristis_rubra | fish_fusiform |
| `pacific_blackdragon` | 太平洋黑龙鱼 | Idiacanthus antrostomus | pacific_blackdragon | fish_eel |
| `pacific_viperfish` | 太平洋蝰鱼 | Chauliodus macouni | pacific_viperfish | fish_elongate |
| `parophrys_vetulus` | 侧枝鲽 | Parophrys vetulus | parophrys_vetulus | fish_disc |
| `parrotfish` | 青点鹦嘴鱼 | Scarus ghobban | parrotfish | fish_fusiform |
| `platichthys_flesus` | 川鲽 | Platichthys flesus | platichthys_flesus | fish_disc |
| `platycaranx_chrysophrys` | 清水魽仔 | Platycaranx chrysophrys | platycaranx_chrysophrys | fish_fusiform |
| `plectorhinchus_chaetodonoides` | 蝴蝶胡椒鲷 | Plectorhinchus chaetodonoides | plectorhinchus_chaetodonoides | fish_fusiform |
| `plectorhinchus_picus` | 多点胡椒鲷 | Plectorhinchus picus | plectorhinchus_picus | fish_fusiform |
| `plectorhinchus_polytaenia` | 多带胡椒鲷 | Plectorhinchus polytaenia | plectorhinchus_polytaenia | fish_fusiform |
| `plectorhinchus_vittatus` | 条纹胡椒鲷 | Plectorhinchus vittatus | plectorhinchus_vittatus | fish_fusiform |
| `plectranthias_fourmanoiri` | 福氏棘花鮨 | Plectranthias fourmanoiri | plectranthias_fourmanoiri | fish_lateral_compressed |
| `plectranthias_japonicus` | 日本棘花鮨 | Plectranthias japonicus | plectranthias_japonicus | fish_lateral_compressed |
| `plectranthias_nanus` | 短棘花鮨 | Plectranthias nanus | plectranthias_nanus | fish_lateral_compressed |
| `plectropomus_leopardus` | 豹纹鳃棘鲈 | Plectropomus leopardus | plectropomus_leopardus | fish_fusiform |
| `pleuronectes_platessa` | 欧洲鲽 | Pleuronectes platessa | pleuronectes_platessa | fish_disc |
| `pleuronectes_quadrituberculatus` | 帕氏鲽 | Pleuronectes quadrituberculatus | pleuronectes_quadrituberculatus | fish_disc |
| `pomacanthus_annularis` | 环纹刺盖鱼 | Pomacanthus annularis | pomacanthus_annularis | fish_disc |
| `pomacanthus_arcuatus` | 灰神仙鱼 | Pomacanthus arcuatus | pomacanthus_arcuatus | fish_disc |
| `pomacanthus_asfur` | 阿拉伯刺盖鱼 | Pomacanthus asfur | pomacanthus_asfur | fish_disc |
| `pomacanthus_chrysurus` | 黄尾刺盖鱼 | Pomacanthus chrysurus | pomacanthus_chrysurus | fish_disc |
| `pomacanthus_maculosus` | 条纹刺盖鱼 | Pomacanthus maculosus | pomacanthus_maculosus | fish_disc |
| `pomacanthus_navarchus` | 蓝额刺盖鱼 | Pomacanthus navarchus | pomacanthus_navarchus | fish_disc |
| `pomacanthus_semicirculatus` | 半环刺盖鱼 | Pomacanthus semicirculatus | pomacanthus_semicirculatus | fish_disc |
| `pomacanthus_sexstriatus` | 六带刺盖鱼 | Pomacanthus sexstriatus | pomacanthus_sexstriatus | fish_disc |
| `pomacanthus_xanthometopon` | 蓝面刺盖鱼 | Pomacanthus xanthometopon | pomacanthus_xanthometopon | fish_disc |
| `pomacanthus_zonipectus` | 胸带刺盖鱼 | Pomacanthus zonipectus | pomacanthus_zonipectus | fish_disc |
| `pomatoschistus_minutus` | 小长臀鰕虎鱼 | Pomatoschistus minutus | pomatoschistus_minutus | fish_elongate |
| `pontinus_kuhlii` | 古氏海鲉 | Pontinus kuhlii | pontinus_kuhlii | fish_fusiform |
| `pontinus_longispinis` | 长棘海鲉 | Pontinus longispinis | pontinus_longispinis | fish_fusiform |
| `priolepis_hipoliti` | 希氏锯鳞鰕虎鱼 | Priolepis hipoliti | priolepis_hipoliti | fish_elongate |
| `prognathodes_aculeatus` | 长吻前颌蝴蝶鱼 | Prognathodes aculeatus | prognathodes_aculeatus | fish_disc |
| `prognathodes_dichrous` | 双色前颌蝴蝶鱼 | Prognathodes dichrous | prognathodes_dichrous | fish_disc |
| `pseudanthias_cooperi` | 库伯氏花鲈 | Pseudanthias cooperi | pseudanthias_cooperi | fish_lateral_compressed |
| `pseudanthias_pleurotaenia` | 方斑拟花鮨 | Pseudanthias pleurotaenia | pseudanthias_pleurotaenia | fish_lateral_compressed |
| `pseudanthias_squamipinnis` | 丝鳍拟花鮨 | Pseudanthias squamipinnis | pseudanthias_squamipinnis | fish_lateral_compressed |
| `pseudobalistes_flavimarginatus` | 黄缘拟板机鲀 | Pseudobalistes flavimarginatus | pseudobalistes_flavimarginatus | fish_lateral_compressed |
| `pseudobalistes_naufragium` | 副鳞鲀 | Pseudobalistes naufragium | pseudobalistes_naufragium | fish_lateral_compressed |
| `pseudocheilinus_hexataenia` | 六线拟唇鱼 | Pseudocheilinus hexataenia | pseudocheilinus_hexataenia | fish_fusiform |
| `pseudocheilinus_ocellatus` | 眼斑拟唇鱼 | Pseudocheilinus ocellatus | pseudocheilinus_ocellatus | fish_fusiform |
| `pterois_antennata` | 触角蓑鲉 | Pterois antennata | pterois_antennata | fish_fusiform |
| `pterois_lunulata` | 环纹蓑鲉 | Pterois lunulata | pterois_lunulata | fish_fusiform |
| `pterois_radiata` | 辐纹蓑鲉 | Pterois radiata | pterois_radiata | fish_fusiform |
| `pterois_sphex` | 蜂蓑鲉 | Pterois sphex | pterois_sphex | fish_fusiform |
| `pufferfish` | 黑斑叉鼻鲀 | Arothron nigropunctatus | fish_puffer | fish_puffer |
| `pygoplites_diacanthus` | 锦纹棘蝶鱼 | Pygoplites diacanthus | pygoplites_diacanthus | fish_disc |
| `pyronotanthias_lori` | 洛氏奇唇鱼 | Pyronotanthias lori | pyronotanthias_lori | fish_lateral_compressed |
| `queen_angelfish` | 女王神仙鱼 | Holacanthus ciliaris | queen_angelfish | fish_lateral_compressed |
| `rastrelliger_faughni` | 富氏金带花鲭 | Rastrelliger faughni | rastrelliger_faughni | fish_fusiform |
| `red_seabream` | 真鲷 | Pagrus major | red_seabream | fish_fusiform |
| `reinhardtius_hippoglossoides` | 马舌鲽 | Reinhardtius hippoglossoides | reinhardtius_hippoglossoides | fish_disc |
| `rhinecanthus_aculeatus` | 斜带吻棘鲀 | Rhinecanthus aculeatus | rhinecanthus_aculeatus | fish_lateral_compressed |
| `rhinecanthus_rectangulus` | 矩斑吻棘鲀 | Rhinecanthus rectangulus | rhinecanthus_rectangulus | fish_lateral_compressed |
| `rhinecanthus_verrucosus` | 毒吻棘鲀 | Rhinecanthus verrucosus | rhinecanthus_verrucosus | fish_lateral_compressed |
| `sailfish` | 东方旗鱼 | Istiophorus platypterus | sailfish | sailfish |
| `sarda_chiliensis` | 智利狐鲣 | Sarda chiliensis | sarda_chiliensis | fish_fusiform |
| `sarda_orientalis` | 东方狐鲣 | Sarda orientalis | sarda_orientalis | fish_fusiform |
| `sardina_pilchardus` | 欧洲沙丁鱼 | Sardina pilchardus | sardina_pilchardus | fish_fusiform |
| `sardine` | 南美沙丁鱼 | Sardinops sagax | fish_fusiform | fish_fusiform |
| `scarus_altipinnis` | 高翅鹦嘴鱼 | Scarus altipinnis | scarus_altipinnis | fish_fusiform |
| `scarus_chameleon` | 蓝臀鹦嘴鱼 | Scarus chameleon | scarus_chameleon | fish_fusiform |
| `scarus_coelestinus` | 紫鹦嘴鱼 | Scarus coelestinus | scarus_coelestinus | fish_fusiform |
| `scarus_coeruleus` | 蓝鹦嘴鱼 | Scarus coeruleus | scarus_coeruleus | fish_fusiform |
| `scarus_dimidiatus` | 弧带鹦嘴鱼 | Scarus dimidiatus | scarus_dimidiatus | fish_fusiform |
| `scarus_festivus` | 新月鹦嘴鱼 | Scarus festivus | scarus_festivus | fish_fusiform |
| `scarus_forsteni` | 福氏鹦哥鱼 | Scarus forsteni | scarus_forsteni | fish_fusiform |
| `scarus_frenatus` | 颊带鹦嘴鱼 | Scarus frenatus | scarus_frenatus | fish_fusiform |
| `scarus_globiceps` | 侧带鹦嘴鱼 | Scarus globiceps | scarus_globiceps | fish_fusiform |
| `scarus_iseri` | 伊氏鹦嘴鱼 | Scarus iseri | scarus_iseri | fish_fusiform |
| `scarus_psittacus` | 鹦鹉鹦嘴鱼 | Scarus psittacus | scarus_psittacus | fish_fusiform |
| `scarus_rubroviolaceus` | 红紫鹦嘴鱼 | Scarus rubroviolaceus | scarus_rubroviolaceus | fish_fusiform |
| `scarus_vetula` | 女王鹦嘴鱼 | Scarus vetula | scarus_vetula | fish_fusiform |
| `scomberomorus_cavalla` | 大耳马鲛 | Scomberomorus cavalla | scomberomorus_cavalla | fish_fusiform |
| `scomberomorus_commerson` | 康氏马鲛 | Scomberomorus commerson | scomberomorus_commerson | fish_fusiform |
| `scomberomorus_queenslandicus` | 昆士兰马鲛 | Scomberomorus queenslandicus | scomberomorus_queenslandicus | fish_fusiform |
| `scomberomorus_regalis` | 条斑马鲛 | Scomberomorus regalis | scomberomorus_regalis | fish_fusiform |
| `scomberomorus_sierra` | 东太平洋马鲛 | Scomberomorus sierra | scomberomorus_sierra | fish_fusiform |
| `scomberomorus_tritor` | 西非马鲛 | Scomberomorus tritor | scomberomorus_tritor | fish_fusiform |
| `scomber_australasicus` | 澳洲鲐 | Scomber australasicus | scomber_australasicus | fish_fusiform |
| `scomber_japonicus` | 日本鲭 | Scomber japonicus | scomber_japonicus | fish_fusiform |
| `scomber_scombrus` | 大西洋鲭 | Scomber scombrus | scomber_scombrus | fish_fusiform |
| `scorpaena_brasiliensis` | 巴西鲉 | Scorpaena brasiliensis | scorpaena_brasiliensis | fish_fusiform |
| `scorpaena_elongata` | 长身鲉 | Scorpaena elongata | scorpaena_elongata | fish_fusiform |
| `scorpaena_plumieri` | 普氏鲉 | Scorpaena plumieri | scorpaena_plumieri | fish_fusiform |
| `scorpaena_porcus` | 黑鲉 | Scorpaena porcus | scorpaena_porcus | fish_fusiform |
| `scorpaena_scrofa` | 红鲉 | Scorpaena scrofa | scorpaena_scrofa | fish_fusiform |
| `scorpaenopsis_brevifrons` | 大口拟鲉 | Scorpaenopsis brevifrons | scorpaenopsis_brevifrons | fish_fusiform |
| `scorpaenopsis_macrochir` | 大手拟鲉 | Scorpaenopsis macrochir | scorpaenopsis_macrochir | fish_fusiform |
| `seahorse` | 吻海马 | Hippocampus reidi | fish_seahorse | fish_seahorse |
| `sebastapistes_coniorta` | 锥鳞头鲉 | Sebastapistes coniorta | sebastapistes_coniorta | fish_fusiform |
| `sebastes_miniatus` | 朱红平鲉 | Sebastes miniatus | sebastes_miniatus | fish_fusiform |
| `sebastes_mystinus` | 蓝平鲉 | Sebastes mystinus | sebastes_mystinus | fish_fusiform |
| `sebastes_norvegicus` | 海平鲉 | Sebastes norvegicus | sebastes_norvegicus | fish_fusiform |
| `sebastes_pinniger` | 橙色平鲉 | Sebastes pinniger | sebastes_pinniger | fish_fusiform |
| `sebastolobus_macrochir` | 大翅鮶鲉 | Sebastolobus macrochir | sebastolobus_macrochir | fish_fusiform |
| `selaroides_leptolepis` | 金带细鲹 | Selaroides leptolepis | selaroides_leptolepis | fish_fusiform |
| `selene_peruviana` | 太平洋月鲹 | Selene peruviana | selene_peruviana | fish_fusiform |
| `selene_vomer` | 大西洋月鲹 | Selene vomer | selene_vomer | fish_disc |
| `seriola_dumerili` | 高体鰤 | Seriola dumerili | seriola_dumerili | fish_fusiform |
| `seriola_lalandi` | 黄尾鰤 | Seriola lalandi | seriola_lalandi | fish_fusiform |
| `seriola_quinqueradiata` | 日本鰤 | Seriola quinqueradiata | seriola_quinqueradiata | fish_fusiform |
| `seriola_rivoliana` | 新西兰鰤 | Seriola rivoliana | seriola_rivoliana | fish_fusiform |
| `solea_solea` | 欧洲鳎 | Solea solea | solea_solea | fish_disc |
| `sphoeroides_annulatus` | 黑点圆鲀 | Sphoeroides annulatus | sphoeroides_annulatus | fish_puffer |
| `sphoeroides_maculatus` | 斑点圆鲀 | Sphoeroides maculatus | sphoeroides_maculatus | fish_puffer |
| `sphoeroides_spengleri` | 带尾圆鲀 | Sphoeroides spengleri | sphoeroides_spengleri | fish_puffer |
| `sphyraena_afra` | 横纹魣 | Sphyraena afra | sphyraena_afra | fish_elongate |
| `sphyraena_barracuda` | 大魣 | Sphyraena barracuda | sphyraena_barracuda | fish_elongate |
| `sphyraena_chrysotaenia` | 黄纹魣 | Sphyraena chrysotaenia | sphyraena_chrysotaenia | fish_elongate |
| `sphyraena_ensis` | 剑形魣 | Sphyraena ensis | sphyraena_ensis | fish_elongate |
| `sphyraena_flavicauda` | 黄尾金梭鱼 | Sphyraena flavicauda | sphyraena_flavicauda | fish_elongate |
| `sphyraena_forsteri` | 大眼金梭鱼 | Sphyraena forsteri | sphyraena_forsteri | fish_elongate |
| `sphyraena_guachancho` | 黄条魣 | Sphyraena guachancho | sphyraena_guachancho | fish_elongate |
| `sphyraena_helleri` | 黄带魣 | Sphyraena helleri | sphyraena_helleri | fish_elongate |
| `sphyraena_putnamae` | 布氏金梭鱼 | Sphyraena putnamae | sphyraena_putnamae | fish_elongate |
| `sphyraena_qenie` | 暗鳍金梭鱼 | Sphyraena qenie | sphyraena_qenie | fish_elongate |
| `sphyraena_sphyraena` | 斯佩魣 | Sphyraena sphyraena | sphyraena_sphyraena | fish_elongate |
| `sphyraena_viridensis` | 黄口魣 | Sphyraena viridensis | sphyraena_viridensis | fish_elongate |
| `sphyraena_waitii` | 韦氏魣 | Sphyraena waitii | sphyraena_waitii | fish_elongate |
| `sprattus_sprattus` | 黍鲱 | Sprattus sprattus | sprattus_sprattus | fish_fusiform |
| `stegastes_acapulcoensis` | 墨西哥眶锯崔鲷 | Stegastes acapulcoensis | stegastes_acapulcoensis | fish_lateral_compressed |
| `stegastes_nigricans` | 黑眶锯雀鲷 | Stegastes nigricans | stegastes_nigricans | fish_lateral_compressed |
| `sufflamen_bursa` | 颈带多棘鳞鲀 | Sufflamen bursa | sufflamen_bursa | fish_lateral_compressed |
| `sufflamen_chrysopterum` | 金鳍鼓气鳞鲀 | Sufflamen chrysopterum | sufflamen_chrysopterum | fish_lateral_compressed |
| `sufflamen_fraenatum` | 黄纹鼓气鳞鲀 | Sufflamen fraenatum | sufflamen_fraenatum | fish_lateral_compressed |
| `sufflamen_verres` | 真多棘鳞鲀 | Sufflamen verres | sufflamen_verres | fish_lateral_compressed |
| `swordfish` | 剑鱼 | Xiphias gladius | swordfish | swordfish |
| `synchiropus_picturatus` | 圆斑青蛙鱼 | Synchiropus picturatus | synchiropus_picturatus | fish_elongate |
| `syngnathus_acus` | 针海龙 | Syngnathus acus | syngnathus_acus | fish_elongate |
| `syngnathus_typhle` | 宽吻海龙 | Syngnathus typhle | syngnathus_typhle | fish_elongate |
| `taenianotus_triacanthus` | 三棘高身鲉 | Taenianotus triacanthus | taenianotus_triacanthus | fish_fusiform |
| `thalassoma_hardwicke` | 哈氏锦鱼 | Thalassoma hardwicke | thalassoma_hardwicke | fish_fusiform |
| `thalassoma_lunare` | 新月锦鱼 | Thalassoma lunare | thalassoma_lunare | fish_fusiform |
| `thalassoma_lutescens` | 黄锦鱼 | Thalassoma lutescens | thalassoma_lutescens | fish_fusiform |
| `thunnus_alalunga` | 长鳍金枪鱼 | Thunnus alalunga | thunnus_alalunga | fish_fusiform |
| `thunnus_albacares` | 黄鳍金枪鱼 | Thunnus albacares | thunnus_albacares | fish_fusiform |
| `thunnus_atlanticus` | 黑鳍金枪鱼 | Thunnus atlanticus | thunnus_atlanticus | fish_fusiform |
| `thunnus_maccoyii` | 南方蓝鳍金枪鱼 | Thunnus maccoyii | thunnus_maccoyii | fish_fusiform |
| `thunnus_obesus` | 大眼金枪鱼 | Thunnus obesus | thunnus_obesus | fish_fusiform |
| `thunnus_orientalis` | 太平洋蓝鳍金枪鱼 | Thunnus orientalis | thunnus_orientalis | fish_fusiform |
| `trachurus_japonicus` | 日本竹筴鱼 | Trachurus japonicus | trachurus_japonicus | fish_fusiform |
| `trachyrhamphus_bicoarctatus` | 短尾粗吻海龙 | Trachyrhamphus bicoarctatus | trachyrhamphus_bicoarctatus | fish_elongate |
| `turrum_coeruleopinnatum` | 广裸若鲹 | Turrum coeruleopinnatum | turrum_coeruleopinnatum | fish_fusiform |
| `turrum_gymnostethus` | 裸胸若鲹 | Turrum gymnostethus | turrum_gymnostethus | fish_fusiform |
| `valenciennea_helsdingenii` | 双带凡塘鳢 | Valenciennea helsdingenii | valenciennea_helsdingenii | fish_elongate |
| `valenciennea_puellaris` | 橙点凡塘鳢 | Valenciennea puellaris | valenciennea_puellaris | fish_elongate |
| `valenciennea_strigata` | 蓝带凡塘鳢 | Valenciennea strigata | valenciennea_strigata | fish_elongate |
| `weedy_seadragon` | 草海龙 | Phyllopteryx taeniolatus | weedy_seadragon | fish_elongate |
| `yellow_boxfish` | 黄箱鲀 | Ostracion cubicum | yellow_boxfish | fish_box |
| `yellow_tang` | 黄高鳍刺尾鱼 | Zebrasoma flavescens | fish_disc | fish_disc |
| `zebrasoma_desjardinii` | 德氏高鳍刺尾鱼 | Zebrasoma desjardinii | zebrasoma_desjardinii | fish_lateral_compressed |
| `zebrasoma_scopas` | 褐高鳍刺尾鱼 | Zebrasoma scopas | zebrasoma_scopas | fish_lateral_compressed |
| `zebrasoma_velifer` | 帆鳍刺尾鱼 | Zebrasoma velifer | zebrasoma_velifer | fish_lateral_compressed |
| `zebrasoma_xanthurum` | 紫高鳍刺尾鱼 | Zebrasoma xanthurum | zebrasoma_xanthurum | fish_lateral_compressed |

## B. 软骨鱼 (chondrichthyes) — 68

| id | name_zh | name_latin | base_mesh | body_plan |
|---|---|---|---|---|
| `aetobatus_narinari` | 白点鹰魟 | Aetobatus narinari | aetobatus_narinari | manta_ray |
| `alopias_pelagicus` | 浅海长尾鲨 | Alopias pelagicus | alopias_pelagicus | shark |
| `alopias_vulpinus` | 狐鲨 | Alopias vulpinus | alopias_vulpinus | shark |
| `bathytoshia_brevicaudata` | 尤氏魟 | Bathytoshia brevicaudata | bathytoshia_brevicaudata | ray |
| `bathytoshia_centroura` | 粗尾魟 | Bathytoshia centroura | bathytoshia_centroura | ray |
| `bathytoshia_lata` | 棘尾魟 | Bathytoshia lata | bathytoshia_lata | ray |
| `blacktip_reef_shark` | 乌翅真鲨 | Carcharhinus melanopterus | shark | shark |
| `blue_shark` | 大青鲨 | Prionace glauca | blue_shark | shark |
| `blue_spotted_stingray` | 蓝斑条尾魟 | Taeniura lymma | ray | ray |
| `brevitrygon_walga` | 沃尔窄尾魟 | Brevitrygon walga | brevitrygon_walga | ray |
| `carcharhinus_albimarginatus` | 白边鳍白眼鲛 | Carcharhinus albimarginatus | carcharhinus_albimarginatus | shark |
| `carcharhinus_altimus` | 大鼻白眼鲛 | Carcharhinus altimus | carcharhinus_altimus | shark |
| `carcharhinus_amblyrhynchos` | 灰礁鲨 | Carcharhinus amblyrhynchos | carcharhinus_amblyrhynchos | shark |
| `carcharhinus_brevipinna` | 蔷薇白眼鲛 | Carcharhinus brevipinna | carcharhinus_brevipinna | shark |
| `carcharhinus_falciformis` | 丝鲨 | Carcharhinus falciformis | carcharhinus_falciformis | shark |
| `carcharhinus_galapagensis` | 直翅真鲨 | Carcharhinus galapagensis | carcharhinus_galapagensis | shark |
| `carcharhinus_leucas` | 公牛鲨 | Carcharhinus leucas | carcharhinus_leucas | shark |
| `carcharhinus_limbatus` | 黑边鳍真鲨 | Carcharhinus limbatus | carcharhinus_limbatus | shark |
| `carcharhinus_longimanus` | 长鳍真鲨 | Carcharhinus longimanus | carcharhinus_longimanus | shark |
| `carcharhinus_obscurus` | 灰真鲨 | Carcharhinus obscurus | carcharhinus_obscurus | shark |
| `carcharhinus_plumbeus` | 铅灰真鲨 | Carcharhinus plumbeus | carcharhinus_plumbeus | shark |
| `carcharhinus_signatus` | 美洲基齿鲨 | Carcharhinus signatus | carcharhinus_signatus | shark |
| `carcharhinus_sorrah` | 色拉白眼鲛 | Carcharhinus sorrah | carcharhinus_sorrah | shark |
| `carcharodon_carcharias` | 大白鲨 | Carcharodon carcharias | carcharodon_carcharias | shark |
| `chiloscyllium_plagiosum` | 条纹斑竹鲨 | Chiloscyllium plagiosum | chiloscyllium_plagiosum | shark |
| `chiloscyllium_punctatum` | 褐带竹鲨 | Chiloscyllium punctatum | chiloscyllium_punctatum | shark |
| `dasyatis_brevis` | 鞭尾魟 | Dasyatis brevis | dasyatis_brevis | ray |
| `dasyatis_pastinaca` | 普通魟 | Dasyatis pastinaca | dasyatis_pastinaca | ray |
| `electric_ray` | 云纹电鳐 | Torpedo marmorata | electric_ray | ray |
| `fontitrygon_geijskesi` | 吉氏魟 | Fontitrygon geijskesi | fontitrygon_geijskesi | ray |
| `fontitrygon_margarita` | 珠粒魟 | Fontitrygon margarita | fontitrygon_margarita | ray |
| `galeocerdo_cuvier` | 鼬鲨 | Galeocerdo cuvier | galeocerdo_cuvier | shark |
| `galeorhinus_galeus` | 澳洲翅鲨 | Galeorhinus galeus | galeorhinus_galeus | shark |
| `ginglymostoma_cirratum` | 铰口鲨 | Ginglymostoma cirratum | ginglymostoma_cirratum | shark |
| `hammerhead_shark` | 无沟双髻鲨 | Sphyrna mokarran | hammerhead | hammerhead |
| `hemitrygon_bennettii` | 笨氏土魟 | Hemitrygon bennettii | hemitrygon_bennettii | ray |
| `hypanus_guttatus` | 长吻魟 | Hypanus guttatus | hypanus_guttatus | ray |
| `isurus_oxyrinchus` | 尖吻鲭鲨 | Isurus oxyrinchus | isurus_oxyrinchus | shark |
| `lamna_ditropis` | 太平洋鼠鲨 | Lamna ditropis | lamna_ditropis | shark |
| `lamna_nasus` | 鼠鲨 | Lamna nasus | lamna_nasus | shark |
| `leopard_shark` | 豹纹三齿鲨 | Triakis semifasciata | leopard_shark | shark |
| `manta_ray` | 双吻前口蝠鲼 | Mobula birostris | manta_ray | manta_ray |
| `mobula_alfredi` | 礁蝠鲼 | Mobula alfredi | mobula_alfredi | manta_ray |
| `mobula_mobular` | 魔鬼蝠鲼 | Mobula mobular | mobula_mobular | manta_ray |
| `mustelus_canis` | 美星鲨 | Mustelus canis | mustelus_canis | shark |
| `mustelus_fasciatus` | 横带星鲨 | Mustelus fasciatus | mustelus_fasciatus | shark |
| `mustelus_higmani` | 小眼星鲨 | Mustelus higmani | mustelus_higmani | shark |
| `mustelus_lenticulatus` | 新西兰星鲨 | Mustelus lenticulatus | mustelus_lenticulatus | shark |
| `mustelus_norrisi` | 诺氏星鲨 | Mustelus norrisi | mustelus_norrisi | shark |
| `negaprion_acutidens` | 昆士兰柠檬鲨 | Negaprion acutidens | negaprion_acutidens | shark |
| `negaprion_brevirostris` | 柠檬鲨 | Negaprion brevirostris | negaprion_brevirostris | shark |
| `neotrygon_kuhlii` | 古氏新魟 | Neotrygon kuhlii | neotrygon_kuhlii | ray |
| `neotrygon_leylandi` | 莱氏魟 | Neotrygon leylandi | neotrygon_leylandi | ray |
| `pateobatis_fai` | 费氏窄尾魟 | Pateobatis fai | pateobatis_fai | ray |
| `pteroplatytrygon_violacea` | 吉勒氏魟 | Pteroplatytrygon violacea | pteroplatytrygon_violacea | ray |
| `rhinoptera_bonasus` | 牛鼻鲼 | Rhinoptera bonasus | rhinoptera_bonasus | manta_ray |
| `rhizoprionodon_terraenovae` | 大西洋斜锯牙鲨 | Rhizoprionodon terraenovae | rhizoprionodon_terraenovae | shark |
| `scoliodon_laticaudus` | 宽尾斜齿鲨 | Scoliodon laticaudus | scoliodon_laticaudus | shark |
| `southern_stingray` | 美洲南方魟 | Hypanus americanus | southern_stingray | ray |
| `sphyrna_lewini` | 路氏双髻鲨 | Sphyrna lewini | sphyrna_lewini | hammerhead |
| `sphyrna_tiburo` | 窄头双髻鲨 | Sphyrna tiburo | sphyrna_tiburo | hammerhead |
| `sphyrna_zygaena` | 锤头双髻鲨 | Sphyrna zygaena | sphyrna_zygaena | hammerhead |
| `squalus_acanthias` | 白斑角鲨 | Squalus acanthias | squalus_acanthias | shark |
| `stegostoma_tigrinum` | 豹纹鲨 | Stegostoma tigrinum | stegostoma_tigrinum | shark |
| `taeniurops_meyeni` | 迈氏条尾魟 | Taeniurops meyeni | taeniurops_meyeni | ray |
| `urogymnus_granulatus` | 粒突魟 | Urogymnus granulatus | urogymnus_granulatus | ray |
| `whale_shark` | 鲸鲨 | Rhincodon typus | whale_shark | shark |
| `whitetip_reef_shark` | 灰三齿鲨 | Triaenodon obesus | whitetip_reef_shark | shark |

## C. 海洋哺乳 (mammalia) — 34

| id | name_zh | name_latin | base_mesh | body_plan |
|---|---|---|---|---|
| `balaena_mysticetus` | 弓头鲸 | Balaena mysticetus | balaena_mysticetus | whale |
| `balaenoptera_acutorostrata` | 小须鲸 | Balaenoptera acutorostrata | balaenoptera_acutorostrata | whale |
| `balaenoptera_bonaerensis` | 南极小须鲸 | Balaenoptera bonaerensis | balaenoptera_bonaerensis | whale |
| `balaenoptera_borealis` | 塞鲸 | Balaenoptera borealis | balaenoptera_borealis | whale |
| `balaenoptera_physalus` | 长须鲸 | Balaenoptera physalus | balaenoptera_physalus | whale |
| `blue_whale` | 蓝鲸 | Balaenoptera musculus | whale | whale |
| `bottlenose_dolphin` | 宽吻海豚 | Tursiops truncatus | dolphin | dolphin |
| `california_sea_lion` | 加州海狮 | Zalophus californianus | california_sea_lion | pinniped |
| `delphinapterus_leucas` | 白鲸 | Delphinapterus leucas | delphinapterus_leucas | dolphin |
| `delphinus_delphis` | 真海豚 | Delphinus delphis | delphinus_delphis | dolphin |
| `dugong` | 儒艮 | Dugong dugon | dugong | whale |
| `eschrichtius_robustus` | 灰鲸 | Eschrichtius robustus | eschrichtius_robustus | whale |
| `eubalaena_australis` | 南露脊鲸 | Eubalaena australis | eubalaena_australis | whale |
| `eubalaena_glacialis` | 北大西洋露脊鲸 | Eubalaena glacialis | eubalaena_glacialis | whale |
| `globicephala_melas` | 长肢领航鲸 | Globicephala melas | globicephala_melas | dolphin |
| `grampus_griseus` | 里氏海豚 | Grampus griseus | grampus_griseus | dolphin |
| `halichoerus_grypus` | 灰海豹 | Halichoerus grypus | halichoerus_grypus | pinniped |
| `harbor_seal` | 港海豹 | Phoca vitulina | pinniped | pinniped |
| `humpback_whale` | 座头鲸 | Megaptera novaeangliae | humpback_whale | whale |
| `hydrurga_leptonyx` | 豹海豹 | Hydrurga leptonyx | hydrurga_leptonyx | pinniped |
| `lagenodelphis_hosei` | 沙捞月海豚 | Lagenodelphis hosei | lagenodelphis_hosei | dolphin |
| `leptonychotes_weddellii` | 威德尔海豹 | Leptonychotes weddellii | leptonychotes_weddellii | pinniped |
| `mirounga_leonina` | 南象海豹 | Mirounga leonina | mirounga_leonina | pinniped |
| `orca` | 虎鲸 | Orcinus orca | orca | orca |
| `phocoena_phocoena` | 港湾鼠海豚 | Phocoena phocoena | phocoena_phocoena | dolphin |
| `phocoena_sinus` | 小头鼠海豚 | Phocoena sinus | phocoena_sinus | dolphin |
| `sperm_whale` | 抹香鲸 | Physeter macrocephalus | sperm_whale | whale |
| `stenella_attenuata` | 热带斑海豚 | Stenella attenuata | stenella_attenuata | dolphin |
| `stenella_clymene` | 短吻飞旋原海豚 | Stenella clymene | stenella_clymene | dolphin |
| `stenella_coeruleoalba` | 条纹海豚 | Stenella coeruleoalba | stenella_coeruleoalba | dolphin |
| `stenella_frontalis` | 花斑原海豚 | Stenella frontalis | stenella_frontalis | dolphin |
| `stenella_longirostris` | 飞旋海豚 | Stenella longirostris | stenella_longirostris | dolphin |
| `steno_bredanensis` | 糙齿长吻原海豚 | Steno bredanensis | steno_bredanensis | dolphin |
| `tursiops_aduncus` | 印度太平洋瓶鼻海豚 | Tursiops aduncus | tursiops_aduncus | dolphin |

## D. 头足类 (cephalopoda) — 60

| id | name_zh | name_latin | base_mesh | body_plan |
|---|---|---|---|---|
| `acanthosepion_pharaonis` | 虎斑乌贼 | Acanthosepion pharaonis | acanthosepion_pharaonis | squid_cuttlefish |
| `alloteuthis_africana` | 非洲异枪乌贼 | Alloteuthis africana | alloteuthis_africana | squid_cuttlefish |
| `alloteuthis_media` | 中型异枪乌贼 | Alloteuthis media | alloteuthis_media | squid_cuttlefish |
| `alloteuthis_subulata` | 欧洲异枪乌贼 | Alloteuthis subulata | alloteuthis_subulata | squid_cuttlefish |
| `amphioctopus_fangsiao` | 短蛸 | Amphioctopus fangsiao | amphioctopus_fangsiao | octopus |
| `amphioctopus_marginatus` | 椰子章鱼 | Amphioctopus marginatus | amphioctopus_marginatus | octopus |
| `ascarosepion_latimanus` | 宽腕乌贼 | Ascarosepion latimanus | ascarosepion_latimanus | squid_cuttlefish |
| `aurosepina_arabica` | 阿拉伯乌贼 | Aurosepina arabica | aurosepina_arabica | squid_cuttlefish |
| `blue_ringed_octopus` | 蓝环章鱼 | Hapalochlaena lunulata | blue_ringed_octopus | octopus |
| `cistopus_indicus` | 老妇蛸 | Cistopus indicus | cistopus_indicus | octopus |
| `common_octopus` | 普通章鱼 | Octopus vulgaris | octopus | octopus |
| `cuttlefish` | 金乌贼 | Sepia esculenta | cuttlefish | squid_cuttlefish |
| `doratosepion_kobiense` | 神户乌贼 | Doratosepion kobiense | doratosepion_kobiense | squid_cuttlefish |
| `doryteuthis_pealeii` | 长鳍近海枪乌贼 | Doryteuthis pealeii | doryteuthis_pealeii | squid_cuttlefish |
| `doryteuthis_pleii` | 细柔枪乌贼 | Doryteuthis pleii | doryteuthis_pleii | squid_cuttlefish |
| `dosidicus_gigas` | 美洲大赤鱿 | Dosidicus gigas | dosidicus_gigas | squid_cuttlefish |
| `enteroctopus_dofleini` | 北太平洋巨型章鱼 | Enteroctopus dofleini | enteroctopus_dofleini | octopus |
| `giant_squid` | 大王乌贼 | Architeuthis dux | giant_squid | squid_cuttlefish |
| `hapalochlaena_maculosa` | 南方蓝环章鱼 | Hapalochlaena maculosa | hapalochlaena_maculosa | octopus |
| `heterololigo_bleekeri` | 长枪乌贼 | Heterololigo bleekeri | heterololigo_bleekeri | squid_cuttlefish |
| `hyaloteuthis_pelagica` | 深海玻璃乌贼 | Hyaloteuthis pelagica | hyaloteuthis_pelagica | squid_cuttlefish |
| `loligo_vulgaris` | 欧洲枪乌贼 | Loligo vulgaris | loligo_vulgaris | squid_cuttlefish |
| `loliolus_japonica` | 日本枪乌贼 | Loliolus japonica | loliolus_japonica | squid_cuttlefish |
| `lolliguncula_brevis` | 短体壳乌贼 | Lolliguncula brevis | lolliguncula_brevis | squid_cuttlefish |
| `lolliguncula_panamensis` | 巴拿马壳乌贼 | Lolliguncula panamensis | lolliguncula_panamensis | squid_cuttlefish |
| `macrotritopus_defilippi` | 大臂蛸 | Macrotritopus defilippi | macrotritopus_defilippi | octopus |
| `nautilus` | 鹦鹉螺 | Nautilus pompilius | nautilus | nautilus |
| `nototodarus_gouldi` | 高氏柔鱼 | Nototodarus gouldi | nototodarus_gouldi | squid_cuttlefish |
| `nototodarus_hawaiiensis` | 夏威夷双柔鱼 | Nototodarus hawaiiensis | nototodarus_hawaiiensis | squid_cuttlefish |
| `octopus_bimaculatus` | 双斑蛸 | Octopus bimaculatus | octopus_bimaculatus | octopus |
| `octopus_bimaculoides` | 加州双斑蛸 | Octopus bimaculoides | octopus_bimaculoides | octopus |
| `octopus_cyanea` | 蓝身章鱼 | Octopus cyanea | octopus_cyanea | octopus |
| `octopus_joubini` | 柔氏蛸 | Octopus joubini | octopus_joubini | octopus |
| `octopus_maya` | 玛雅蛸 | Octopus maya | octopus_maya | octopus |
| `octopus_tehuelchus` | 德华蛸 | Octopus tehuelchus | octopus_tehuelchus | octopus |
| `octopus_tetricus` | 粗野蛸 | Octopus tetricus | octopus_tetricus | octopus |
| `octopus_variabilis` | 长蛸 | Octopus variabilis | octopus_variabilis | octopus |
| `rhombosepion_prashadi` | 朴氏乌贼 | Rhombosepion prashadi | rhombosepion_prashadi | squid_cuttlefish |
| `sepia_aculeata` | 目乌贼 | Sepia aculeata | sepia_aculeata | squid_cuttlefish |
| `sepia_apama` | 巨型乌贼 | Sepia apama | sepia_apama | squid_cuttlefish |
| `sepia_brevimana` | 短体乌贼 | Sepia brevimana | sepia_brevimana | squid_cuttlefish |
| `sepia_elliptica` | 椭乌贼 | Sepia elliptica | sepia_elliptica | squid_cuttlefish |
| `sepia_longipes` | 长臂乌贼 | Sepia longipes | sepia_longipes | squid_cuttlefish |
| `sepia_lorigera` | 蛛形乌贼 | Sepia lorigera | sepia_lorigera | squid_cuttlefish |
| `sepia_mestus` | 丰收乌贼 | Sepia mestus | sepia_mestus | squid_cuttlefish |
| `sepia_officinalis` | 欧洲乌贼 | Sepia officinalis | sepia_officinalis | squid_cuttlefish |
| `sepia_recurvirostra` | 卷须乌贼 | Sepia recurvirostra | sepia_recurvirostra | squid_cuttlefish |
| `sepia_subtenuipes` | 纤细腕乌贼 | Sepia subtenuipes | sepia_subtenuipes | squid_cuttlefish |
| `sepia_tenuipes` | 细腕乌贼 | Sepia tenuipes | sepia_tenuipes | squid_cuttlefish |
| `sepiella_inermis` | 曼氏无针乌贼 | Sepiella inermis | sepiella_inermis | squid_cuttlefish |
| `sepiella_japonica` | 日本无针乌贼 | Sepiella japonica | sepiella_japonica | squid_cuttlefish |
| `sepioteuthis_lessoniana` | 莱氏拟乌贼 | Sepioteuthis lessoniana | sepioteuthis_lessoniana | squid_cuttlefish |
| `sepioteuthis_sepioidea` | 加勒比礁鱿 | Sepioteuthis sepioidea | sepioteuthis_sepioidea | squid_cuttlefish |
| `squid` | 剑尖枪乌贼 | Uroteuthis edulis | squid_cuttlefish | squid_cuttlefish |
| `sthenoteuthis_oualaniensis` | 紫背鸢乌贼 | Sthenoteuthis oualaniensis | sthenoteuthis_oualaniensis | squid_cuttlefish |
| `thaumoctopus_mimicus` | 拟态章鱼 | Thaumoctopus mimicus | thaumoctopus_mimicus | octopus |
| `todarodes_pacificus` | 太平洋褶柔鱼 | Todarodes pacificus | todarodes_pacificus | squid_cuttlefish |
| `uroteuthis_duvaucelii` | 印度枪乌贼 | Uroteuthis duvaucelii | uroteuthis_duvaucelii | squid_cuttlefish |
| `vampire_squid` | 吸血乌贼 | Vampyroteuthis infernalis | vampire_squid | octopus |
| `warty_octopus` | 北太平洋疣蛸 | Graneledone boreopacifica | warty_octopus | octopus |

## E. 刺胞动物 (cnidaria) — 45

| id | name_zh | name_latin | base_mesh | body_plan |
|---|---|---|---|---|
| `acropora_digitifera` | 指形轴孔珊瑚 | Acropora digitifera | acropora_digitifera | coral_branching |
| `acropora_humilis` | 矮轴孔珊瑚 | Acropora humilis | acropora_humilis | coral_branching |
| `acropora_millepora` | 千孔轴孔珊瑚 | Acropora millepora | acropora_millepora | coral_branching |
| `acropora_palmata` | 鹿角掌珊瑚 | Acropora palmata | acropora_palmata | coral_branching |
| `actinia_equina` | 马蹄海葵 | Actinia equina | actinia_equina | sea_anemone |
| `aequorea_victoria` | 维多利亚多管水母 | Aequorea victoria | aequorea_victoria | jellyfish |
| `anemonia_viridis` | 绿蛇海葵 | Anemonia viridis | anemonia_viridis | sea_anemone |
| `anthopleura_elegantissima` | 聚群海葵 | Anthopleura elegantissima | anthopleura_elegantissima | sea_anemone |
| `anthopleura_xanthogrammica` | 巨绿海葵 | Anthopleura xanthogrammica | anthopleura_xanthogrammica | sea_anemone |
| `big_red_jelly` | 大红水母 | Tiburonia granrojo | big_red_jelly | jellyfish |
| `box_jellyfish` | 澳洲箱水母 | Chironex fleckeri | box_jellyfish | jellyfish |
| `brain_coral` | 脑珊瑚 | Pseudodiploria strigosa | coral_brain | coral_brain |
| `bubblegum_coral` | 泡泡糖珊瑚 | Paragorgia arborea | bubblegum_coral | coral_branching |
| `catostylus_mosaicus` | 马赛克水母 | Catostylus mosaicus | catostylus_mosaicus | jellyfish |
| `chrysaora_colorata` | 紫纹海刺水母 | Chrysaora colorata | chrysaora_colorata | jellyfish |
| `chrysaora_fuscescens` | 太平洋海刺水母 | Chrysaora fuscescens | chrysaora_fuscescens | jellyfish |
| `chrysaora_hysoscella` | 罗盘水母 | Chrysaora hysoscella | chrysaora_hysoscella | jellyfish |
| `chrysaora_quinquecirrha` | 大西洋海刺水母 | Chrysaora quinquecirrha | chrysaora_quinquecirrha | jellyfish |
| `colpophyllia_natans` | 巨石脑珊瑚 | Colpophyllia natans | colpophyllia_natans | coral_brain |
| `cotylorhiza_tuberculata` | 地中海蛋黄水母 | Cotylorhiza tuberculata | cotylorhiza_tuberculata | jellyfish |
| `diploria_labyrinthiformis` | 迷宫脑珊瑚 | Diploria labyrinthiformis | diploria_labyrinthiformis | coral_brain |
| `heteractis_aurora` | 珠状海葵 | Heteractis aurora | heteractis_aurora | sea_anemone |
| `heteractis_crispa` | 皮革海葵 | Heteractis crispa | heteractis_crispa | sea_anemone |
| `japanese_sea_nettle` | 日本海刺水母 | Chrysaora pacifica | japanese_sea_nettle | jellyfish |
| `lion_mane_jelly` | 狮鬃水母 | Cyanea capillata | lion_mane_jelly | jellyfish |
| `magnificent_anemone` | 壮丽海葵 | Radianthus magnifica | magnificent_anemone | sea_anemone |
| `mastigias_papua` | 巴布亚硝水母 | Mastigias papua | mastigias_papua | jellyfish |
| `moon_jelly` | 海月水母 | Aurelia aurita | jellyfish | jellyfish |
| `orbicella_annularis` | 环星珊瑚 | Orbicella annularis | orbicella_annularis | coral_brain |
| `pelagia_noctiluca` | 夜光游水母 | Pelagia noctiluca | pelagia_noctiluca | jellyfish |
| `phacellophora_camtschatica` | 煎蛋水母 | Phacellophora camtschatica | phacellophora_camtschatica | jellyfish |
| `phantom_jelly` | 巨型冥河水母 | Stygiomedusa gigantea | phantom_jelly | jellyfish |
| `pocillopora_damicornis` | 鹿角杯形珊瑚 | Pocillopora damicornis | pocillopora_damicornis | coral_branching |
| `pocillopora_meandrina` | 菜花珊瑚 | Pocillopora meandrina | pocillopora_meandrina | coral_branching |
| `pom_anemone` | 绒球海葵 | Liponema brevicorne | pom_anemone | sea_anemone |
| `porites_lobata` | 团块滨珊瑚 | Porites lobata | porites_lobata | coral_brain |
| `porites_lutea` | 黄滨珊瑚 | Porites lutea | porites_lutea | coral_brain |
| `rhizostoma_pulmo` | 肺根口水母 | Rhizostoma pulmo | rhizostoma_pulmo | jellyfish |
| `sea_anemone` | 奶嘴海葵 | Entacmaea quadricolor | sea_anemone | sea_anemone |
| `seriatopora_hystrix` | 鸟巢珊瑚 | Seriatopora hystrix | seriatopora_hystrix | coral_branching |
| `staghorn_coral` | 鹿角轴孔珊瑚 | Acropora cervicornis | coral_branching | coral_branching |
| `stichodactyla_gigantea` | 巨型地毯海葵 | Stichodactyla gigantea | stichodactyla_gigantea | sea_anemone |
| `stichodactyla_haddoni` | 哈氏地毯海葵 | Stichodactyla haddoni | stichodactyla_haddoni | sea_anemone |
| `stichodactyla_mertensii` | 默氏地毯海葵 | Stichodactyla mertensii | stichodactyla_mertensii | sea_anemone |
| `stylophora_pistillata` | 柱形珊瑚 | Stylophora pistillata | stylophora_pistillata | coral_branching |

## F. 甲壳类 (crustacea) — 89

| id | name_zh | name_latin | base_mesh | body_plan |
|---|---|---|---|---|
| `antarctic_krill` | 南极磷虾 | Euphausia superba | antarctic_krill | shrimp_lobster |
| `batepenaeopsis_tenella` | 细巧仿对虾 | Batepenaeopsis tenella | batepenaeopsis_tenella | shrimp_lobster |
| `calappa_hepatica` | 肝斑馒头蟹 | Calappa hepatica | calappa_hepatica | crab |
| `callinectes_arcuatus` | 弓形美青蟹 | Callinectes arcuatus | callinectes_arcuatus | crab |
| `callinectes_bellicosus` | 好战美青蟹 | Callinectes bellicosus | callinectes_bellicosus | crab |
| `callinectes_exasperatus` | 多皱美青蟹 | Callinectes exasperatus | callinectes_exasperatus | crab |
| `callinectes_larvatus` | 变形美青蟹 | Callinectes larvatus | callinectes_larvatus | crab |
| `callinectes_marginatus` | 白边美青蟹 | Callinectes marginatus | callinectes_marginatus | crab |
| `callinectes_ornatus` | 华丽美丽蟹 | Callinectes ornatus | callinectes_ornatus | crab |
| `callinectes_pallidus` | 好斗美青蟹 | Callinectes pallidus | callinectes_pallidus | crab |
| `callinectes_sapidus` | 蓝蟹 | Callinectes sapidus | callinectes_sapidus | crab |
| `callinectes_similis` | 小美青蟹 | Callinectes similis | callinectes_similis | crab |
| `cancer_pagurus` | 普通黄道蟹 | Cancer pagurus | cancer_pagurus | crab |
| `carcinus_maenas` | 欧洲绿蟹 | Carcinus maenas | carcinus_maenas | crab |
| `carpilius_convexus` | 隆背爱洁蟹 | Carpilius convexus | carpilius_convexus | crab |
| `carpilius_maculatus` | 红斑爱洁蟹 | Carpilius maculatus | carpilius_maculatus | crab |
| `charybdis_feriata` | 锈斑蟳 | Charybdis feriata | charybdis_feriata | crab |
| `charybdis_japonica` | 日本蟳 | Charybdis japonica | charybdis_japonica | crab |
| `chionoecetes_opilio` | 雪蟹 | Chionoecetes opilio | chionoecetes_opilio | crab |
| `chlorotocus_crassicornis` | 厚角绿虾 | Chlorotocus crassicornis | chlorotocus_crassicornis | shrimp_lobster |
| `cleaner_shrimp` | 清洁虾 | Lysmata amboinensis | shrimp_lobster | shrimp_lobster |
| `coconut_crab` | 椰子蟹 | Birgus latro | crab | crab |
| `crangon_crangon` | 欧洲褐虾 | Crangon crangon | crangon_crangon | shrimp_lobster |
| `cronius_ruber` | 红梭子蟹 | Cronius ruber | cronius_ruber | crab |
| `dardanus_megistos` | 白斑寄居蟹 | Dardanus megistos | dardanus_megistos | hermit_crab |
| `dardanus_pedunculatus` | 海葵寄居蟹 | Dardanus pedunculatus | dardanus_pedunculatus | hermit_crab |
| `giant_isopod` | 大王具足虫 | Bathynomus giganteus | giant_isopod | shrimp_lobster |
| `grapsus_grapsus` | 红岩蟹 | Grapsus grapsus | grapsus_grapsus | crab |
| `hermit_crab` | 陆寄居蟹 | Coenobita clypeatus | hermit_crab | hermit_crab |
| `homarus_americanus` | 美洲螯龙虾 | Homarus americanus | homarus_americanus | shrimp_lobster |
| `homarus_gammarus` | 欧洲螯龙虾 | Homarus gammarus | homarus_gammarus | shrimp_lobster |
| `jasus_paulensis` | 圣保罗岩龙虾 | Jasus paulensis | jasus_paulensis | shrimp_lobster |
| `justitia_longimana` | 长臂沟龙虾 | Justitia longimana | justitia_longimana | shrimp_lobster |
| `lysmata_debelius` | 火焰虾 | Lysmata debelius | lysmata_debelius | shrimp_lobster |
| `lysmata_wurdemanni` | 薄荷虾 | Lysmata wurdemanni | lysmata_wurdemanni | shrimp_lobster |
| `macrocheira_kaempferi` | 日本巨螯蟹 | Macrocheira kaempferi | macrocheira_kaempferi | crab |
| `macropetasma_africana` | 非洲巨阳虾 | Macropetasma africana | macropetasma_africana | shrimp_lobster |
| `mantis_shrimp` | 雀尾螳螂虾 | Odontodactylus scyllarus | mantis_shrimp | shrimp_lobster |
| `melicertus_marginatus` | 缘沟对虾 | Melicertus marginatus | melicertus_marginatus | shrimp_lobster |
| `metacarcinus_magister` | 珍宝蟹 | Metacarcinus magister | metacarcinus_magister | crab |
| `metapenaeopsis_barbata` | 须赤虾 | Metapenaeopsis barbata | metapenaeopsis_barbata | shrimp_lobster |
| `metapenaeopsis_lamellata` | 高脊赤虾 | Metapenaeopsis lamellata | metapenaeopsis_lamellata | shrimp_lobster |
| `metapenaeopsis_novaeguineae` | 北方赤虾 | Metapenaeopsis novaeguineae | metapenaeopsis_novaeguineae | shrimp_lobster |
| `metapenaeopsis_palmensis` | 宽突赤虾 | Metapenaeopsis palmensis | metapenaeopsis_palmensis | shrimp_lobster |
| `metapenaeopsis_stridulans` | 音响赤虾 | Metapenaeopsis stridulans | metapenaeopsis_stridulans | shrimp_lobster |
| `metapenaeus_affinis` | 近缘新对虾 | Metapenaeus affinis | metapenaeus_affinis | shrimp_lobster |
| `metapenaeus_bennettae` | 绿尾新对虾 | Metapenaeus bennettae | metapenaeus_bennettae | shrimp_lobster |
| `metapenaeus_dobsoni` | 刺足新对虾 | Metapenaeus dobsoni | metapenaeus_dobsoni | shrimp_lobster |
| `metapenaeus_monoceros` | 独角新对虾 | Metapenaeus monoceros | metapenaeus_monoceros | shrimp_lobster |
| `metapenaeus_moyebi` | 沙栖新对虾 | Metapenaeus moyebi | metapenaeus_moyebi | shrimp_lobster |
| `metapenaeus_stebbingi` | 游隼新对虾 | Metapenaeus stebbingi | metapenaeus_stebbingi | shrimp_lobster |
| `metapenaeus_tenuipes` | 细足新对虾 | Metapenaeus tenuipes | metapenaeus_tenuipes | shrimp_lobster |
| `nematopalaemon_hastatus` | 河口线足虾 | Nematopalaemon hastatus | nematopalaemon_hastatus | shrimp_lobster |
| `nephrops_norvegicus` | 挪威海螯虾 | Nephrops norvegicus | nephrops_norvegicus | shrimp_lobster |
| `pagurus_bernhardus` | 欧洲寄居蟹 | Pagurus bernhardus | pagurus_bernhardus | hermit_crab |
| `palaemon_elegans` | 美丽长臂虾 | Palaemon elegans | palaemon_elegans | shrimp_lobster |
| `palinurellus_gundlachi` | 加勒比恐怖龙虾 | Palinurellus gundlachi | palinurellus_gundlachi | shrimp_lobster |
| `palinurellus_wieneckii` | 印太恐怖龙虾 | Palinurellus wieneckii | palinurellus_wieneckii | shrimp_lobster |
| `palinurus_elephas` | 欧洲刺龙虾 | Palinurus elephas | palinurus_elephas | shrimp_lobster |
| `pandalus_borealis` | 北方长额虾 | Pandalus borealis | pandalus_borealis | shrimp_lobster |
| `pandalus_goniurus` | 驼背长额虾 | Pandalus goniurus | pandalus_goniurus | shrimp_lobster |
| `pandalus_hypsinotus` | 朝鲜长额虾 | Pandalus hypsinotus | pandalus_hypsinotus | shrimp_lobster |
| `pandalus_kessleri` | 远东长额虾 | Pandalus kessleri | pandalus_kessleri | shrimp_lobster |
| `pandalus_platyceros` | 斑点长额虾 | Pandalus platyceros | pandalus_platyceros | shrimp_lobster |
| `panulirus_argus` | 加勒比龙虾 | Panulirus argus | panulirus_argus | shrimp_lobster |
| `panulirus_echinatus` | 刺龙虾 | Panulirus echinatus | panulirus_echinatus | shrimp_lobster |
| `panulirus_gracilis` | 细龙虾 | Panulirus gracilis | panulirus_gracilis | shrimp_lobster |
| `panulirus_homarus` | 波纹龙虾 | Panulirus homarus | panulirus_homarus | shrimp_lobster |
| `panulirus_interruptus` | 加州龙虾 | Panulirus interruptus | panulirus_interruptus | shrimp_lobster |
| `panulirus_japonicus` | 日本龙虾 | Panulirus japonicus | panulirus_japonicus | shrimp_lobster |
| `panulirus_longipes` | 长足龙虾 | Panulirus longipes | panulirus_longipes | shrimp_lobster |
| `panulirus_penicillatus` | 密毛龙虾 | Panulirus penicillatus | panulirus_penicillatus | shrimp_lobster |
| `panulirus_polyphagus` | 黄斑龙虾 | Panulirus polyphagus | panulirus_polyphagus | shrimp_lobster |
| `panulirus_stimpsoni` | 中国龙虾 | Panulirus stimpsoni | panulirus_stimpsoni | shrimp_lobster |
| `panulirus_versicolor` | 锦带龙虾 | Panulirus versicolor | panulirus_versicolor | shrimp_lobster |
| `penaeus_japonicus` | 日本对虾 | Penaeus japonicus | penaeus_japonicus | shrimp_lobster |
| `penaeus_longistylus` | 红斑对虾 | Penaeus longistylus | penaeus_longistylus | shrimp_lobster |
| `penaeus_monodon` | 斑节对虾 | Penaeus monodon | penaeus_monodon | shrimp_lobster |
| `percnon_gibbesi` | 大西洋扁蟹 | Percnon gibbesi | percnon_gibbesi | crab |
| `periclimenes_brevicarpalis` | 白斑海葵虾 | Periclimenes brevicarpalis | periclimenes_brevicarpalis | shrimp_lobster |
| `portunus_gracilimanus` | 纤手梭子蟹 | Portunus gracilimanus | portunus_gracilimanus | crab |
| `portunus_hastatus` | 矛形梭子蟹 | Portunus hastatus | portunus_hastatus | crab |
| `portunus_pelagicus` | 远海梭子蟹 | Portunus pelagicus | portunus_pelagicus | crab |
| `portunus_trituberculatus` | 三疣梭子蟹 | Portunus trituberculatus | portunus_trituberculatus | crab |
| `portunus_xantusii` | 浠氏梭子蟹 | Portunus xantusii | portunus_xantusii | crab |
| `rhynchocinetes_durbanensis` | 骆驼虾 | Rhynchocinetes durbanensis | rhynchocinetes_durbanensis | shrimp_lobster |
| `spiny_lobster` | 锦绣龙虾 | Panulirus ornatus | spiny_lobster | shrimp_lobster |
| `stenopus_hispidus` | 美人虾 | Stenopus hispidus | stenopus_hispidus | shrimp_lobster |
| `thor_amboinensis` | 橙斑短指虾 | Thor amboinensis | thor_amboinensis | shrimp_lobster |

## G. 棘皮动物 (echinodermata) — 30

| id | name_zh | name_latin | base_mesh | body_plan |
|---|---|---|---|---|
| `asterias_amurensis` | 北太平洋海星 | Asterias amurensis | asterias_amurensis | starfish |
| `asterias_rubens` | 欧洲海星 | Asterias rubens | asterias_rubens | starfish |
| `bohadschia_argus` | 豹斑海参 | Bohadschia argus | bohadschia_argus | sea_cucumber |
| `brittle_star` | 刺蛇尾 | Ophiothrix fragilis | brittle_star | brittle_star |
| `crown_of_thorns` | 棘冠海星 | Acanthaster planci | starfish | starfish |
| `diadema_antillarum` | 大西洋长棘海胆 | Diadema antillarum | diadema_antillarum | sea_urchin |
| `echinometra_lucunter` | 岩钻海胆 | Echinometra lucunter | echinometra_lucunter | sea_urchin |
| `echinometra_mathaei` | 梅氏长海胆 | Echinometra mathaei | echinometra_mathaei | sea_urchin |
| `fromia_indica` | 印度海星 | Fromia indica | fromia_indica | starfish |
| `fromia_monilis` | 珠粒海星 | Fromia monilis | fromia_monilis | starfish |
| `holothuria_atra` | 黑海参 | Holothuria atra | holothuria_atra | sea_cucumber |
| `holothuria_edulis` | 粉红海参 | Holothuria edulis | holothuria_edulis | sea_cucumber |
| `holothuria_scabra` | 糙海参 | Holothuria scabra | holothuria_scabra | sea_cucumber |
| `linckia_laevigata` | 蓝指海星 | Linckia laevigata | linckia_laevigata | starfish |
| `linckia_multifora` | 多孔指海星 | Linckia multifora | linckia_multifora | starfish |
| `long_spined_urchin` | 刺冠海胆 | Diadema setosum | sea_urchin | sea_urchin |
| `ochre_sea_star` | 赭色海星 | Pisaster ochraceus | ochre_sea_star | starfish |
| `oreaster_reticulatus` | 网纹海星 | Oreaster reticulatus | oreaster_reticulatus | starfish |
| `paracentrotus_lividus` | 紫海胆 | Paracentrotus lividus | paracentrotus_lividus | sea_urchin |
| `pink_urchin` | 脆壳粉海胆 | Strongylocentrotus fragilis | pink_urchin | sea_urchin |
| `protoreaster_lincki` | 红棘海星 | Protoreaster lincki | protoreaster_lincki | starfish |
| `protoreaster_nodosus` | 巧克力海星 | Protoreaster nodosus | protoreaster_nodosus | starfish |
| `purple_sea_urchin` | 太平洋紫海胆 | Strongylocentrotus purpuratus | purple_sea_urchin | sea_urchin |
| `sand_dollar` | 五孔海钱 | Clypeaster humilis | sand_dollar | sand_dollar |
| `sea_cucumber` | 玉足海参 | Holothuria leucospilota | sea_cucumber | sea_cucumber |
| `sea_pig` | 球海猪 | Scotoplanes globosa | sea_pig | sea_cucumber |
| `spiny_star` | 棘垫海星 | Hippasteria phrygiana | spiny_star | starfish |
| `thelenota_ananas` | 梅花参 | Thelenota ananas | thelenota_ananas | sea_cucumber |
| `tripneustes_gratilla` | 白棘三列海胆 | Tripneustes gratilla | tripneustes_gratilla | sea_urchin |
| `tripneustes_ventricosus` | 西印度白海胆 | Tripneustes ventricosus | tripneustes_ventricosus | sea_urchin |

## H. 爬行类 (reptilia) — 15

| id | name_zh | name_latin | base_mesh | body_plan |
|---|---|---|---|---|
| `banded_seakrait` | 蓝灰扁尾海蛇 | Laticauda colubrina | sea_snake | sea_snake |
| `caretta_caretta` | 蠵龟 | Caretta caretta | caretta_caretta | sea_turtle |
| `green_sea_turtle` | 绿海龟 | Chelonia mydas | sea_turtle | sea_turtle |
| `hawksbill_turtle` | 玳瑁 | Eretmochelys imbricata | hawksbill_turtle | sea_turtle |
| `hydrophis_curtus` | 短尾海蛇 | Hydrophis curtus | hydrophis_curtus | sea_snake |
| `hydrophis_cyanocinctus` | 青环海蛇 | Hydrophis cyanocinctus | hydrophis_cyanocinctus | sea_snake |
| `hydrophis_ornatus` | 黑斑海蛇 | Hydrophis ornatus | hydrophis_ornatus | sea_snake |
| `hydrophis_platura` | 长吻海蛇 | Hydrophis platura | hydrophis_platura | sea_snake |
| `hydrophis_spiralis` | 黄环海蛇 | Hydrophis spiralis | hydrophis_spiralis | sea_snake |
| `laticauda_laticaudata` | 蓝扁尾海蛇 | Laticauda laticaudata | laticauda_laticaudata | sea_snake |
| `laticauda_semifasciata` | 半环扁尾海蛇 | Laticauda semifasciata | laticauda_semifasciata | sea_snake |
| `leatherback_turtle` | 棱皮龟 | Dermochelys coriacea | leatherback_turtle | sea_turtle |
| `lepidochelys_kempii` | 肯氏丽龟 | Lepidochelys kempii | lepidochelys_kempii | sea_turtle |
| `lepidochelys_olivacea` | 太平洋丽龟 | Lepidochelys olivacea | lepidochelys_olivacea | sea_turtle |
| `natator_depressa` | 平背龟 | Natator depressa | natator_depressa | sea_turtle |

## I. 其他无脊椎 (other_invertebrata) — 67

| id | name_zh | name_latin | base_mesh | body_plan |
|---|---|---|---|---|
| `annachlamys_macassarensis` | 美丽环扇贝 | Annachlamys macassarensis | annachlamys_macassarensis | brachiopod |
| `aplysia_californica` | 加州海兔 | Aplysia californica | aplysia_californica | sea_slug |
| `aplysia_dactylomela` | 环斑海兔 | Aplysia dactylomela | aplysia_dactylomela | sea_slug |
| `aplysia_punctata` | 斑点海兔 | Aplysia punctata | aplysia_punctata | sea_slug |
| `aplysina_aerophoba` | 变色黄海绵 | Aplysina aerophoba | aplysina_aerophoba | coral_brain |
| `aplysina_archeri` | 紫管海绵 | Aplysina archeri | aplysina_archeri | coral_brain |
| `argopecten_irradians` | 海湾扇贝 | Argopecten irradians | argopecten_irradians | brachiopod |
| `argopecten_purpuratus` | 紫扇贝 | Argopecten purpuratus | argopecten_purpuratus | brachiopod |
| `argopecten_ventricosus` | 太平洋海湾扇贝 | Argopecten ventricosus | argopecten_ventricosus | brachiopod |
| `bloodybelly` | 红腹栉水母 | Lampocteis cruentiventer | bloodybelly | ctenophore |
| `blue_dragon_nudibranch` | 大西洋海神海蛞蝓 | Glaucus atlanticus | sea_slug | sea_slug |
| `callyspongia_vaginalis` | 管状海绵 | Callyspongia vaginalis | callyspongia_vaginalis | coral_brain |
| `christmas_worm` | 圣诞树管虫 | Spirobranchus giganteus | christmas_worm | brachiopod |
| `chromodoris_annae` | 安娜多彩海蛞蝓 | Chromodoris annae | chromodoris_annae | sea_slug |
| `chromodoris_dianae` | 戴安娜多彩海蛞蝓 | Chromodoris dianae | chromodoris_dianae | sea_slug |
| `chromodoris_lochi` | 洛氏多彩海蛞蝓 | Chromodoris lochi | chromodoris_lochi | sea_slug |
| `chromodoris_magnifica` | 华丽多彩海蛞蝓 | Chromodoris magnifica | chromodoris_magnifica | sea_slug |
| `chromodoris_willani` | 威氏多彩海蛞蝓 | Chromodoris willani | chromodoris_willani | sea_slug |
| `comb_jelly` | 淡海栉水母 | Mnemiopsis leidyi | ctenophore | ctenophore |
| `flexopecten_glaber` | 光滑扇形凹口扇贝 | Flexopecten glaber | flexopecten_glaber | brachiopod |
| `giant_barrel_sponge` | 巨型桶海绵 | Xestospongia muta | giant_barrel_sponge | coral_brain |
| `giant_clam` | 大砗磲 | Tridacna gigas | giant_clam | brachiopod |
| `giant_tubeworm` | 巨型管虫 | Riftia pachyptila | giant_tubeworm | brachiopod |
| `hippopus_hippopus` | 马蹄砗磲 | Hippopus hippopus | hippopus_hippopus | brachiopod |
| `hypselodoris_bullockii` | 布氏海蛞蝓 | Hypselodoris bullockii | hypselodoris_bullockii | sea_slug |
| `hypselodoris_festiva` | 蓝黄海蛞蝓 | Hypselodoris festiva | hypselodoris_festiva | sea_slug |
| `hypselodoris_infucata` | 彩斑海蛞蝓 | Hypselodoris infucata | hypselodoris_infucata | sea_slug |
| `hypselodoris_tryoni` | 特氏海蛞蝓 | Hypselodoris tryoni | hypselodoris_tryoni | sea_slug |
| `jorunna_parva` | 海兔子 | Jorunna parva | jorunna_parva | sea_slug |
| `laevichlamys_squamosa` | 疏鳞海扇蛤 | Laevichlamys squamosa | laevichlamys_squamosa | brachiopod |
| `lamp_shell` | 海豆芽 | Lingula anatina | brachiopod | brachiopod |
| `lithophaga_teres` | 光石蛏 | Lithophaga teres | lithophaga_teres | brachiopod |
| `lopha_cristagalli` | 鸡冠牡蛎 | Lopha cristagalli | lopha_cristagalli | brachiopod |
| `mimachlamys_crassicostata` | 华贵栉孔扇贝 | Mimachlamys crassicostata | mimachlamys_crassicostata | brachiopod |
| `modiolus_auriculatus` | 耳偏顶蛤 | Modiolus auriculatus | modiolus_auriculatus | brachiopod |
| `modiolus_barbatus` | 多毛偏顶蛤 | Modiolus barbatus | modiolus_barbatus | brachiopod |
| `modiolus_metcalfei` | 角偏顶蛤 | Modiolus metcalfei | modiolus_metcalfei | brachiopod |
| `modiolus_modiolus` | 偏顶蛤 | Modiolus modiolus | modiolus_modiolus | brachiopod |
| `modiolus_philippinarum` | 菲律宾偏顶蛤 | Modiolus philippinarum | modiolus_philippinarum | brachiopod |
| `mytilus_californianus` | 加州贻贝 | Mytilus californianus | mytilus_californianus | brachiopod |
| `mytilus_edulis` | 紫贻贝 | Mytilus edulis | mytilus_edulis | brachiopod |
| `mytilus_galloprovincialis` | 地中海贻贝 | Mytilus galloprovincialis | mytilus_galloprovincialis | brachiopod |
| `mytilus_unguiculatus` | 厚壳贻贝 | Mytilus unguiculatus | mytilus_unguiculatus | brachiopod |
| `nembrotha_cristata` | 绿疣海蛞蝓 | Nembrotha cristata | nembrotha_cristata | sea_slug |
| `nembrotha_kubaryana` | 绿斑海蛞蝓 | Nembrotha kubaryana | nembrotha_kubaryana | sea_slug |
| `ostrea_lurida` | 希腊牡蛎 | Ostrea lurida | ostrea_lurida | brachiopod |
| `pecten_fumatus` | 南澳洲扇贝 | Pecten fumatus | pecten_fumatus | brachiopod |
| `pecten_jacobaeus` | 地中海扇贝 | Pecten jacobaeus | pecten_jacobaeus | brachiopod |
| `pecten_maximus` | 大西洋扇贝 | Pecten maximus | pecten_maximus | brachiopod |
| `perna_canaliculus` | 绿唇贻贝 | Perna canaliculus | perna_canaliculus | brachiopod |
| `perna_viridis` | 翡翠贻贝 | Perna viridis | perna_viridis | brachiopod |
| `phyllidia_elegans` | 雅致叶海蛞蝓 | Phyllidia elegans | phyllidia_elegans | sea_slug |
| `phyllidia_ocellata` | 眼斑叶海蛞蝓 | Phyllidia ocellata | phyllidia_ocellata | sea_slug |
| `phyllidia_varicosa` | 蓝纹叶海蛞蝓 | Phyllidia varicosa | phyllidia_varicosa | sea_slug |
| `phyllidiella_pustulosa` | 粉疣海蛞蝓 | Phyllidiella pustulosa | phyllidiella_pustulosa | sea_slug |
| `pinctada_margaritifera` | 黑蝶贝 | Pinctada margaritifera | pinctada_margaritifera | brachiopod |
| `pinctada_maxima` | 白蝶贝 | Pinctada maxima | pinctada_maxima | brachiopod |
| `planostrea_pestigris` | 掌牡蛎 | Planostrea pestigris | planostrea_pestigris | brachiopod |
| `queen_conch` | 女王凤凰螺 | Aliger gigas | queen_conch | brachiopod |
| `spanish_dancer` | 血六鳃海麒麟 | Hexabranchus sanguineus | spanish_dancer | sea_slug |
| `tridacna_crocea` | 番红砗磲 | Tridacna crocea | tridacna_crocea | brachiopod |
| `tridacna_derasa` | 平滑砗磲 | Tridacna derasa | tridacna_derasa | brachiopod |
| `tridacna_maxima` | 小砗磲 | Tridacna maxima | tridacna_maxima | brachiopod |
| `tridacna_squamosa` | 鳞砗磲 | Tridacna squamosa | tridacna_squamosa | brachiopod |
| `xestospongia_testudinaria` | 网纹桶海绵 | Xestospongia testudinaria | xestospongia_testudinaria | coral_brain |
| `yellow_tube_sponge` | 黄色管海绵 | Aplysina fistularis | yellow_tube_sponge | coral_brain |
| `zygochlamys_patagonica` | 巴塔哥尼亚扇贝 | Zygochlamys patagonica | zygochlamys_patagonica | brachiopod |

## J. 海岸植物 (coastal_flora) — 12

以下植物在 [flora.json](../data/flora.json) 中单独维护，按株型生成三维网格。

| id | 中文名 | 学名 | 科 | 株型 |
|---|---|---|---|---|
| `red_mangrove` | 美洲红树 | Rhizophora mangle | Rhizophoraceae | root |
| `black_mangrove` | 黑红树 | Avicennia germinans | Acanthaceae | air |
| `white_mangrove` | 白红树 | Laguncularia racemosa | Combretaceae | white |
| `buttonwood` | 银叶钮扣树 | Conocarpus erectus | Combretaceae | button |
| `seagrape` | 海葡萄树 | Coccoloba uvifera | Polygonaceae | grape |
| `saw_palmetto` | 锯叶棕 | Serenoa repens | Arecaceae | fan |
| `spanish_bayonet` | 丝兰 | Yucca aloifolia | Asparagaceae | blade |
| `coconut_palm` | 椰子 | Cocos nucifera | Arecaceae | palm |
| `sea_purslane` | 海马齿 | Sesuvium portulacastrum | Aizoaceae | succulent |
| `beach_glory` | 厚藤 | Ipomoea pes-caprae | Convolvulaceae | vine |
| `beach_sunflower` | 海滨向日葵 | Helianthus debilis | Asteraceae | sun |
| `sea_oats` | 海燕麦 | Uniola paniculata | Poaceae | oats |
