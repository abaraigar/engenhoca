import csv, json
exec(open('gather_an.py').read().split('# nós:')[0])   # G, ct, go, gol, ref, lock, flat()
S = json.load(open('era/gospawn.json'))
sent = {int(k): v for k, v in S['sent'].items()}
um = {int(r['ID']): r for r in csv.DictReader(open('wowf/UiMap.csv', encoding='utf-8'))}
A = {}
for r in csv.DictReader(open('wowf/UiMapAssignment.csv', encoding='utf-8')):
    u = int(r['UiMapID'])
    if r['WMOGroupID'] != '0' or um.get(u, {}).get('Type') != '3': continue
    A.setdefault(int(r['MapID']), []).append((u, float(r['Region_0']), float(r['Region_1']), float(r['Region_3']), float(r['Region_4']),
        float(r['UiMin_0']), float(r['UiMin_1']), float(r['UiMax_0']), float(r['UiMax_1'])))
sp = {int(r['ID']) for r in csv.DictReader(open('wowf/ItemSparse.csv', encoding='utf-8'))}
GATHER = {2447,765,2449,785,2450,3820,2453,3355,3369,3356,3357,3818,3821,3358,3819,4625,8831,8836,8838,8839,8845,8846,13464,13463,13465,13466,13467,13468,
          2770,2771,2775,2772,2776,3858,7911,11370,10620}
info = {}  # go entry -> (kind, item, req)
for e, (t, name, d0, d1) in go.items():
    if t == 3 and d0 in lock:
        lt_, sk = lock[d0]
        loot = {it: p for it, p in flat(gol, d1).items() if it in GATHER}
        if loot:
            info[e] = ('herb' if lt_ == 2 else 'mine', max(loot, key=loot.get), sk)
    elif t == 25:
        loot = {it: p for it, p in flat(gol, d1).items() if it in sp and it not in GATHER}
        if loot:
            info[e] = ('fish', max(loot, key=loot.get), 0)
pts = {}
for g, i, mp, x, y in S['spawn']:
    for e in ([i] if i else sent.get(g, [])):
        if e not in info: continue
        kind, item, req = info[e]
        for (u, x0, y0, x1, y1, a0, b0, a1, b1) in A.get(mp, []):
            if x0 <= x <= x1 and y0 <= y <= y1:
                mu = a0 + (a1 - a0) * (y1 - y) / (y1 - y0)
                mv = b0 + (b1 - b0) * (x1 - x) / (x1 - x0)
                if 0 <= mu < 1 and 0 <= mv < 1:
                    pts.setdefault((u, kind, item, req), set()).add((int(mu * 1000), int(mv * 1000)))
out = ['# Pontos de coleta (Classic 1.12): cardumes de peixe (pesca), ervas e minérios, por mapa de zona.',
       '# Posições: banco de dados aberto do CMaNGOS (github.com/cmangos/classic-db z2815: gameobject,',
       '# gameobject_spawn_entry, gameobject_template, gameobject_loot_template); perícia: tabela Lock do',
       '# cliente do Forever; conversão para o mapa: UiMapAssignment do cliente (wago.tools). Fatos numéricos.',
       '# pts = pares xxxyyy (0..999 = 0..99,9% do mapa).',
       'map,kind,item,req,pts']
n = 0
for (u, kind, item, req), s in sorted(pts.items()):
    out.append('%d,%s,%d,%d,%s' % (u, kind, item, req, ''.join('%03d%03d' % p for p in sorted(s))))
    n += len(s)
open('C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/Bugiganga/ferramentas/coleta_classic.csv', 'w', encoding='utf-8', newline='\n').write('\n'.join(out) + '\n')
print('linhas', len(out) - 6, 'pontos', n, 'fish', sum(len(s) for k, s in pts.items() if k[1] == 'fish'))
