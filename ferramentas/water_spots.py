# Pontos para pescar em cada zona: beira de água (lago, rio, mar) do terreno do Forever (ADT: MH2O + área do MCNK)
import sys, os, csv, struct
sys.path.insert(0, 'pylibs')
import numpy as np
from scipy import ndimage
TILE = 1600.0 / 3.0; CHUNK = TILE / 16.0; CELL = CHUNK / 8.0
def chunks(buf):
    i = 0
    while i + 8 <= len(buf):
        tag = buf[i:i+4][::-1].decode(errors='replace'); size = struct.unpack('<I', buf[i+4:i+8])[0]
        yield tag, buf[i+8:i+8+size]; i += 8 + size
fishable = {int(r['ID']) for r in csv.DictReader(open('dl_lock/LiquidType.csv', encoding='utf-8')) if r['SoundBank'] in ('0', '1')}
parent = {int(r['ID']): int(r['ParentAreaID']) for r in csv.DictReader(open('areatable.csv', encoding='utf-8'))}
def top(a):
    for _ in range(10):
        p = parent.get(a, 0)
        if not p: return a
        a = p
    return a
um = {int(r['ID']): r for r in csv.DictReader(open('wowf/UiMap.csv', encoding='utf-8'))}
ZON = [1426,1429,1420,1432,1436,1421,1433,1431,1437,1424,1416,1417,1434,1435,1418,1425,1427,1419,1428,1422,1423,1430,
       1411,1412,1438,1439,1413,1442,1440,1441,1443,1445,1444,1446,1447,1448,1449,1450,1452,1451,1453,1455,1458,1454,1456,1457]
zrow = {}
for r in csv.DictReader(open('wowf/UiMapAssignment.csv', encoding='utf-8')):
    u = int(r['UiMapID'])
    if u in ZON and r['OrderIndex'] == '0' and r['WMOGroupID'] == '0': zrow[u] = r
N = 64 * 128
out = []
for cont in (0, 1):
    water = np.zeros((N, N), dtype=bool)   # [gy, gx]
    land = np.zeros((N, N), dtype=bool)
    area = np.zeros((1024, 1024), dtype=np.int32)
    for ty in range(64):
        for tx in range(64):
            p = 'mm/root_%d_%d_%d.adt' % (cont, tx, ty)
            if not os.path.exists(p): continue
            buf = open(p, 'rb').read()
            ci = 0; mh2o = None
            for tag, body in chunks(buf):
                if tag == 'MCNK':
                    cy, cx = divmod(ci, 16); ci += 1
                    area[ty*16+cy, tx*16+cx] = top(struct.unpack('<I', body[0x34:0x38])[0])
                    land[ty*128+cy*8:ty*128+cy*8+8, tx*128+cx*8:tx*128+cx*8+8] = True
                elif tag == 'MH2O':
                    mh2o = body
            if not mh2o: continue
            for c in range(256):
                oi, lc, oa = struct.unpack('<3I', mh2o[c*12:c*12+12])
                if not lc or not oi: continue
                cy, cx = divmod(c, 16)
                for l in range(lc):
                    lt, lvf, hmin, hmax, xo, yo, w, h, oe, ov = struct.unpack('<HHffBBBBII', mh2o[oi+l*24:oi+l*24+24])
                    if lt not in fishable: continue
                    ex = None
                    if oe:
                        bits = int.from_bytes(mh2o[oe:oe+(w*h+7)//8], 'little')
                    for yy in range(h):
                        for xx in range(w):
                            if oe and not (bits >> (yy*w+xx)) & 1: continue
                            gy = ty*128 + cy*8 + yo + yy; gx = tx*128 + cx*8 + xo + xx
                            water[gy, gx] = True
    land &= ~water
    # corpo d'água de bom tamanho e beira (água encostada em terra)
    lab, n = ndimage.label(water)
    size = ndimage.sum(water, lab, index=np.arange(n + 1))
    big = size[lab] >= 40          # ~ 700 jardas² (sem poças)
    shore = water & big & ndimage.binary_dilation(land, iterations=1)
    gy, gx = np.nonzero(shore)
    zarea = area[gy // 8, gx // 8]
    wx = 32 * TILE - gy * CELL - CELL / 2
    wyy = 32 * TILE - gx * CELL - CELL / 2
    for u, r in zrow.items():
        if int(r['MapID']) != cont: continue
        aid = int(r['AreaID'])
        sel = zarea == aid
        if not sel.any(): continue
        X, Y = wx[sel], wyy[sel]
        x0, y0, x1, y1 = float(r['Region_0']), float(r['Region_1']), float(r['Region_3']), float(r['Region_4'])
        a0, b0, a1, b1 = float(r['UiMin_0']), float(r['UiMin_1']), float(r['UiMax_0']), float(r['UiMax_1'])
        mu = a0 + (a1 - a0) * (y1 - Y) / (y1 - y0)
        mv = b0 + (b1 - b0) * (x1 - X) / (x1 - x0)
        ok = (mu >= 0.02) & (mu < 0.98) & (mv >= 0.02) & (mv < 0.98)
        X, Y, mu, mv = X[ok], Y[ok], mu[ok], mv[ok]
        if len(X) == 0: continue
        # espalhados: o primeiro perto do centro da zona, depois sempre o mais longe dos já escolhidos (mín. 220 jardas)
        cxw, cyw = X.mean(), Y.mean()
        d = (X - cxw) ** 2 + (Y - cyw) ** 2
        pick = [int(np.argmin(d))]
        dmin = (X - X[pick[0]]) ** 2 + (Y - Y[pick[0]]) ** 2
        while len(pick) < 8:
            j = int(np.argmax(dmin))
            if dmin[j] < 220 ** 2: break
            pick.append(j)
            dmin = np.minimum(dmin, (X - X[j]) ** 2 + (Y - Y[j]) ** 2)
        pts = ''.join('%03d%03d' % (int(mu[j]*1000), int(mv[j]*1000)) for j in pick)
        out.append('%d,spot,0,0,%s' % (u, pts))
        print(u, um[u]['Name_lang'], len(pick), int(sel.sum()))
hdr = ['# Onde pescar em cada zona: pontos na beira de lagos, rios e mar (água de verdade, sem lava/gosma',
       '# e sem poças), do terreno do próprio cliente do Forever (ADT: MH2O e a área de cada pedaço; wago.tools).',
       '# Até 8 por zona, espalhados. pts = pares xxxyyy (0..999 do mapa da zona).',
       'map,kind,item,req,pts']
open('C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/Bugiganga/ferramentas/pesca_pontos.csv', 'w', encoding='utf-8', newline='\n').write('\n'.join(hdr + out) + '\n')
