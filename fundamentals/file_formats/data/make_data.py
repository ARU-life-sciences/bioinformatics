#!/usr/bin/env python3
"""
Make the small example files for the "Biological file formats"
tutorial (fundamentals/file_formats/file_formats.typ).

Everything is built from the SARS-CoV-2 reference genome MN908947.3
(isolate Wuhan-Hu-1), so the files all agree with one another:

  reference.fasta  the reference genome (one record, 29,903 bp)
  genes.fasta      coding sequences of nine genes (multi-record)
  genes.gff3       gene annotation, 1-based (from the GenBank record)
  genes.bed        the same genes, 0-based half-open
  reads.fastq      simulated single-end Illumina-style reads
  aligned.sam      the "true" alignments of those reads
  aligned.bam      binary version of aligned.sam (needs samtools)
  variants.vcf     the variants carried by the simulated sample

The reads come from a made-up sample that carries a few mutations in
the nucleocapsid (N) gene. They are mutations seen in the Omicron
BA.1 lineage (N:P13L, N:E31-S33 deletion, N:R203K, N:G204R), plus one
extra low-coverage SNP in ORF8 that a variant caller would flag as
low quality. Reads are simulated, NOT produced by a real sequencer or
aligner: we know where each read came from, so we can write its
"perfect" alignment and keep everything small and consistent.

Usage (from inside the data/ directory):
    python3 make_data.py

Needs Python 3.8+ and internet access (to download MN908947.3 and the
PhiX genome from ENA). If samtools is on your PATH, aligned.bam is
also written. The random seed is fixed, so re-running gives the same
files.
"""

import math
import random
import shutil
import subprocess
import urllib.request

ENA = "https://www.ebi.ac.uk/ena/browser/api/fasta/"
CHROM = "MN908947.3"
DESC = ("Severe acute respiratory syndrome coronavirus 2 "
        "isolate Wuhan-Hu-1, complete genome")
SAMPLE = "sample1"
SEED = 2026

# Gene annotation, copied from the GenBank record MN908947.3
# (1-based, inclusive coordinates; all genes are on the + strand).
# orf1ab's CDS has two parts because of a -1 ribosomal frameshift.
GENES = [
    ("orf1ab", 266, 21555, "orf1ab polyprotein",
     [(266, 13468), (13468, 21555)]),
    ("S", 21563, 25384, "surface glycoprotein", None),
    ("ORF3a", 25393, 26220, "ORF3a protein", None),
    ("E", 26245, 26472, "envelope protein", None),
    ("M", 26523, 27191, "membrane glycoprotein", None),
    ("ORF6", 27202, 27387, "ORF6 protein", None),
    ("ORF7a", 27394, 27759, "ORF7a protein", None),
    ("ORF8", 27894, 28259, "ORF8 protein", None),
    ("N", 28274, 29533, "nucleocapsid phosphoprotein", None),
    ("ORF10", 29558, 29674, "ORF10 protein", None),
]
UTR5 = (1, 265)
UTR3 = (29675, 29903)

# Region the simulated reads come from (reference coordinates).
READ_REGION = (28200, 29000)
N_READS = 60          # mapped reads
READ_LEN = 100
ADAPTER = "AGATCGGAAGAGC"   # start of the Illumina TruSeq adapter

CODON = {}
_b = "TCAG"
_aa = ("FFLLSSSSYY**CC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRR"
       "VVVVAAAADDEEGGGG")
for _i, _c in enumerate(a + b + c for a in _b for b in _b for c in _b):
    CODON[_c] = _aa[_i]


def fetch_fasta(acc):
    """Download a single-record FASTA from ENA; return the sequence."""
    with urllib.request.urlopen(ENA + acc) as handle:
        text = handle.read().decode()
    lines = text.strip().splitlines()
    return "".join(lines[1:]).upper()


def wrap(seq, width=60):
    return "\n".join(seq[i:i + width] for i in range(0, len(seq), width))


def revcomp(seq):
    return seq[::-1].translate(str.maketrans("ACGTN", "TGCAN"))


def translate(seq):
    return "".join(CODON.get(seq[i:i + 3], "X")
                   for i in range(0, len(seq) - 2, 3))


def sub(ref, start, end):
    """1-based inclusive slice of the reference."""
    return ref[start - 1:end]


def write_reference(ref):
    with open("reference.fasta", "w") as out:
        out.write(f">{CHROM} {DESC}\n{wrap(ref)}\n")


def check_genes(ref):
    """Every CDS should start with ATG, end in a stop, no early stops."""
    for name, start, end, _, parts in GENES:
        if parts:
            cds = "".join(sub(ref, s, e) for s, e in parts)
        else:
            cds = sub(ref, start, end)
        prot = translate(cds)
        assert len(cds) % 3 == 0, name
        assert cds.startswith("ATG"), name
        assert prot.endswith("*") and "*" not in prot[:-1], name


def write_genes_fasta(ref):
    with open("genes.fasta", "w") as out:
        for name, start, end, product, parts in GENES:
            if parts:      # orf1ab is 21 kb - leave it out
                continue
            out.write(f">{name} {CHROM}:{start}-{end} {product}\n")
            out.write(wrap(sub(ref, start, end)) + "\n")


def write_gff3(ref):
    rows = [("region", 1, len(ref), ".",
             f"ID={CHROM};Name=Wuhan-Hu-1;genome=genomic")]
    rows.append(("five_prime_UTR", UTR5[0], UTR5[1], ".",
                 "ID=utr5;Name=5'UTR"))
    for name, start, end, product, parts in GENES:
        rows.append(("gene", start, end, ".",
                     f"ID=gene-{name};Name={name};"
                     "gene_biotype=protein_coding"))
        for s, e in (parts or [(start, end)]):
            attr = (f"ID=cds-{name};Parent=gene-{name};Name={name};"
                    f"product={product}")
            if parts:
                attr += ";Note=-1 ribosomal frameshift at 13468"
            rows.append(("CDS", s, e, "0", attr))
    rows.append(("three_prime_UTR", UTR3[0], UTR3[1], ".",
                 "ID=utr3;Name=3'UTR"))
    with open("genes.gff3", "w") as out:
        out.write("##gff-version 3\n")
        out.write(f"##sequence-region {CHROM} 1 {len(ref)}\n")
        for ftype, s, e, phase, attr in rows:
            out.write("\t".join([CHROM, "GenBank", ftype, str(s),
                                 str(e), ".", "+", phase, attr]) + "\n")


def write_bed():
    # BED is 0-based, half-open: start = GFF start - 1, end unchanged
    with open("genes.bed", "w") as out:
        for name, start, end, _, _ in GENES:
            out.write(f"{CHROM}\t{start - 1}\t{end}\t{name}\t0\t+\n")


def left_align_deletion(ref, start, end):
    """Shift a deletion of ref[start..end] (1-based) as far left as
    possible, as variant normalisation tools do."""
    while start > 1 and ref[start - 2] == ref[end - 1]:
        start -= 1
        end -= 1
    return start, end


def make_sample(ref, snps, deletion):
    """Return the sample's sequence and, for each sample base, the
    reference position (1-based) it lines up with."""
    seq = list(ref)
    for pos, r, a in snps:
        assert ref[pos - 1] == r, (pos, r)
        seq[pos - 1] = a
    d_start, d_end = deletion
    keep = [i for i in range(len(ref))
            if not d_start - 1 <= i <= d_end - 1]
    return [seq[i] for i in keep], [i + 1 for i in keep]


def quality_profile(rng, length):
    """Illumina-like qualities: high at first, falling off at the
    3' end of the read, with a little noise."""
    quals = []
    for i in range(length):
        q = 38 - 0.0011 * i * i + rng.randint(-4, 2)
        if i < 4:
            q -= 3
        if rng.random() < 0.01:
            q = rng.randint(8, 15)       # an occasional poor base
        quals.append(int(max(2, min(41, round(q)))))
    return quals


def add_errors(rng, seq, quals):
    """Introduce substitutions with probability 10^(-Q/10)."""
    seq = list(seq)
    for i, q in enumerate(quals):
        if seq[i] != "N" and rng.random() < 10 ** (-q / 10):
            seq[i] = rng.choice([b for b in "ACGT" if b != seq[i]])
    return "".join(seq)


def phred(quals):
    return "".join(chr(q + 33) for q in quals)


def main():
    rng = random.Random(SEED)
    ref = fetch_fasta(CHROM)
    phix = fetch_fasta("J02482.1")
    assert len(ref) == 29903

    write_reference(ref)
    check_genes(ref)
    write_genes_fasta(ref)
    write_gff3(ref)
    write_bed()

    # --- the mutations carried by our made-up sample ---------------
    n_start = 28274
    snps = [(28311, "C", "T"),      # N codon 13: CCA -> CTA (P13L)
            (28881, "G", "A"),      # N codon 203: AGG -> AAA (R203K)
            (28882, "G", "A"),
            (28883, "G", "C")]      # N codon 204: GGA -> CGA (G204R)
    # deletion of N codons 31-33 (E31, R32, S33)
    deletion = left_align_deletion(ref, n_start + 90, n_start + 98)

    # read placement first, so we can find a low-coverage position
    sample_len = len(ref) - (deletion[1] - deletion[0] + 1)
    _, s2r = make_sample(ref, [], deletion)
    r2s = {r: i for i, r in enumerate(s2r)}
    lo = r2s[READ_REGION[0]]
    hi = r2s[READ_REGION[1]]
    reads = []
    for k in range(N_READS):
        length = READ_LEN
        if rng.random() < 0.15:                  # quality-trimmed
            length = rng.randint(60, READ_LEN - 1)
        start = rng.randint(lo, hi - length)
        strand = "-" if rng.random() < 0.5 else "+"
        reads.append([start, length, strand])
    reads[7][2] = "+"        # read 8 will carry adapter read-through
    reads[7][1] = READ_LEN

    cover = [0] * sample_len
    for start, length, _ in reads:
        for i in range(start, start + length):
            cover[i] += 1
    # an extra SNP in ORF8 where only two reads overlap
    low = None
    for r in range(READ_REGION[0] + 5, 28259):
        if cover[r2s[r]] == 2 and ref[r - 1] in "CG":
            low = r
            break
    assert low is not None
    snps.append((low, ref[low - 1], "T" if ref[low - 1] == "C" else "A"))
    snps.sort()
    sample, s2r = make_sample(ref, snps, deletion)

    # check the amino-acid changes are the ones we claim
    nref = sub(ref, n_start, 29533)
    nalt = "".join(b for b, r in zip(sample, s2r)
                   if n_start <= r <= 29533)
    pref, palt = translate(nref), translate(nalt)
    assert pref[12] == "P" and palt[12] == "L"
    assert pref[30:33] == "ERS" and len(palt) == len(pref) - 3
    assert pref[202:204] == "RG" and palt[199:201] == "KR"

    # --- simulate reads ---------------------------------------------
    fastq, sam = [], []
    for k, (start, length, strand) in enumerate(reads):
        name = f"read_{k + 1:03d}"
        frag = "".join(sample[start:start + length])
        quals = quality_profile(rng, length)
        clip = 0
        if k == 7:                   # adapter read-through
            clip = 12
            frag = frag[:length - clip] + ADAPTER[:clip]
        if k == 2:                   # a quality line starting with @
            quals[0] = 31
        read = frag if strand == "+" else revcomp(frag)
        if k == 20:                  # two bases the sequencer missed
            read = read[:40] + "NN" + read[42:]
            quals[40] = quals[41] = 2
        if k != 7:
            read = add_errors(rng, read, quals)
        fastq.append(f"@{name}\n{read}\n+\n{phred(quals)}\n")

        # SAM stores the forward-strand version of every read
        seq = read if strand == "+" else revcomp(read)
        qual = quals if strand == "+" else quals[::-1]
        aligned = length - clip
        rpos = [s2r[i] for i in range(start, start + aligned)]
        cigar, run, nm = [], 1, 0
        for a, b in zip(rpos, rpos[1:]):
            if b == a + 1:
                run += 1
            else:
                cigar += [f"{run}M", f"{b - a - 1}D"]
                nm += b - a - 1
                run = 1
        cigar.append(f"{run}M")
        if clip:
            cigar.append(f"{clip}S")
        nm += sum(1 for base, p in zip(seq, rpos)
                  if base != ref[p - 1])
        flag = 0 if strand == "+" else 16
        sam.append((rpos[0], name, [
            name, str(flag), CHROM, str(rpos[0]), "60", "".join(cigar),
            "*", "0", "0", seq, phred(qual), f"NM:i:{nm}",
            f"RG:Z:{SAMPLE}"]))

    # two reads from the PhiX control that do not map to SARS-CoV-2
    for j in range(2):
        k = N_READS + j
        name = f"read_{k + 1:03d}"
        s = rng.randint(0, len(phix) - READ_LEN)
        read = phix[s:s + READ_LEN]
        quals = quality_profile(rng, READ_LEN)
        read = add_errors(rng, read, quals)
        fastq.append(f"@{name}\n{read}\n+\n{phred(quals)}\n")
        sam.append((10 ** 9, name, [
            name, "4", "*", "0", "0", "*", "*", "0", "0", read,
            phred(quals), f"RG:Z:{SAMPLE}"]))

    with open("reads.fastq", "w") as out:
        out.write("".join(fastq))

    sam.sort(key=lambda x: (x[0], x[1]))
    with open("aligned.sam", "w") as out:
        out.write("@HD\tVN:1.6\tSO:coordinate\n")
        out.write(f"@SQ\tSN:{CHROM}\tLN:{len(ref)}\n")
        out.write(f"@RG\tID:{SAMPLE}\tSM:{SAMPLE}\tPL:ILLUMINA\n")
        out.write("@PG\tID:make_data\tPN:make_data.py\tVN:1.0\t"
                  "CL:python3 make_data.py\n")
        for _, _, fields in sam:
            out.write("\t".join(fields) + "\n")

    write_vcf(ref, sam, snps, deletion)

    if shutil.which("samtools"):
        subprocess.run(["samtools", "view", "--no-PG", "-b", "-o",
                        "aligned.bam", "aligned.sam"], check=True)
    else:
        print("samtools not found: aligned.bam not written")


def pileup(ref, sam):
    """For each reference position, the read bases (and qualities)
    aligned to it, plus which reads have a deletion after it."""
    bases, dels = {}, {}
    for _, _, f in sam:
        if f[1] == "4":
            continue
        pos, seq, qual = int(f[3]), f[9], f[10]
        i = 0
        num = ""
        for ch in f[5]:
            if ch.isdigit():
                num += ch
                continue
            n = int(num)
            num = ""
            if ch == "M":
                for _ in range(n):
                    bases.setdefault(pos, []).append(
                        (seq[i], ord(qual[i]) - 33))
                    pos += 1
                    i += 1
            elif ch == "D":
                dels.setdefault(pos - 1, []).append(n)
                pos += n
            elif ch == "S":
                i += n
    return bases, dels


def site_qual(n_alt, alt_q, n_ref, ref_q, prior=1e-3):
    """A simple haploid model: -10 log10 P(no variant | reads)."""
    def lik(match_q, mismatch_q):
        p = 1.0
        for q in match_q:
            p *= 1 - 10 ** (-q / 10)
        for q in mismatch_q:
            p *= 10 ** (-q / 10) / 3
        return p
    p_ref = lik(ref_q, alt_q) * (1 - prior)
    p_alt = lik(alt_q, ref_q) * prior
    post = p_ref / (p_ref + p_alt)
    return min(225.0, round(-10 * math.log10(max(post, 1e-300)), 1))


def write_vcf(ref, sam, snps, deletion):
    bases, dels = pileup(ref, sam)
    records = []
    for pos, r, a in snps:
        here = bases.get(pos, [])
        alt_q = [q for b, q in here if b == a]
        ref_q = [q for b, q in here if b == r]
        records.append((pos, r, a, len(here), len(ref_q), alt_q,
                        ref_q, "snp"))
    d_start, d_end = deletion
    anchor = d_start - 1
    r = sub(ref, anchor, d_end)
    a = ref[anchor - 1]
    here = bases.get(anchor, [])
    n_alt = len(dels.get(anchor, []))
    # reads with a base aligned inside the deleted stretch carry REF
    n_ref = len(bases.get(d_end, []))
    records.append((anchor, r, a, len(here), n_ref, [30] * n_alt,
                    [30] * n_ref, "del"))
    records.sort()

    header = [
        "##fileformat=VCFv4.2",
        "##source=make_data.py (simulated example data)",
        "##reference=reference.fasta",
        f"##contig=<ID={CHROM},length={len(ref)}>",
        '##INFO=<ID=DP,Number=1,Type=Integer,'
        'Description="Total read depth at the site">',
        '##INFO=<ID=TYPE,Number=A,Type=String,'
        'Description="Type of variant: snp or del">',
        '##FILTER=<ID=PASS,Description="All filters passed">',
        '##FILTER=<ID=LowQual,'
        'Description="QUAL below 30 or read depth below 5">',
        '##FORMAT=<ID=GT,Number=1,Type=String,'
        'Description="Genotype">',
        '##FORMAT=<ID=DP,Number=1,Type=Integer,'
        'Description="Read depth">',
        '##FORMAT=<ID=AD,Number=R,Type=Integer,'
        'Description="Read depth for the REF and ALT alleles">',
        "\t".join(["#CHROM", "POS", "ID", "REF", "ALT", "QUAL",
                   "FILTER", "INFO", "FORMAT", SAMPLE]),
    ]
    with open("variants.vcf", "w") as out:
        out.write("\n".join(header) + "\n")
        for pos, r, a, dp, n_ref, alt_q, ref_q, vtype in records:
            qual = site_qual(len(alt_q), alt_q, n_ref, ref_q)
            flt = "PASS" if qual >= 30 and dp >= 5 else "LowQual"
            gt = "1" if len(alt_q) > n_ref else "0"
            out.write("\t".join([
                CHROM, str(pos), ".", r, a, f"{qual:g}", flt,
                f"DP={dp};TYPE={vtype}", "GT:DP:AD",
                f"{gt}:{dp}:{n_ref},{len(alt_q)}"]) + "\n")


if __name__ == "__main__":
    main()
