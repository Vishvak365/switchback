"""What every step shares: where the course lies, its streets, and how it is cut into windows. Metres, x east and z south of 34.88 N 85.35 W."""
import sys, os, json, numpy as np
from scipy.ndimage import map_coordinates
os.chdir(sys.argv[1]); LA0, LO0 = 34.88, -85.35; MY = 110940.; MX = 111320 * np.cos(np.radians(LA0)); MI = 1609.344; BOXES = 'ncs'
def lean(x, z):
    """How far maps and aerial pictures lie from the laser surveys, which everything here is set by. Found from the yellow line, from where the grass begins and from the walls of the houses, all three alike: a metre and a half in Tennessee, half a metre in Georgia."""
    t = np.clip((-11649 - np.asarray(z, float)) / 300 + .5, 0, 1); return np.stack([.25 + .85 * t, .5 + .7 * t], -1)
def line(e): g = np.array([((p['lon'] - LO0) * MX, -(p['lat'] - LA0) * MY) for p in e['geometry'] if p], float).reshape(-1, 2); return g + lean(*g.T)
def xy(la, lo): p = np.array([(lo - LO0) * MX, -(la - LA0) * MY]); return p + lean(*p)
_d = np.load('dem10.npz'); DEM = np.maximum(_d['D'], 0)
def dem(x, z):
    la = LA0 - np.asarray(z) / MY; lo = LO0 + np.asarray(x) / MX; mx = lo * 20037508.342789 / 180; my = np.log(np.tan((90 + la) * np.pi / 360)) * 6378137; return map_coordinates(DEM, [(_d['y1'] - my) / _d['st'] - .5, (mx - _d['x0']) / _d['st'] - .5], order=1, mode='nearest')
WAYS, COVER, RELS, NODES = {}, {}, {}, []
for b in BOXES:
    WAYS |= {e['id']: e for e in json.load(open(f'roads_{b}.json'))['elements'] if 'geometry' in e}
    for e in json.load(open(f'cover_{b}.json'))['elements']: (COVER if e['type'] == 'way' and 'geometry' in e else RELS)[e['id']] = e
_n = {e['id']: e for b in BOXES for e in json.load(open(f'nodes_{b}.json'))['elements']}; NODES = [(tuple(xy(e['lat'], e['lon'])), e.get('tags', {})) for e in _n.values()]; node = lambda f: np.array([p for p, t in NODES if f(t)], float).reshape(-1, 2)
if os.path.exists('road.npz'):
    R = np.load('road.npz'); rx, rz, ry, rw, rs = R['x'], R['z'], R['y'], R['w'], R['style']; N = len(rx); L2 = np.stack([rx, rz], 1); TN = np.gradient(L2, axis=0); TN /= np.hypot(*TN.T)[:, None]; RT = np.stack([-TN[:, 1], TN[:, 0]], 1); NOUT, WINDOWS, OVER = 18533, 17, 150; bank = R['bank'] if 'bank' in R else np.zeros(N)
    def banked(q, u):
        """How much higher the asphalt is u metres right of the middle: bends are banked as the laser found them, straights fall off to both sides."""
        b = bank[q]; return b * u - np.abs(u) * .015 * np.clip(1.3 - 14 * np.abs(b), 0, 1)
    def cut(k):
        """Points of the road in a window: seventeen along the way out, with some to spare at both ends, and one for the streets of St. Elmo that only the way back uses."""
        return (20600, 21160) if k == WINDOWS else (max(0, k * NOUT // WINDOWS - OVER), (k + 1) * NOUT // WINDOWS + OVER)
if os.path.exists('tcc.png'):
    from PIL import Image as _I
    _t = np.asarray(_I.open('tcc.png').convert('RGB')).astype(np.float32).sum(2); _v = np.unique(_t)[::-1]; _t = np.clip(np.interp(-_t, -_v, np.linspace(0, 100, len(_v))), 0, 100).astype(np.float32)
    def canopy(x, z):
        """Share of the ground under trees, percent (U.S. Forest Service, 30 m)."""
        la, lo = LA0 - np.asarray(z) / MY, LO0 + np.asarray(x) / MX; return map_coordinates(_t, [(35.125 - la) / (35.125 - 34.635) * _t.shape[0] - .5, (lo + 85.52) / (85.52 - 85.19) * _t.shape[1] - .5], order=1, mode='nearest')
