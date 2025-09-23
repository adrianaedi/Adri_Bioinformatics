#!/usr/bin/env python3

### Import modules begins
import re, sys, pathlib


### Import modules ends
### Import data begins


# QC input
if len(sys.argv) != 3:
    sys.exit(f"Usage: {sys.argv[0]} BEFORE_NanoStats.txt AFTER_NanoStats.txt")


# fields
metrics_order = ["Mean read length", "Mean read quality", "Median read length", "Median read quality", "Number of reads", "Read length N50", "STDEV read length", "Total bases"]
qcuts = ["Q10","Q15","Q20","Q25","Q30"]


# define keys and values in dict
def parse_nanostats(p):
    txt = pathlib.Path(p).read_text()
    d = {}

    # Identify lines w format [any: anyspaces + digits + mix_of_digits/commas/dots/spaces end ($)]; flags=re.M means ^ matches start and $ end of each line. Without it, it matches only the whole string
    for m in re.finditer(r"^(.*?):\s+([0-9][0-9,.\s]*)$", txt, flags=re.M):
        key = m.group(1).strip()			# all before :
        k_val = m.group(2).strip().replace(" ", "")	# all after :
        d[key] = k_val

    # Identify lines w format (all fields to capture are kept in brackets) [>Qdigit(1/more): spaces + digit/comma(1/more) + spaces(1/more) + ( + 1/more chracters not ")" ([^)]+ + ) + spaces (1/more) + digit/. (1/more) + Mb]
    for m in re.finditer(r"^>Q(\d+):\s+([\d,]+)\s+\(([^)]+)\)\s+([0-9.]+)Mb$", txt, flags=re.M):
        qc = f"Q{m.group(1)}"			# after >Q and before :
        reads = m.group(2)			# after : and before (
        perc = m.group(3)
        mb = m.group(4)				# after ) and before Mb
        d[f">{qc}"] = f"{reads} ; {perc}; {mb}Mb"


    # Identify lines w format
    top_quality = []
    for m in re.finditer(r"^(\d):\s+([0-9.]+)\s+\((\d+)\)$", txt, flags=re.M):
        top_score =int(m.group(1))
        score = float(m.group(2))
        length = int(m.group(3))
        if top_score <= 5:
            top_quality.append((top_score, score, length))
    top_quality.sort(key=lambda x: x[0])

    # Identify lines w format
    top_length = []
    for m in re.finditer(r"^(\d):\s+(\d+)\s+\(([\d.]+)\)$", txt, flags=re.M):
        top_len = int(m.group(1))
        length = int(m.group(2))
        score = float(m.group(3))
        if top_len <= 5:
            top_length.append((top_len, length, score))
    top_length.sort(key=lambda x: x[0])

    d["_top5_quality"] = top_quality
    d["_top5_length"] = top_length

    return d

# parse input files
before = parse_nanostats(sys.argv[1])
after  = parse_nanostats(sys.argv[2])

# print Markdown table. These will be transferred to the md_file, written in the main make_report script
print("| Metric | Before | After |")
print("|---:|---:|---:|")

#
for k in metrics_order:
    print(f"| {k} | {before.get(k,'-')} | {after.get(k,'-')} |")		# return before[k] if exists else, return "-"

#
for qc in qcuts:
    row = f">{qc}"
    print(f"| {row} (reads; %; Mb) | {before.get(row,'-')} | {after.get(row,'-')} |")

#
print(f"| Top 5 mean quality (score; length) | - | - |")
b = before.get("_top5_quality", []); a = after.get("_top5_quality", [])
for i in range(5):
    bcell = f"{b[i][1]}; {b[i][2]}" if len(b) > i else "-"	# length is 1-based, index is 0-based
    acell = f"{a[i][1]}; {a[i][2]}" if len(a) > i else "-"
    print(f"| {i+1} | {bcell} | {acell} |")

#
print(f"| Top 5 longest reads (length; score) | - | - |")
b = before.get("_top5_length", []); a = after.get("_top5_length", [])
for i in range(5):
    bcell = f"{b[i][1]}; {b[i][2]}" if len(b) > i else "-"
    acell = f"{a[i][1]}; {a[i][2]}" if len(a) > i else "-"
    print(f"| {i+1} | {bcell} | {acell} |")


