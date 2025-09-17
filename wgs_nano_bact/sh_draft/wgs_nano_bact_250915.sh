#!/usr/bin/bash

#--
# usage: ./wgs_nano_bact.sh pathto_fastqfile ont_model(default: modelformedaka="${2:-r1041_e82_400bps_sup_v5.0.0}")
#--

# Stop script if a command fails
set -euo pipefail


#--- Source conda
source ~/miniconda3/etc/profile.d/conda.sh


#--- Input fastq
fname=$(basename "$1")
sample=${fname%%.*}


#--- Output folder
rm -rf "output/output_${sample}"        # remove old data in folder
mkdir -p "output/output_${sample}"	# create folder if absent
output="output/output_${sample}"	# output folder


#----------------------------------------------------------------------------- conda env 1 (4m)
conda activate nanoplot_filtlong_nanofilt



#--- Basecalling — Dorado


#--- [37s] QC plot before - nanoplot (plot read length/quality distributions)
echo ""
echo "1 Running NanoPlot..."
time NanoPlot --fastq "$1" -o "${output}/1_nanoplot_out"


#--- [1m43s] QC filter - filtlong (filter by quality, length)
#echo ""
#echo "2 Running filtlong. Harsh filtering. Only if there's a lot of reads..."
#time filtlong --keep_percent 90 --min_length 1000 "$1" > "${output}/2_filtlong_reads.fastq"


#--- [1m4s] QC filter - nanofilt (filter by Q#, length)
echo ""
echo "2 Running NanoFilt..."
time zcat "$1" | NanoFilt -q 10 -l 1000 > "${output}/3_nanofilt_reads.fastq"


#--- [1m10s] QC plot after - nanoplot (plot read length/quality distributions)
echo ""
echo "3 Running NanoPlot on Nanofilt filtered data..."
time NanoPlot --fastq "${output}/3_nanofilt_reads.fastq" -o "${output}/4_nanoplot_out"




################################### INDICATOR IF PASS, CONTINUE. ELSE, ERROR MESSAGE & STOP #################################




conda deactivate
#----------------------------------------------------------------------------- conda env 2 (51m)
conda activate flye_fastani



#--- [51m] Assembly — Flye (ONT) [alternative: Raven - lightweight, less accurate]
echo ""
echo "4 Running Flye for DNA assembly..."
time flye --nano-raw "${output}/3_nanofilt_reads.fastq" --genome-size 5m --plasmids --out-dir "${output}/5_flye_out" --threads 8



conda deactivate
#----------------------------------------------------------------------------- conda env 3 (0.5m)
conda activate bandage



echo ""
echo "5 Running Bandage for node graph generation..."
time Bandage image "${output}/5_flye_out/assembly_graph.gfa" "${output}/6_Bandage_nodegraph.png"



conda deactivate
#----------------------------------------------------------------------------- conda env 4
conda activate minimap2_samtools_racon



#--- [1m13s] Map reads to assembly (fastq to fasta) - minimap2, samtools	(racon runs minimap2 internally)
# echo ""
# echo "6 Running minimap2 to generate SAM file..."
# mkdir -p "${output}/6_minimap2"
# time minimap2 -x map-ont -t 8 -a "${output}/5_flye_out/assembly.fasta" "${output}/3_nanofilt_reads.fastq" > "${output}/6_minimap2/6_minimap2_r0.sam"
# time samtools stats "${output}/6_minimap2/6_minimap2_r0.sam" > "${output}/6_minimap2/6_minimap2_r0_aln.stats"


#--- Polish 1 - racon (lightweight)
echo ""
echo "7 Running racon to polish..."
mkdir -p "${output}/7_racon_out"
time racon -t 8 "${output}/3_nanofilt_reads.fastq" "${output}/6_minimap2/6_minimap2_r0.sam" "${output}/5_flye_out/assembly.fasta" > "${output}/7_racon_out/7_assembly.racon1.fasta"


#--- Re-map reads to assembly - minimap2, samtools
#echo ""
#echo "8 Running second minimap2 to generate SAM file..."
#mkdir -p "${output}/8_minimap2"
#time minimap2 -x map-ont -t 8 -a "${output}/7_racon_out/7_assembly.racon1.fasta" "${output}/3_nanofilt_reads.fastq" > "${output}/8_minimap2/8_minimap2_reads.r1.sam"
#time samtools stats "${output}/8_minimap2/8_minimap2_reads.r1.sam" > "${output}/8_minimap2/8_minimap2_aln.stats"


#--- Polish 2 - racon (lightweight)
echo ""
echo "9 Running second racon to polish..."
mkdir -p "${output}/9_racon_out"
time racon -t 8 "${output}/3_nanofilt_reads.fastq" "${output}/8_minimap2/8_minimap2_reads.r1.sam" "${output}/7_racon_out/7_assembly.racon1.fasta" > "${output}/9_racon_out/9_assembly.racon2.fasta"


#--- Re-map reads to assembly - minimap2, samtools
echo ""
echo "10 Running third minimap2 and samtools to generate BAM file..."
mkdir -p "${output}/10_minimap2"
time minimap2 -x map-ont -t 8 -a "${output}/9_racon_out/9_assembly.racon2.fasta" "${output}/3_nanofilt_reads.fastq" | samtools sort -o "${output}/10_minimap2/10_minimap2_reads.r2.bam"
time samtools index "${output}/10_minimap2/10_minimap2_reads.r2.bam"
time samtools stats "${output}/10_minimap2/10_minimap2_reads.r2.bam" > "${output}/10_minimap2/10_minimap2_aln.stats"



conda deactivate
#----------------------------------------------------------------------------- conda env 5
conda activate medaka



#--- Extract sequencer model
modelformedaka="${2:-r1041_e82_400bps_sup_v5.0.0}"
echo ""
echo "model for medaka: $modelformedaka"


#--- Polish 3 - Medaka (accurate)
echo "Running medaka to polish sequences..."
mkdir -p "${output}/11_medaka_out"
time medaka_consensus -i "${output}/3_nanofilt_reads.fastq" -d "${output}/9_racon_out/9_assembly.racon2.fasta" -o "${output}/11_medaka_out" -t 8 -m "$modelformedaka"



conda deactivate
#----------------------------------------------------------------------------- conda env 6
conda activate quast



#--- QC Assembly #contigs, N50 etc.
echo "Running quast to QC assembly fasta sequences..."
quast.py "${output}/11_medaka_out/consensus.fasta" -o "${output}/12_quast_out" -t 8



conda deactivate
#----------------------------------------------------------------------------- conda env 7
conda activate busco571



#--- QC Assembly Completeness
echo "Running BUSCO 5.7.1 to QC sequence completeness..."
busco -i "${output}/11_medaka_out/consensus.fasta" -o "${output}/13_busco_out" -l bacteria_odb10 -m genome -c 8



conda deactivate
#----------------------------------------------------------------------------- conda env 8
conda activate checkm2



# CheckM to test for contamination (large DB ~40GB); checkm2 (DB ~1.74GB)
# checkm2 database --download --path .
echo "Running checkm2 to test for contamination..."
checkm2 predict --genome-path "${output}/11_medaka_out/consensus.fasta" --output-directory "${output}/14_checkm2_out" --threads 8 --database_path "${output}/../../../db/checkm2_db/CheckM2_database/uniref100.KO.1.dmnd"



conda deactivate
#----------------------------------------------------------------------------- conda env 9
conda activate seqkit



echo "Building a QC stats using seqkit..."
seqkit stats "${output}/11_medaka_out/consensus.fasta" > "${output}/15_seqkit_stats.txt"
# seqkit stats "${output}/14_checkm2_out/protein_files/consensus.faa" > "${output}/15_seqkit_stats.txt"



conda deactivate
#----------------------------------------------------------------------------- docker container 10

echo "Running Bakta for gene annotation..."
HOST_BASE="$(pwd)/.."           # mounts Bioinformatics/
MOUNT_POINT="/data"

CONSENSUS="${MOUNT_POINT}/wgs_nano_bact/${output}/11_medaka_out/consensus.fasta"
BAKTA_OUT="${MOUNT_POINT}/wgs_nano_bact/${output}/16_bakta_out"
BAKTA_DB="${MOUNT_POINT}/db/bakta_db_light"

sudo docker run --rm --user "$(id -u)":"$(id -g)" -v "${HOST_BASE}:${MOUNT_POINT}" oschwengers/bakta --output "${BAKTA_OUT}" --db "${BAKTA_DB}" --force "${CONSENSUS}"	# id -u/-g means set to user/group, not the root







conda deactivate
#----------------------------------------------------------------------------- conda env 11
# prokka is not up-to-date
conda activate prokka






conda deactivate
#----------------------------------------------------------------------------- conda env 11
conda activate flye_fastani



#--- Species ID (FASTA)
# fastANI: assembly-based to confirm species by Average Nucleotide Identity (>=95% ANI ~ same species)
echo "Running fastANI..."
fastANI --query "${output}/11_medaka_out/consensus.fasta" --refList in_refseq/in_refseq_paths.txt --threads 8 --output "${output}/15_fastani_speciesid.tsv"



conda deactivate
#----------------------------------------------------------------------------- conda env 11
# conda activate


#--- Species ID (FASTA)
# GTDB-Tk: assembly-based by using curated Genome Taxonomy Database (bacteria/archaea)
# XXX Not downloaded since db is >60GB



# Annotation — Bakta, Prokka (submission: PGAP)

# Strain typing/serotype — mlst, Kaptive, SISTR, ECTyper

# AMR/virulence — AMRFinderPlus, ABRicate (ResFinder, CARD, VFDB)

# Plasmids/MGEs — MOB-suite, PlasmidFinder, ISEScan

# Prophage/CRISPR — PhiSpy, IslandViewer, CRISPRCasFinder

# Variants — minimap2 + Clair3 (SNP/indel), Sniffles2 (SV)

# Pan-genome/orthologs — Panaroo, PPanGGOLiN, OrthoFinder

# Pathways — eggNOG-mapper, KofamScan

# Phylogeny — Gubbins + IQ-TREE (or Mashtree for quick)












#------------------------------------------------------- Additional remarks

# Computer limitations
# 1 threads/CPU = 12


#conda rename -n wgs_nano_bacteria nanoplot_filtlong_nanofilt

# conda env list

# minimap2 | samtools - generate bam


#--- Species ID - Not downloaded: db is >100GB
# kraken2 (fast, read-level classifier for quick check/contamination screening)


#--- Species ID (FASTA) - Not downloaded: db is >60GB
# GTDB-Tk: assembly-based by using curated Genome Taxonomy Database (bacteria/archaea)


#--- busco compatibility
# conda create -n busco5py310 -c conda-forge -c bioconda python=3.10 busco=5.7.1 hmmer prodigal


#--- install bakta using docker
# sudo docker pull oschwengers/bakta
# use docker (alternative to conda)
# docker bakta: https://hub.docker.com/r/oschwengers/bakta
# db: https://zenodo.org/records/14916843
# additional: point out gene names e.g. tRNA/rRNA/CDS in circular genome etc.
