#!/bin/bash
set -euo pipefail

# Log file
LOG_FILE=/home/waccbip/Dorothy/T_Minister/metagenomics_script/metagenomics_workflow.log.txt

# Ensure log directory exists
LOG_DIR=$(dirname "$LOG_FILE")
mkdir -p "$LOG_DIR"
if [ ! -w "$LOG_DIR" ]; then
  echo "Error: Log directory $LOG_DIR is not writable." | tee -a "$LOG_FILE"
  exit 1
fi

# Source Conda and activate environment
echo "Sourcing Conda initialization..." | tee -a "$LOG_FILE"
source /home/waccbip/anaconda3/etc/profile.d/conda.sh || { echo "Error: Failed to source Conda" | tee -a "$LOG_FILE"; exit 1; }
echo "Activating Conda environment meta_env..." | tee -a "$LOG_FILE"
conda activate meta_env || { echo "Error: Failed to activate meta_env" | tee -a "$LOG_FILE"; exit 1; }
command -v fastqc >/dev/null 2>&1 || { echo "Error: fastqc not found in meta_env" | tee -a "$LOG_FILE"; exit 1; }
command -v fastp >/dev/null 2>&1 || { echo "Error: fastp not found in meta_env" | tee -a "$LOG_FILE"; exit 1; }

# Define samples and directories
SAMPLES=("E01")
DATA_DIR=/home/waccbip/Dorothy/T_Minister/data
TRIM_DIR=/home/waccbip/Dorothy/T_Minister/trimmed-Trimgalore
FASTQ_DIR=/home/waccbip/Dorothy/T_Minister/fastq-results
ASSEMBLY_DIR=/home/waccbip/Dorothy/T_Minister/assembly-megahit
QUAST_DIR=/home/waccbip/Dorothy/T_Minister/quast-results
# ... (other directories: TOP_CONTIGS_DIR, BLAST_DIR, etc.)

# Create and check directories
for dir in "$FASTQ_DIR" "$TRIM_DIR" "$ASSEMBLY_DIR" "$QUAST_DIR"; do
  mkdir -p "$dir"
  if [ ! -w "$dir" ]; then
    echo "Error: Directory $dir is not writable." | tee -a "$LOG_FILE"
    exit 1
  fi
done

# Verify input files exist
for sample in "${SAMPLES[@]}"; do
  if [ ! -f "$DATA_DIR/${sample}_1.fq.gz" ] || [ ! -f "$DATA_DIR/${sample}_2.fq.gz" ]; then
    echo "Error: Input files for $sample not found in $DATA_DIR" | tee -a "$LOG_FILE"
    ls -l "$DATA_DIR" | tee -a "$LOG_FILE"
    exit 1
  fi
done

# Create untrimmed directory for FastQC results
UNTRIMMED_DIR="$FASTQ_DIR/untrimmed"
echo "Creating untrimmed directory $UNTRIMMED_DIR..." | tee -a "$LOG_FILE"
if [ ! -d "$UNTRIMMED_DIR" ]; then
  mkdir -p "$UNTRIMMED_DIR"
  if [ $? -ne 0 ]; then
    echo "Error: Failed to create $UNTRIMMED_DIR" | tee -a "$LOG_FILE"
    exit 1
  fi
fi
if [ ! -w "$UNTRIMMED_DIR" ]; then
  echo "Error: Directory $UNTRIMMED_DIR is not writable" | tee -a "$LOG_FILE"
  exit 1
fi

# Quality check with FastQC on untrimmed FASTQ files
echo "Starting quality check with FastQC on untrimmed FASTQ files..." | tee -a "$LOG_FILE"
for sample in "${SAMPLES[@]}"; do
  in1="$DATA_DIR/${sample}_1.fq.gz"
  in2="$DATA_DIR/${sample}_2.fq.gz"
  report1="$UNTRIMMED_DIR/${sample}_1_fastqc.html"
  report2="$UNTRIMMED_DIR/${sample}_2_fastqc.html"

  if [ -f "$report1" ] && [ -f "$report2" ]; then
    echo "FastQC already completed for $sample, skipping..." | tee -a "$LOG_FILE"
    continue
  fi

  if [ ! -f "$in1" ] || [ ! -f "$in2" ]; then
    echo "Error: Input files $in1 and/or $in2 not found for $sample" | tee -a "$LOG_FILE"
    ls -l "$DATA_DIR" | tee -a "$LOG_FILE"
    continue
  fi

  echo "Running FastQC for $sample..." | tee -a "$LOG_FILE"
  fastqc "$in1" "$in2" -o "$UNTRIMMED_DIR" --threads 4 >> "$LOG_FILE" 2>&1
  if [ $? -eq 0 ]; then
    echo "FastQC completed successfully for $sample" | tee -a "$LOG_FILE"
  else
    echo "Error: FastQC failed for $sample, check logs" | tee -a "$LOG_FILE"
  fi
done
echo "FastQC on untrimmed FASTQ files completed." | tee -a "$LOG_FILE"

# Quality control with fastp (trimming)
echo "Starting quality control with fastp..." | tee -a "$LOG_FILE"
for sample in "${SAMPLES[@]}"; do
  in1="$DATA_DIR/${sample}_1.fq.gz"
  in2="$DATA_DIR/${sample}_2.fq.gz"
  out1="$FASTQ_DIR/${sample}_trimmed_1.fq.gz"
  out2="$FASTQ_DIR/${sample}_trimmed_2.fq.gz"
  report="$FASTQ_DIR/${sample}_fastp.html"
  json_report="$FASTQ_DIR/${sample}_fastp.json"

  if [ -f "$out1" ] && [ -f "$out2" ] && [ -f "$report" ]; then
    echo "fastp already completed for $sample, skipping..." | tee -a "$LOG_FILE"
    continue
  fi

  if [ ! -f "$in1" ] || [ ! -f "$in2" ]; then
    echo "Error: Input files $in1 and/or $in2 not found for $sample" | tee -a "$LOG_FILE"
    ls -l "$DATA_DIR" | tee -a "$LOG_FILE"
    continue
  fi

  echo "Running fastp for $sample..." | tee -a "$LOG_FILE"
  fastp --in1 "$in1" --in2 "$in2" \
        --out1 "$out1" --out2 "$out2" \
        --html "$report" --json "$json_report" \
        --thread 4 \
        --cut_front --cut_tail --qualified_quality_phred 20 >> "$LOG_FILE" 2>&1
  if [ $? -eq 0 ]; then
    echo "fastp completed successfully for $sample" | tee -a "$LOG_FILE"
  else
    echo "Error: fastp failed for $sample, check logs" | tee -a "$LOG_FILE"
  fi
done
echo "Quality control with fastp completed." | tee -a "$LOG_FILE"
