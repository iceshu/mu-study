"""Official GPT image route; originals/log kept outside repo, 128px game assets.
Run from repo root. Retries twice then records nearest sibling fallback.
"""
import concurrent.futures, json, pathlib, subprocess, shutil
from PIL import Image
ROOT = pathlib.Path(__file__).resolve().parents[3]
OUT = ROOT / 'client/godot/assets/ui/icons'
WORK = pathlib.Path.home() / 'workspace/verification/bag-equip/icon-generation'
TOOL = pathlib.Path.home() / 'workspace/custom-connectors/custom.openai/bin/openai_image.py'
DESCS = ['small battle axe','short sword','curved dagger','slender rapier','Roman gladius','hand axe','spiked mace','broad flat short sword','skull wizard staff','short bow','long bow','crossbow']
for material in ['brown leather','crimson reinforced leather','green elven vine']:
    DESCS += [material+' '+s for s in ['helmet','chest armor','leggings','pair of gloves','pair of boots']]
DESCS += ['round shield','red healing potion flask','blue mana potion flask','golden cut blessing jewel','blue cut soul jewel','purple chaos gemstone','pair of green fairy wings','pair of white angel wings','pair of crimson demon wings']
IDS = list(range(1,29))+[101,102,201,202,203,401,402,403]
def generate(pair):
    i, desc = pair
    raw = WORK / f'item_{i}.png'
    for attempt in range(2):
        p = subprocess.run(['python3',str(TOOL),'--model','gpt-image-1-mini','--prompt',f'Single inventory game icon: {desc}. MU Online fantasy RPG style, bright saturated colors, polished gold trim, strong readable silhouette at 48 pixels. One centered item fills 85 percent of square, clean very dark navy background, no text, no letters, no numbers, no frame, no collage.','--out',str(raw)],capture_output=True,text=True)
        (WORK / f'{i}-{attempt}.log').write_text(p.stdout+p.stderr)
        if p.returncode == 0:
            Image.open(raw).convert('RGBA').resize((128,128),Image.Resampling.LANCZOS).save(OUT/f'item_{i}.png')
            return str(i), {'source':'generated','description':desc}
    return str(i), {'source':'failed','description':desc}
if __name__ == '__main__':
    WORK.mkdir(parents=True,exist_ok=True)
    OUT.mkdir(parents=True,exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        records = dict(pool.map(generate,zip(IDS,DESCS)))
    for i in IDS:
        if records[str(i)]['source'] == 'failed':
            group = list(range(1,13)) if i<=12 else ([13+(i-13)%5+5*k for k in range(3)] if i<=27 else ([101,102] if i in [101,102] else ([401,402,403] if i>=401 else [201,202,203])))
            siblings = [s for s in group if records.get(str(s),{}).get('source')=='generated']
            if not siblings:
                raise RuntimeError(f'No usable sibling for {i}; inspect generation logs')
            sibling = min(siblings,key=lambda s:abs(s-i))
            shutil.copyfile(OUT/f'item_{sibling}.png',OUT/f'item_{i}.png')
            records[str(i)].update(source='fallback',sibling=sibling)
    (OUT/'item_manifest.json').write_text(json.dumps(records,ensure_ascii=False,indent=2)+'\n')
