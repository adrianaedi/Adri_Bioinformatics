#!/usr/bin/env python3

### Import modules begins
import re, sys, pathlib


### Import modules ends
### Import data begins


# QC input
if len(sys.argv) != 2:
	sys.exit(f"Usage: {sys.argv[0]} seqkit_stats.txt")

txt = pathlib.Path(sys.argv[1]).read_text().splitlines()

header = txt[0].split("\t")[:8]
print("| " + "| ".join(header) + " |")

print("|---|---|---|---:|---:|---:|---:|---:|")		# ---: = align-right


for line in txt[1:]:					# skip header
	fields = line.split("\t")[:8]
	print("| " + " | ".join(fields) + " |")


### Import data ends
