extends VBoxContainer
## The field card doubles as a hint. Tie each guided question to its own fact.
const QUESTIONS := {
	"coconut_crab": ["椰子蟹在岛上能找到哪些食物？", "落果和腐肉", "只吃成熟椰肉", "只吃活珊瑚"],
	"hermit_crab": ["陆寄居蟹用什么把身体固定在借来的螺壳里？", "腹部末端的钩状尾肢", "粗大的左螯", "眼柄旁的长触角"],
	"crown_of_thorns": ["棘冠海星爬过活珊瑚后，为什么可能留下一道白色痕迹？", "珊瑚虫被消化，露出骨骼", "管足在珊瑚上分泌白色沙粒", "背上的长棘会脱落并铺满珊瑚"],
	"ochre_sea_star": ["赭色海星用什么抓住贻贝？", "腕下成列的管足", "背面的短棘", "中央的筛板"],
	"hippocampus_bargibanti": ["豆丁海马的红色疣突为什么不容易被发现？", "很像周围的珊瑚虫", "能变成透明的鳞片", "平时全埋在海沙中"],
	"whale_shark": ["两次遇见的鲸鲨是不是同一条，可以比对什么？", "身上的斑点图案", "张嘴的幅度", "尾鳍摆动的快慢"],
	"lionfish": ["狮子鱼捕食时，怎样把小鱼逼进角落？", "张开宽大的胸鳍", "用尾鳍拍打沙地", "收起胸鳍贴底滑行"],
	"clownfish": ["在礁区，什么能给这条小丑鱼提供庇护？", "海葵的触手", "海龟的背甲", "海胆的棘"],
	"blue_tang": ["遇到危险时，蓝吊会游向哪里躲藏？", "珊瑚枝之间", "沙地深处", "水面浮藻上"],
	"copperband_butterflyfish": ["那根细长的吻适合怎样取食？", "伸进狭缝寻找小动物", "在水面滤食浮游生物", "咬碎厚实的贝壳"],
	"seahorse": ["完成孵化的是谁？", "腹部带育儿袋的雄鱼", "把卵藏在海草里的雌鱼", "轮流护卵的双亲"],
	"leafy_seadragon": ["雄性叶海龙把卵带在哪里？", "尾巴腹面的育卵区", "腹部封闭的育儿袋", "叶状皮瓣的末端"],
	"hammerhead_shark": ["沙下的魟鱼没有露出身体。双髻鲨能感知什么线索？", "微弱电场", "鳞片的反光", "沙面上的足迹"],
	"green_sea_turtle": ["成年的绿海龟通常会在哪种食物旁停留取食？", "海草和藻类", "成群的磷虾", "礁石上的海绵"],
	"hawksbill_turtle": ["从斜后方看，玳瑁的背甲有什么特点？", "盾片重叠，后缘像锯齿", "光滑柔软，有纵向棱脊", "表面平整，盾片分离"],
	"moon_jelly": ["除了伞体收缩，什么最能影响它的长距离移动？", "海流", "尾鳍摆动", "步足爬行"],
	"bottlenose_dolphin": ["海豚群中，什么声音能帮助辨认个体？", "独特的签名哨声", "拍打海面的声响", "换气时的喷气声"],
	"common_octopus": ["普通章鱼的血液呈蓝色，与什么有关？", "血蓝蛋白", "皮肤里的色素", "墨囊里的墨汁"],
	"orca": ["典型的虎鲸母系家庭常由谁带领？", "年长的雌性", "最年轻的雄性", "同龄的幼鲸"],
	"red_mangrove": ["树干伸向泥面的弓形根，怎样帮助附近的小鱼？", "在根间提供躲藏的空隙", "把鱼卵抬出水面", "为小鱼制造淡水"],
	"black_mangrove": ["从泥面向上伸的短根有什么作用？", "帮助地下组织交换气体", "收集传粉昆虫", "把果实抬到高处"],
	"white_mangrove": ["除叶片形状外，辨认白红树还能看哪里？", "叶柄靠近叶片的一对腺体", "长出木刺的叶尖", "叶背的一条锯齿"],
	"buttonwood": ["钮扣树的名字来自哪一部分？", "成球状的果序", "圆形的叶痕", "盘绕的气根"],
	"seagrape": ["海岸上这棵海葡萄树属于哪一类？", "蓼科木本植物", "水下的绿藻", "附生的蕨类"],
	"saw_palmetto": ["沿扇形叶片往下看，哪里有细小的齿？", "叶柄边缘", "花瓣中央", "果皮内侧"],
	"spanish_bayonet": ["沙地排水很快。较厚的叶表皮有什么作用？", "减少水分流失", "吸引鱼群", "加快水分蒸发"],
	"coconut_palm": ["什么让椰果有机会抵达另一座岛？", "带纤维层的果实可以漂浮", "干燥果实爆裂弹射", "薄翅随风滑翔"],
	"sea_purslane": ["肉质小叶能储存什么？", "水分", "沙粒", "花粉"],
	"beach_glory": ["厚藤的叶片让人联想到山羊脚，原因是什么？", "叶片顶端向内凹", "叶柄长出锯齿", "叶片卷成细针"],
	"beach_sunflower": ["那一圈黄色围住的深色花心里有什么？", "许多管状小花", "一枚巨大的种子", "一片变色的叶子"],
	"sea_oats": ["海燕麦如何帮助沙粒在岸上堆积？", "茎叶拦住风吹的沙粒", "根部把沙粒推出海水", "果实分泌黏液粘住沙粒"],
	"barreleye": ["管眼鱼进食时，眼睛能从朝上转向哪里？", "身体前方", "尾鳍方向", "始终只能朝上"],
	"pacific_viperfish": ["它夜间通常向哪里移动觅食？", "较浅的海水", "潮间带岩缝", "海床泥沙中"],
	"fangtooth": ["根据刚才的观察，成鱼的长度接近什么？", "一只手掌", "一粒米", "一辆小汽车"],
	"vampire_squid": ["细丝收集的“海雪”指什么？", "下沉的有机碎屑", "上升的气泡", "冻结的海水"],
	"bloodybelly": ["深红色的胃有什么作用？", "遮住发光的猎物", "向海面反射红光", "吸引海鸟"],
	"big_red_jelly": ["它最显眼的外形特征是什么？", "巨大的红色伞体", "五条带棘的腕", "成排的绿色管足"],
	"phantom_jelly": ["它的带状口腕能有多长？", "约十米", "约十厘米", "不到一毫米"],
	"sea_pig": ["海猪靠什么在软底行走？", "粗长的管足", "一对胸鳍", "坚硬的螯"],
	"pom_anemone": ["身体收缩时还可以观察哪个部位？", "密集的触手", "扇形尾鳍", "带刺的背甲"],
	"giant_tubeworm": ["没有消化道的成体如何获得营养？", "依靠体内共生细菌", "用羽冠咬碎贝壳", "直接进行光合作用"],
	"pink_urchin": ["哪种来自浅水的食物能下沉供它取食？", "海带碎片", "海盐结晶", "石英砂粒"],
	"spiny_star": ["除了贝类，它还会吃什么？", "海葵和珊瑚", "沙滩上的种子", "盐晶和岩石"],
	"bubblegum_coral": ["扇形枝条如何帮助珊瑚虫取食？", "从水流中捕获颗粒", "在沙中掘洞找食物", "夹碎大型贝壳"],
	"warty_octopus": ["研究人员追踪的雌性连续护卵多久？", "约四年半", "约四小时", "约四天"],
}
const FIRST_HINTS := {
	"clownfish": "观察小丑鱼身边柔软、随水流摆动的部分。哪种动物有这样的结构？",
	"giant_tubeworm": "热液区没有阳光。想想谁能利用喷口附近的化学物质。",
	"coconut_palm": "想象一个成熟的椰果落进海水里，海流会带它去哪儿？",
	"whale_shark": "留意它换方向游动时，身体上哪些细节始终保持不变。",
	"lionfish": "从正面看，身体两侧有哪些部位展开后像扇子？",
}
var _tried := {}
var question := {}
var _id := ""
var _feedback: Label
var _answered := false


static func make_question(id: String) -> Dictionary:
	var entry := CreatureDatabase.get_species(id)
	var options := []
	var prompt := ""
	var clue := String(entry.features[0])
	if QUESTIONS.has(id):
		var parts: Array = QUESTIONS[id]
		prompt = parts[0]
		var fact := 1 if id in ["leafy_seadragon", "whale_shark", "lionfish"] else 0
		clue = entry.fun_facts[fact]
		options = parts.slice(1)
	else:
		prompt = SettingsManager.tr2("刚才的识别卡上，哪条特征属于它？", "Which field mark was on its card?")
		options.append(entry.features[0])
		var plant: bool = entry.group == "coastal_flora"
		var ids := CreatureDatabase.ids_in_group(entry.group).duplicate() if plant else Array(CreatureDatabase.species_ids)
		ids.shuffle()
		for other_id: String in ids:
			var other := CreatureDatabase.get_species(other_id)
			if (other.group == entry.group and not plant) or other.features.is_empty():
				continue
			var distractor: String = other.features[0]
			if not entry.features.has(distractor) and not options.has(distractor):
				options.append(distractor)
			if options.size() == 3:
				break
	var correct: String = options.front()
	options.shuffle()
	var hint: String = FIRST_HINTS.get(id, entry.get("observation_zh", ""))
	if hint.is_empty() or hint.contains(correct) or hint == clue:
		hint = SettingsManager.tr2("转动模型，对照刚才的知识卡再选一次。", "Rotate the model and recall its card.")
	return {"prompt": prompt, "options": options, "correct": correct,
		"hint": hint, "explanation": clue if QUESTIONS.has(id) or entry.fun_facts.is_empty() else entry.fun_facts[0]}


func setup(id: String) -> void:
	_id = id
	question = make_question(id)
	add_theme_constant_override("separation", 15)
	add_child(UITheme.label(SettingsManager.tr2("随堂题  ·  观察与记忆", "Field review"), UITheme.FONT_HEADING, UITheme.ACCENT, true))
	var prompt := UITheme.label(question.prompt, UITheme.FONT_HEADING, UITheme.TEXT)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(prompt)
	for option: String in question.options:
		var button := UITheme.button(option, _choose.bind(option))
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.y = 60
		button.add_theme_font_size_override("font_size", 19)
		add_child(button)
	_feedback = UITheme.label("", UITheme.FONT_BODY, UITheme.AMBER)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_feedback)


func _choose(option: String) -> void:
	if _answered or _tried.has(option) or not question.options.has(option):
		return
	_tried[option] = true
	var correct: bool = option == question.correct
	LearningSystem.submit_review(_id, correct)
	for button in get_children():
		if button is Button and (correct or button.text == option):
			button.disabled = true
			if button.text == option:
				button.add_theme_color_override("font_disabled_color", UITheme.accent_color() if correct else UITheme.error_color())
	if correct:
		_answered = true
		_feedback.add_theme_color_override("font_color", UITheme.ACCENT)
		_feedback.text = SettingsManager.tr2("答对了！", "Correct! ") + question.explanation
		_feedback.text += SettingsManager.tr2("\n已复习 %d 种", "\nReviewed %d species") % LearningSystem.reviewed_count()
	else:
		if _tried.size() == 1:
			_feedback.text = SettingsManager.tr2("再看一眼。", "Take another look. ") + question.hint
		else:
			_feedback.text = SettingsManager.tr2("再试一次。", "One more try. ") + question.explanation
