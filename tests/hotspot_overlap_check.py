"""Fail if any two hotspots in a room overlap (mouse-click blocking).
Headless sims call hotspots by ID, so overlaps are invisible to them."""
import glob, itertools, json, sys
bad = 0
for f in sorted(glob.glob('packs/*/pack.json')):
    d = json.load(open(f))
    for room, v in d['views'].items():
        for a, b in itertools.combinations(v['hotspots'], 2):
            ra, rb = a['rect'], b['rect']
            ox = min(ra[0]+ra[2], rb[0]+rb[2]) - max(ra[0], rb[0])
            oy = min(ra[1]+ra[3], rb[1]+rb[3]) - max(ra[1], rb[1])
            if ox > 0.02 and oy > 0.02:
                print('OVERLAP', f, room, a['id'], b['id']); bad += 1
print(f'hotspot overlaps: {bad}')
sys.exit(1 if bad else 0)
