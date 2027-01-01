# Gera ProfissoesDados.lua a partir das tabelas do cliente do WoW Forever
# (wago.tools, product=wowf). Só números (nomes vêm do jogo na hora), mais os
# nomes de ferramentas / lugares (bigorna, forja) em pt e en.
#   python -I build_profdata.py <pasta csv> <saida.lua>
import csv, sys, os

src, out = sys.argv[1], sys.argv[2]

def load(name):
    with open(os.path.join(src, name + '.csv'), encoding='utf-8') as f:
        return list(csv.DictReader(f))

def I(v):
    try:
        return int(float(v))
    except Exception:
        return 0

PROFS = {171: 'alchemy', 164: 'blacksmithing', 333: 'enchanting', 202: 'engineering',
         165: 'leatherworking', 197: 'tailoring', 185: 'cooking', 129: 'firstaid'}

sla = load('SkillLineAbility')
names = {I(r['ID']): r['Name_lang'] for r in load('SpellName')}
reag = {}
for r in load('SpellReagents'):
    lst = []
    for k in range(8):
        it, n = I(r['Reagent_%d' % k]), I(r['ReagentCount_%d' % k])
        if it > 0 and n > 0:
            lst.append((it, n))
    if lst:
        reag[I(r['SpellID'])] = lst
create = {}
for r in load('SpellEffect'):
    if I(r['Effect']) == 24 and I(r['EffectItemType']) > 0:
        sid = I(r['SpellID'])
        if sid not in create:
            cnt = max(1, I(r['EffectBasePointsF']))
            create[sid] = (I(r['EffectItemType']), cnt)
cool = set()
for r in load('SpellCooldowns'):
    if I(r['RecoveryTime']) >= 60000 or I(r['CategoryRecoveryTime']) >= 60000:
        cool.add(I(r['SpellID']))
catcd = {I(r['ID']) for r in load('SpellCategory') if I(r['ChargeRecoveryTime']) >= 60000}
for r in load('SpellCategories'):
    if I(r['Category']) in catcd or I(r['ChargeCategory']) in catcd:
        cool.add(I(r['SpellID']))
tools = {}
for r in load('SpellTotems'):
    t = []
    for k in range(2):
        c = I(r['RequiredTotemCategoryID_%d' % k])
        if c:
            t.append('c%d' % c)
        it = I(r['Totem_%d' % k])
        if it:
            t.append('i%d' % it)
    if t:
        tools[I(r['SpellID'])] = t
focus = {}
for r in load('SpellCastingRequirements'):
    f = I(r['RequiresSpellFocus'])
    if f:
        focus[I(r['SpellID'])] = f

sparse = {I(r['ID']): r for r in load('ItemSparse')}
itemcls = {I(r['ID']): (I(r['ClassID']), I(r['SubclassID'])) for r in load('Item')}
ieff = {I(r['ID']): r for r in load('ItemEffect')}
# pergaminho de receita -> receita que ensina
teach = {}
for r in load('ItemXItemEffect'):
    e = ieff.get(I(r['ItemEffectID']))
    if e and I(e['TriggerType']) == 6:
        item = I(r['ItemID'])
        if itemcls.get(item, (0,))[0] == 9:
            teach.setdefault(I(e['SpellID']), []).append(item)

BAD = ('UNUSED', 'DEPRECATED', 'TEST', '[PH]', 'OLD', 'ZZ', 'QA ', 'DND', 'DEBUG', 'NYI')
def bad_name(n):
    u = (n or '').upper()
    return (not n) or any(u.startswith(b) or (' ' + b) in u or ('(' + b) in u for b in BAD)

recipes = {p: [] for p in PROFS}
seen = set()
items_needed = set()
ritems_out = {}
for r in sla:
    p = I(r['SkillLine'])
    if p not in PROFS:
        continue
    sid = I(r['Spell'])
    if sid in seen:
        continue
    y, g = I(r['TrivialSkillLineRankLow']), I(r['TrivialSkillLineRankHigh'])
    if sid not in reag or g <= 0:
        continue
    if bad_name(names.get(sid)):
        continue
    # material que não existe neste cliente (ou "DEPRECATED ITEM"): a receita não pode ser feita
    if any(it not in sparse or bad_name(sparse[it]['Display_lang']) for it, _ in reag[sid]):
        continue
    seen.add(sid)
    # pergaminhos válidos (com nome e da mesma profissão)
    learn, rlist = 0, []
    for it in teach.get(sid, []):
        s = sparse.get(it)
        if not s or bad_name(s['Display_lang']):
            continue
        rk = I(s['RequiredSkillRank'])
        rlist.append(it)
        items_needed.add(it)
        ritems_out[it] = (sid, rk, I(s['BuyPrice']), I(s['MinFactionID']), I(s['MinReputation']), I(s['RequiredAbility']))
        learn = rk if not learn else min(learn, rk)
    out_item, out_n = create.get(sid, (0, 0))
    if out_item:
        items_needed.add(out_item)
    for it, _ in reag[sid]:
        items_needed.add(it)
    flags = 0
    if sid in cool: flags |= 1
    acq = I(r['AcquireMethod'])
    if acq == 1: flags |= 2           # vem junto com a profissão
    cm = I(r['ClassMask'])
    rm = I(r['RaceMasks_0'])
    recipes[p].append(dict(s=sid, y=y, g=g, u=max(1, I(r['NumSkillUps'])), learn=learn, flags=flags,
                           out=out_item, n=out_n, reag=reag[sid], items=rlist, cm=cm if cm > 0 else 0,
                           rm=rm if rm not in (0, -1) else 0, tools=tools.get(sid), focus=focus.get(sid, 0)))

# nomes de ferramentas / lugares
def names_of(table):
    d = {}
    for loc in ('', '_ptBR'):
        path = os.path.join(src, table + loc + '.csv')
        if os.path.exists(path):
            for r in csv.DictReader(open(path, encoding='utf-8')):
                d.setdefault(I(r['ID']), {})['pt' if loc else 'en'] = r['Name_lang']
    return d
tcat, sfo = names_of('TotemCategory'), names_of('SpellFocusObject')
used_c, used_f = set(), set()
for p in recipes:
    for x in recipes[p]:
        for t in x['tools'] or []:
            if t[0] == 'c': used_c.add(int(t[1:]))
            else: items_needed.add(int(t[1:]))
        if x['focus']: used_f.add(x['focus'])

def q(s):
    return '"' + (s or '').replace('\\', '\\\\').replace('"', '\\"') + '"'

# esfolar (Classic 1.12, ver esfolar_classic.csv): o cliente não diz que bicho dá que couro
skins = []
spath = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'esfolar_classic.csv')
if os.path.exists(spath):
    for r in csv.DictReader(l for l in open(spath, encoding='utf-8') if not l.startswith('#')):
        it = I(r['item'])
        if it in sparse:
            skins.append((it, I(r['req']), r['npcs'].strip()))
            items_needed.add(it)
L = []
L.append('-- GERADO por build_profdata.py a partir das tabelas do cliente do WoW Forever')
L.append('-- (wago.tools, product=wowf). Não editar à mão.')
L.append('-- Receita: { spell, amarelo, cinza, pontos, aprender, flags, item feito, quantos, "item:qtd ...", "pergaminhos", classe, raça, "ferramentas", lugar }')
L.append('-- flags: 1 = tem recarga, 2 = vem junto com a profissão')
L.append('local _, NS = ...')
L.append('local D = {}')
L.append('NS.ProfData = D')
L.append('D.recipes = {')
total = 0
for p in sorted(recipes):
    L.append('[%d] = {' % p)
    for x in sorted(recipes[p], key=lambda z: (z['y'], z['s'])):
        rs = ' '.join('%d:%d' % (a, b) for a, b in x['reag'])
        its = ' '.join(str(i) for i in x['items'])
        tl = ' '.join(x['tools'] or [])
        L.append('{%d,%d,%d,%d,%d,%d,%d,%d,"%s","%s",%d,%d,"%s",%d},' % (
            x['s'], x['y'], x['g'], x['u'], x['learn'], x['flags'], x['out'], x['n'], rs, its, x['cm'], x['rm'], tl, x['focus']))
        total += 1
    L.append('},')
L.append('}')
# itens: id = { compra, venda, qualidade, classe, subclasse }
L.append('-- item: { compra no comerciante, venda, qualidade, classe, subclasse }')
L.append('D.items = {')
for it in sorted(items_needed):
    s = sparse.get(it)
    if not s:
        continue
    c, sc = itemcls.get(it, (0, 0))
    qual = I(s.get('OverallQualityID', 0))
    L.append('[%d]={%d,%d,%d,%d,%d},' % (it, I(s['BuyPrice']), I(s['SellPrice']), qual, c, sc))
L.append('}')
L.append('-- pergaminho: { receita, nível para aprender, preço no comerciante, facção, reputação, especialização exigida (feitiço; 0 = nenhuma) }')
L.append('D.recipeItems = {')
for it in sorted(ritems_out):
    a = ritems_out[it]
    L.append('[%d]={%d,%d,%d,%d,%d,%d},' % (it, *a))
L.append('}')
L.append('D.toolCats = {')
for c in sorted(used_c):
    n = tcat.get(c, {})
    L.append('[%d]={en=%s,pt=%s},' % (c, q(n.get('en')), q(n.get('pt') or n.get('en'))))
L.append('}')
L.append('D.focus = {')
for f in sorted(used_f):
    n = sfo.get(f, {})
    L.append('[%d]={en=%s,pt=%s},' % (f, q(n.get('en')), q(n.get('pt') or n.get('en'))))
L.append('}')
# instrutor (Classic 1.12, ver instrutor_classic.csv): o cliente do Forever não traz
train, ranks, sets, setIdx = {}, {}, [], {}
def SetOf(txt):
    # (as listas de instrutores se repetem muito: vira um número)
    txt = (txt or '').strip()
    if not txt:
        return 0
    if txt not in setIdx:
        sets.append(txt)
        setIdx[txt] = len(sets)
    return setIdx[txt]
tpath = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'instrutor_classic.csv')
if os.path.exists(tpath):
    have = {x['s'] for p in recipes for x in recipes[p]}
    yellow = {x['s']: x['y'] for p in recipes for x in recipes[p]}
    for r in csv.DictReader(l for l in open(tpath, encoding='utf-8') if not l.startswith('#')):
        line, s, req, cost, lvl = (I(r[k]) for k in ('line', 'spell', 'req', 'cost', 'level'))
        if I(r['rank']):
            if req > 1:
                ranks.setdefault(line, []).append((req, lvl, cost, SetOf(r.get('trainers'))))
        elif s in have:
            # o Forever mudou onde cada receita fica amarela; o nível de aprender vai junto
            # (os pergaminhos do próprio cliente mostram isso: pedem o mesmo tanto a menos)
            cy = I(r.get('yellow', 0))
            if cy > 0 and yellow.get(s):
                req = max(1, req + yellow[s] - cy)
            train[s] = (req, cost, lvl, SetOf(r.get('trainers')))
L.append('-- instrutores (NPC) que ensinam: D.train/D.ranks apontam para uma destas listas')
L.append('D.trainerSets = {')
for txt in sets:
    L.append('"%s",' % txt)
L.append('}')
L.append('-- instrutor (Classic 1.12, deslocado pelas cores do Forever): receita = { nível de profissão, preço, nível do personagem, lista de instrutores }')
L.append('D.train = {')
for s in sorted(train):
    L.append('[%d]={%d,%d,%d,%d},' % (s, *train[s]))
L.append('}')
L.append('-- graus: profissão = { { nível de profissão, nível do personagem, preço, lista de instrutores } ... } (Artífice, Especialista, Artesão)')
L.append('D.ranks = {')
for line in sorted(ranks):
    L.append('[%d]={%s},' % (line, ','.join('{%d,%d,%d,%d}' % g for g in sorted(ranks[line]))))
L.append('}')
# pontos de coleta nos mapas de zona (ver coleta_classic.csv)
pins = {}
# (e pesca_pontos.csv: onde pescar, na beira da água, tirado do terreno)
for fname in ('coleta_classic.csv', 'pesca_pontos.csv'):
    cpath = os.path.join(os.path.dirname(os.path.abspath(__file__)), fname)
    if not os.path.exists(cpath):
        continue
    for r in csv.DictReader(l for l in open(cpath, encoding='utf-8') if not l.startswith('#')):
        it = I(r['item'])
        if it in sparse or r['kind'] == 'spot':
            pins.setdefault(I(r['map']), []).append((r['kind'], it, I(r['req']), r['pts'].strip()))
L.append('-- coleta no mapa da zona: mapa = { { "herb"|"mine"|"fish"|"spot", item, perícia, "xxxyyy..." } } (0..999)')
L.append('D.pins = {')
for m in sorted(pins):
    L.append('[%d]={%s},' % (m, ','.join('{"%s",%d,%d,"%s"}' % x for x in pins[m])))
L.append('}')
L.append('-- esfolar (Classic 1.12): couro = { perícia, "bicho:chance ..." }, na ordem da perícia')
L.append('D.skin = {')
for it, req, npcs in skins:
    L.append('[%d]={%d,"%s"},' % (it, req, npcs))
L.append('}')
L.append('D.skinOrder = {%s}' % ','.join(str(it) for it, _, _ in sorted(skins, key=lambda x: (x[1], x[0]))))
# comerciantes anotados pelos jogadores: não vêm do cliente, ficam como estão no arquivo atual
if os.path.exists(out):
    old = open(out, encoding='utf-8').read().replace('\r\n', '\n')
    k = old.find('-- bichos de esfolar do mundo aberto') # (e os comerciantes, logo depois)
    if k < 0: k = old.find('-- comerciantes do Forever anotados')
    if k >= 0:
        L.append(old[k:].rstrip('\n'))
with open(out, 'w', encoding='utf-8', newline='\n') as fo:
    fo.write('\n'.join(L) + '\n')
print('receitas', total, {PROFS[p]: len(recipes[p]) for p in recipes}, 'itens', len(items_needed), 'pergaminhos', len(ritems_out), 'instrutor', len(train), 'bytes', os.path.getsize(out))
