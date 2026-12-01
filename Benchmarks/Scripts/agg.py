import collections
import re
import sys
import xml.etree.ElementTree as ET


def main_thread_stacks(path, min_seconds):
    ids = {}

    def resolve(element):
        ref = element.get('ref')
        if ref is not None:
            return ids[ref]
        if element.get('id') is not None:
            ids[element.get('id')] = element
        for child in element:
            resolve(child)
        return element

    for row in ET.parse(path).getroot().iter('row'):
        elements = {child.tag: resolve(child) for child in row}
        thread = elements.get('thread')
        if thread is None or 'Main Thread' not in (thread.get('fmt') or ''):
            continue
        sample_time = elements.get('sample-time')
        if sample_time is None or int(sample_time.text) / 1e9 < min_seconds:
            continue
        backtrace = elements.get('tagged-backtrace')
        if backtrace is None:
            backtrace = elements.get('backtrace')
        if backtrace is None:
            continue
        yield [resolve(frame).get('name') or '?' for frame in backtrace.findall('frame')]


if len(sys.argv) < 3:
    sys.exit('usage: agg.py <time-profile.xml> <min-seconds> [regex]')
path, min_seconds = sys.argv[1], float(sys.argv[2])
pattern = re.compile(sys.argv[3]) if len(sys.argv) > 3 else None

self_counts = collections.Counter()
inclusive_counts = collections.Counter()
total = 0
for stack in main_thread_stacks(path, min_seconds):
    total += 1
    if stack:
        self_counts[stack[0]] += 1
    for name in set(stack):
        inclusive_counts[name] += 1

if total == 0:
    sys.exit('no main-thread samples after %g s' % min_seconds)
print('main-thread samples (ms)', total)
print('== inclusive')
for name, count in inclusive_counts.most_common(3000):
    if pattern is not None and not pattern.search(name):
        continue
    print(f'{count * 100 / total:5.1f}% {name[:160]}')
print('== self top 30')
for name, count in self_counts.most_common(30):
    print(f'{count * 100 / total:5.1f}% {name[:160]}')
