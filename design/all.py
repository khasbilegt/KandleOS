#!/usr/bin/env python3
"""Regenerate every screen and check the set as a whole. Usage: python3 -B design/all.py [SHOT_TOOL [Name ...]]

With SHOT_TOOL, renders to design/png and fails if the content is not the artboard size.
"""
import glob, os, re, subprocess, sys
from html.parser import HTMLParser
ROOT = os.path.dirname(os.path.abspath(__file__))
os.chdir(ROOT)
for script in ('build.py', 'lib/set1.py', 'lib/set2.py', 'lib/set3.py'):
    subprocess.run([sys.executable, '-B', script], check=True)

VOID = {'meta', 'link', 'br', 'input', 'img', 'hr'}
RAMP = {'#%x%x%x' % (i, i, i) for i in range(16)}

class Tags(HTMLParser):
    def __init__(self):
        super().__init__(); self.stack = []; self.bad = []
    def handle_starttag(self, t, a):
        if t not in VOID: self.stack.append(t)
    def handle_startendtag(self, t, a): pass
    def handle_endtag(self, t):
        if not self.stack or self.stack.pop() != t: self.bad.append(t)

files = {os.path.basename(p)[:-8]: open(p).read() for p in glob.glob('project/*.dc.html')}
links, problems, buttons = {}, [], {}
for name, h in files.items():
    body = h.split('</helmet>')[1].split('<script type="text/x-dc"')[0]
    t = Tags(); t.feed(body.replace('</x-dc>', ''))
    if t.bad or t.stack != []:
        if t.bad or t.stack[:1] != []: problems.append(f'{name}: tags {t.bad} {t.stack}')
    links[name] = [x[:-8] for x in re.findall(r'href="([^"]+\.dc\.html)"', body)]
    problems += [f'{name}: no screen {x}' for x in links[name] if x not in files]
    for bad in ('{{', 'opacity', 'shadow:', 'gradient', 'blur', '\u2014'):
        if bad in body: problems.append(f'{name}: {bad!r}')
    problems += [f'{name}: grey {c}' for c in set(re.findall(r'#[0-9a-f]{3}\b', body)) if c not in RAMP]
    problems += [f'{name}: font {s}' for s in re.findall(r'font-size[:=]"?([0-9.]+)', body)
                 if float(s) < 14 and 'viewBox="0 0 150 225"' not in body]
    for b in re.findall(r'<button [^>]*>(.*?)</button>', body, re.S):
        label = re.sub(r'<[^>]+>', ' ', b).split()
        if label and len(label) > 1 or (label and len(label[0]) > 1):
            buttons.setdefault(' '.join(label)[:40], []).append(name)

# gestures (hold, swipe, sleep) open these: selecting text, the quick panel
seen, todo = set(), ['Welcome', 'Main', 'Select', 'Quick']
while todo:
    n = todo.pop()
    if n not in seen and n in files:
        seen.add(n); todo += links[n]
print(len(files), 'screens. States with no link to them:', ', '.join(sorted(set(files) - seen)) or 'none')
print('Buttons with no drawn target:', ', '.join(sorted(buttons)))
print('\n'.join(problems) or 'static checks pass')

if len(sys.argv) > 1:
    for name in sys.argv[2:] or sorted(files):
        w, h, px = (390, 844, 1170) if name == 'Phone' else (600, 800, 1236)
        out = subprocess.run([sys.argv[1], f'project/{name}.dc.html', f'png/{name}.png', str(w), str(h), str(px)],
                             capture_output=True, text=True, check=True).stdout
        if f'"sw":{w},"sh":{h}' not in out:
            problems.append(f'{name}: size {out.strip()}'); print(problems[-1])
    print('rendered')
sys.exit(1 if problems else 0)
