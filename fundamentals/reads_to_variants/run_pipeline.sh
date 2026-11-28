#!/usr/bin/env bash
#
# run_pipeline.sh - from paired-end reads to a table of variants
#
# Usage:   ./run_pipeline.sh [SAMPLE]
#     or:  bash run_pipeline.sh [SAMPLE]
#
# It expects these files in the current directory:
#   reference.fasta        the reference genome
#   SAMPLE_R1.fastq.gz     read 1 of each pair
#   SAMPLE_R2.fastq.gz     read 2 of each pair
#   truth.tsv              (optional) the variants we expect to find
#
# SAMPLE defaults to "sample". Everything is written to results_SAMPLE/
#
# Run it inside the conda environment from environment.yml:
#   conda activate reads2variants

# Stop at the first error (-e), treat unset variables as errors (-u),
# and count a pipe as failed if any command in it fails (pipefail).
set -euo pipefail

# ---- Settings ------------------------------------------------------
SAMPLE="${1:-sample}"   # first argument, or "sample" if none given
REF="reference.fasta"
R1="${SAMPLE}_R1.fastq.gz"
R2="${SAMPLE}_R2.fastq.gz"
OUT="results_${SAMPLE}"
THREADS=2

mkdir -p "$OUT"
echo "Sample: $SAMPLE (results will be in $OUT/)"

# ---- 1. Read QC and trimming ---------------------------------------
echo "1. Checking and trimming reads"
seqkit stats --quiet -a "$R1" "$R2" > "$OUT/read_stats.tsv"
fastp -i "$R1" -I "$R2" \
  -o "$OUT/trimmed_R1.fastq.gz" -O "$OUT/trimmed_R2.fastq.gz" \
  --html "$OUT/fastp.html" --json "$OUT/fastp.json" \
  2> "$OUT/fastp.log"

# ---- 2. Index the reference (only if it is not indexed yet) --------
echo "2. Indexing the reference"
if [ ! -f "$REF.bwt" ]; then
  bwa index "$REF" 2> "$OUT/bwa_index.log"
fi
samtools faidx "$REF"

# ---- 3. Map the reads, then sort and index the alignments ----------
echo "3. Mapping reads"
bwa mem -t "$THREADS" -R "@RG\tID:${SAMPLE}\tSM:${SAMPLE}" \
  "$REF" "$OUT/trimmed_R1.fastq.gz" "$OUT/trimmed_R2.fastq.gz" \
  2> "$OUT/bwa_mem.log" \
  | samtools sort -o "$OUT/$SAMPLE.bam" -
samtools index "$OUT/$SAMPLE.bam"

# ---- 4. Mapping statistics -----------------------------------------
echo "4. Summarising the mapping"
samtools flagstat "$OUT/$SAMPLE.bam" > "$OUT/flagstat.txt"
samtools coverage "$OUT/$SAMPLE.bam" > "$OUT/coverage.tsv"

# ---- 5. Call variants (a virus is haploid, so --ploidy 1) ----------
# bcftools norm writes indels in their standard, left-aligned form
echo "5. Calling variants"
bcftools mpileup -f "$REF" -a AD,DP "$OUT/$SAMPLE.bam" \
  2> "$OUT/mpileup.log" \
  | bcftools call --ploidy 1 -mv \
  | bcftools norm -f "$REF" -Oz -o "$OUT/$SAMPLE.vcf.gz" \
  2> "$OUT/norm.log"
bcftools index -t "$OUT/$SAMPLE.vcf.gz"

# ---- 6. A readable table of the variants ---------------------------
echo "6. Making a table of variants"
bcftools query -H -f '%POS\t%REF\t%ALT\t%QUAL\t[%DP]\t[%AD]\n' \
  "$OUT/$SAMPLE.vcf.gz" > "$OUT/variants.tsv"

# ---- 7. Compare with the truth set, if we have one -----------------
if [ -f truth.tsv ]; then
  echo "7. Comparing calls with truth.tsv"
  # one POS:REF:ALT label per variant, sorted so comm can compare
  tail -n +2 truth.tsv | cut -f 2-4 | tr '\t' ':' | sort \
    > "$OUT/truth.txt"
  bcftools query -f '%POS:%REF:%ALT\n' "$OUT/$SAMPLE.vcf.gz" | sort \
    > "$OUT/calls.txt"
  # comm -12: in both files; -23: only in truth; -13: only in calls
  comm -12 "$OUT/truth.txt" "$OUT/calls.txt" > "$OUT/found.txt"
  comm -23 "$OUT/truth.txt" "$OUT/calls.txt" > "$OUT/missed.txt"
  comm -13 "$OUT/truth.txt" "$OUT/calls.txt" > "$OUT/false_pos.txt"
fi

# ---- Summary -------------------------------------------------------
# count lines with wc -l; tr -d ' ' removes the padding macOS adds
count() { wc -l < "$1" | tr -d ' '; }
bcftools view -H "$OUT/$SAMPLE.vcf.gz" > "$OUT/records.txt"

echo
echo "Summary for $SAMPLE"
grep "primary mapped" "$OUT/flagstat.txt"
echo "Mean depth:      $(tail -n 1 "$OUT/coverage.tsv" | cut -f 7)"
echo "Variants called: $(count "$OUT/records.txt")"
if [ -f truth.tsv ]; then
  echo "Planted variants found:  $(count "$OUT/found.txt")"
  echo "Planted variants missed: $(count "$OUT/missed.txt")"
  echo "False positives:         $(count "$OUT/false_pos.txt")"
fi
echo "Variant table: $OUT/variants.tsv"
