#!/usr/bin/env python3
"""
simulate_reads.py - make the practice data for "From reads to variants".

What it does
------------
1. Reads the SARS-CoV-2 reference genome (MN908947.3, Wuhan-Hu-1).
2. Plants a handful of known variants (SNPs and two small indels) to make
   an imaginary "sample" genome. Most are famous mutations seen in real
   variants of concern, so they are fun to look up afterwards.
3. Simulates ~40x coverage of paired-end 150 bp Illumina-like reads from
   the sample genome: realistic-ish base qualities that fall off along
   the read, sequencing errors drawn from those qualities, and a few
   short DNA fragments that run into the sequencing adapter.
4. Mixes in ~3% of read pairs of random DNA. These stand in for the
   contaminating, non-viral DNA found in real samples (e.g. from the
   host cells), and will not map to the reference.
5. Writes:
     sample_R1.fastq.gz, sample_R2.fastq.gz   the reads
     truth.tsv                                 the planted variants

The variants in truth.tsv are written exactly as a VCF would describe
them (1-based position on the reference; indels include the base before
the event), so they can be compared directly with bcftools output.

Only the Python 3 standard library is needed. The random seed is fixed,
so running the script again gives identical files.

Usage
-----
    python3 simulate_reads.py reference.fasta [output_directory]

where reference.fasta is MN908947.3, e.g. from
    https://www.ebi.ac.uk/ena/browser/api/fasta/MN908947.3
"""

import gzip
import os
import random
import sys

SEED = 2026
N_PAIRS = 4000            # 4000 pairs x 2 x 150 bp / 29,903 bp ~ 40x
READ_LEN = 150
FRAG_MEAN, FRAG_SD = 320, 60
FRAG_MIN = 100            # fragments shorter than READ_LEN hit adapter
SHORT_FRAG_RATE = 0.02    # 2% of fragments are short ones
CONTAM_RATE = 0.03        # 3% of pairs are random "contaminant" DNA
ADAPTER = "AGATCGGAAGAGC"  # start of the Illumina TruSeq adapter
CHROM = "MN908947.3"

# (POS, REF, ALT, gene, effect, note) - VCF-style, on the reference
VARIANTS = [
    (241, "C", "T", "5'UTR", "non-coding", "B.1 lineage marker"),
    (3037, "C", "T", "ORF1ab", "nsp3 F106F", "synonymous; B.1"),
    (14408, "C", "T", "ORF1ab", "RdRp P323L", "B.1 lineage marker"),
    (21764, "ATACATG", "A", "S", "H69_V70del",
     "6 bp deletion; Alpha"),
    (22204, "T", "TGAGCCAGAA", "S", "ins214EPE",
     "9 bp insertion; Omicron BA.1"),
    (23063, "A", "T", "S", "N501Y", "Alpha, Beta, Gamma, Omicron"),
    (23403, "A", "G", "S", "D614G", "spread worldwide in 2020"),
    (23604, "C", "A", "S", "P681H", "Alpha, Omicron"),
    (27972, "C", "T", "ORF8", "Q27*", "premature stop codon; Alpha"),
    (28881, "G", "A", "N", "R203K", "B.1.1 (one of 3 adjacent changes)"),
]

COMPLEMENT = str.maketrans("ACGTN", "TGCAN")


def revcomp(seq):
    return seq.translate(COMPLEMENT)[::-1]


def read_fasta(path):
    with open(path) as handle:
        lines = [line.strip() for line in handle]
    seq = "".join(line for line in lines if not line.startswith(">"))
    return seq.upper()


def make_sample_genome(ref):
    """Apply VARIANTS to the reference, working from the end backwards
    so that indels do not shift the positions of earlier variants."""
    sample = ref
    for pos, r, a, *_ in sorted(VARIANTS, reverse=True):
        start = pos - 1
        found = sample[start:start + len(r)]
        if found != r:
            sys.exit(f"REF mismatch at {pos}: expected {r}, found {found}")
        sample = sample[:start] + a + sample[start + len(r):]
    return sample


def qualities(rng, length, read_number):
    """Phred scores that start high and fall off towards the 3' end.
    Read 2 is a little worse than read 1, as on a real Illumina run."""
    offset = rng.gauss(0, 1.5) - (1.5 if read_number == 2 else 0.0)
    bad_tail = rng.random() < 0.05   # ~5% of reads have a poor tail
    tail_start = rng.randint(100, 140)
    quals = []
    for i in range(length):
        q = 37.5 - 9.0 * (i / READ_LEN) ** 2 + offset + rng.gauss(0, 2.5)
        if bad_tail and i >= tail_start:
            q = rng.gauss(10, 4)
        quals.append(int(min(41, max(2, round(q)))))
    return quals


def sequence_read(rng, template, read_number):
    """Turn a template (fragment, maybe plus adapter) into a FASTQ read,
    adding errors according to the quality scores."""
    bases = list(template[:READ_LEN])
    quals = qualities(rng, READ_LEN, read_number)
    for i, q in enumerate(quals):
        if rng.random() < 10 ** (-q / 10):
            bases[i] = rng.choice([b for b in "ACGT" if b != bases[i]])
    return "".join(bases), "".join(chr(q + 33) for q in quals)


def random_tail(rng, n):
    return "".join(rng.choice("ACGT") for _ in range(n))


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    ref_path = sys.argv[1]
    out_dir = sys.argv[2] if len(sys.argv) > 2 else "."
    os.makedirs(out_dir, exist_ok=True)

    rng = random.Random(SEED)
    ref = read_fasta(ref_path)
    if len(ref) != 29903:
        sys.exit(f"Expected MN908947.3 (29,903 bp), got {len(ref)} bp")
    sample = make_sample_genome(ref)

    # truth table
    with open(os.path.join(out_dir, "truth.tsv"), "w") as out:
        out.write("CHROM\tPOS\tREF\tALT\tGENE\tEFFECT\tNOTE\n")
        for pos, r, a, gene, effect, note in VARIANTS:
            out.write(f"{CHROM}\t{pos}\t{r}\t{a}\t{gene}\t{effect}\t{note}\n")

    # gzip with mtime=0 so the files are byte-for-byte reproducible
    def gz_open(name):
        raw = open(os.path.join(out_dir, name), "wb")
        return raw, gzip.GzipFile(filename="", mode="wb", fileobj=raw,
                                  mtime=0, compresslevel=9)

    raw1, r1 = gz_open("sample_R1.fastq.gz")
    raw2, r2 = gz_open("sample_R2.fastq.gz")

    for n in range(1, N_PAIRS + 1):
        if rng.random() < SHORT_FRAG_RATE:
            frag_len = rng.randint(FRAG_MIN, READ_LEN - 10)
        else:
            frag_len = max(READ_LEN + 10, int(rng.gauss(FRAG_MEAN, FRAG_SD)))
        if rng.random() < CONTAM_RATE:
            frag = random_tail(rng, frag_len)
        else:
            start = rng.randint(0, len(sample) - frag_len)
            frag = sample[start:start + frag_len]
        if rng.random() < 0.5:          # fragments come from both strands
            frag = revcomp(frag)
        pad = READ_LEN + len(ADAPTER)   # enough to fill a read
        t1 = frag + ADAPTER + random_tail(rng, pad)
        t2 = revcomp(frag) + ADAPTER + random_tail(rng, pad)
        s1, q1 = sequence_read(rng, t1, 1)
        s2, q2 = sequence_read(rng, t2, 2)
        name = f"sample_{n:05d}"
        r1.write(f"@{name}/1\n{s1}\n+\n{q1}\n".encode())
        r2.write(f"@{name}/2\n{s2}\n+\n{q2}\n".encode())

    for handle in (r1, r2, raw1, raw2):
        handle.close()
    print(f"Wrote {N_PAIRS} read pairs and {len(VARIANTS)} variants "
          f"to {out_dir}")


if __name__ == "__main__":
    main()
