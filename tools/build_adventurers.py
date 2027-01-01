"""Bake G160 outfits. Run from repo root with the extracted KayKit gltf directory."""
import copy
import json
import struct
import sys
from pathlib import Path

OUT = Path('client/godot/assets/models/characters/adventurers')
# Head, torso, arms, legs; rigid props retain the source bone-local transform.
# H = hooded Rogue. All five exports use the same joint order and bind pose.
RECIPES = {
    'knight': ('KKKK', '1H_Sword'),
    'mage': ('MMMM', 'Mage_Hat 1H_Wand'),
    'elf': ('RRRR', '1H_Crossbow'),
    'blade_master': ('KBKK', 'Knight_Helmet Knight_Cape 2H_Sword'),
    'grand_master': ('HMKM', 'Mage_Cape Spellbook_open 2H_Staff'),
    'high_elf': ('HRKR', 'Rogue_Cape 2H_Crossbow'),
    'gladiator': ('HKKM', 'Mage_Cape 1H_Sword'),
    'duel_master': ('KMKK', 'Knight_Helmet Mage_Cape 1H_Sword'),
    'smith': ('BBBB', '1H_Axe'),
    'keeper': ('KRRK', 'Spellbook'),
    'innkeeper': ('BRBR', 'Mug'),
    'portal': ('MMRM', 'Mage_Hat Spellbook_open'),
    'chaos': ('HRBB', 'Throwable'),
    'angel': ('KKMK', 'Knight_Cape Badge_Shield 1H_Wand'),
    'charon': ('HBMB', 'Barbarian_Cape 2H_Staff'),
    'forest': ('RRMR', 'Rogue_Cape 1H_Wand'),
    'ice': ('BKKK', 'Barbarian_Hat Knight_Cape'),
    'dungeon': ('HBKR', 'Knife Spike_Shield'),
    'anfi': ('RKBK', '1H_Sword Round_Shield'),
    'lina': ('RMRR', 'Mug'),
    'lucy': ('MMMK', 'Mage_Cape 2H_Staff'),
    'sea': ('HMMR', 'Spellbook 1H_Wand'),
    'sand': ('BBRB', 'Barbarian_Hat Spellbook_open'),
}
CLIPS = {'Idle': 'Idle', 'Walking_A': 'Walk', 'Death_A': 'Death',
         '1H_Melee_Attack_Slice_Diagonal': 'Attack', 'Hit_A': 'Hit'}
EXTRA = {'gladiator': 'Spellcast_Shoot', 'duel_master': 'Spellcast_Shoot',
         'mage': 'Spellcast_Shoot', 'grand_master': 'Spellcast_Raise',
         'elf': '1H_Ranged_Shoot', 'high_elf': '2H_Ranged_Shoot',
         'blade_master': '2H_Melee_Attack_Slice'}


def read(name):
    data = (Path(sys.argv[1]) / (name + '.glb')).read_bytes()
    end = 20 + struct.unpack_from('<I', data, 12)[0]
    return json.loads(data[20:end]), data[end + 8:]


def joints(doc):
    return [doc['nodes'][i]['name'] for i in doc['skins'][0]['joints']]


def split_limb(result, binary, mesh, arm):
    """Separate cuff/boot triangles in bind space; retain shared skin weights."""
    def unpack(index, fmt):
        accessor = result['accessors'][index]
        view = result['bufferViews'][accessor['bufferView']]
        assert 'byteStride' not in view and not accessor.get('byteOffset')
        return struct.unpack_from('<' + fmt * accessor['count'], binary, view['byteOffset'])

    p, = mesh['primitives']
    assert result['accessors'][p['indices']]['componentType'] == 5123
    verts = unpack(p['attributes']['POSITION'], 'fff')
    indices = unpack(p['indices'], 'H')
    groups = [[], []]
    for i in range(0, len(indices), 3):
        tri = indices[i:i + 3]
        center = sum(verts[3 * j + (0 if arm else 1)] for j in tri) / 3
        groups[abs(center) > .65 if arm else center < .23].extend(tri)
    mesh['primitives'] = []
    for group in groups:
        assert group
        view = len(result['bufferViews'])
        result['bufferViews'].append(dict(buffer=0, byteOffset=len(binary), byteLength=len(group)*2))
        binary.extend(struct.pack('<' + 'H' * len(group), *group))
        binary.extend(bytes(-len(binary) % 4))
        mesh['primitives'].append(dict(p, indices=len(result['accessors'])))
        result['accessors'].append(dict(bufferView=view, componentType=5123, count=len(group), type='SCALAR'))


def bake(name, parts, props):
    base = sources['K'][0]
    result = {k: copy.deepcopy(base[k]) for k in ('asset', 'scenes', 'scene', 'nodes', 'skins', 'samplers')}
    for k in ('meshes', 'materials', 'images', 'textures', 'bufferViews', 'accessors', 'animations'):
        result[k] = []
    binary = bytearray()
    indices = {}

    def add(key, obj):
        result[key].append(obj)
        return len(result[key]) - 1

    def copy_index(src, key, index):
        ident = src, key, index
        if ident not in indices:
            doc, data = sources[src]
            obj = doc[key][index].copy()
            if key == 'bufferViews':
                start = obj.get('byteOffset', 0)
                obj['byteOffset'] = len(binary)
                binary.extend(data[start:start + obj['byteLength']])
                binary.extend(bytes(-len(binary) % 4))
            else:
                obj['bufferView'] = copy_index(src, 'bufferViews', obj['bufferView'])
            indices[ident] = add(key, obj)
        return indices[ident]

    def acc(index, src='K'):
        return copy_index(src, 'accessors', index)

    materials = {}
    nodes = result['nodes']
    # Preserve animation target indices until all attachments have been rebuilt.
    for node in nodes:
        if 'children' in node:
            node['children'] = [i for i in node['children'] if 'mesh' not in base['nodes'][i]]
            if not node['children']:
                del node['children']
    for i, node in enumerate(nodes):
        if 'mesh' in node:
            nodes[i] = {}
    for src, (doc, _) in sources.items():
        assert joints(doc) == joints(base)
        for i, node in enumerate(doc['nodes']):
            if 'mesh' not in node:
                continue
            if 'skin' in node:
                part = node['name'].split('_')[1]
                slot = next(i for i, prefix in enumerate(('Head', 'Body', 'Arm', 'Leg')) if part.startswith(prefix))
                if parts[slot] != src:
                    continue
            elif node['name'] not in props.split() or src == 'H':
                continue
            if src not in materials:
                texture = add('textures', {'source': copy_index(src, 'images', 0), 'sampler': 0})
                mat = copy.deepcopy(doc['materials'][0])
                mat['pbrMetallicRoughness']['baseColorTexture']['index'] = texture
                materials[src] = add('materials', mat)
            mesh = copy.deepcopy(doc['meshes'][node['mesh']])
            for p in mesh['primitives']:
                p['attributes'] = {k: acc(v, src) for k, v in p['attributes'].items()}
                p['indices'] = acc(p['indices'], src)
                p['material'] = materials[src]
            if 'skin' in node and slot >= 2 and (name == 'knight' or name in EXTRA):
                split_limb(result, binary, mesh, slot == 2)
            parent = next(n['name'] for n in doc['nodes'] if i in n.get('children', []))
            target = next(n for n in nodes if n.get('name') == parent)
            target.setdefault('children', []).append(len(nodes))
            nodes.append(dict(node, mesh=add('meshes', mesh)))
    assert len(result['meshes']) == 6 + len(props.split())
    skin = result['skins'][0]
    skin['inverseBindMatrices'] = acc(skin['inverseBindMatrices'])
    for anim in base['animations']:
        key = anim['name']
        if key not in CLIPS and key != EXTRA.get(name):
            continue
        clip = copy.deepcopy(anim)
        clip['name'] = CLIPS.get(key, key)
        for s in clip['samplers']:
            for field in ('input', 'output'):
                s[field] = acc(s[field])
        add('animations', clip)
    # Compact discarded mesh nodes and remap all references.
    remap = {old: new for new, old in enumerate(i for i, n in enumerate(nodes) if n)}
    result['nodes'] = [n for n in nodes if n]
    for n in result['nodes']:
        if 'children' in n:
            n['children'] = [remap[i] for i in n['children']]
    skin['joints'] = [remap[i] for i in skin['joints']]
    result['scenes'][0]['nodes'] = [remap[i] for i in base['scenes'][0]['nodes']]
    for clip in result['animations']:
        for channel in clip['channels']:
            t = channel['target']
            t['node'] = remap[t['node']]
    result['buffers'] = [{'byteLength': len(binary)}]
    header = json.dumps(result, separators=(',', ':')).encode()
    header += b' ' * (-len(header) % 4)
    (OUT / (name + '.glb')).write_bytes(struct.pack('<4sIII4s', b'glTF', 2,
        28 + len(header) + len(binary), len(header), b'JSON') + header +
        struct.pack('<I4s', len(binary), b'BIN\0') + binary)


if __name__ == '__main__':
    sources = dict(zip('BKMRH', map(read, ['Barbarian', 'Knight', 'Mage', 'Rogue', 'Rogue_Hooded'])))
    OUT.mkdir(parents=True, exist_ok=True)
    for name, recipe in RECIPES.items():
        bake(name, *recipe)
