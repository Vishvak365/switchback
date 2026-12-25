"""Open water along the 9W road, from OpenStreetMap. Usage: water.py data_dir -> water.pkl: the Hudson, and ponds and creeks, as polygons in metres."""
import json, os, sys, pickle, numpy as np
from shapely.geometry import Polygon, LineString, MultiPolygon, box
from shapely.ops import polygonize, unary_union, linemerge
os.chdir(sys.argv[1]); LA0, LO0 = 40.985, -73.93; MY = 111046.; MX = 111320 * np.cos(np.radians(LA0)); xz = lambda g: [((p['lon'] - LO0) * MX, -(p['lat'] - LA0) * MY) for p in g if p]
rel, way = {}, {}
for f in ('cover_nj', 'cover_ny'):
    for e in json.load(open(f + '.json'))['elements']: (rel if e['type'] == 'relation' else way)[e['id']] = e
for f in ('rels', 'river2'):
    for e in json.load(open(f + '.json'))['elements']:
        if e['type'] == 'relation': rel[e['id']] = e
HUDSON = (2389521, 1845135, 14141926, 17066325)
def multi(e):
    out = {'outer': [], 'inner': []}
    for m in e['members']:
        if m.get('geometry') and len([p for p in m['geometry'] if p]) > 1: out['inner' if m.get('role') == 'inner' else 'outer'].append(LineString(xz(m['geometry'])))
    a = unary_union(list(polygonize(unary_union(out['outer'])))) if out['outer'] else Polygon(); b = unary_union(list(polygonize(unary_union(out['inner'])))) if out['inner'] else Polygon(); return a.difference(b)
frame = box(-13000, -18500, 11000, 16500); river, still = [], []
for i in HUDSON:
    q = multi(rel[i]); print(i, rel[i]['tags'].get('name'), round(q.area / 1e6, 1), 'km2', [round(v) for v in q.bounds] if not q.is_empty else ''); river.append(q)
coast = [LineString(xz(e['geometry'])) for e in way.values() if e.get('tags', {}).get('natural') == 'coastline']; m = linemerge(coast); print('coast', [(round(l.length), [round(v) for v in l.bounds]) for l in getattr(m, 'geoms', [m])])
river = unary_union([q.buffer(1.5) for q in river]).buffer(-1.5).intersection(frame); print('river', round(river.area / 1e6, 1), [round(v) for v in river.bounds])
for e in list(way.values()) + list(rel.values()):
    t = e.get('tags', {})
    if t.get('natural') != 'water' or e['id'] in HUDSON: continue
    q = multi(e) if e['type'] == 'relation' else Polygon(xz(e['geometry'])).buffer(0) if len(e.get('geometry', [])) > 3 else Polygon()
    if q.area > 120 and not q.intersects(river): still.append((q, t.get('name')))
pickle.dump((river, still, list(coast)), open('water.pkl', 'wb')); print('still', len(still))
from PIL import Image, ImageDraw
im = Image.new('RGB', (800, 1170)); d = ImageDraw.Draw(im); T = lambda c: [((x + 13000) / 30, (z + 18500) / 30) for x, z in c]
for q in getattr(river, 'geoms', [river]): d.polygon(T(q.exterior.coords), fill=(40, 80, 200)); [d.polygon(T(r.coords), fill=0) for r in q.interiors]
for l in coast: d.line(T(l.coords), fill=(255, 200, 0), width=2)
R = np.load('road.npz'); d.line(T(zip(R['x'], R['z'])), fill=(255, 80, 80), width=2); im.save('river.png')
