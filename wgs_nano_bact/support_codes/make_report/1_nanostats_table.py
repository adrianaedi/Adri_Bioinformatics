#!/usr/bin/env python3



import re, sys, pathlib

if len(sys.argv) != 3:
    sys.exit(f"Usage: {sys.argv[0]} BEFORE_NanoStats.txt AFTER_NanoStats.txt")

metrics_order = [
    "Mean read length",
    "Mean read quality",
    "Median read length",
    "Median read quality",
    "Number of reads",
    "Read length N50",
    "STDEV read length",
    "Total bases",
]
qcuts = ["Q10","Q15","Q20","Q25","Q30"]

def parse_nanostats(p):
    txt = pathlib.Path(p).read_text()
    d = {}
    # General summary lines like: "Mean read length:                7,533.0"
    for m in re.finditer(r"^(.*?):\s+([0-9][0-9,.\s]*)$", txt, flags=re.M):
        key = m.group(1).strip()
        val = m.group(2).strip().replace(" ", "")
        d[key] = val
    # Q-cut lines like: ">Q10:   82796 (100.0%) 623.7Mb"
    for m in re.finditer(r"^>Q(\d+):\s+([\d,]+)\s+\([^)]+\)\s+([0-9.]+)Mb$", txt, flags=re.M):
        qc = f"Q{m.group(1)}"
        reads = m.group(2)
        mb = m.group(3)
        d[f">{qc}"] = f"{reads} ; {mb}Mb"
    return d

before = parse_nanostats(sys.argv[1])
after  = parse_nanostats(sys.argv[2])

# Print Markdown table
print("| Metric | Before | After |")
print("|---|---:|---:|")

for k in metrics_order:
    print(f"| {k} | {before.get(k,'-')} | {after.get(k,'-')} |")

for qc in qcuts:
    row = f">{qc}"
    print(f"| {row} (reads; Mb) | {before.get(row,'-')} | {after.get(row,'-')} |")
