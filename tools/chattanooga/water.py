"""Open water by the course, from OpenStreetMap: the Tennessee River, ponds, creeks. Usage: water.py data_dir -> water.pkl"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pickle
from common import *
from shapely.geometry import Polygon, LineString, box
from shapely.ops import polygonize, unary_union
RIVER = (1172516, 1172954, 14343968, 14343970, 14344141, 2317125, 1377483)
def multi(e):
    out = {'outer': [], 'inner': []}
    for m in e['members']:
        if m.get('geometry') and len([p for p in m['geometry'] if p]) > 1: out['inner' if m.get('role') == 'inner' else 'outer'].append(LineString(line(m)))
    a, b = [unary_union(list(polygonize(unary_union(out[k])))) if out[k] else Polygon() for k in ('outer', 'inner')]; return a.difference(b)
rel = {e['id']: e for e in json.load(open('rels.json'))['elements'] if e['tags'].get('natural') == 'water'}; frame = box(-16000, -30000, 16000, 28000)
river = unary_union([multi(rel[i]).buffer(1.5) for i in RIVER]).buffer(-1.5).intersection(frame); print('river km2', round(river.area / 1e6, 1), [round(v) for v in river.bounds]); still = []
for e in list(COVER.values()) + [e for i, e in rel.items() if i not in RIVER]:
    t = e.get('tags', {})
    if t.get('natural') != 'water': continue
    q = multi(e) if e['type'] == 'relation' else Polygon(line(e)).buffer(0) if len(e['geometry']) > 3 else Polygon()
    if q.area > 60 and not q.intersects(river): still.append((q, t.get('name')))
creeks = [(LineString(line(e)), 5. if e['tags']['waterway'] == 'river' else 1.8) for e in COVER.values() if e['tags'].get('waterway') in ('river', 'stream') and len(e['geometry']) > 1 and e['tags'].get('tunnel') is None]
pickle.dump((river, still, creeks), open('water.pkl', 'wb')); print('still', len(still), 'creeks', len(creeks))
