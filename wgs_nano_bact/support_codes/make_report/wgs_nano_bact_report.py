#!/usr/bin/env python3

### Import modules begin
import argparse, subprocess, pathlib, sys, datetime
### Import modules end

### Import data begin
# General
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
SCRIPT3_SAMTOOLS = SCRIPTDIR / "3_samtools_table.py"
SCRIPT4_SEQKIT = SCRIPTDIR / "4_seqkit_table.py"

# Write Markdown
md = []


#- - - - - - - - - - - - - - - - - - - -0 Process Outlline
md.append("\n\\clearpage\n\n")		# create new page



#- - - - - - - - - - - - - - - - - - - - 1 NanoPlot (before and after filter)
FI_NANOPLOT1 = OUTDIR / "1_plot_FASTQ_out" / "NanoStats.txt"
FI_NANOPLOT2 = OUTDIR / "3_plot_FASTQ_out" / "NanoStats.txt"

# writing
md.append("\n\\clearpage\n\n")
md.append("## Sequencing statistics for FASTQ data\n\n")

# fetch data
try:
	res = subprocess.run([sys.executable, str(SCRIPT1_NANOPLOT), str(FI_NANOPLOT1), str(FI_NANOPLOT2)], text=True, check=True, capture_output=True)
	md.append(res.stdout.rstrip() + "\n\n")
except subprocess.CalledProcessError as e:
	sys.exit(f"1_nanostats_table failed:\n{e.stderr}")


#- - - - - - - - - - - - - - - - - - - -2 Flye DNA Assembly (FASTQ -> FASTA)
FI_FLYE = OUTDIR / "4_genomeassembly_out" / "assembly_info.txt"

# writing
md.append("\n\\clearpage\n\n")
md.append("## Assembly statistics (FASTA data)\n\n")

# fetch data
try:
	res = subprocess.run([sys.executable, str(SCRIPT2_FLYE), str(FI_FLYE)], text=True, check=True, capture_output=True)
	md.append(res.stdout.rstrip() + "\n\n")
except subprocess.CalledProcessError as e:
	sys.exit(f"2_flye_table failed:\n{e.stderr}")


#- - - - - - - - - - - - - - - - - - - -3 Bandage for genomic contiguity inspection
FI_BANDAGE = OUTDIR / "5_bandage_nodegraph.png"

# writing
md.append("\n\\clearpage\n\n")
md.append("## De novo assembly graph\n\n")
md.append("To check for genome contiguity by displaying the connections (edges) between contigs.\n\n")

# fetch data
if not FI_BANDAGE.exists():
	sys.exit(f"Bandage image not found at: {FI_BANDAGE}")

md.append(f"![Assembly graph]({FI_BANDAGE})\n\n")



#- - - - - - - - - - - - - - - - - - - -4 Samtools for before polish and after medaka
FI_SAMTOOLS1 = OUTDIR / "7_genomemap_aln.stats"
FI_SAMTOOLS2 = OUTDIR / "11_genomemap_aln.stats"

# writing
md.append("\n\\clearpage\n\n")
md.append("## Statistics for FASTA before and after sequence polishing\n\n")

# fetch data
try:
	res = subprocess.run([sys.executable, str(SCRIPT3_SAMTOOLS), str(FI_SAMTOOLS1), str(FI_SAMTOOLS2)], text=True, check=True, capture_output=True)
	md.append(res.stdout.rstrip() + "\n\n")
except subprocess.CalledProcessError as e:
	sys.exit(f"3_samtools_table.py failed:\n{e.stderr}")



#- - - - - - - - - - - - - - - - - - - -5 Seqkit for statistics summary
FI_SEQKIT = OUTDIR / "13_polishedgenome.stats"

# writing
md.append("\n\\clearpage\n\n")
md.append("## Final summary of FASTA sequences\n\n")

# fetch data
try:
	res = subprocess.run([sys.executable, str(SCRIPT4_SEQKIT), str(FI_SEQKIT)], text=True, check=True, capture_output=True)
	md.append(res.stdout.rstrip() + "\n\n")
except subprocess.CalledProcessError as e:
	sys.exit(f"4_seqkit_table.py failed: \n{e.stderr}")



#- - - - - - - - - - - - - - - - - - - -6 














### Import data ends
### Render to PDF begins

report_md = OUTDIR / "report.md"
report_pdf = OUTDIR / "report.pdf"
report_md.write_text("".join(md), encoding="utf-8")
print(f"Writing {report_md}...")
subprocess.run(["pandoc", str(report_md), "-o", str(report_pdf), "--from", "markdown+raw_tex", "--pdf-engine", "xelatex", "-V", "geometry:margin=1in", "-V", "classoption=titlepage", "--metadata", "title=Whole Genome Sequencing (Bacteria) Report", "--metadata", f"date=Date: {today}"], check=True)


### Render to PDF ends

