#import "../../typst/format.typ": conf, formatter, shell, watchout, question, my_pagebreak, further

#show: doc => conf(
  title: [Biological file formats],
  authors: (
    (
      name: "Max Carter-Brown",
      affiliation: "Anglia Ruskin University, Wellcome Sanger Institute",
      email: "max.carter-brown@aru.ac.uk",
    ),
  ),
  doc,
)

#show: doc => formatter(doc)

// keep code blocks and coloured boxes in one piece across pages
#set block(breakable: false)

// a small box used in the workflow figure
#let fmt(name, what) = box(
  stroke: 1pt + luma(120), fill: luma(245), inset: 6pt, radius: 3pt,
)[#strong(name) \ #text(size: 9pt, what)]

= Outcomes

#text(weight: "bold")[By the end of this document, you should be able to]:

+ Recognise FASTA, FASTQ, SAM/BAM, VCF, GFF3 and BED files, and say what each one is for
+ Place each format in a typical sequencing workflow
+ Decode a FASTQ quality character into an error probability
+ Read the key columns of SAM (FLAG, POS, CIGAR) and VCF (POS, REF, ALT, QUAL) records
+ Explain the difference between 1-based and 0-based coordinates
+ Summarise these files with `head`, `grep`, `wc`, `cut`, `sort`, `uniq` and `awk`

= Introduction

Most of bioinformatics is programs turning one file into another. A sequencer writes reads; an aligner places those reads on a reference genome; a variant caller lists where the sample differs from the reference; and an annotation tells you which genes those differences fall in. Each step has its own standard file format, and nearly all of them are *plain text*, so the shell tools you already know work on every one.

#figure(
  align(center)[
    #fmt("FASTQ", [reads]) #sym.arrow.r
    #fmt("SAM/BAM", [alignments]) #sym.arrow.r
    #fmt("VCF", [variants]) #sym.arrow.r
    #fmt("GFF3 / BED", [genes hit?])
    #v(4pt)
    #fmt("FASTA", [the reference genome, used by every step])
  ],
  caption: [A typical workflow and the format used at each step.],
)

Our example files all describe the same thing: the SARS-CoV-2 reference genome (isolate Wuhan-Hu-1, accession `MN908947.3`, 29,903 bases @wu2020new) and a made-up sample of the virus. We *simulated* 62 short reads from a sample carrying four amino-acid changes in the nucleocapsid (_N_) gene that are found in the Omicron BA.1 lineage, plus one doubtful extra change in _ORF8_. Because we know where every read came from, all the files agree with one another, which you will check as you go. The script that made them, `make_data.py`, is in the same folder if you are curious.

= Getting the files

Make a folder to work in and download the files with `curl`. The `for` loop runs the same `curl` command once for each file name; `-O` saves each file under its own name and `-s` keeps `curl` quiet.

#shell(
  ```bash
  mkdir formats_tutorial
  cd formats_tutorial
  BASE="https://raw.githubusercontent.com/ARU-life-sciences"
  URL="$BASE/bioinformatics/main/fundamentals/file_formats/data"
  for f in reference.fasta genes.fasta reads.fastq aligned.sam \
           aligned.bam variants.vcf genes.gff3 genes.bed
  do
    curl -s -O "$URL/$f"
  done
  ls -l
  ```,
  [Downloading the example files],
)

You should see eight files, none bigger than about 30 KB. If one is only a few bytes, open it with `cat`: a typo in the URL gives you a file containing `404: Not Found`.

= FASTA: sequences

FASTA @pearson1988improved is the simplest format: a header line starting with `>`, then the sequence over one or more lines. The first word of the header is the sequence's *ID*; other files refer to the sequence by that ID. `reference.fasta` holds one record (the genome) and `genes.fasta` holds nine (every gene except the very long _orf1ab_).

#shell(
  ```bash
  head -n 3 reference.fasta
  grep -c ">" genes.fasta
  grep -v ">" reference.fasta | tr -d '\n' | wc -c
  ```,
  [Look at the reference, count records, and count bases],
)

```
>MN908947.3 Severe acute respiratory syndrome coronavirus 2 isolate
Wuhan-Hu-1, complete genome
ATTAAAGGTTTATACCTTCCCAGGTAACAAACCAACCAACTTTCGATCTCTTGTAGATCT
GTTCTCTAAACGAACTTTAAAATCTGTGTGGCTGTCACTCGGCTGCATGCTTAGTGCACT
9
   29903
```

(The header is really one long line; it is wrapped here to fit the page. The macOS version of `wc` pads its answer with spaces; the Linux version does not.)

#watchout(
  title: [Always quote the ">" in grep],
  [`grep -c > genes.fasta` without quotes does not search for `>`. The shell treats `>` as *redirection* and overwrites `genes.fasta` with nothing. Write `grep -c ">" genes.fasta`.],
)

The _(Fasta) file manipulation_ tutorial ended by asking how you would count the bases in *each* record of a multi-line FASTA file. `awk` makes this possible. An `awk` program is a list of `pattern {action}` pairs that are tried on every line: here, a header line prints the previous record's total and resets the counter, any other line adds its `length` to the counter, and `END` prints the last record.

#shell(
  ```bash
  awk '/^>/ {if (name) print name, len; name = $1; len = 0; next}
       {len += length($0)}
       END {print name, len}' genes.fasta
  ```,
  [Length of every record in a FASTA file],
)

```
>S 3822
>ORF3a 828
>E 228
...
>N 1260
>ORF10 117
```

#question(
  [
    + Divide each gene length by 3. Why is every answer a whole number?
    + The N protein is 419 amino acids long, but the _N_ gene is 1,260 bases. Explain the difference.
    + Which line of the `awk` program would you change to print only the IDs without the `>`? (Hint: look up `substr`.)
  ],
  title: [Question time],
)

= FASTQ: reads with qualities

A sequencer does not just report bases; it reports how sure it is of each one. FASTQ @cock2010sanger stores both, using exactly *four lines per read*:

+ `@` followed by the read name
+ the sequence
+ a `+` (sometimes followed by the name again)
+ one quality character per base

#shell(
  ```bash
  head -n 4 reads.fastq | cut -c 1-60
  ```,
  [The first read (cut to 60 characters to fit the page)],
)

```
@read_001
AATGCTGCAATCGTGCTACAACTTCCTCAAGGAACAACATTGCCAAAAGGCTTCTACGCA
+
DDDEFHCIIDHDDGDIEFFEFIDDEHDHBEEHGBCGFEEFCFAABAFFDDBA@FF@A?CE
```

== Phred quality scores

Each quality is a *Phred score* @ewing1998basecalling, $Q = -10 log_(10) P$, where $P$ is the probability that the base is wrong. Every 10 points makes an error ten times less likely:

#align(center, table(
  columns: 4, align: center,
  [*Q*], [*P(error)*], [*Accuracy*], [*Character*],
  [10], [1 in 10], [90%], [`+`],
  [20], [1 in 100], [99%], [`5`],
  [30], [1 in 1,000], [99.9%], [`?`],
  [40], [1 in 10,000], [99.99%], [`I`],
))

To store a two-digit number as one character, FASTQ adds 33 to the score and writes the character with that ASCII code ("Phred+33"). To decode, take the ASCII code and subtract 33. Take the eighth character of `read_001`, `I`:

#shell(
  ```bash
  printf '%d\n' "'I"
  ```,
  [Print the ASCII code of a character (note the single quote before `I`)],
)

This prints `73`, so $Q = 73 - 33 = 40$ and $P = 10^(-40 \/ 10) = 0.0001$: about one chance in 10,000 that this base is wrong. Compare `#` (ASCII 35, $Q = 2$, $P approx 0.63$), which sequencers use for bases they could not call at all; you will find two of them, sitting under two `N`s, in `read_021`.

#further(
  [Very old Illumina files (pipeline versions 1.3--1.7) added 64 instead of 33. If a FASTQ file has no characters below `;` and lots of lower-case letters, be suspicious. All modern data is Phred+33.],
)

== Counting reads

Because every record is four lines, the number of reads is the number of lines divided by four. `awk` keeps a line counter called `NR`; at the `END` it holds the total. `NR % 4 == 2` ("the remainder after dividing by 4 is 2") picks out line 2 of every record, the sequence.

#shell(
  ```bash
  awk 'END {print NR / 4}' reads.fastq
  awk 'NR % 4 == 2 {print length($0)}' reads.fastq | sort -n | uniq -c
  ```,
  [Count reads, then tabulate read lengths],
)

```
62
   1 63
   1 74
   1 78
   1 92
  58 100
```

Most reads are 100 bases; a few were trimmed shorter to remove low-quality ends.

#watchout(
  title: [Don't count reads by searching for "\@"],
  [It is tempting to count lines starting with `@`, but `@` is also a quality character ($Q = 31$), so quality lines can start with it too. In our file `grep -c "^@" reads.fastq` says 69, not 62: seven quality lines start with `@`. Use the line count, or a pattern that only matches your read names such as `"^@read_"`.],
)

#question(
  [
    + Decode the quality characters `0`, `:` and `F`. Which base would you trust least?
    + Modify the `awk` command to print the *total* number of bases sequenced. (Hint: `{total += length($0)} END {print total}`.)
    + Use `grep -A` to find the quality line of `read_021`. Which positions are `#`?
    + Why do you think quality tends to fall towards the end of a read?
  ],
  title: [Question time],
)

= SAM and BAM: reads aligned to a reference

An aligner works out where each read came from in the reference and writes a SAM (Sequence Alignment/Map) file @li2009sequence. Header lines start with `@`; then there is one line per read with *11 mandatory tab-separated columns*, followed by optional `TAG:TYPE:VALUE` fields.

#shell(
  ```bash
  grep "^@" aligned.sam
  grep -v "^@" aligned.sam | cut -f 1-6 | head -n 5
  ```,
  [The header, then the first six columns of the first five reads],
)

```
@HD     VN:1.6  SO:coordinate
@SQ     SN:MN908947.3   LN:29903
@RG     ID:sample1      SM:sample1      PL:ILLUMINA
@PG     ID:make_data    PN:make_data.py VN:1.0  CL:python3 make_data.py
read_054        0       MN908947.3      28214   60      100M
read_057        0       MN908947.3      28226   60      100M
read_029        16      MN908947.3      28233   60      100M
read_034        0       MN908947.3      28234   60      100M
read_055        16      MN908947.3      28275   60      89M9D11M
```

`@SQ` names the reference sequence and its length: `MN908947.3`, 29,903 bases, matching the FASTA. `SO:coordinate` says the reads are *sorted* by position, which is why they are no longer in the order they had in the FASTQ. All our mapped reads have `MAPQ` 60, the top score for common aligners; 0 would mean the read fits equally well in more than one place.

#align(center, table(
  columns: (auto, auto, 1fr), align: left,
  [*Col*], [*Name*], [*Meaning*],
  [1], [`QNAME`], [read name (as in the FASTQ, without the `@`)],
  [2], [`FLAG`], [yes/no facts about the read, added up into one number],
  [3], [`RNAME`], [reference sequence the read aligned to (`*` if none)],
  [4], [`POS`], [leftmost aligned position, *1-based*],
  [5], [`MAPQ`], [mapping quality: Phred-scaled confidence in the position],
  [6], [`CIGAR`], [how the read lines up with the reference],
  [7--9], [`RNEXT`, `PNEXT`, `TLEN`], [where the read's mate went (for paired reads; ours are single-end, hence `*`, `0`, `0`)],
  [10], [`SEQ`], [the read sequence, on the reference's forward strand],
  [11], [`QUAL`], [the qualities, Phred+33 as in FASTQ],
))

== FLAG

Each property of a read is a power of two, and FLAG is their sum. The common ones are 1 (read is paired), 4 (read is *unmapped*), 16 (read aligned to the *reverse strand*), 256 (secondary alignment), 1024 (PCR duplicate) and 2048 (supplementary alignment). So 0 means "mapped, forward strand" and 16 means "mapped, reverse strand". The #link("https://broadinstitute.github.io/picard/explain-flags.html")[Explain SAM Flags] page decodes any value for you.

#shell(
  ```bash
  grep -v "^@" aligned.sam | cut -f 2 | sort | uniq -c
  awk '$2 == 4' aligned.sam | cut -f 1-6
  ```,
  [Count reads by FLAG, then show the unmapped ones],
)

```
  36 0
  24 16
   2 4
read_061        4       *       0       0       *
read_062        4       *       0       0       *
```

The two unmapped reads come from PhiX, a small virus that sequencing labs add to Illumina runs as a control. They will not align to SARS-CoV-2, and that is exactly right.

== CIGAR

CIGAR is a run-length description of the alignment: a number then an operation. `M` means aligned to the reference (a match *or* a mismatch), `I` is an insertion in the read, `D` a deletion from the read, `S` a soft clip (bases kept in `SEQ` but not aligned) and `N` a skipped region, used for introns in RNA-seq. So `100M` is 100 aligned bases, and `89M9D11M` is 89 aligned bases, 9 reference bases missing from the read, then 11 more aligned bases.

#shell(
  ```bash
  grep -v "^@" aligned.sam | cut -f 6 | sort | uniq -c | sort -rn
  grep "^read_008" aligned.sam | cut -f 10 | cut -c 81-100
  ```,
  [Tabulate CIGAR strings; look at the end of `read_008` (CIGAR `88M12S`)],
)

The last 12 bases of `read_008`, `AGATCGGAAGAG`, are the start of the Illumina sequencing adapter, not virus. The aligner could not place them, so it soft-clipped them.

== BAM

BAM is the same information as SAM, stored in a compressed *binary* format. Binary files are not lines of text: they are bytes that only make sense to a program that knows the layout. In exchange, BAM is much smaller (here about 5 KB against 16 KB, but real BAMs are gigabytes), faster to read, and can be *indexed* so a program can jump straight to one region of the genome.

#shell(
  ```bash
  ls -l aligned.sam aligned.bam
  file aligned.bam
  head -c 100 aligned.bam
  ```,
  [Compare the sizes, and see what happens if you treat BAM as text],
)

`head` prints gibberish (it may even upset your terminal; type `reset` if so). To read a BAM you need `samtools view aligned.bam`, which turns it back into SAM text. You will install and use `samtools` in the next tutorial, _From reads to variants_.

#question(
  [
    + Count how many reads have a deletion (`D`) in their CIGAR with `awk '$6 ~ /D/'`. Keep this number for the VCF section.
    + `read_029` has FLAG 16. Compare the start of its sequence in `reads.fastq` with the end of its `SEQ` in `aligned.sam`. What has the aligner done, and why?
    + What would the FLAG be for a read that is paired (1) and on the reverse strand (16)?
  ],
  title: [Question time],
)

= VCF: variants

A variant caller reads the alignments and lists every position where the sample differs from the reference in a VCF (Variant Call Format) file @danecek2011variant. Meta-information lines start with `##` and define every abbreviation used later; one line starting `#CHROM` names the columns; then there is one line per variant.

#shell(
  ```bash
  grep -c "^##" variants.vcf
  grep "^##FILTER" variants.vcf
  grep -v "^#" variants.vcf | cut -f 1-7
  ```,
  [Count meta lines, read the FILTER definitions, view the variants],
)

```
MN908947.3      28227   .       C       T       49.5    LowQual
MN908947.3      28311   .       C       T       225     PASS
MN908947.3      28363   .       AGAACGCAGT      A       225     PASS
MN908947.3      28881   .       G       A       211.6   PASS
MN908947.3      28882   .       G       A       195.6   PASS
MN908947.3      28883   .       G       C       203.6   PASS
```

The eight fixed columns are `CHROM` and `POS` (where; 1-based), `ID` (a database name such as a dbSNP `rs` number, or `.`), `REF` and `ALT` (the reference and alternative alleles), `QUAL` (Phred-scaled confidence that there really is a variant here: 30 means a 1 in 1,000 chance of being wrong), `FILTER` (`PASS`, or the name of a filter it failed), and `INFO` (`;`-separated `KEY=value` facts about the site).

Single-base changes are easy to read: at 28,311 the reference `C` is a `T` in our sample. Insertions and deletions include one *anchor* base before the change, so `REF=AGAACGCAGT`, `ALT=A` at 28,363 means the nine bases `GAACGCAGT` (28,364--28,372) are deleted. Our `QUAL` values come from a simple model in `make_data.py`, but they behave like real ones: the variant at 28,227 is covered by only two reads, so it gets a low score and fails the `LowQual` filter.

== Genotype columns

After the eight fixed columns come `FORMAT`, which lists the fields reported for each sample, and then one column per sample.

#shell(
  ```bash
  grep -v "^#" variants.vcf | cut -f 2,8-10
  ```,
  [`POS`, then `INFO`, `FORMAT` and our sample's column],
)

```
28227   DP=2;TYPE=snp   GT:DP:AD        1:2:0,2
28311   DP=11;TYPE=snp  GT:DP:AD        1:11:0,11
28363   DP=13;TYPE=del  GT:DP:AD        1:13:0,13
...
```

So for 28,311, `GT` (genotype) is `1` (the first `ALT` allele; `0` would be `REF`), `DP` is 11 reads, and `AD` (allele depths) says 0 reads show `REF` and 11 show `ALT`. A virus has one copy of its genome, so it has one allele per site. A diploid such as a human has two, written `0/0`, `0/1` (heterozygous) or `1/1`; a `|` instead of `/` means the alleles are _phased_ (we know which chromosome each is on).

#shell(
  ```bash
  grep -v "^#" variants.vcf | cut -f 7 | sort | uniq -c
  grep -v "^#" variants.vcf | awk '{print $4 ">" $5}' | sort | uniq -c
  ```,
  [Count variants by FILTER, then by type of change],
)

```
   1 LowQual
   5 PASS
   1 AGAACGCAGT>A
   2 C>T
   2 G>A
   1 G>C
```

#question(
  [
    + Compare `DP` for the deletion with the number of reads you found with a `D` in their CIGAR. Do the SAM and VCF agree?
    + The _N_ gene starts at 28,274. Which codon does the change at 28,311 fall in? (Codon $n$ starts at $28274 + 3(n - 1)$.) Is that consistent with the name of this mutation, P13L?
    + The deletion removes nine bases from inside _N_. Why does it not wreck the rest of the protein? Which amino acids does it remove? (Hint: codons 31--33.)
    + Three neighbouring bases (28,881--28,883) change together, giving the changes R203K and G204R. Why might a caller report these as three variants instead of one?
    + Write an `awk` command that prints only variants that `PASS` *and* have `QUAL` of at least 200.
  ],
  title: [Question time],
)

= GFF3 and BED: annotation

Annotation files describe *features*: genes, coding sequences (CDS), UTRs, repeats and so on. You need them to turn "position 28,311" into "the _N_ gene".

== GFF3

GFF3 has nine tab-separated columns: sequence ID, source, feature type, start, end, score, strand, phase (for CDS: where the first codon starts), and attributes (`key=value` pairs separated by `;`). Features are linked into a hierarchy with `ID` and `Parent`, so a CDS points at the gene it belongs to. Coordinates are *1-based and inclusive*: a feature from 266 to 21,555 includes both of those bases.

#shell(
  ```bash
  head -n 6 genes.gff3 | cut -f 3-5
  grep -v "^#" genes.gff3 | cut -f 3 | sort | uniq -c
  awk -F '\t' '$3 == "gene" {print $4, $5, $5 - $4 + 1}' genes.gff3
  ```,
  [Feature types and positions, a count of each type, and gene lengths],
)

Look at the attributes for _orf1ab_ (`grep orf1ab genes.gff3`): it has *two* CDS lines with the same `ID`. Two-thirds of the way along, the ribosome slips back one base (a "ribosomal frameshift") and carries on in a different reading frame, so the protein is made from two overlapping pieces of the genome. The `-F '\t'` tells `awk` to split on tabs only, because the attributes column contains spaces.

== BED

BED, from the UCSC Genome Browser, is a leaner format: chromosome, start, end, then optional name, score, strand and display columns. The catch is that BED is *0-based and half-open*: the first base of a chromosome is 0, and the end position is *not* included. So the same _N_ gene is `28274 29533` in GFF3 but `28273 29533` in BED, and its length is simply `end - start`.

#shell(
  ```bash
  grep -w N genes.bed
  awk '{print $4, $3 - $2}' genes.bed
  ```,
  [The _N_ gene in BED, and every gene's length],
)

#watchout(
  title: [The off-by-one trap],
  [
    Is position 28,273 (1-based, as in a VCF) inside _N_? It is not: _N_ starts at 28,274. Asking the GFF3 file correctly finds no gene, but the "obvious" BED test wrongly reports _N_:
    ```bash
    awk -F '\t' '$3 == "gene" &&
      $4 <= 28273 && $5 >= 28273' genes.gff3
    awk '$2 <= 28273 && $3 >= 28273' genes.bed
    ```
    For a 1-based position `p`, the correct BED test is `$2 < p && $3 >= p`. Whenever you mix formats, check which counting system each one uses.
  ],
)

Now we can join the files up. This loop takes each variant position from the VCF and asks the BED file which gene it falls in, using the correct test:

#shell(
  ```bash
  grep -v "^#" variants.vcf | cut -f 2 | while read pos
  do
    awk -v p="$pos" '$2 < p && $3 >= p {print p, $4}' genes.bed
  done
  ```,
  [Which gene does each variant hit?],
)

For anything bigger than a toy, use a dedicated tool such as `bedtools intersect` @quinlan2010bedtools, which handles the coordinate systems for you.

#question(
  [
    + Run the loop. Which genes carry our sample's variants?
    + Convert the GFF3 coordinates of _ORF10_ to BED by hand, then check against `genes.bed`.
    + How many CDS features are there, and why is that one more than the number of genes?
    + Why might a format designer choose half-open coordinates? (Hint: what is the length of a feature, and what happens when two features sit end to end?)
  ],
  title: [Question time],
)

= Summary

#align(center, table(
  columns: 4, align: left,
  [*Format*], [*Holds*], [*Coordinates*], [*Quick look*],
  [FASTA], [sequences], [--], [`grep -c ">"`],
  [FASTQ], [reads + qualities], [--], [`awk 'END {print NR/4}'`],
  [SAM/BAM], [alignments], [1-based], [`cut -f 2`, `samtools view`],
  [VCF], [variants], [1-based], [`grep -v "^#" | cut -f 1-7`],
  [GFF3], [annotation], [1-based, inclusive], [`cut -f 3 | sort | uniq -c`],
  [BED], [intervals], [0-based, half-open], [`awk '{print $3 - $2}'`],
))

In the next tutorial, _From reads to variants_, you will make SAM, BAM and VCF files yourself, using a real aligner and variant caller instead of our simulation.

#further(
  [
    The formats are defined by specifications that are worth skimming:
    - #link("https://samtools.github.io/hts-specs/SAMv1.pdf")[SAM] and #link("https://samtools.github.io/hts-specs/VCFv4.2.pdf")[VCF] specifications (hts-specs)
    - #link("https://github.com/The-Sequence-Ontology/Specifications/blob/master/gff3.md")[GFF3 specification] (Sequence Ontology)
    - #link("https://genome.ucsc.edu/FAQ/FAQformat.html")[UCSC file format FAQ] (BED and many others)
  ],
)

#bibliography("./file_formats.bib")
