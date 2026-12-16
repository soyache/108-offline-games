#!/usr/bin/env python3
"""Genera Juegos108/Recursos/Arcade108.ttf, la letra de píxeles propia de la app.

Cada letra es una cuadrícula de 5 x 7. Las minúsculas usan el mismo dibujo que las mayúsculas.
No usa librerías: escribe el archivo TrueType a mano.
    python3 herramientas/generar_letra_arcade.py
"""
import os, struct

P = 100  # unidades por píxel (1000 por em: a 20 pt cada píxel mide 2 pt)
G = {
'A':'01110 10001 10001 11111 10001 10001 10001','B':'11110 10001 10001 11110 10001 10001 11110',
'C':'01110 10001 10000 10000 10000 10001 01110','D':'11110 10001 10001 10001 10001 10001 11110',
'E':'11111 10000 10000 11110 10000 10000 11111','F':'11111 10000 10000 11110 10000 10000 10000',
'G':'01110 10001 10000 10111 10001 10001 01111','H':'10001 10001 10001 11111 10001 10001 10001',
'I':'01110 00100 00100 00100 00100 00100 01110','J':'00111 00010 00010 00010 00010 10010 01100',
'K':'10001 10010 10100 11000 10100 10010 10001','L':'10000 10000 10000 10000 10000 10000 11111',
'M':'10001 11011 10101 10101 10001 10001 10001','N':'10001 11001 10101 10011 10001 10001 10001',
'O':'01110 10001 10001 10001 10001 10001 01110','P':'11110 10001 10001 11110 10000 10000 10000',
'Q':'01110 10001 10001 10001 10101 10010 01101','R':'11110 10001 10001 11110 10100 10010 10001',
'S':'01111 10000 10000 01110 00001 00001 11110','T':'11111 00100 00100 00100 00100 00100 00100',
'U':'10001 10001 10001 10001 10001 10001 01110','V':'10001 10001 10001 10001 10001 01010 00100',
'W':'10001 10001 10001 10101 10101 11011 10001','X':'10001 10001 01010 00100 01010 10001 10001',
'Y':'10001 10001 01010 00100 00100 00100 00100','Z':'11111 00001 00010 00100 01000 10000 11111',
'0':'01110 10001 10001 10001 10001 10001 01110','1':'00100 01100 00100 00100 00100 00100 01110',
'2':'01110 10001 00001 00110 01000 10000 11111','3':'11110 00001 00001 01110 00001 00001 11110',
'4':'00010 00110 01010 10010 11111 00010 00010','5':'11111 10000 11110 00001 00001 10001 01110',
'6':'00110 01000 10000 11110 10001 10001 01110','7':'11111 00001 00010 00100 01000 01000 01000',
'8':'01110 10001 10001 01110 10001 10001 01110','9':'01110 10001 10001 01111 00001 00010 01100',
' ':'00000 00000 00000 00000 00000 00000 00000','.':'00000 00000 00000 00000 00000 01100 01100',
',':'00000 00000 00000 00000 01100 01100 01000',':':'00000 01100 01100 00000 01100 01100 00000',
';':'00000 01100 01100 00000 01100 01100 01000','!':'00100 00100 00100 00100 00100 00000 00100',
'¡':'00100 00000 00100 00100 00100 00100 00100','?':'01110 10001 00001 00110 00100 00000 00100',
'¿':'00100 00000 00100 01100 10000 10001 01110','-':'00000 00000 00000 01110 00000 00000 00000',
'–':'00000 00000 00000 11111 00000 00000 00000','+':'00000 00100 00100 11111 00100 00100 00000',
'=':'00000 00000 11111 00000 11111 00000 00000','/':'00001 00001 00010 00100 01000 10000 10000',
'(':'00010 00100 01000 01000 01000 00100 00010',')':'01000 00100 00010 00010 00010 00100 01000',
'%':'11001 11001 00010 00100 01000 10011 10011',"'":'00100 00100 01000 00000 00000 00000 00000',
'"':'01010 01010 01010 00000 00000 00000 00000','«':'00000 00101 01010 10100 01010 00101 00000',
'»':'00000 10100 01010 00101 01010 10100 00000','·':'00000 00000 00000 01100 01100 00000 00000',
'…':'00000 00000 00000 00000 00000 10101 10101','×':'00000 10001 01010 00100 01010 10001 00000',
'°':'01100 10010 10010 01100 00000 00000 00000','#':'01010 01010 11111 01010 11111 01010 01010',
'&':'01100 10010 10100 01000 10101 10010 01101','*':'00000 10101 01110 11111 01110 10101 00000',
'<':'00010 00100 01000 10000 01000 00100 00010','>':'01000 00100 00010 00001 00010 00100 01000',
'_':'00000 00000 00000 00000 00000 00000 11111','▶':'10000 11000 11100 11110 11100 11000 10000',
'→':'00000 00100 00010 11111 00010 00100 00000','←':'00000 00100 01000 11111 01000 00100 00000',
'↑':'00100 01110 10101 00100 00100 00100 00100','↓':'00100 00100 00100 00100 10101 01110 00100',
'$':'00100 01111 10100 01110 00101 11110 00100','@':'01110 10001 10111 10101 10111 10000 01110',
'♥':'00000 01010 11111 11111 01110 00100 00000','★':'00100 00100 11111 01110 01110 11011 10001',
'□':'11111 10001 10001 10001 10001 10001 11111',
}
SAME = {'—':'–','−':'–','‹':'<','›':'>','’':"'",'‘':"'",'“':'"','”':'"',' ':' ',' ':' ',' ':' ','⭐':'★'}
ACC = {'Á':('A','a'),'É':('E','a'),'Í':('I','a'),'Ó':('O','a'),'Ú':('U','a'),'Ü':('U','d'),'Ñ':('N','t'),
       'À':('A','g'),'È':('E','g'),'Ö':('O','d'),'Ä':('A','d'),'Ç':('C','')}
MARK = {'a':[(3,9),(2,8)],'g':[(1,9),(2,8)],'d':[(1,8),(3,8)],'t':[(1,8),(2,8),(3,8),(4,9)],'':[]}

def pixels(rows):
    return {(x, 6 - y) for y, r in enumerate(rows.split()) for x, b in enumerate(r) if b == '1'}
glyph = {c: pixels(r) for c, r in G.items()}
for c, (b, m) in ACC.items():
    glyph[c] = glyph[b] | set(MARK[m])

names = ['□'] + [c for c in glyph if c != '□']   # el 0 es .notdef
index = {c: i for i, c in enumerate(names)}
cmap = {ord(c): i for c, i in index.items()}
for c in list(index):
    if c.lower() != c and len(c.lower()) == 1: cmap[ord(c.lower())] = index[c]
for a, b in SAME.items(): cmap[ord(a)] = index[b]

def outline(px):
    """Un contorno por tira horizontal, con 4 unidades de solape para que no queden rendijas."""
    out = []
    for y in sorted({p[1] for p in px}):
        x = 0
        while x < 6:
            if (x, y) in px:
                x0 = x
                while (x, y) in px: x += 1
                a, b, c, d = x0*P, y*P, x*P, (y+1)*P + (4 if any((k, y+1) in px for k in range(x0, x)) else 0)
                out.append([(a, b), (a, d), (c, d), (c, b)])
            x += 1
    return out

def glyf(px):
    cs = outline(px)
    if not cs: return b'', (0, 0, 0, 0), 0, 0
    pts = [p for c in cs for p in c]
    box = (min(p[0] for p in pts), min(p[1] for p in pts), max(p[0] for p in pts), max(p[1] for p in pts))
    d = struct.pack('>hhhhh', len(cs), *box)
    n = -1
    for c in cs: n += len(c); d += struct.pack('>H', n)
    d += struct.pack('>H', 0) + bytes([1] * len(pts))
    for k in (0, 1):
        prev = 0
        for p in pts: d += struct.pack('>h', p[k] - prev); prev = p[k]
    if len(d) % 4: d += b'\0' * (4 - len(d) % 4)
    return d, box, len(pts), len(cs)

data, loca, hmtx, mp, mc = b'', [0], b'', 0, 0
X0 = Y0 = 9999; X1 = Y1 = -9999
for c in names:
    g, box, np_, nc = glyf(glyph[c])
    data += g; loca.append(len(data)); mp = max(mp, np_); mc = max(mc, nc)
    if g: X0, Y0, X1, Y1 = min(X0, box[0]), min(Y0, box[1]), max(X1, box[2]), max(Y1, box[3])
    hmtx += struct.pack('>Hh', 600, box[0])
N = len(names)

codes = sorted(cmap); segs = []
for c in codes:
    if segs and c == segs[-1][1] + 1 and cmap[c] - c == segs[-1][2]: segs[-1][1] = c
    else: segs.append([c, c, cmap[c] - c])
segs.append([0xFFFF, 0xFFFF, 1])
s = len(segs); e = 1; k = 0
while e * 2 <= s: e *= 2; k += 1
sub = struct.pack('>HHHH', s*2, e*2, k, s*2 - e*2)
sub += b''.join(struct.pack('>H', x[1]) for x in segs) + b'\0\0' + b''.join(struct.pack('>H', x[0]) for x in segs)
sub += b''.join(struct.pack('>H', x[2] & 0xFFFF) for x in segs) + b'\0\0' * s
cm = struct.pack('>HHHHI', 0, 1, 3, 1, 12) + struct.pack('>HHH', 4, len(sub) + 6, 0) + sub

recs = [(1,'Arcade108'),(2,'Regular'),(3,'Arcade108-Regular 1.0'),(4,'Arcade108'),(5,'Version 1.0'),(6,'Arcade108-Regular')]
st = b''; nr = b''
for i, t in recs:
    b = t.encode('utf-16-be'); nr += struct.pack('>HHHHHH', 3, 1, 0x409, i, len(b), len(st)); st += b
ASC, DESC = 1000, -200
T = {
'cmap': cm, 'glyf': data, 'hmtx': hmtx, 'loca': b''.join(struct.pack('>I', x) for x in loca),
'head': struct.pack('>IIIIHHQQhhhhHHhhh', 0x10000, 0x10000, 0, 0x5F0F3CF5, 3, 1000, 0, 0, X0, Y0, X1, Y1, 0, 8, 2, 1, 0),
'hhea': struct.pack('>IhhhHhhhhhhhhhhhH', 0x10000, ASC, DESC, 0, 600, 0, 0, X1, 1, 0, 0, 0, 0, 0, 0, 0, N),
'maxp': struct.pack('>IHHHHHHHHHHHHHH', 0x10000, N, mp, mc, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0),
'name': struct.pack('>HHH', 0, len(recs), 6 + len(nr)) + nr + st,
'post': struct.pack('>IIhhIIIII', 0x30000, 0, -100, 50, 1, 0, 0, 0, 0),
'OS/2': struct.pack('>HhHHHhhhhhhhhhhh10sIIII4sHHHhhhHHIIhhHHH', 4, 600, 400, 5, 0, 600, 600, 0, 100, 600, 600, 0, 300, 50, 300, 0,
        bytes(10), 3, 0, 0, 0, b'J108', 0x40, min(codes), min(max(codes), 0xFFFF), ASC, DESC, 0, ASC, -DESC, 1, 0, 500, 700, 0, 32, 1),
}
def checksum(b):
    b += b'\0' * (-len(b) % 4)
    return sum(struct.unpack('>%dI' % (len(b)//4), b)) & 0xFFFFFFFF
n = len(T); e = 1; k = 0
while e * 2 <= n: e *= 2; k += 1
def build(T):
    off = 12 + 16*n; d = struct.pack('>IHHHH', 0x10000, n, e*16, k, n*16 - e*16); body = b''
    for t in sorted(T):
        b = T[t]; d += struct.pack('>4sIII', t.encode(), checksum(b), off + len(body), len(b)); body += b + b'\0' * (-len(b) % 4)
    return d + body
adj = (0xB1B0AFBA - checksum(build(T))) & 0xFFFFFFFF
T['head'] = T['head'][:8] + struct.pack('>I', adj) + T['head'][12:]
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Juegos108', 'Recursos', 'Arcade108.ttf')
open(out, 'wb').write(build(T)); print(N, 'letras,', os.path.getsize(out), 'bytes')
