import gzip, re, json, sys
WANT = {'creature_template', 'skinning_loot_template', 'gameobject_template', 'gameobject_loot_template', 'reference_loot_template', 'fishing_loot_template'}
def rows(vals):
    i, n = 0, len(vals)
    while i < n:
        if vals[i] != '(':
            i += 1; continue
        i += 1; row = []; cur = []; q = False
        while i < n:
            c = vals[i]
            if q:
                if c == '\\': cur.append(vals[i+1]); i += 2; continue
                if c == "'": q = False
                else: cur.append(c)
            else:
                if c == "'": q = True
                elif c == ',': row.append(''.join(cur)); cur = []
                elif c == ')': row.append(''.join(cur)); break
                else: cur.append(c)
            i += 1
        yield row
        i += 1
data = {t: [] for t in WANT}
with gzip.open('era/cdb.sql.gz', 'rt', encoding='utf-8', errors='replace') as f:
    for line in f:
        m = re.match(r'INSERT INTO `(\w+)` VALUES ', line)
        if m and m[1] in WANT:
            data[m[1]].extend(rows(line[m.end():]))
for t in data: print(t, len(data[t]), file=sys.stderr)
ct = {int(r[0]): (r[1], int(r[3]), int(r[4]), int(r[58])) for r in data['creature_template']}
go = {int(r[0]): (int(r[1]), r[3], int(r[8]), int(r[9])) for r in data['gameobject_template']}
def lt(rs):
    d = {}
    for r in rs: d.setdefault(int(r[0]), []).append((int(r[1]), float(r[2]), int(r[3]), int(r[4])))
    return d
json.dump({'ct': ct, 'go': go, 'skin': lt(data['skinning_loot_template']), 'gol': lt(data['gameobject_loot_template']),
           'ref': lt(data['reference_loot_template']), 'fish': lt(data['fishing_loot_template'])}, open('era/gather.json', 'w'))
