"""Rebuild the second catalogue from the 2024.07 FishBase/SeaLifeBase parquet snapshots.
Run with Python 3.12, duckdb and the directory holding fb_*.parquet and slb_*.parquet.
Data attribution and non-commercial terms are in docs/SOURCES.md.
"""
from collections import defaultdict
from html import unescape
import json
from pathlib import Path
from random import Random
import re
import sys

import duckdb

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'data/species'
EDITION = 'shelf-1000'
NOTES = {k: args for k, *args in (row.split() for row in Path(__file__).with_name(
    'form_notes.txt').read_text(encoding='utf8').splitlines() if row.strip())}

# Family to mesh plans. A genus choice can refine the underlying anatomy further.
FORMS = {
    'Acanthuridae': 'tang', 'Chaetodontidae': 'butter', 'Pomacanthidae': 'angel',
    'Labridae': 'wrasse', 'Scaridae': 'parrot', 'Pomacentridae': 'damsel',
    'Anthiadidae': 'school', 'Epinephelidae': 'perch', 'Lutjanidae': 'snap',
    'Haemulidae': 'sweet', 'Balistidae': 'trigger', 'Tetraodontidae': 'puffer',
    'Diodontidae': 'spiny', 'Muraenidae': 'moray', 'Syngnathidae': 'pipe',
    'Gobiidae': 'goby', 'Bothidae': 'flat', 'Pleuronectidae': 'flat',
    'Scorpaenidae': 'rock', 'Sebastidae': 'rock', 'Scombridae': 'swift',
    'Carangidae': 'jack', 'Sphyraenidae': 'needle', 'Engraulidae': 'bait',
    'Clupeidae': 'bait', 'Myctophidae': 'deep', 'Carcharhinidae': 'shark',
    'Triakidae': 'shark', 'Dasyatidae': 'ray',
    'Delphinidae': 'dolphin', 'Loliginidae': 'squid', 'Ommastrephidae': 'squid',
    'Sepiidae': 'cuttle', 'Octopodidae': 'octopus', 'Penaeidae': 'shrimp',
    'Pandalidae': 'shrimp', 'Palaemonidae': 'shrimp', 'Palinuridae': 'lobster',
    'Nephropidae': 'clawed', 'Portunidae': 'swimcrab', 'Mytilidae': 'mussel',
    'Pectinidae': 'scallop', 'Ostreidae': 'oyster',
}
GENERA = dict(Naso='unicorn', Forcipiger='longnose', Heniochus='banner', Centropyge='dwarf',
              Labroides='cleaner', Hippocampus='horse', Plectorhinchus='sweet')
ZONES = dict(zip("RGKSODPB", "coral_reef seagrass_meadow rocky_reef sandy_flat open_ocean deep_sea polar sponge_garden".split()))
LENGTHS = dict(TL='全长', FL='叉长', SL='标准体长', WD='体盘宽', ML='外套膜长', CW='头胸甲宽',
               CL='头胸甲长', SHL='壳长', SHH='壳高', BL='体长')
DIET = dict(zip("hocdpfy","herbivore omnivore carnivore detritivore planktivore filter_feeder symbiotic".split()))
SOCIAL = dict(s='school',p='pair_or_small_group',a='solitary',g='colony')
PIGMENTS = {
    '黑':'232732','绿':'508773','碧':'318682','蓝':'236995','青':'38869A','黄':'EAB833','金':'C69636',
    '白':'EDE7D8','绯':'C9554E','红':'B74738','朱':'CC5234','赤':'B24A37','紫':'774D93',
    '褐':'8D6146','棕':'96603D','橙':'EC873C','灰':'75858C','银':'BAC7CF','粉':'E7A099',
}
MARKS = [('眼斑|眼点','eye'),('虎|横带|横纹','v5'),('纵线|纵纹|纵带','h4'),
         ('条纹|条带|带纹','v4'),('点|星|珠','dots'),('斑纹|斑|花','blotch'),
         ('云|纹','mottled'),('环|圈','eyelets'),('网','net'),('尾','tips'),('缘','rim')]
WORDS = dict(eye='眼斑', dots='点斑', blotch='块斑', mottled='斑驳纹', eyelets='环斑', net='网纹',
             tips='鳍端颜色', rim='边缘色带', plain='背腹色差', v5='横带', v4='横带', h4='纵带',
             glow='发光器', grad='渐变色', belly='腹部颜色', maze='曲线纹', saddle='鞍形斑')
# Pick representative hues for illustration. These are never used as diagnostic data.
def paint(name, profile, reference, rng):
    colors = list(reference['colors'].values())[:3]
    if profile in ('bait','swift','jack','dolphin','needle','shark'):
        colors = ['#345469','#D7E1DE','#93AABE']
    mark = next((t for pattern,t in MARKS if re.search(pattern,name)), 'plain')
    if profile=='deep':
        colors,mark = ['#1B3342','#929BA5','#51BFE4'],'glow'
    if profile in ('flat','ray','rock','goby','moray','octopus','cuttle') and mark=='plain':
        mark = 'mottled'
    if profile in ('lobster','shrimp','clawed','squid','octopus'):
        colors = ['#C27954','#EDD4B0','#6D3641']
    for letter, color in PIGMENTS.items():
        if letter in name:
            colors[0 if mark=='plain' else 1] = '#'+color
            break
    def varied(code):
        light = rng.uniform(.86,1.06)
        return '#'+''.join('%02X'%min(249,int(int(code[i:i+2],16)*light)) for i in (1,3,5))
    return mark,dict(zip(('primary','secondary','accent'),map(varied,colors)))

def fetch(db, folder):
    def path(t):
        return (folder / f'{db}_{t}.parquet').as_posix().replace("'","''")
    # A single ecology observation per taxon. Do not aggregate incompatible stocks.
    shape = f"left join '{path('morphdat')}' m using (SpecCode)" if db=='fb' else ''
    morph = 'm.MaximumDepth, m.CShape' if db=='fb' else 'null, null'
    return duckdb.sql(f"""
        select s.SpecCode, s.Genus, s.Species, f.Class, f."Order", f.Family, s.FBname, c.ComName,
            s.DepthRangeShallow, s.DepthRangeDeep, s.Length, s.LTypeMaxM, s.CommonLength,
            s.DemersPelag, e.Schooling, e.Solitary, e.FeedingType, e.SeaGrassBeds, e.CoralReefs,
            e.Sand, e.Rocky, {morph}
        from '{path('species')}' s
        join '{path('families')}' f using(FamCode)
        join '{path('comnames')}' c using(SpecCode)
        left join '{path('ecology')}' e using(SpecCode) {shape}
        where s.Saltwater=1 and coalesce(s.Fresh,0)=0 and c.Language='Mandarin Chinese' and c.C_Code='156'
          and s.Length between 2 and 480 and s.DepthRangeShallow>=0 and s.DepthRangeDeep>s.DepthRangeShallow
          and s.DepthRangeDeep>=12 and f.Family in {tuple(FORMS)}
          and c.ComName is not null and f.Class is not null and f."Order" is not null
        order by s.SpecCode, abs(c.PreferredName) desc, length(c.ComName) desc, c.ComName, e.autoctr, 22, 23
    """).fetchall()

def candidates(db, folder, pool, names, used):
    rows = defaultdict(list)
    seen = set()
    for (code,genus,species,cl,order,family,eng,raw,start,end,maximum,unit,common,zone,
         school,solo,food,grass,reef,sand,rock,depth,tail) in fetch(db, folder):
        latin = genus+' '+species
        name = unescape(raw).strip()
        unit = str(unit).upper()
        if (latin.lower() in used or name in names or latin in seen or unit not in LENGTHS or
            not re.fullmatch('[A-Z][a-z]+ [a-z]+',latin) or not re.fullmatch('[一-鿿㐀-䶿]{3,11}', name)):
            continue
        if 12 < start < 70 or (start >= 70 and end<90):
            continue
        p = GENERA.get(genus,FORMS[family])
        if p not in pool or (p=='deep' and end<150) or (p=='dolphin' and genus not in
                ('Stenella','Delphinus','Tursiops','Sousa','Lagenorhynchus','Lagenodelphis','Steno')):
            continue
        if p=='flat' and (start>8 or end<46):
            continue
        if p in ('octopus','mussel','oyster','scallop','swimcrab','clawed','lobster','shrimp','ray') and (start>6 or end<23):
            continue
        if p in ('damsel','goby','angel','horse','wrasse','butter','snap','tang') and start>6:
            continue
        seen.add(latin)
        rank = (4*bool(eng) + 2*bool(common) + bool(food) + 2*bool(depth) + bool(tail)
                + bool(reef or rock or grass) + bool(school or solo))
        rows[p].append((rank,{k:v for k,v in locals().items() if k in FIELDS}))
    return rows
FIELDS = 'db code genus species cl order family eng start end maximum unit common zone school solo food grass reef sand rock depth tail latin name p'.split()


HAN = str.maketrans("圓帶強擬條槍澤無熒燈異祕籠約紅紋細絢綠網線緣縱纖蓋蘭諾貝費輻鈍銀鋸錐鏈長閃間雙韋頜頦頭頰頸額馬駝魚魯鮐鮫鯊鯔鯖鯛鯡鯨鰈鰓鰭鰹鱔鱗鱧鱸鸚鸝黃齒龍鰺鮃鯷鮋魨", "圆带强拟条枪泽无荧灯异秘笼约红纹细绚绿网线缘纵纤盖兰诺贝费辐钝银锯锥链长闪间双韦颌颏头颊颈额马驼鱼鲁鲐鲛鲨鲻鲭鲷鲱鲸鲽鳃鳍鲣鳝鳞鳢鲈鹦鹂黄齿龙鲹鲆鳀鲉鲀")
PREFERRED = dict(abalistes_stellatus="宽尾鳞鲀", amphioctopus_fangsiao="短蛸",
                 caranx_lugubris="阔步鲹", bothus_pantherinus="豹鲆", euthynnus_affinis="巴鲣",
                 naso_minor="小鼻鱼", octopus_variabilis="长蛸")


def record(row, reference):
    profile = row['p']
    model,zone,diet,social,feature,fact = NOTES[profile]
    name, latin = row['name'],row['latin']
    unit,maximum = row['unit'],row['maximum']
    key = latin.lower().replace(' ','_')
    name = PREFERRED.get(key, name.translate(HAN))
    rng = Random(key)
    mark,colors = paint(name,profile,reference,rng)
    lo,hi = int(row['start']),int(row['end'])
    if profile=='oyster':
        fact = '牡蛎将一侧贝壳固定在基底上，水流会把细小食物送到鳃部。'
    if profile=='ray':
        zone='K'
    if profile=='flat':
        zone='S'
    elif profile in ('scallop','shrimp','swimcrab','clawed'):
        zone='K' if hi<42 else 'S'
    elif profile not in ('deep','needle','jack','swift','dolphin','shark','horse','pipe','bait'):
        if row['reef'] or row['zone']=='reef-associated':
            zone='R'
        elif row['grass'] and lo<4 and profile in ('goby','wrasse','puffer'):
            zone='G'
        elif row['rock'] and hi>27:
            zone='K'
    if zone=='G' and lo>3:
        zone='R'
    if zone=='K' and hi<22:
        zone='R'
    if zone=='D' or lo>=70:
        zone='D'
    elif lo>=9 and hi>25:
        zone='K'
    habitats = [ZONES[zone]]
    if zone in ('R','K') and hi>=27:
        habitats.append('sponge_garden' if zone=='R' else 'kelp_forest')
    if profile=='dolphin':
        lo=0
    if row['school'] or row['solo']:
        social = 's' if row['school'] else 'a'
    if profile in ('ray','shark'):
        social='a'
    if profile=='dolphin':
        social='p'
    feeding = row['food'] or ''
    if 'plankton' in feeding:
        diet = 'p'
    elif 'macrofauna' in feeding:
        diet = 'c'
    elif 'grazing' in feeding:
        diet = 'h'
    elif 'detritus+animals' in feeding:
        diet = 'o'
    size = min(row['common'] or maximum*.7,maximum)
    if unit == 'ML':
        size *= 3.1 if profile=='octopus' else 1.67
    if unit in ('CW','CL'):
        size *= 2 if unit=='CW' else 2.65
    if unit=='SL':
        size *= 1.12
    size = round(size,1)
    speed = 0.0 if profile in ('scallop','mussel','oyster') else .09 if reference['group']=='crustacea' else .16 if profile in ('horse','pipe','goby','flat') else round(min(2.1,.36+size*.007),2)
    fb = row['db']=='fb'
    source = 'FishBase' if fb else 'SeaLifeBase'
    site = 'www.fishbase.se' if fb else 'www.sealifebase.ca'
    taxonomy = dict(kingdom='Animalia',phylum=reference['taxonomy']['phylum'],
                    family=row['family'],genus=row['genus'],species=row['species'])
    taxonomy.update({'class':row['cl'],'order':row['order']})
    facts = [fact, f"{source} 收录的{name}最大{LENGTHS[unit]}为 {maximum:.4g} 厘米。",
             f"{name}的记录水深为 {lo} 至 {hi} 米。"]
    reference_shape = {}
    if fb and row['depth'] and 6 < row['depth'] < 80:
        reference_shape['body_depth'] = round(row['depth'],2)
    if row['tail'] in ('rounded','forked','emarginate','truncate','lunate'):
        reference_shape['tail'] = row['tail']
    return dict(id=key,edition=EDITION,name_zh=name,name_en=row['eng'] or latin,name_latin=latin,
        group=reference['group'],taxonomy=taxonomy,base_mesh=key,body_plan=model,atlas_profile=profile,
        atlas_pattern=mark,morphology=reference_shape,variant=reference['variant'],colors=colors,habitat=habitats,
        depth_range_m=[lo,hi],depth_estimate=False,activity=reference['activity'],diet=DIET[diet],social=SOCIAL[social],
        predators=[],prey=[],iucn='NA',size_cm=[size,size],size_basis='model',
        observation_zh=f"先看{name}的轮廓，再沿着身体寻找{WORDS[mark]}。",
        features=[feature,f"模型以{WORDS[mark]}作为辨认线索"],fun_facts=facts,
        behavior=dict(school_radius=3 if social=='s' else 1,max_speed=speed,
                      alert_distance=0 if speed<.1 else 3,flee_speed_mult=1.14),
        sources=[source+' 2024.07'],source_url=f"https://{site}/summary/{int(row['code'])}")


def main(folder, write):
    pool, names, used, codes = defaultdict(list),set(),set(),set()
    for path in sorted(OUT.glob('*.json')):
        d = json.loads(path.read_text(encoding='utf-8-sig'))
        if d.get('edition')==EDITION or d['taxonomy']['kingdom']!='Animalia':
            continue
        names.add(d['name_zh'])
        used.add(d['name_latin'].lower())
        codes.add(d.get('source_url'))
        if d.get('atlas_profile'):
            pool[d['atlas_profile']].append(d)
    chosen = []
    for db, count in (('slb',100),('fb',400)):
        rows = candidates(db,folder,pool,names,used)
        for options in rows.values():
            options.sort(key=lambda pair: (-pair[0],pair[1]['latin']))
        print(db,{k:len(v) for k,v in rows.items()})
        before = len(chosen)
        while len(chosen)<before+count:
            prior = len(chosen)
            for profile, options in sorted(rows.items()):
                if not options:
                    continue
                _, row = options.pop(0)
                ref = min(pool[profile],key=lambda d:(d['taxonomy']['genus']!=row['genus'],d['taxonomy']['family']!=row['family']))
                item = record(row, ref)
                if item['name_zh'] in names or item['source_url'] in codes or item['name_latin'].lower() in used:
                    continue
                chosen.append(item)
                names.add(item['name_zh'])
                used.add(item['name_latin'].lower())
                codes.add(item['source_url'])
                if len(chosen)>=before+count:
                    break
            if len(chosen)==prior and not any(rows.values()):
                raise ValueError(f'Only {len(chosen)-before} eligible {db} records')
    print('animals',len(used),'added',len(chosen),'measured',sum(bool(c['morphology']) for c in chosen))
    assert len(used)==1000 and len(names)==1000
    if write:
        for item in chosen:
            path = OUT / (item['id']+'.json')
            assert not path.exists() or json.loads(path.read_text(encoding='utf8')).get('edition')==EDITION
            path.write_text(json.dumps(item,indent=2,ensure_ascii=False)+'\n',encoding='utf8')


if __name__ == '__main__':
    main(Path(sys.argv[1]),'--write' in sys.argv)
