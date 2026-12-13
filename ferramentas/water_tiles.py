import csv, struct, os, json
TILE = 1600.0 / 3.0
def chunks(buf):
    i = 0
    while i + 8 <= len(buf):
        tag = buf[i:i+4][::-1].decode(errors='replace'); size = struct.unpack('<I', buf[i+4:i+8])[0]
        yield tag, buf[i+8:i+8+size]; i += 8 + size
um = {int(r['ID']): r for r in csv.DictReader(open('wowf/UiMap.csv', encoding='utf-8'))}
ZON = [1426,1429,1420,1432,1436,1421,1433,1431,1437,1424,1416,1417,1434,1435,1418,1425,1427,1419,1428,1422,1423,1430,
       1411,1412,1438,1439,1413,1442,1440,1441,1443,1445,1444,1446,1447,1448,1449,1450,1452,1451,1453,1455,1458,1454,1456,1457]
rows = {}
for r in csv.DictReader(open('wowf/UiMapAssignment.csv', encoding='utf-8')):
    u = int(r['UiMapID'])
    if u in ZON and r['OrderIndex'] == '0' and r['WMOGroupID'] == '0':
        rows[u] = r
need = {}
for u, r in rows.items():
    cont = int(r['MapID'])
    x0, y0, x1, y1 = float(r['Region_0']), float(r['Region_1']), float(r['Region_3']), float(r['Region_4'])
    for ty in range(int(32 - x1 / TILE), int(32 - x0 / TILE) + 1):
        for tx in range(int(32 - y1 / TILE), int(32 - y0 / TILE) + 1):
            need.setdefault((cont, tx, ty), set()).add(u)
VER = '1.60.1.71346'
todo = []
for cont in (0, 1):
    maid = [b for t, b in chunks(open('mm/wdt_%d.bin' % cont, 'rb').read()) if t == 'MAID'][0]
    for (c, tx, ty) in need:
        if c != cont: continue
        k = ty * 64 + tx
        fd = struct.unpack('<8I', maid[k*32:k*32+32])[0]
        p = 'mm/root_%d_%d_%d.adt' % (cont, tx, ty)
        if fd and not (os.path.exists(p) and os.path.getsize(p) > 200):
            todo.append(('https://wago.tools/api/casc/%d?version=%s' % (fd, VER), p))
print(len(rows), 'zonas', len(need), 'tiles', len(todo), 'faltam')
json.dump(todo, open('mm/water_todo.json', 'w'))
