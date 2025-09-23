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


#--- [37s] QC plot before - nanoplot (plot read length/quality distributions)
echo ""
echo "1 Running NanoPlot..."
time NanoPlot --fastq "$1" -o "${output}/1_plot_FASTQ_out"


#--- [1m4s] QC filter - nanofilt (filter by Q#, length)
echo ""
echo "2 Running NanoFilt..."
time zcat "$1" | NanoFilt -q 10 -l 1000 > "${output}/2_reads_filtered.fastq"


#--- [1m10s] QC plot after - nanoplot (plot read length/quality distributions)
echo ""
echo "3 Running NanoPlot on Nanofilt filtered data..."
time NanoPlot --fastq "${output}/2_reads_filtered.fastq" -o "${output}/3_plot_FASTQ_out"




################################### INDICATOR IF PASS, CONTINUE. ELSE, ERROR MESSAGE & STOP #################################




conda deactivate
#----------------------------------------------------------------------------- conda env 2 (51m)
conda activate flye

#--- [51m] Assembly — Flye (ONT) [alternative: Raven - lightweight, less accurate]
echo ""
echo "4 Running Flye for DNA assembly..."
time flye --nano-raw "${output}/2_reads_filtered.fastq" --genome-size 5m --plasmids --out-dir "${output}/4_genomeassembly_out" --threads 8



conda deactivate
#----------------------------------------------------------------------------- conda env 3 (0.5m)
conda activate bandage

echo ""
echo "5 Running Bandage for node graph generation..."
time Bandage image "${output}/4_genomeassembly_out/assembly_graph.gfa" "${output}/5_bandage_nodegraph.png"



conda deactivate
#----------------------------------------------------------------------------- conda env 4
conda activate minimap2_samtools_racon

#--- [1m13s] Map reads to assembly (fastq to fasta) - minimap2, samtools	(racon runs minimap2 internally)
echo ""
echo "6 Running minimap2 to generate SAM file..."
mkdir -p "${output}/6_genome_mapping_out"
time minimap2 -x map-ont -t 8 -a "${output}/4_genomeassembly_out/assembly.fasta" "${output}/2_reads_filtered.fastq" > "${output}/6_genome_mapping_out/6_genomemap_aln.sam"

echo "7 Running samtools stats to build statistics for genome alignment SAM file..."
time samtools stats "${output}/6_genome_mapping_out/6_genomemap_aln.sam" > "${output}/7_genomemap_aln.stats"


#--- Polish 1 - racon (lightweight)
echo ""
echo "8 Running racon to polish..."
mkdir -p "${output}/8_genome_polish_out"
time racon -t 8 "${output}/2_reads_filtered.fastq" "${output}/6_genome_mapping_out/6_genomemap_aln.sam" "${output}/4_genomeassembly_out/assembly.fasta" > "${output}/8_genome_polish_out/8_assembly_polished.fasta"


#--- Re-map reads to assembly - minimap2, samtools
echo ""
echo "9 Running second minimap2 to generate SAM file..."
mkdir -p "${output}/9_genome_mapping_out"
time minimap2 -x map-ont -t 8 -a "${output}/8_genome_polish_out/8_assembly_polished.fasta" "${output}/2_reads_filtered.fastq" > "${output}/9_genome_mapping_out/9_genomemap_aln.sam"

echo "10 Running samtools stats to build statistics for genome alignment SAM file..."
time samtools stats "${output}/9_genome_mapping_out/9_genomemap_aln.sam" > "${output}/10_genomemap_aln.stats"


#--- Polish 2 - racon (lightweight)
echo ""
echo "11 Running second racon to polish..."
mkdir -p "${output}/11_genome_polish_out"
time racon -t 8 "${output}/2_reads_filtered.fastq" "${output}/9_genome_mapping_out/9_genomemap_aln.sam" "${output}/8_genome_polish_out/8_assembly_polished.fasta" > "${output}/11_genome_polish_out/11_assembly_polished.fasta"



conda deactivate
#----------------------------------------------------------------------------- conda env 5
conda activate medaka

#--- Extract sequencer model
modelformedaka="${2:-r1041_e82_400bps_sup_v5.0.0}"
echo ""
echo "model for medaka: $modelformedaka"
#--- Polish 3 - Medaka (accurate)
echo "12 Running medaka to polish sequences..."
mkdir -p "${output}/12_finalpolish_out"
time medaka_consensus -i "${output}/2_reads_filtered.fastq" -d "${output}/11_genome_polish_out/11_assembly_polished.fasta" -o "${output}/12_finalpolish_out" -t 8 -m "$modelformedaka"



conda deactivate
#----------------------------------------------------------------------------- conda env 6
conda activate seqkit

echo "13 Building a QC stats using seqkit..."
seqkit stats "${output}/12_finalpolish_out/consensus.fasta" > "${output}/13_polishedgenome.stats"



conda deactivate
#----------------------------------------------------------------------------- conda env 7
conda activate minimap2_samtools_racon

#--- Re-map reads to assembly - minimap2, samtools
echo ""
echo "14 Running third minimap2 and samtools to generate BAM file..."
mkdir -p "${output}/14_genome_mapping_out"
time minimap2 -x map-ont -t 8 -a "${output}/14_genome_mapping_out/consensus.fasta" "${output}/2_reads_filtered.fastq" | samtools sort -o "${output}/14_genome_mapping_out/14_genomemap_aln.bam"
time samtools index "${output}/14_genome_mapping_out/14_genomemap_aln.bam"

echo "15 Running samtools stats to build statistics for genome alignment SAM file..."
time samtools stats "${output}/14_genome_mapping_out/14_genomemap_aln.bam" > "${output}/11_minimap2_samtools/11_genomemap_aln.stats"

echo "16 Indexing polished reference genome (FASTA)..."
time samtools faidx "${output}/12_finalpolish_out/consensus.fasta"


conda deactivate
#----------------------------------------------------------------------------- docker container 8

### this part - since the reference genome is FASTA file of the same individual as the FASTQ file, the variants reflect sequencing errors.

echo ""
echo "16 Running clair3 for variant calling: SNPs (~99.7%) and INDELS (80.6% and above)..."
mkdir -p "${output}/16_varsnpindels_out"
HOST_BASE="$(pwd)/.."
MOUNT_POINT="/data"
INPUT_DIR="${MOUNT_POINT}/wgs_nano_bact/${output}/14_genome_mapping_out"
OUTPUT_DIR="${MOUNT_POINT}/wgs_nano_bact/${output}"
THREADS="8"
MODEL_NAME="r1041_e82_400bps_sup_v500"
time sudo docker run --rm -it --user "$(id -u)":"$(id -g)" -v "${HOST_BASE}:${MOUNT_POINT}" hkubal/clair3:latest /opt/bin/run_clair3.sh --bam_fn="${OUTPUT_DIR}/14_genome_mapping_out/14_genomemap_aln.bam" --ref_fn="${OUTPUT_DIR}/12_finalpolish_out/consensus.fasta" --threads="${THREADS}" --platform="ont" --model_path="/opt/models/r1041_e82_400bps_sup_v500" --output="${OUTPUT_DIR}/16_varsnpindels_out" --include_all_ctgs --haploid_precise --no_phasing_for_fa --disable_c_impl --sample_name=SAMPLE



conda deactivate
#----------------------------------------------------------------------------- conda env 9
conda activate sniffles

echo ""
echo "17 Runnning sniffles for variant calling: structural variants..."
sniffles -i "${output}/10_minimap2/10_samtools.aln.sorted.r2.bam" -v "../17_structural_variants.vcf"



conda deactivate
#----------------------------------------------------------------------------- conda env 10
conda activate quast

#--- QC Assembly #contigs, N50 etc.
echo ""
echo "18 Running quast to QC assembly fasta sequences..."
quast.py "${output}/12_finalpolish_out/consensus.fasta" -o "${output}/18_assemblystats_out" -t 8



conda deactivate
#----------------------------------------------------------------------------- conda env 11
conda activate busco571

#--- QC Assembly Completeness
echo ""
echo "19 Running BUSCO 5.7.1 to QC sequence completeness..."
busco -i "${output}/12_finalpolish_out/consensus.fasta" -o "${output}/19_buscoreport_out" -l bacteria_odb10 -m genome -c 8



conda deactivate
#----------------------------------------------------------------------------- conda env 12
conda activate checkm2

# CheckM to test for contamination (large DB ~40GB); checkm2 (DB ~1.74GB)
# checkm2 database --download --path .

echo ""
echo "20 Running checkm2 to test for contamination..."
checkm2 predict --genome-path "${output}/12_finalpolish_out/consensus.fasta" --output-directory "${output}/14_contamination_out" --threads 8 --database_path "${output}/../../../db/checkm2_db/CheckM2_database/uniref100.KO.1.dmnd"



conda deactivate
#----------------------------------------------------------------------------- conda env 13
conda activate amrfinder

#--- AMR search
echo ""
echo "21-1 Running NCBI-amrfinderplus v3.10.24"
mkdir -p "${output}/21_AMR_out"
amrfinder -n "${output}/12_finalpolish_out/consensus.fasta" -o "${output}/21_AMR_out/21_amrfinder.txt"



conda deactivate
#----------------------------------------------------------------------------- conda env 14
conda activate abricate

echo ""
echo "21-2 Running abricate for vfdb, card, ncbi, plasmidfinder, argannot, resfinder, megares, ecoli_vf and ecoh"
mkdir -p "${output}/21_AMR_out/abricate_out"
abricate_dir="${output}/21_AMR_out/abricate_out"
input_file="${output}/12_finalpolish_out/consensus.fasta"
#--- Anti Bacterial Resistance search
abricate "${input_file}" > "${abricate_dir}/ncbi_out.tab"		# [default db: ncbi]
abricate --db vfdb "${input_file}" > "${abricate_dir}/vfdb_out.tab"
abricate --db card "${input_file}" > "${abricate_dir}/card_out.tab"
abricate --db plasmidfinder "${input_file}" > "${abricate_dir}/plasmidfinder_out.tab"
abricate --db argannot "${input_file}" > "${abricate_dir}/argannot_out.tab"
abricate --db resfinder "${input_file}" > "${abricate_dir}/resfinder_out.tab"
abricate --db megares "${input_file}" > "${abricate_dir}/megares_out.tab"
abricate --db ecoli_vf "${input_file}" > "${abricate_dir}/ecoli_vf_out.tab"
abricate --db ecoh "${input_file}" > "${abricate_dir}/ecoh_out.tab"
abricate --summary "${abricate_dir}/ncbi_out.tab" "${abricate_dir}/vfdb_out.tab" "${abricate_dir}/card_out.tab" "${abricate_dir}/plasmidfinder_out.tab" "${abricate_dir}/argannot_out.tab" "${abricate_dir}/resfinder_out.tab" ${abricate_dir}/megares_out.tab" "${abricate_dir}/ecoli_vf_out.tab" "${abricate_dir}/ecoh_out.tab"



conda deactivate
#----------------------------------------------------------------------------- conda env 15
conda activate fastani

#--- Species ID (FASTA)
# fastANI: assembly-based to confirm species by Average Nucleotide Identity (>=95% ANI ~ same species)
echo ""
echo "22 Running fastANI..."
fastANI --query "${output}/12_finalpolish_out/consensus.fasta" --refList ../../../db/ncbi/refseq_all.txt --threads 8 --output "${output}/22_speciesID.tsv"



conda deactivate
#----------------------------------------------------------------------------- conda env 16
conda activate prodigal

echo ""
echo "23 Running prodigal to annotate proteins with prodigal..."
mkdir -p "${output}/23_proteinseq_out"
prodigal_dir="${output}/23_proteinseq_out"
prodigal -i "${output}/12_finalpolish_out/consensus.fasta" -a "${prodigal_dir}/proteins.faa" -d "${prodigal_dir}/cds.fna" -o genes.gff



conda deactivate
#----------------------------------------------------------------------------- conda env 17
conda activate eggnog_mapper

echo ""
echo "24 Running eggnog-mapper for functional genes/pathway..."











# Strain typing/serotype — mlst, Kaptive, SISTR, ECTyper

# Plasmids/MGEs — MOB-suite, PlasmidFinder, ISEScan

# Prophage/CRISPR — PhiSpy, IslandViewer, CRISPRCasFinder

# Variants — minimap2 + Clair3 (SNP/indel), Sniffles2 (SV)

# Pan-genome/orthologs — Panaroo, PPanGGOLiN, OrthoFinder

# Pathways — eggNOG-mapper, KofamScan

# Phylogeny — Gubbins + IQ-TREE (or Mashtree for quick)



conda deactivate
#----------------------------------------------------------------------------- docker container 14
### might be deleted - status unconfirmed


echo ""
echo "21 Running Bakta for gene annotation..."
HOST_BASE="$(pwd)/.."           # mounts Bioinformatics/
MOUNT_POINT="/data"

CONSENSUS="${MOUNT_POINT}/wgs_nano_bact/${output}/12_finalpolish_out/consensus.fasta"
BAKTA_OUT="${MOUNT_POINT}/wgs_nano_bact/${output}/16_geneannotation_out"
BAKTA_DB="${MOUNT_POINT}/db/bakta_db_light"

sudo docker run --rm --user "$(id -u)":"$(id -g)" -v "${HOST_BASE}:${MOUNT_POINT}" oschwengers/bakta --output "${BAKTA_OUT}" --db "${BAKTA_DB}" --force "${CONSENSUS}"	# id -u/-g means set to user/group, not the root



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



#--- eggnog-mapper
db: http://eggnog5.embl.de/download/eggnog_5.0/per_tax_level/2/



# ensure to update db



