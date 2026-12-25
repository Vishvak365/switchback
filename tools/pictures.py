#!/usr/bin/env python3
"""Takes every picture in screenshots/ from the app as it is now, and writes the page that shows them.

    tools/pictures.py            build, take all pictures, write screenshots/README.md (about two minutes; it opens windows)
    tools/pictures.py roads      only the roads
    tools/pictures.py app        only the app's screens
    tools/pictures.py real       what the app itself shows of real roads: every season at eight hours (Assets/real, Assets/pictures)
    tools/pictures.py --check    say whether the pictures still belong to this code (release.sh asks this)

Roads come from RouteLibrary, so a new road gets a picture and a place on the page by itself. To choose
its view, add it to tools/pictures.json: at (km) or place, hour, cloud, cam, bunch. The order there is the order on the
page. App screens are in SCREENS below. They use a throwaway folder and a made-up rider, never your own rides.
"""
import concurrent.futures as cf, glob, hashlib, json, os, re, shutil, subprocess as sp, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); PICS = f'{ROOT}/screenshots'; APP = f'{ROOT}/build/Switchback.app'; STAMP = f'{PICS}/made-from.txt'
# name, seconds until the picture, settings, title, caption
SCREENS = [
    ('ride', 24, dict(DEMO='ride', ROUTE='col-de-la-borne', AT=9200, RIDDEN=1100, HOUR=19.4), 'Riding by heart rate', 'The app moves the watts to keep your heart where it should be.'),
    ('tv', 18, dict(DEMO='director', SHOT='bike', ROUTE='mesa-road', AT=2900, RIDDEN=1300, HOUR=19.6), 'The TV view', 'Cameras cut like a race broadcast, with the numbers on the rider.'),
    ('found', 21, dict(DEMO='ride', ROUTE='harbour-loop', AT=4950, HOUR=19.8), 'Finding places', 'Every road hides a few. Some only show at dawn, at night or in the rain.'),
    ('group', 40, dict(DEMO='host', ROUTE='copper-beeches', RIDER='host'), 'Riding with a friend', 'Same road, same workout, each at your own watts.'),
    ('home', 10, dict(DEMO='plain'), 'Start in one click', 'Say how long and how hard. Every day also brings a new road.'),
    ('atlas', 10, dict(DEMO='atlas'), 'The island', 'The map draws itself as you ride.'),
    ('workouts', 10, dict(DEMO='workouts'), 'Workouts', 'By watts or by heart rate. Build your own, or import ZWO, ERG and MRC files.'),
    ('real', 12, dict(DEMO='real', SEASON='autumn', HOUR=16.4), 'Real roads', 'Central Park, 9W and a race course in Chattanooga, measured. Pick the season and drag the sun to the hour you want.'),
    ('garage', 10, dict(DEMO='garage'), 'The garage', 'Five bikes, and kit for both riders.'),
    ('after', 14, dict(DEMO='after', ROUTE='corniche'), 'After the ride', 'Your road as a relief model, with your power painted on it.'),
    ('history', 10, dict(DEMO='history'), 'Your rides', 'Every ride is written to your own disk, second by second.'),
]
def run(*a, **k): return sp.run(a, capture_output=True, text=True, **k)
def version(): return re.search(r'MARKETING_VERSION = ([\d.]+);', open(f'{ROOT}/Switchback.xcodeproj/project.pbxproj').read())[1]
def made_from():
    """One number for everything that can change a picture."""
    h = hashlib.sha256(version().encode()); files = run('git', '-C', ROOT, 'ls-files', '-co', '--exclude-standard', 'App', 'Kit/Sources', 'tools/pictures.json', 'tools/pictures.py').stdout.split('\n')
    for f in sorted(x for x in files if x and os.path.isfile(f'{ROOT}/{x}')): h.update(f.encode() + hashlib.sha256(open(f'{ROOT}/{f}', 'rb').read()).digest())
    return f'{version()} {h.hexdigest()[:16]}\n'
def shot():
    r = run('swift', 'build', '-c', 'release', '--product', 'switchback-shot', cwd=f'{ROOT}/Kit')
    if r.returncode: sys.exit(r.stdout[-2000:] + r.stderr[-2000:])
    return run('swift', 'build', '-c', 'release', '--show-bin-path', cwd=f'{ROOT}/Kit').stdout.strip() + '/switchback-shot'
def roads(tool):
    order = list(views()); all_ = [json.loads(l) for l in run(tool, 'list').stdout.splitlines()]
    if not all_: sys.exit('switchback-shot listed no roads')
    return sorted(all_, key=lambda r: order.index(r['id']) if r['id'] in order else len(order))
def views(): return json.load(open(f'{ROOT}/tools/pictures.json'))
def tiny(f, d):
    b = f'{d}/{hashlib.md5(f.encode()).hexdigest()}.bmp'; return open(b, 'rb').read()[-64 * 36 * 3:] if run('sips', '-z', '36', '64', '-s', 'format', 'bmp', f, '--out', b).returncode == 0 else b''
def keep(new, old, d):
    """Replaces a picture only when it looks different, so that the repository doesn't grow for nothing."""
    if os.path.exists(old):
        a, b = tiny(new, d), tiny(old, d)
        if a and len(a) == len(b) and sum(abs(x - y) for x, y in zip(a, b)) / len(a) < 1.5: return False
    os.makedirs(os.path.dirname(old), exist_ok=True); shutil.copyfile(new, old); return True

def take_real(tool, d):
    v = views(); os.makedirs(f'{ROOT}/Assets/real', exist_ok=True); jobs = []
    for r in roads(tool):
        if r['real']: jobs += [(r, s, i, h) for s, l in r['hours'].items() for i, h in enumerate(l)] + [(r, 'autumn', None, 16)]
    def one(j):
        r, s, i, h = j; c = dict(v[r['id']], hour=h, season=s); out = f'{d}/{r["id"]}-{s}-{i}.png'; q = run(tool, r['id'], out, 'w=1600', 'h=800', 'frames=60', *[f'{k}={x}' for k, x in c.items()])
        if q.returncode or not os.path.exists(out): return f'{r["id"]} {s} {h}: {q.stdout[-200:]}{q.stderr[-200:]}'
        if i is None: run('sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '80', out, '--out', f'{ROOT}/Assets/pictures/{r["id"]}.jpg')
        else: run('sips', '-s', 'format', 'heic', '-s', 'formatOptions', '62', out, '--out', f'{ROOT}/Assets/real/{r["id"]}-{s}-{i}.heic')
    with cf.ThreadPoolExecutor(2) as e: bad = [x for x in e.map(one, jobs) if x]
    if bad: sys.exit('\n'.join(['No picture of:'] + bad))

def take_roads(tool, d):
    v = views()
    def one(r):
        c = v.get(r['id']); p = [x for x in r['places'] if x['when'] == 'any']
        if c is None: c = dict(place=p[0]['id'], hour=19.5) if p else dict(at=r['km'] / 2, hour=19.5, bunch=1)
        c = dict(c); out = f'{d}/{r["id"]}.jpg'
        if r['real']: # One of each season.
            for s, h in dict(spring=17.2, summer=9.5, autumn=16.0, winter=10.5).items():
                o = f'{d}/{r["id"]}-{s}.jpg'; q = run(tool, r['id'], o, 'w=1200', 'h=675', 'frames=48', *[f'{k}={x}' for k, x in dict(c, season=s, hour=h).items()])
                if q.returncode or not os.path.exists(o): return f'{r["id"]}, {s}: {q.stdout[-200:]}{q.stderr[-200:]}'
                keep(o, f'{PICS}/roads/{r["id"]}-{s}.jpg', d)
            return
        if 'place' in c: c['cam'] = 'place'
        q = run(tool, r['id'], out, 'w=1200', 'h=675', 'frames=48', *[f'{k}={x}' for k, x in c.items()])
        if q.returncode or not os.path.exists(out): return f'{r["id"]}: {q.stdout[-200:]}{q.stderr[-200:]}'
        keep(out, f'{PICS}/roads/{r["id"]}.jpg', d)
    with cf.ThreadPoolExecutor(3) as e: bad = [x for x in e.map(one, roads(tool)) if x]
    if bad: sys.exit('\n'.join(['No picture of:'] + bad))
    ids = {i for r in roads(tool) for i in ([f'{r["id"]}-{s}' for s in r['hours']] if r['real'] else [r['id']])}
    for f in glob.glob(f'{PICS}/roads/*.jpg'):
        if os.path.basename(f)[:-4] not in ids: os.remove(f)

def take_screens(d):
    def start(name, at, env):
        home = f'{d}/{name}'; os.makedirs(home, exist_ok=True); json.dump(dict(name='Alex', ftp=230, weightKg=72), open(f'{home}/profile.json', 'w'))
        e = dict(HOME=home, SEED=1, SIZE='1440x900', SNAP=home, SNAP_AT=at, **env); c = ['open', '-n', APP]
        for k, v in e.items(): c += ['--env', f'SWITCHBACK_{k}={v}']
        sp.run(c + ['--stderr', f'{home}.err', '--args', '-ApplePersistenceIgnoreState', 'YES'], check=True); time.sleep(0.8)
    def wait(names, limit):
        end = time.time() + limit
        while time.time() < end and not all(os.path.exists(f'{d}/{n}.png') for n in names): time.sleep(0.5)
        time.sleep(1.5) # Each copy closes itself after its picture.
    by = {s[0]: s for s in SCREENS}
    for batch in (['home', 'atlas', 'real', 'workouts', 'garage', 'after', 'history'], ['ride', 'tv', 'found'], ['group']):
        for n in batch: start(n, by[n][1], by[n][2])
        if 'group' in batch: time.sleep(3); start('friend', by['group'][1], dict(DEMO='join', RIDER='friend'))
        wait(batch, max(by[n][1] for n in batch) + 25)
    for n in by:
        if not os.path.exists(f'{d}/{n}.png'): sys.exit(f'No picture of the app: {n}')
        run('sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '82', '-Z', '1400', f'{d}/{n}.png', '--out', f'{d}/{n}.jpg'); keep(f'{d}/{n}.jpg', f'{PICS}/app/{n}.jpg', d)

def page(tool):
    every = roads(tool); rs = [r for r in every if not r['real']]; say = lambda r: f'**{r["name"]}** · {r["km"]:.1f} km, {round(r["climb"])} m of climbing<br>{r["blurb"]}'
    def table(cells): return ['| | |', '| :---: | :---: |'] + [f'| {" | ".join((cells + [""])[i:i + 2])} |' for i in range(0, len(cells), 2)]
    a = rs[0]; o = ['<!-- Written by tools/pictures.py, do not edit by hand. -->', '# What Switchback looks like', '', '[The roads](#the-roads) · [The app](#the-app) · [Back to the front page](../README.md)', '', '## The roads', '', f'All {len(rs)} of them, drawn by the app itself. White Pass only looks like this after dark.' if a['id'] == 'white-pass' else f'All {len(rs)} of them, drawn by the app itself.', '', f'![{a["name"]}](roads/{a["id"]}.jpg)', '', say(a).replace('<br>', '  \n'), '']
    o += table([f'![{r["name"]}](roads/{r["id"]}.jpg)<br>{say(r)}' for r in rs[1:]])
    o += ['', '## Real roads', '', 'Surveyed roads that exist, with their own seasons and their own sun.', '']
    for r in every:
        if r['real']: o += [say(r).replace('<br>', '\\\n'), ''] + table([f'![{r["name"]}, {s}](roads/{r["id"]}-{s}.jpg)<br>{s.capitalize()}' for s in ('spring', 'summer', 'autumn', 'winter')]) + ['']
    o += ['## The app', '']
    return '\n'.join(o + table([f'![{t}](app/{n}.jpg)<br>**{t}**<br>{c}' for n, _, _, t, c in SCREENS]) + ['', f'Pictures taken from version {version()} by `tools/pictures.py`. The riders and numbers are simulated.', ''])
def front(tool):
    """The front page only counts the roads."""
    rs = [r for r in roads(tool) if not r['real']]; return re.sub(r'\*\*\d+ roads and \d+ places', f'**{len(rs)} roads and {sum(len(r["places"]) for r in rs)} places', open(f'{ROOT}/README.md').read())
def read(f): return open(f).read() if os.path.exists(f) else ''

def check(tool):
    bad = []
    if not os.path.exists(STAMP) or open(STAMP).read() != made_from(): bad.append('the app has changed since the pictures were taken')
    if page(tool) != read(f'{PICS}/README.md') or front(tool) != read(f'{ROOT}/README.md'): bad.append('the pages do not match the roads and screens')
    bad += [f'no picture {m}' for m in re.findall(r'!\[[^]]*\]\(([^)]+)\)', read(f'{PICS}/README.md')) if not os.path.exists(f'{PICS}/{m}')]
    if bad: sys.exit('error: ' + '; '.join(bad) + '. Run tools/pictures.py and commit the result.')
    print('The pictures belong to this version.')

if __name__ == '__main__':
    what = sys.argv[1] if len(sys.argv) > 1 else 'all'; tool = shot(); t = time.time()
    if what == '--check': check(tool); sys.exit()
    if what not in ('all', 'roads', 'app', 'real'): sys.exit(__doc__)
    if what == 'real':
        with tempfile.TemporaryDirectory() as d: take_real(tool, d); print(f'done, {time.time() - t:.0f} s'); sys.exit()
    before = made_from()
    with tempfile.TemporaryDirectory() as d:
        if what != 'app': take_roads(tool, d); print(f'roads done, {time.time() - t:.0f} s')
        if what != 'roads': sp.run([f'{ROOT}/tools/build-app.sh'], check=True); take_screens(d); print(f'app done, {time.time() - t:.0f} s')
    for f, text in ((f"{PICS}/README.md", page(tool)), (f"{ROOT}/README.md", front(tool))): open(f, "w").write(text)
    if what == 'all': open(STAMP, 'w').write(before)
    else: print('Run it without "roads" or "app" before a release.')
