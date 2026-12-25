"""The bike course of the river race in Chattanooga: middle of the road, lanes and height from laser, paint as measured. Usage: road.py data_dir -> road.npz
data_dir holds line.npy (the course every 2 m: out along Riverfront Parkway, round McLemore Cove, back to town), joint.npz and edges.npz (what the pictures show along it), strip.npz (its frame), near.npy (laser points within 14 m), laser.npz (yellow line and lanes, from laser.py), path.json, roads_*.json."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import itertools
from common import *
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter1d as g1, median_filter
Z = np.load('strip.npz'); J = np.load('joint.npz'); P, r = Z['P'], Z['r']; N = len(J['c']); E = {k: np.r_[v, np.repeat(v[-1:], N - len(v))] for k, v in np.load('edges.npz').items()}; s = np.arange(N) * 4.; I = (s).astype(int); P, r = P[I], r[I]; OUT = 74132.
# Town: where the kerbs are, metres right of the map's line, read off the aerial picture. Then every painted line: kind and offsets along the road.
EDGE = np.array([float(v) for v in '''0 -6 8 160 -7 9 190 -5.6 4.8 440 -5.4 4.8 470 -5.2 4.4 540 -5 4.4 560 -4.6 4.5 780 -4.6 4.5 800 -5 4.3 905 -6 3.9 935 -4 3.8 1030 -4 4 1390 -3.9 4.3 1425 -4 4.6 1500 -4 4.2 1580 -4 4.6 1620 -4.2 4.2 1690 -4.6 3.6 1704 -8 3.6 1742 -8.2 3.7 1754 -5 3.7 1840 -4.6 3.7 1856 -8.2 3.8 1892 -8.2 4 1945 -4.6 4 2050 -4.5 3.9 2075 -4.6 3.5 2160 -4.8 3.9 2240 -5 3.6 2256 -8.6 3.2 2290 -9 3.2 2314 -12 3.5 2420 -12 5 2440 -10.5 9 2470 -10.5 10.5 2590 -10 10 2600 -10 8 2640 -12.5 6 2660 -12 5.6 2720 -12 8 2800 -12 9 2870 -11 9 2900 -9 7.5 2940 -9 6.3 3030 -9 6.2 3100 -10 6.6 3200 -9 7.6 3240 -9 8 3300 -10 7.4 3400 -10 7 3480 -9 7.2 3600 -9 8 3660 -8 8 3700 -8 7.8 3782 -8 7.6 3796 -4.2 7.6 3857 -4 7.6 3870 -7.5 7.6 3966 -7.8 7.8 3978 -4.3 7.6 4030 -5 6.4 4107 -6 5.3 4150 -7 6 4200 -8 8 4240 -8 8 4300 -10 7.5 4400 -12 7 4440 -12 8 4600 -13 7.8 4690 -13 6.5 4720 -13 4.5 4760 -11 5 4790 -10 8.8 4870 -9.5 9 4920 -9 10 4960 -11.5 9.6 5000 -12.6 9.6 5050 -12 9.5 5100 -12 9.5 5160 -12 8.8 5200 -10.5 9.5 5240 -9 11 5270 -11 8.6 5300 -12.6 6.4 5325 -14 4.6 5350 -12.5 6.5 5380 -7.5 11.4 5420 -8.6 10.8 5450 -9.8 10.2 5500 -9.5 12 5540 -11.5 11 5600 -11 10 5640 -9.5 9 5660 -8.6 6.8 5700 -6.3 6.4 5750 -4.6 6.4 5830 -4.2 6.8 5930 -4.2 6.9 5990 -4.1 7.1 6090 -4 7 6110 -5.5 6.5 6130 -7 5.2 6145 -5.5 6.5 6160 -3.9 7.6 6290 -4 7.7 6400 -3.8 7.6 6450 -2.9 7.8 6600 -2.8 8 6700 -3 8.4 6790 -3.4 8.4 6820 -4 7 6900 -4 6.8 7000 -5.4 6.4 7070 -6 6.5 7090 -5.5 5.2 7130 -5.4 4.8 7270 -5.2 5 7930 -5 4.8 7950 -4.5 4 7980 -3.2 3.9 8100 -3.3 3.9 8200 -3.2 4.2 8250 -4 4.4 8270 -4 6 8370 -4.2 6.8 8385 -5 5.5
83010 -4 5.5 83180 -4.2 5.4 83195 -4.8 3 83230 -5.6 2.2 83300 -5.6 2.4 83350 -5.2 2.8 83420 -4.4 3.6 83500 -4.6 3.2 83600 -5.8 2.4 83740 -5.4 2.8 83830 -5 3 83900 -5 3.4 83970 -5 3.2 84010 -4 4'''.split()]).reshape(-1, 3)
W, WD, Y, YD, YY, YL, YR, BIKE, HATCH, DOT = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10  # White, white broken, yellow, yellow broken, double yellow, solid on the left with broken on the right, the other way round, bike lane, yellow stripes up to the next line, short white dots.
LINES = [(k, np.array(o, float).reshape(-1, 2)) for k, o in [
    (YY, [190, -.4, 540, -.3, 780, -.2, 800, -.6, 900, -1]), (BIKE, [940, -.3, 1330, -.2]), (BIKE, [940, 1.3, 1330, 1.4]),
    (WD, [1340, .1, 1380, .1]), (WD, [1430, .2, 1600, .1, 1690, -.4, 1840, -.5, 1890, -.3]), (WD, [1945, -.3, 2050, -.3]), (WD, [2075, -.5, 2240, -.7, 2290, -.9]), (W, [1700, -4.4, 1744, -4.6]), (W, [1856, -4.6, 1890, -4.5]), (W, [2256, -5, 2292, -5]),
    (YL, [2312, -8.2, 2360, -8, 2420, -7.6]), (YR, [2312, -4.6, 2360, -4.4, 2420, -4]), (WD, [2312, -.9, 2420, -.2]),
    (YL, [2470, -1.8, 2550, -2.9, 2600, -2.9, 2640, -7.4, 2660, -8.5, 2700, -7.6, 2760, -6.6, 2862, -7.2]), (YR, [2470, 2.2, 2550, 1.4, 2600, .9, 2640, -4, 2660, -4.2, 2700, -3.6, 2760, -2.6, 2862, -3]), (WD, [2470, 5.6, 2550, 4.8, 2600, 4.2, 2640, -.5, 2660, -.7, 2700, 0, 2760, .9, 2862, .6]), (WD, [2470, -5.4, 2550, -6.4, 2600, -6.3, 2640, -10.8]), (BIKE, [2470, 9, 2590, 8.4]), (BIKE, [2640, 3.2, 2660, 3, 2720, 4.2, 2862, 4.2]),
    (BIKE, [2872, 3.8, 2925, .3, 3030, -.2, 3100, .2, 3150, 1, 3200, 1.8, 3240, 2, 3300, 1.6, 3350, 1.3, 3430, 1.2]), (BIKE, [3468, 2.1, 3560, 2.5, 3610, 2.7, 3650, 2.5]), (WD, [2925, -3.4, 3030, -3.6, 3100, -3.2, 3200, -1.9, 3350, -2.4, 3430, -2.4]), (WD, [3468, -1.7, 3560, -1.2, 3650, -1.2]), (YR, [2925, -7.2, 3030, -7.3, 3100, -7, 3200, -5.8, 3350, -6.1, 3430, -5.9]), (YR, [3468, -5.2, 3520, -4.8, 3600, -5.2, 3650, -5.2]),
    (WD, [3700, .2, 3790, 0, 3857, -.2, 3970, 0, 4030, -.9, 4107, -1.8]), (WD, [3700, 3.9, 3790, 3.7, 3857, 3.5, 3970, 3.7, 4030, 2.7, 4107, 1.7]), (W, [3700, -3.5, 3790, -3.7]), (W, [3868, -3.9, 3968, -3.9]),
    (YL, [4250, -7.5, 4300, -7.6, 4400, -8, 4440, -8.4, 4535, -8.3, 4600, -8, 4700, -8, 4745, -7, 4775, -5, 4790, -2.4, 4866, -2.5]), (YR, [4250, -4, 4300, -4.3, 4400, -4.5, 4440, -4.8, 4535, -4.6, 4600, -4, 4700, -3.4, 4745, -3, 4775, 0, 4790, 2, 4866, 1.8]), (YL, [4890, -1.6, 4910, -1, 4950, -2.4, 5000, -3.5, 5040, -2.6, 5100, -3.7, 5150, -4.5, 5200, -3, 5230, .2]), (YR, [4890, 2.6, 4910, 3, 4950, 2, 5000, .6, 5040, 1, 5100, .2, 5150, -.3, 5200, .7, 5230, 1.5]),
    (WD, [4250, -.5, 4350, -.6, 4440, -1.2, 4600, -.3, 4745, .4, 4775, 4, 4790, 5.5, 4866, 5.5]), (WD, [4890, 6.2, 4910, 6.5, 4950, 5.6, 5000, 4.4, 5100, 3.6, 5150, 3.2, 5200, 4.2, 5240, 5, 5270, 2, 5300, 0, 5325, -2, 5350, -.9, 5370, 2.5, 5385, 5.5, 5420, 4.7, 5450, 4, 5500, 5.8, 5540, 3.6, 5620, 4]), (WD, [4790, -5.9, 4866, -6]), (WD, [4890, -5.6, 4910, -5, 4950, -6, 5000, -7, 5100, -7.2, 5150, -8, 5200, -6.2, 5240, -2.5, 5270, -5, 5300, -7, 5325, -9, 5350, -8, 5385, -1.6, 5420, -2.4, 5450, -3.2, 5500, -1.5, 5540, -7.8, 5620, -7]), (W, [4580, 3.5, 4690, 3.5]),
    (YY, [5234, 1.4, 5250, 1.6, 5270, -1.5, 5300, -3.5, 5325, -5.6, 5350, -4.5, 5370, -1, 5385, 2, 5420, 1.2, 5450, .5, 5500, 2.2]), (YY, [5506, -2.8, 5560, -4.3, 5624, -3.4]), (W, [5506, 2.2, 5560, -.8, 5624, .3]),
    (YL, [5652, -1, 5750, -.9, 5830, -.7, 5925, -.6]), (YR, [5652, 2.7, 5750, 2.9, 5830, 2.9, 5925, 3]), (YL, [5945, -.5, 6090, -.3, 6110, -1.6, 6132, -3]), (YR, [5945, 3.1, 6090, 3.3, 6110, 2, 6132, .6]), (YL, [6158, -.2, 6300, 0, 6450, .7, 6600, .7, 6700, .5, 6780, .4]), (YR, [6158, 3.6, 6300, 3.8, 6450, 4.2, 6600, 4.4, 6700, 4.6, 6780, 4.6]), (YL, [6806, 0, 6900, 0, 7000, -1.5, 7064, -1.6]), (YR, [6806, 3.6, 6900, 3.6, 7000, 2.2, 7064, 2]),
    (YY, [7112, -.4, 7270, -.2, 7925, -.2]), (BIKE, [7112, -3.8, 7925, -3.7]), (BIKE, [7112, 3.3, 7925, 3.4]),
    # Four junctions on GA 193 with pockets to turn left from, read off the laser picture: hatched wedge, turning lane, hatched wedge.
    (YY, [10990, 2.35, 11003, 2.3, 11020, 1.3, 11036, 0, 11045, -1.1, 11060, -.6, 11075, .1, 11098, .5]), (HATCH, [11036, .1, 11045, -1, 11060, -.5, 11075, .2, 11098, .6]), (YY, [11036, .5, 11050, 1.8, 11060, 2.9, 11075, 4.1, 11098, 4.8]), (W, [11128, -.4, 11150, -.9, 11168, -.7]), (YY, [11128, 3.1, 11150, 2.7, 11170, 2.7]), (YY, [11172, -.7, 11190, -.9, 11205, -.8, 11222, 0]), (HATCH, [11173, -.6, 11190, -.8, 11205, -.7, 11222, .1]), (YY, [11173, 2.6, 11190, 1.7, 11205, 1.1, 11222, .7]), (YY, [11223, .5, 11240, .6]),
    (W, [10990, -1.35, 11003, -1.2, 11020, -1.9, 11045, -4.1, 11060, -3.6, 11080, -2.8, 11098, -3]), (W, [11125, -4.1, 11150, -4.5, 11200, -4.1, 11230, -3, 11240, -3]), (W, [10990, 5.6, 11020, 5.3, 11040, 4.9, 11060, 6, 11080, 7.4, 11098, 7.8]), (W, [11145, 6.7, 11170, 6.4, 11200, 4.9, 11240, 4.2]),
    (YY, [14570, -1.1, 14592, -1.1, 14620, -2.6, 14660, -2.95, 14720, -3.6]), (HATCH, [14600, -1.65, 14650, -2.75]), (YY, [14600, -.6, 14650, .4]), (W, [14672, .3, 14716, .2]), (YY, [14740, -3.75, 14770, -4, 14800, -3.6, 14864, -3.4]), (W, [14740, -.1, 14800, 0, 14862, .6]), (YY, [14898, .4, 14950, .5, 14980, .3]), (W, [14898, -3.5, 14950, -3.7]), (HATCH, [14982, -3.2, 15005, -2.7, 15028, -1.6]), (YY, [14982, .3, 15005, -.5, 15030, -1.2]), (YY, [15030, -1.3, 15070, -1.3]), (W, [14920, -6.8, 14960, -6.8]), (W, [14898, 3.8, 14955, 3.8]),
    (W, [14570, 2.6, 14620, 3.4, 14650, 3.85, 14700, 3.8, 14760, 3.2, 14800, 3.6, 14860, 4.1]), (W, [14570, -5.1, 14620, -6, 14660, -6.4, 14700, -7.1, 14760, -7.5, 14800, -7, 14864, -6.7]), (W, [14985, 3.7, 15000, 3.1, 15030, 2.2, 15070, 1.8]), (W, [14985, -8.5, 15030, -5.6, 15070, -5.3]),
    (YY, [15440, -.45, 15470, -.7, 15500, -1.05, 15540, -1.4, 15580, -1.7, 15620, -2.2, 15700, -2.3, 15800, -2.2]), (HATCH, [15470, -.6, 15500, -.95, 15540, -1.3, 15580, -1.6, 15588, -1.7]), (YY, [15470, .1, 15500, .5, 15540, 1.25, 15565, 1.65, 15588, 1.6]), (W, [15620, 1.35, 15700, 1.3, 15800, 1.3]), (W, [15845, -1.4, 15870, -.85, 15900, -1.4, 15928, -1.85]), (YY, [15845, 2.3, 15870, 2.8, 15890, 2.7, 15920, 2.05, 15930, 2]), (YY, [15932, -1.9, 15955, -1.6, 15980, -.65, 16000, 0, 16020, .5, 16040, .9]), (HATCH, [15933, -1.8, 15955, -1.5, 15980, -.55, 16000, .1, 16020, .6, 16036, .9]), (YY, [15933, 2, 15980, 2.25, 16000, 2.2, 16020, 1.8, 16036, 1.4]), (YY, [16041, 1.1, 16050, 1.05]),
    (W, [15440, -4.1, 15500, -4.5, 15560, -5.45, 15620, -5.9, 15700, -5.85, 15740, -5.5, 15800, -5.5]), (W, [15845, -4.9, 15870, -4.1, 15900, -4.7, 15930, -5.3, 15950, -5.3, 15980, -3.5, 16000, -2.8, 16030, -2.4, 16050, -2.65]), (W, [15440, 3, 15480, 3.4, 15520, 4.35, 15560, 5.3, 15600, 5.2, 15700, 4.9, 15800, 5.1]), (W, [15850, 6.1, 15880, 6.1, 15900, 5.5, 15920, 5.2, 15980, 5.5, 16000, 5.4, 16030, 4.7, 16050, 4.45]), (W, [15745, 8.6, 15790, 8.7]), (W, [15728, -9, 15790, -9]),
    (YY, [17650, 1, 17700, 1.25, 17735, 1.8, 17760, .9, 17780, .5, 17800, -.2, 17825, .6, 17850, 1.5, 17880, .9, 17910, -.2, 17932, -.8]), (HATCH, [17745, 1.55, 17760, 1, 17780, .6, 17800, -.1, 17825, .7, 17850, 1.6]), (YY, [17745, 2.2, 17765, 3, 17790, 2.5, 17810, 3.6, 17850, 5]), (W, [17862, 4.8, 17900, 3.6, 17936, 2.4]), (W, [17968, -2, 18000, -1.7]), (YY, [17968, 2.1, 18010, 1.4]), (HATCH, [18008, -1.2, 18050, .1]), (YY, [18010, 1.4, 18052, .7]), (YY, [18052, .5, 18070, .3]),
    (W, [17650, 4.2, 17700, 4.8, 17740, 6.1, 17765, 6.5, 17800, 6.3, 17820, 7.4, 17850, 8.15, 17880, 7.65, 17936, 6.1]), (W, [17650, -2.6, 17700, -2.2, 17740, -1.85, 17800, -2.6, 17830, -2.15, 17850, -2, 17930, -3.5]), (W, [17968, 5.3, 18010, 4.8, 18050, 4, 18070, 3.2]), (W, [17968, -5.2, 18010, -4.8, 18040, -4.1, 18070, -3.4])]]
HAND = [(10990., 11240.), (14570., 15070.), (15440., 16050.), (17650., 18070.), (64850., 65340.)]; HEDGE = np.array([10990, -2.3, 6.6, 11003, -2.1, 6.6, 11020, -2.8, 6.2, 11045, -5, 5.9, 11060, -4.5, 7.2, 11080, -3.7, 8.4, 11098, -3.9, 8.8, 11125, -5.2, 8.3, 11150, -5.5, 7.6, 11200, -5, 5.8, 11240, -3.9, 5.1, 14570, -6, 3.5, 14650, -7.3, 4.9, 14720, -8.1, 4.9, 14864, -7.7, 5.2, 14898, -7.9, 7.2, 14920, -10.4, 7.2, 14960, -10.7, 7.1, 14985, -10, 5.8, 15030, -6.6, 3.2, 15070, -6.2, 2.8, 15440, -5.1, 4, 15470, -5.7, 4.9, 15500, -6.6, 6.4, 15560, -7.8, 7.6, 15620, -8.2, 7.4, 15700, -8.3, 7.4, 15725, -9.3, 8.8, 15790, -9.4, 9, 15815, -9.4, 9.6, 15850, -8.7, 9, 15890, -8.4, 8.2, 15930, -8.2, 7.9, 15950, -7, 7.8, 15980, -5.7, 7.7, 16020, -4.2, 7, 16050, -3.7, 5.6,
    17650, -3.5, 5.1, 17700, -3.1, 5.7, 17760, -2.8, 7.4, 17800, -3.5, 7.3, 17850, -2.9, 9.1, 17936, -4.5, 7, 17968, -6.1, 6.2, 18010, -5.7, 5.7, 18070, -4.3, 4.1], float).reshape(-1, 3); SQUARE = np.array([64850, -7, 6.5, 64990, -5.3, 6.7, 65005, -5.6, 5.4, 65040, -8.8, 3.7, 65100, -8.3, 4.2, 65190, -8.2, 3.8, 65240, -6.3, 3.3, 65300, -4.3, 3.3, 65340, -4.1, 3.3], float).reshape(-1, 3)  # The last one from the yellow line: Chickamauga's shops with their parking.
town = (s < 8388) | (s >= 83010) & (s <= 84020); hand = np.zeros(N, bool)
for a, b in HAND: hand |= (s >= a) & (s <= b)
# What was read off pictures is moved to where the laser has it.
Q = np.load('laser.npz'); pic = (r * lean(*(P + lean(*P.T)).T)).sum(1); EDGE[:, 1:] += np.interp(EDGE[:, 0], s, pic)[:, None]
for k, o in LINES:
    if o[0, 0] < 8388 or o[0, 0] >= 83010: o[:, 1] += np.interp(o[:, 0], s, pic)
photo = g1(J['c'], 2.2) + pic; narrow = (s >= 26.16 * MI) & (s < 28.06 * MI); mid_ = Q['yel'] + np.where(narrow, g1(median_filter(np.nan_to_num(Q['right'] - Q['left']) / 2, 15), 4), 0); c = np.where(town, photo, g1(median_filter(mid_, 5), 1.6)); mi = s / MI; at = lambda T, k: np.interp(s, T[:, 0], T[:, k])
# Asphalt outside the white line: wide with rumble strips on the new part of 193, narrow after it.
back = s >= OUT; new193 = (mi > 6.72) & (mi < 12.36) | back & (mi < 50.6); elmo = (s >= 8388) & (mi < 6.72) | back & (mi >= 50.6) & ~town; old193 = (mi >= 12.36) & (mi < 22.60); west = (mi >= 22.6) & (mi < 26.16); andrews = (mi >= 26.16) & (mi < 28.06); hog = (mi >= 28.06) & (mi < 30.59); cove = (mi >= 30.59) & (mi < 40.0); lee = (mi >= 40.0) & (mi < 41.12); chick = (mi >= 41.12) & ~back
# The lane ends where laser light turns bright; the white line lies just there, and the asphalt goes on for half a metre on old roads, for more than one on the new part of 193 and in St. Elmo.
kinds_ = [elmo, new193, old193, west, andrews, hog, cove, lee, chick]; wl, wr = np.zeros(N), np.zeros(N)
for g_ in kinds_:
    k = np.flatnonzero(g_)
    for a_, o in ((Q['left'], wl), (Q['right'], wr)): v = a_[k]; md = np.nanmedian(v[(v > 2.2) & (v < 3.9)]); v = np.where(np.abs(v - md) < .8, v, md); o[k] = np.clip(g1(median_filter(v, 41), 8), md - .35, md + .35)
wl, wr = np.where(andrews, 2.95, wl + .22), np.where(andrews, 2.95, wr + .22); sh = np.select([elmo, new193, andrews], [1.05, 1.05, .2], .4); wl, wr, sh = [np.where(town, w_, g1(w_, 6)) for w_ in (wl, wr, sh)]
Lk, Rk = c - wl - sh, c + wr + sh; Lk, Rk = np.where(town, at(EDGE, 1), Lk), np.where(town, at(EDGE, 2), Rk); square = (s >= 64850) & (s <= 65340); Lk, Rk = np.where(hand, np.where(square, c + at(SQUARE, 1), at(HEDGE, 1)), Lk), np.where(hand, np.where(square, c + at(SQUARE, 2), at(HEDGE, 2)), Rk); Lk, Rk = g1(Lk, 1.6), g1(Rk, 1.6); m = g1((Lk + Rk) / 2, 2.); hw = (Rk - Lk) / 2
X = P + r * m[:, None]; X = np.stack([g1(X[:, k], 1.3) for k in (0, 1)], 1)
for _ in range(60):  # Street corners become bends of nine metres and more.
    h = np.unwrap(np.arctan2(np.gradient(X[:, 0]), -np.gradient(X[:, 1]))); tight = g1((np.abs(np.gradient(h)) / 4 > 1 / 9.5).astype(float), 1.5); tight = np.minimum(tight * 4, 1)[:, None]; X[1:-1] += (tight[1:-1] * .5) * ((X[:-2] + X[2:]) / 2 - X[1:-1])
# Height: the middle of the ground points under the tyres; on bridges the deck. Bumps of the survey are smoothed away.
rows = [(leg, w) for leg in ('out', 'back') for w, _ in itertools.groupby(json.load(open('path.json'))[leg][1])]; names, bridge, limit = np.full(N, '', object), np.zeros(N, bool), np.zeros(N); T = cKDTree(P)
for leg, w in rows:
    t = WAYS[w]['tags']; g = line(WAYS[w]); d = np.r_[0, np.cumsum(np.hypot(*np.diff(g, axis=0).T))]; q = np.linspace(0, d[-1], max(int(d[-1] / 2), 2)); g = np.stack([np.interp(q, d, g[:, k]) for k in (0, 1)], 1); half = back if leg == 'back' else ~back; k = np.flatnonzero(half); dd, i = cKDTree(P[k]).query(g); i = k[np.unique(i[dd < 5])]; names[i] = t.get('name') or t.get('ref'); bridge[i] |= t.get('bridge') == 'yes'; limit[i] = float(t.get('maxspeed', '0 mph').split()[0])
for i in range(1, N): names[i] = names[i] or names[i - 1]
A = np.load('near.npy'); y, dk = np.full(N, np.nan), np.full(N, np.nan); G, D = A[A[:, 3] == 2], A[A[:, 3] == 17]
for reach in (2.4, 4.2, 6.5):
    t = cKDTree(G[:, :2]); 
    for i in np.flatnonzero(np.isnan(y)):
        k = t.query_ball_point(X[i], reach)
        if len(k) > 5: y[i] = np.median(G[k, 2])
if len(D):
    t = cKDTree(D[:, :2])
    for i in np.flatnonzero(np.convolve(bridge, np.ones(5), 'same') > 0):
        k = t.query_ball_point(X[i], 2.6)
        if len(k) > 5: dk[i] = np.median(D[k, 2])
far = 16; gap = np.interp(s, s[~np.isnan(y)], y[~np.isnan(y)]); up = np.flatnonzero((gap - np.maximum(np.r_[np.full(far, 1e9), gap[:-far]], np.r_[gap[far:], np.full(far, 1e9)]) > 2.2) & ~bridge); own_ = {w for _, w in rows}; over = np.concatenate([np.stack([np.interp(np.linspace(0, 1, 60), np.linspace(0, 1, len(g)), g[:, k]) for k in (0, 1)], 1) for g in [line(e) for i_, e in (WAYS | COVER).items() if i_ not in own_ and e['tags'].get('bridge') not in (None, 'no') and len(e['geometry']) > 1]]); up = up[cKDTree(over).query(X[up])[0] < 22]; up = np.unique(np.clip(up[:, None] + np.arange(-3, 4), 0, N - 1)); print('decks over the road left out at mi', sorted({float(round(mi[i], 2)) for i in up})); y[up] = np.nan; up_ = np.isin(np.arange(N), up)
print('bridges with a measured deck', int((~np.isnan(dk)).sum()), 'of', int(bridge.sum()), 'points; ground missing at', int(np.isnan(y).sum())); y = np.where(np.isnan(dk), np.where(bridge, np.nan, y), dk); full = np.interp(s, s[~np.isnan(y)], y[~np.isnan(y)]); odd = np.abs(full - median_filter(full, 9)) > .9; bad = np.isnan(y) | odd; y = np.interp(s, s[~bad], y[~bad]); y = g1(y, 2.6)
# Paint. Out of town: the yellow line down the middle, broken where one may pass, and a white line at each edge.
SL = 8; off, kind = np.zeros((N, SL), np.float32), np.zeros((N, SL), np.float32); share = E['yper'] / np.maximum(E['ymean'], 1); lit = E['lit'] > .35; share = np.interp(s, s[lit], share[lit]); pas = median_filter((share > .34).astype(int), 31) > 0; near_ = {}
rural = ~town & (~hand | (s >= 64850) & (s <= 65340)); off[rural, 0] = (c - m)[rural]; kind[rural, 0] = np.where(pas[rural] & (new193 | old193 | chick | west)[rural], YD, YY); wh_ = rural & ~hand & ~andrews & ~(lee & (mi > 40.3)); off[wh_, 1] = (c - wl - m)[wh_]; off[wh_, 2] = (c + wr - m)[wh_]; kind[wh_, 1] = kind[wh_, 2] = W; el = elmo & wh_; kind[el, 1] = kind[el, 2] = BIKE
for a, b in ((8388, 8396), (83000, 83010)): kind[(s >= a) & (s < b)] = 0
for k, o in LINES:
    i = np.flatnonzero((s >= o[0, 0]) & (s <= o[-1, 0]))
    if not len(i): continue
    free = [q for q in range(SL - (k == HATCH)) if (kind[i, q] == 0).all()]; q = free[0]; off[i, q] = np.interp(s[i], o[:, 0], o[:, 1]) - m[i]; kind[i, q] = k
# Stripes fill the space up to the double line that starts at the same metre: put that one in the next slot.
for i in range(N):
    h = np.flatnonzero(kind[i] == HATCH)
    if len(h):
        h = h[0]; o = [q for q in range(SL) if kind[i, q] == YY and off[i, q] > off[i, h]]
        if o: q = max(o, key=lambda q: off[i, q]); n = h + 1; off[i, [n, q]] = off[i, [q, n]]; kind[i, [n, q]] = kind[i, [q, n]]
# Surface: 0 asphalt, 1 concrete; how light it is; how cracked; rumble strips outside the white line.
conc = (s > 1390) & (s < 2594) | (s > 2644) & (s < 3200) | (mi > 2.28) & (mi < 2.47); tone = g1(median_filter(E['tone'], 75), 20); tone = np.where(s < 9.8e3, 176, tone); tone = np.clip((tone - 176) / 45, -.6, .5); tone[(s >= 2594) & (s <= 2644)] = -.5; crack = np.select([town, elmo, new193, old193 & (mi < 21.4), old193, west, andrews, hog, cove, lee, chick], [.45, .4, .12, .15, .75, .6, .7, .8, .6, .5, .5], .3); surf = np.stack([conc, tone, crack, new193 & ~hand], 1).astype(np.float32)
style = np.where(town | elmo & (mi < 6.0) | elmo & back & (mi > 51.35) | lee & (mi > 40.28) & (mi < 40.66), 0, np.where(andrews | hog, 2, 1))
# Each line keeps its place in the table for as long as it lasts, so that nothing jumps where one way of measuring meets another.
for i in range(1, N):
    if i == 18533 or (kind[i] == HATCH).any() or (kind[i - 1] == HATCH).any(): continue
    new_o, new_k, left_ = np.zeros(SL, np.float32), np.zeros(SL, np.float32), [q for q in range(SL) if kind[i, q]]
    for q in range(SL):
        c_ = [p for p in left_ if kind[i, p] == kind[i - 1, q] and abs(off[i, p] - off[i - 1, q]) < .8]
        if kind[i - 1, q] and c_: p = min(c_, key=lambda p: abs(off[i, p] - off[i - 1, q])); new_o[q], new_k[q] = off[i, p], kind[i, p]; left_.remove(p)
    for p in left_: q = [v for v in range(SL) if not new_k[v] and (not kind[i - 1, v] or True)][0]; new_o[q], new_k[q] = off[i, p], kind[i, p]
    off[i], kind[i] = new_o, new_k
# A crew paints a longer sweep than a camera reads: outside town every line is evened out over some sixty metres, stretch by stretch.
soft = g1(rural.astype(np.float32), 5)
for q in range(SL):
    for r_ in np.split(np.arange(N), np.flatnonzero((np.diff(kind[:, q]) != 0) | (np.arange(1, N) == 18533)) + 1):
        if len(r_) > 6 and kind[r_[0], q] not in (0, HATCH, DOT, BIKE): v = off[r_, q]; k = soft[r_]; off[r_, q] = k * g1(median_filter(v, 9, mode='nearest'), 8, mode='nearest') + (1 - k) * g1(v, 2.5, mode='nearest')
# How the road leans: a plane with a crown laid through the points on the asphalt, seven metres either way.
LB = np.load('bright.npy'); T = cKDTree(LB[:, :2]); tn = np.gradient(X, axis=0); tn /= np.hypot(*tn.T)[:, None] + 1e-9; rt = np.stack([-tn[:, 1], tn[:, 0]], 1); bank = np.full(N, np.nan)
for i in np.flatnonzero(~bridge):
    k = T.query_ball_point(X[i], 9)
    if len(k) < 40: continue
    d = LB[k, :2] - X[i]; u, a_ = d @ rt[i], d @ tn[i]; k_ = (np.abs(u) < min(hw[i] - .2, 4.5)) & (np.abs(a_) < 7)
    if k_.sum() < 30: continue
    v = LB[k, 2][k_]; M = np.c_[np.ones(k_.sum()), a_[k_], u[k_], np.abs(u[k_])]; w_ = np.ones(len(v))
    for _ in range(4): q = np.linalg.lstsq(M * w_[:, None], v * w_, rcond=None)[0]; e = v - M @ q; w_ = 1 / np.sqrt(np.maximum(np.abs(e), .02))
    if np.median(np.abs(e)) < .04: bank[i] = q[2]
print('lean measured at %.0f %%' % (np.isfinite(bank).mean() * 100), np.nanpercentile(bank, [1, 5, 50, 95, 99]).round(3)); f_ = np.isfinite(bank) & ~up_; bank = np.interp(s, s[f_], bank[f_]); bank[bridge] = 0; bank = np.clip(g1(median_filter(bank, 7), 3), -.1, .1); tight_ = g1((np.abs(np.gradient(np.unwrap(np.arctan2(tn[:, 0], -tn[:, 1])))) / 4 > 1 / 18).astype(float), 3); bank *= 1 - np.minimum(tight_ * 3, 1)  # Street corners stay level.
np.savez('road.npz', bank=bank, x=X[:, 0], z=X[:, 1], y=y, w=hw * 2, style=style, bridge=bridge, names=names.astype(str), limit=limit, off=off, kind=kind, surf=surf, mid=np.where(town, 0, c - m), mi=mi, map=P, right=r, m=m)
g = np.diff(y) / 4; h = np.hypot(*np.diff(X, axis=0).T); print('points', N, 'km %.2f' % (h.sum() / 1000), 'climb %.0f m' % np.maximum(np.diff(y), 0).sum(), 'steepest %.1f %.1f' % (g.max() * 100, g.min() * 100), 'at mi', mi[g.argmax()].round(2), mi[g.argmin()].round(2), 'passing zones %.1f km' % (pas[rural].sum() * .004)); hd = np.unwrap(np.arctan2(np.diff(X[:, 0]), -np.diff(X[:, 1]))); k = np.abs(np.diff(hd)) / 4; i = np.argsort(-k)[:300]; print('tight bends', sorted({(round(float(mi[q]), 1), round(float(1 / k[q]))) for q in i if k[q] > 1 / 12})[:30])
