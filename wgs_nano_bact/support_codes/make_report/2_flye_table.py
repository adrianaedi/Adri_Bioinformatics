#!/usr/bin/env python3

### Import modules begins
import re, sys, pathlib


### Import modules ends
### Import data begins

# QC input
if len(sys.argv) != 2:
    sys.exit(f"Usage: {sys.argv[0]} assembly_info.txt")

txt = pathlib.Path(sys.argv[1]).read_text().splitlines()

# header
print("| seq_name | length | coverage | circular | repeat | multiplicity | alt_group | graph_path |")
print("|---|---:|---:|---:|---:|---:|---:|---:|")

# data
for line in txt[1:]:				# skip header
    fields = line.split("\t")[:8]
    print("| " + " | ".join(fields) + " |")


### Import data ends
