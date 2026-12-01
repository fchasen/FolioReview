import collections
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


if len(sys.argv) < 4:
    sys.exit('usage: callees.py <time-profile.xml> <min-seconds> <frame-substring> [depth]')
path, min_seconds, focus = sys.argv[1], float(sys.argv[2]), sys.argv[3]
depth = int(sys.argv[4]) if len(sys.argv) > 4 else 1

counts = collections.Counter()
total = 0
hits = 0
for stack in main_thread_stacks(path, min_seconds):
    total += 1
    index = next((i for i, name in enumerate(stack) if focus in name), None)
    if index is None:
        continue
    hits += 1
    if index == 0:
        key = '(self)'
    else:
        key = ' -> '.join(reversed(stack[max(0, index - depth):index]))
    counts[key] += 1

if total == 0:
    sys.exit('no main-thread samples after %g s' % min_seconds)
print(f'focus {hits * 100 / total:.1f}% of main')
for key, count in counts.most_common(25):
    print(f'{count * 100 / total:5.1f}% {key[:220]}')
