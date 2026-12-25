"""Shared: the park's own plane. Metres east (x) and south (z) of 40.7823 N, 73.9654 W, on the WGS84 ellipsoid."""
import math, numpy as np
LAT0,LON0=40.7823,-73.9654
p=math.radians(LAT0); MY=111132.92-559.82*math.cos(2*p)+1.175*math.cos(4*p)-.0023*math.cos(6*p); MX=111412.84*math.cos(p)-93.5*math.cos(3*p)+.118*math.cos(5*p)
def xz(lon,lat): return (np.asarray(lon,float)-LON0)*MX, -(np.asarray(lat,float)-LAT0)*MY
def ll(x,z): return LON0+np.asarray(x,float)/MX, LAT0-np.asarray(z,float)/MY
