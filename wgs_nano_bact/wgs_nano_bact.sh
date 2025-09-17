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
conda activate flye



#--- [51m] Assembly — Flye (ONT) [alternative: Raven - lightweight, less accurate]
echo ""
echo "4 Running Flye for DNA assembly..."
time flye --nano-raw "${output}/3_nanofilt_reads.fastq" --genome-size 5m --plasmids --out-dir "${output}/4_flye_out" --threads 8



conda deactivate
#----------------------------------------------------------------------------- conda env 3 (0.5m)
conda activate bandage



echo ""
echo "5 Running Bandage for node graph generation..."
time Bandage image "${output}/4_flye_out/assembly_graph.gfa" "${output}/5_bandage_nodegraph.png"



conda deactivate
#----------------------------------------------------------------------------- conda env 4
conda activate minimap2_samtools_racon



#--- [1m13s] Map reads to assembly (fastq to fasta) - minimap2, samtools	(racon runs minimap2 internally)
echo ""
echo "6 Running minimap2 to generate SAM file..."
mkdir -p "${output}/6_minimap2"
time minimap2 -x map-ont -t 8 -a "${output}/4_flye_out/assembly.fasta" "${output}/3_nanofilt_reads.fastq" > "${output}/6_minimap2/6_minimap2_r0.sam"
time samtools stats "${output}/6_minimap2/6_minimap2_r0.sam" > "${output}/6_minimap2/6_minimap2_r0_aln.stats"


#--- Polish 1 - racon (lightweight)
echo ""
echo "7 Running racon to polish..."
mkdir -p "${output}/7_racon_out"
time racon -t 8 "${output}/3_nanofilt_reads.fastq" "${output}/6_minimap2/6_minimap2_r0.sam" "${output}/4_flye_out/assembly.fasta" > "${output}/7_racon_out/7_assembly.racon1.fasta"


#--- Re-map reads to assembly - minimap2, samtools
echo ""
echo "8 Running second minimap2 to generate SAM file..."
mkdir -p "${output}/8_minimap2"
time minimap2 -x map-ont -t 8 -a "${output}/7_racon_out/7_assembly.racon1.fasta" "${output}/3_nanofilt_reads.fastq" > "${output}/8_minimap2/8_minimap2_reads.r1.sam"
time samtools stats "${output}/8_minimap2/8_minimap2_reads.r1.sam" > "${output}/8_minimap2/8_minimap2_aln.stats"


#--- Polish 2 - racon (lightweight)
echo ""
echo "9 Running second racon to polish..."
mkdir -p "${output}/9_racon_out"
time racon -t 8 "${output}/3_nanofilt_reads.fastq" "${output}/8_minimap2/8_minimap2_reads.r1.sam" "${output}/7_racon_out/7_assembly.racon1.fasta" > "${output}/9_racon_out/9_assembly.racon2.fasta"


#--- Re-map reads to assembly - minimap2, samtools
#echo ""
#echo "10 Running third minimap2 and samtools to generate BAM file..."
#mkdir -p "${output}/10_minimap2"
#time minimap2 -x map-ont -t 8 -a "${output}/9_racon_out/9_assembly.racon2.fasta" "${output}/3_nanofilt_reads.fastq" | samtools sort -o "${output}/10_minimap2/10_samtools.aln.sorted.r2.bam"
#time samtools index "${output}/10_minimap2/10_samtools.aln.sorted.r2.bam"
#time samtools stats "${output}/10_minimap2/10_samtools.aln.sorted.r2.bam" > "${output}/10_minimap2/10_minimap2_aln.stats"



conda deactivate
#----------------------------------------------------------------------------- conda env 5
conda activate medaka



#--- Extract sequencer model
modelformedaka="${2:-r1041_e82_400bps_sup_v5.0.0}"
echo ""
echo "model for medaka: $modelformedaka"


#--- Polish 3 - Medaka (accurate)
echo "10 Running medaka to polish sequences..."
mkdir -p "${output}/10_medaka_out"
time medaka_consensus -i "${output}/3_nanofilt_reads.fastq" -d "${output}/9_racon_out/9_assembly.racon2.fasta" -o "${output}/10_medaka_out" -t 8 -m "$modelformedaka"



conda deactivate
#----------------------------------------------------------------------------- conda env 4
conda activate minimap2_samtools_racon



#--- Re-map reads to assembly - minimap2, samtools
echo ""
echo "11 Running third minimap2 and samtools to generate BAM file..."
mkdir -p "${output}/11_minimap2_samtools"
time minimap2 -x map-ont -t 8 -a "${output}/10_medaka_out/consensus.fasta" "${output}/3_nanofilt_reads.fastq" | samtools sort -o "${output}/11_minimap2_samtools/11_samtools.aln.sorted.r2.bam"
time samtools index "${output}/11_minimap2_samtools/11_samtools.aln.sorted.r2.bam"
time samtools stats "${output}/11_minimap2_samtools/11_samtools.aln.sorted.r2.bam" > "${output}/11_minimap2_samtools/11_samtools_aln.stats"



conda deactivate
#----------------------------------------------------------------------------- conda env 5
conda activate clair3



echo ""
echo "12 Running clair3 for variant calling: SNPs (~99.7%) and INDELS (80.6% and above)"

# ensure if the model is confirmed, use. else, use generic ont.
run_clair3.sh --bam_fn="${output}/11_minimap2_samtools/11_samtools.aln.sorted.r2.bam" ref_fn="${output}/10_medaka_out/consensus.fasta" --platform=ont --model_path="/home/adribot/miniconda3/envs/clair3/bin/models/ont" --output clair3_out



conda deactivate
#----------------------------------------------------------------------------- conda env 6
conda activate sniffles



sniffles -i "${output}/10_minimap2/10_samtools.aln.sorted.r2.bam" -v sv.vcf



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
conda activate amrfinder



#--- AMR search
echo "Running ncbi-amrfinderplus v3.10.24"
amrfinder -n "${output}/11_medaka_out/consensus.fasta" -o "${output}/17_amrfinder_out"



conda deactivate
#----------------------------------------------------------------------------- conda env 12
conda activate abricate



echo "Running abricate for vfdb, card, ncbi, plasmidfinder, argannot, resfinder, megares, ecoli_vf and ecoh"
mkdir "${output}/18_abricate_out"
#--- Anti Bacterial Resistance search
abricate "${output}/11_medaka_out/consensus.fasta" > "${output}/18_abricate_out/ncbi_out.tab"		# [default db: ncbi]
abricate --db vfdb "${output}/11_medaka_out/consensus.fasta" > "${output}/18_abricate_out/vfdb_out.tab"
abricate --db card "${output}/11_medaka_out/consensus.fasta" > "${output}/18_abricate_out/card_out.tab"
abricate --db plasmidfinder "${output}/11_medaka_out/consensus.fasta" > "${output}/18_abricate_out/plasmidfinder_out.tab"
abricate --db argannot "${output}/11_medaka_out/consensus.fasta" > "${output}/18_abricate_out/argannot_out.tab"
abricate --db resfinder "${output}/11_medaka_out/consensus.fasta" > "${output}/18_abricate_out/resfinder_out.tab"
abricate --db megares "${output}/11_medaka_out/consensus.fasta" > "${output}/18_abricate_out/megares_out.tab"
abricate --db ecoli_vf "${output}/11_medaka_out/consensus.fasta" > "${output}/18_abricate_out/ecoli_vf_out.tab"
abricate --db ecoh "${output}/11_medaka_out/consensus.fasta" > "${output}/18_abricate_out/ecoh_out.tab"
abricate --summary "${output}/18_abricate_out/ncbi_out.tab" "${output}/18_abricate_out/vfdb_out.tab" "${output}/18_abricate_out/card_out.tab" "${output}/18_abricate_out/plasmidfinder_out.tab" "${output}/18_abricate_out/argannot_out.tab" "${output}/18_abricate_out/resfinder_out.tab" "${output}/18_abricate_out/megares_out.tab" "${output}/18_abricate_out/ecoli_vf_out.tab" "${output}/18_abricate_out/ecoh_out.tab"


conda deactivate
#----------------------------------------------------------------------------- conda env 13
conda activate fastani



#--- Species ID (FASTA)
# fastANI: assembly-based to confirm species by Average Nucleotide Identity (>=95% ANI ~ same species)
echo "Running fastANI..."
fastANI --query "${output}/11_medaka_out/consensus.fasta" --refList ../../../db/ncbi/refseq_all.txt --threads 8 --output "${output}/15_fastani_speciesid.tsv"



conda deactivate
#----------------------------------------------------------------------------- conda env 14



# Strain typing/serotype — mlst, Kaptive, SISTR, ECTyper

# Plasmids/MGEs — MOB-suite, PlasmidFinder, ISEScan

# Prophage/CRISPR — PhiSpy, IslandViewer, CRISPRCasFinder

# Variants — minimap2 + Clair3 (SNP/indel), Sniffles2 (SV)

# Pan-genome/orthologs — Panaroo, PPanGGOLiN, OrthoFinder

# Pathways — eggNOG-mapper, KofamScan

# Phylogeny — Gubbins + IQ-TREE (or Mashtree for quick)










#----------------------------------------------------------------------------- Generate PDF report

python3 support_codes/make_report/wgs_nano_bact_report.py "${output}"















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


#--- install ncbi databases for fastANI (wgs)
# pip install ncbi-genome-download
# Grab only ref sequences:	ncbi-genome-download bacteria -s refseq -g "Escherichia coli" --refseq-categories reference,representative -F fasta -o refseq_ecoli_small
# Grab all E coli from ncbi:	ncbi-genome-download bacteria -s refseq -g "Escherichia coli" -F fasta -o refseq_ecoli


#--- source bashrc file everytime edited, to add path and activate
# source ~/.bashrc


#--- ncbi-amrfinderplus db
# db: https://ftp.ncbi.nlm.nih.gov/pathogen/Antimicrobial_resistance/AMRFinderPlus/database/




# ensure to update db



