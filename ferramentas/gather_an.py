import json, csv
G = json.load(open('era/gather.json'))
ct = {int(k): v for k, v in G['ct'].items()}; go = {int(k): v for k, v in G['go'].items()}
def L(name): return {int(k): v for k, v in G[name].items()}
skin, gol, ref = L('skin'), L('gol'), L('ref')
lock = {}
for r in csv.DictReader(open('dl_lock/Lock.csv', encoding='utf-8')):
    for i in range(8):
        if r['Type_%d' % i] == '2' and r['_Index_%d' % i] in ('2', '3'):
            lock[int(r['ID'])] = (int(r['_Index_%d' % i]), int(r['Skill_%d' % i]))
def flat(tbl, e, mul=1.0, depth=0, out=None):
    out = {} if out is None else out
    rs = tbl.get(e, [])
    groups = {}
    for it, ch, g, mc in rs: groups.setdefault(g, []).append((it, ch, mc))
    for g, lst in groups.items():
        if g == 0:
            items = [(it, abs(ch), mc) for it, ch, mc in lst]
        else:
            fixed = sum(abs(ch) for _, ch, _ in lst if ch != 0)
            zero = [x for x in lst if x[1] == 0]
            items = [(it, abs(ch) if ch != 0 else (100 - fixed) / len(zero), mc) for it, ch, mc in lst]
        for it, ch, mc in items:
            p = mul * ch / 100
            if mc < 0 and depth < 4: flat(ref, -mc, p, depth + 1, out)
            elif mc >= 0: out[it] = out.get(it, 0) + p
    return out
# nós: item -> [(go, nome, tipo, perícia, chance)]
nodes = {}
for e, (t, name, d0, d1) in go.items():
    if t != 3 or d0 not in lock: continue
    lt_, sk = lock[d0]
    for it, p in flat(gol, d1).items():
        nodes.setdefault(it, []).append((e, name, lt_, sk, round(p * 100, 1)))
# esfolar: item -> [(npc, nome, lo, hi, perícia, chance)]
def req(lv): return 0 if lv < 10 else ((lv - 10) * 10 if lv < 20 else lv * 5)
skinned = {}
for e, (name, lo, hi, sl) in ct.items():
    if not sl: continue
    for it, p in flat(skin, sl).items():
        skinned.setdefault(it, []).append((e, name, lo, hi, req(lo), round(p * 100, 1)))
json.dump({'nodes': nodes, 'skinned': skinned}, open('era/gather2.json', 'w'))
sp = {int(r['ID']): r['Display_lang'] for r in csv.DictReader(open('wowf/ItemSparse.csv', encoding='utf-8'))}
for it in (2447,765,2449,785,2450,3820,2453,3355,3369,3356,3357,3818,3821,3358,3819,4625,8831,8836,8838,8839,8845,8846,13464,13463,13465,13466,13467,13468,2770,2771,2775,2772,2776,3858,7911,11370,10620):
    ns = [n for n in nodes.get(it, []) if n[4] >= 20]
    print(it, sp.get(it), 'min', min((n[3] for n in ns), default=None), [(n[0], n[1], n[3], n[4]) for n in ns][:4])
