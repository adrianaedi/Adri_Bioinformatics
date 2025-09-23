#!/usr/bin/env python3

### Import modules begins
import re, sys, pathlib


### Import modules ends
### Import data begins

# QC input
if len(sys.argv) != 3:
	sys.exit(f"Usage: {sys.argv[0]} BEFORE_aln.stats AFTER_aln.stats")


SN_LINE = re.compile(r"^SN\s+(.+?):\s+([0-9]+(?:\.[0-9]+)?(?:e[+-]?\d+)?)(?:\s+#.*)?$", flags=re.M | re.I)


def parse_samtools(p):
	txt = pathlib.Path(p).read_text(encoding="utf-8", errors="replace")
	d = {}

	for m in SN_LINE.finditer(txt):
		key, value = m.group(1).strip(), m.group(2).strip()
		d[key] = value
	return d

before = parse_samtools(sys.argv[1])
after = parse_samtools(sys.argv[2])

# combine the metrics for stable output
all_keys = list(before.keys())
for k in after.keys():
	if k not in before:
		all_keys.append(k)

# header
print("| Metric | Before | After |")
print("|---|---:|---:|")

for k in all_keys:
	print(f"| {k} | {before.get(k, '-')} | {after.get(k, '-')} |")


### Import data ends
