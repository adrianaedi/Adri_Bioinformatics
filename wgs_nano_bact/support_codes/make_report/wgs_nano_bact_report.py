#!/usr/bin/env python3

### Import modules begin

import argparse, subprocess, pathlib, sys, datetime


### Import modules end
### Import data begin
#--- General
# Basic
today = datetime.date.today().strftime("%d/%m/%Y")

# Directory for output files
p = argparse.ArgumentParser()
p.add_argument("outdir", help="Pipeline output folder (root of your results)")
args = p.parse_args()
OUTDIR = pathlib.Path(args.outdir).resolve()

# Directory for script
SCRIPTDIR = pathlib.Path(__file__).resolve().parent
SCRIPT1_NANOPLOT = SCRIPTDIR / "1_nanostats_table.py"
SCRIPT2_FLYE = SCRIPTDIR / "2_flye_table.py"

# Write Markdown
md = []


#--- 1-1&3 NanoPlot (before and after filter)
FI_NANOPLOT1 = OUTDIR / "1_nanoplot_out" / "NanoStats.txt"
FI_NANOPLOT2 = OUTDIR / "3_nanoplot_out" / "NanoStats.txt"

# writing
md.append("## Sequencing statistics for FASTQ data\n\n")

# fetch data
try:
	res = subprocess.run([sys.executable, str(SCRIPT1_NANOPLOT), str(FI_NANOPLOT1), str(FI_NANOPLOT2)], text=True, check=True, capture_output=True)
	md.append(res.stdout.rstrip() + "\n\n")
except subprocess.CalledProcessError as e:
	sys.exit(f"1_nanostats_table failed:\n{e.stderr}")


#--- 2-5 flye DNA Assembly (FASTQ -> FASTA)
FI_FLYE = OUTDIR / "5_flye_out" / "assembly_info.txt"

# writing
md.append("## Assembly statistics (FASTA data)\n\n")

# fetch data
try:
	res = subprocess.run([sys.executable, str(SCRIPT2_FLYE), str(FI_FLYE)], text=True, check=True, capture_output=True)
	md.append(res.stdout.rstrip() + "\n\n")
except subprocess.CalledProcessError as e:
	sys.exit(f"2_flye_table failed")


### Import data ends
### Render to PDF begins

report_md = OUTDIR / "report.md"
report_pdf = OUTDIR / "report.pdf"
report_md.write_text("".join(md), encoding="utf-8")
print(f"Writing {report_md}...")
subprocess.run(["pandoc", str(report_md), "-o", str(report_pdf), "--from", "gfm", "--pdf-engine", "xelatex", "-V", "geometry:margin=1in", "-V", "classoption=titlepage", "--metadata", "title=Whole Genome Sequencing (Bacteria) Report", "--metadata", f"date=Date: {today}"], check=True)


### Render to PDF ends
