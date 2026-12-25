"""Starts the road in the parking lot of Fort Lee Historic Park, then gathers the laser points along it. Usage: near.py data_dir (line0.npy: the matched streets) -> line.npy, near.npy"""
import sys, os, glob, json, numpy as np
from scipy.spatial import cKDTree
os.chdir(sys.argv[1]); LA0, LO0 = 40.985, -73.93; MY = 111046.; MX = 111320 * np.cos(np.radians(LA0)); L = np.load('line0.npy')
W = {e['id']: e for e in json.load(open('roads_nj.json'))['elements']}; g = np.array([((p['lon'] - LO0) * MX, -(p['lat'] - LA0) * MY) for p in W[226130113]['geometry']]); s = np.r_[0, np.cumsum(np.hypot(*np.diff(g, axis=0).T))]; q = np.arange(0, s[-1], 2.); g = np.stack([np.interp(q, s, g[:, k]) for k in (0, 1)], 1)
lot = np.array([-2797., 14915.]); i = np.hypot(*(g - lot).T).argmin(); print('road passes the lot at', g[i].round(), 'distance', np.hypot(*(g[i] - lot)).round(1)); g = g[i:]; j = np.hypot(*(L - g[-1]).T).argmin(); print('joins', j, np.hypot(*(L[j] - g[-1])).round(2)); L = np.concatenate([g, L[j + 1:]]); np.save('line.npy', L); T = cKDTree(L); P = []
for d in ('NY_SE4', 'USGS_L'):
    for f in glob.glob(d + '/*.npy'):
        a = np.load(f); a = a[(a[:, 3] == 2) | (a[:, 3] == 17)]
        if len(a): q = T.query(a[:, :2], distance_upper_bound=12)[0]; P.append(np.c_[a[q < 12], np.full((q < 12).sum(), d == 'NY_SE4')])
np.save('near.npy', np.concatenate(P)); print('km', len(L) * 2 / 1000)
