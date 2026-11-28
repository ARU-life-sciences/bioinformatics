#import "../../typst/format.typ": conf, formatter, shell, watchout, question, my_pagebreak, further

#show: doc => conf(
  title: [From reads to variants: your first bioinformatics pipeline],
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

// program output is shown slightly smaller than the commands
#let output(body) = text(size: 10pt, body)

// keep the coloured boxes in one piece rather than splitting them
// across two pages
#let unsplit(f) = (..args) => block(breakable: false, f(..args))
#let question = unsplit(question)
#let watchout = unsplit(watchout)
#let further = unsplit(further)
// and keep code and program output in one piece too
#show raw.where(block: true): it => block(breakable: false, it)

= Outcomes

#text(weight: "bold")[By the end of this document, you should be able to]:

+ Install bioinformatics software into a conda environment from an `environment.yml` file
+ Describe the steps that take raw sequencing reads to a list of variants, and say why each step is needed
+ Check and trim reads (`seqkit`, `fastp`), map them to a reference (`bwa mem`) and summarise the alignments (`samtools`)
+ Call, normalise and inspect variants (`bcftools`), and check them against a known answer
+ Look at alignments and variants in a genome browser (IGV)
+ Run the whole pipeline as a bash script

This practical takes about *three hours*, including installing the software. You will need a Mac, a Linux computer, or a Windows computer that can run WSL (@install).

= Introduction

You have spent the terminal tutorials learning to move around, look inside files, chain commands with pipes and write small scripts. Now we will put all of that together and do some real bioinformatics.

One of the most common jobs in genomics is *resequencing*: we sequence the genome of an individual (a patient, a bacterial isolate, a virus from a swab) and ask how it *differs* from a reference genome we already know. Those differences are called *variants*. Hospitals use this routine to find disease-causing mutations, public health labs use it to track antibiotic resistance, and during the COVID-19 pandemic it was used millions of times to follow new variants of SARS-CoV-2.

The routine has the same shape almost every time (@pipeline). Each step is a separate program that reads one file and writes another, which is exactly the kind of thing the command line is good at.

#figure(
  table(
    columns: (auto, 1fr, auto),
    align: left,
    inset: 6pt,
    table.header([*Step*], [*Why do we need it?*], [*Tools*]),
    [1. Read QC], [Check how much data we have and how good it is; trim off adapter], [`seqkit`, `fastp`],
    [2. Index], [Let the mapper search the reference quickly], [`bwa index`, `samtools faidx`],
    [3. Map], [Find where in the genome each read came from], [`bwa mem`],
    [4. Sort, index], [Put alignments in genome order so tools can jump to any position], [`samtools sort`, `samtools index`],
    [5. Summarise], [Did the mapping work? How deep is the coverage?], [`samtools flagstat`, `samtools coverage`],
    [6. Call variants], [Find positions where the reads disagree with the reference], [`bcftools mpileup`, `call`],
    [7. Check the calls], [Make a readable table, tidy up the indels and compare with the truth], [`bcftools query`, `norm`, `comm`],
    [8. Look], [See the evidence for each variant with your own eyes], [IGV],
  ),
  caption: [The reads-to-variants routine. Inputs are reads (FASTQ) and a reference (FASTA); the outputs are alignments (BAM) and variants (VCF).],
)<pipeline>

We will use FASTA, FASTQ, SAM/BAM and VCF files throughout. You do not need to know them in detail before you start, but the #link("https://aru-life-sciences.github.io/bioinformatics/fundamentals/file_formats/pdf/file_formats.pdf")[File formats] tutorial explains each one if you want to look something up.

== Our data, and why it is simulated

Our reference is the very first SARS-CoV-2 genome, isolate Wuhan-Hu-1 (accession MN908947.3), sequenced in January 2020 @wu2020new. It is only 29,903 bases long, so every step runs in seconds on a laptop.

Our "sample" is imaginary. We took the reference, planted ten known mutations in it, and then used a small program to *simulate* Illumina paired-end reads from the mutated genome: realistic base qualities, sequencing errors, a little adapter, and some contaminating DNA. Most of the mutations are famous ones from real variants of concern, such as spike D614G @korber2020tracking and N501Y.

Why simulate? Because *we know the right answer*. With real data, you never know for sure whether you found every variant. With simulated data, we can check our pipeline against the truth, see what it gets right and wrong, and find out how much data it needs. Testing on data with a known answer is a habit you should take into every analysis you do.

= Installing the software <install>

== Why conda?

Bioinformatics programs are written by many different groups, in many languages, and each one depends on other software libraries. Installing them by hand is slow and fragile. *Conda* is a package manager that downloads a program along with everything it needs. *Bioconda* is a community channel of well over 10,000 bioinformatics packages for conda @gruning2018bioconda.

Conda also lets you make *environments*: separate, named collections of software. We will make one environment just for this practical, so it cannot clash with anything else on your computer.

== Windows users: install WSL first

The tools we need do not run on Windows directly, but they run perfectly in the *Windows Subsystem for Linux* (WSL), which gives you a real Ubuntu Linux terminal inside Windows. Open *PowerShell* as Administrator (right-click, "Run as administrator") and run:

#shell(
  ```bash
  wsl --install
  ```,
  [Installing WSL and Ubuntu (Windows PowerShell, as Administrator)],
)

Restart your computer, then open *Ubuntu* from the Start menu. It will ask you to choose a Linux username and password. From now on, type every command in this practical into the Ubuntu terminal and follow the Linux instructions. Microsoft's guide is at #link("https://learn.microsoft.com/en-us/windows/wsl/install").

== Install Miniforge

We recommend *Miniforge*, a small installer for conda that uses the free, community-run conda-forge channel by default (#link("https://github.com/conda-forge/miniforge")). The same commands work on Linux, WSL and both kinds of Mac, because `$(uname)` and `$(uname -m)` fill in your operating system and processor type for you.

#shell(
  ```bash
  cd ~
  URL=https://github.com/conda-forge/miniforge/releases/latest/download
  curl -L -O "$URL/Miniforge3-$(uname)-$(uname -m).sh"
  bash Miniforge3-$(uname)-$(uname -m).sh
  ```,
  [Downloading and running the Miniforge installer],
)

Press Enter to read the licence, type `yes` to accept it, accept the suggested location, and answer `yes` when asked whether to initialise conda. Then *close the terminal and open a new one*. Your prompt should now start with `(base)`. Check it worked:

#shell(
  ```bash
  conda --version
  ```,
  [Checking conda is installed],
)

#watchout(title: [Already have conda?])[
  If you already have Anaconda or Miniconda installed, you do not need Miniforge as well. Skip to setting up the channels below.
]

== Set up the channels

Channels are the places conda downloads packages from. Bioconda asks you to set them up like this, once:

#shell(
  ```bash
  conda config --add channels bioconda
  conda config --add channels conda-forge
  conda config --set channel_priority strict
  conda config --show channels
  ```,
  [Adding the bioconda and conda-forge channels],
)

The last command should list `conda-forge` first and `bioconda` second. Order matters: conda looks in conda-forge first, and `strict` priority stops it mixing packages from different channels in ways that can break.

== Create the environment

An `environment.yml` file is a recipe for an environment: its name, its channels, and the programs (and versions) to install. Make a folder for this practical and download the recipe. We store the long web address in a variable, `BASE`, to save typing.

#shell(
  ```bash
  mkdir ~/reads_to_variants
  cd ~/reads_to_variants
  REPO=https://raw.githubusercontent.com/ARU-life-sciences
  BASE=$REPO/bioinformatics/main/fundamentals/reads_to_variants
  curl -O $BASE/environment.yml
  cat environment.yml
  ```,
  [Downloading the environment recipe],
)

You will see that it installs six programs: `seqkit`, `fastp`, `bwa`, `minimap2`, `samtools` and `bcftools`. Now create the environment and switch it on (*activate* it). Creating it takes a few minutes.

#shell(
  ```bash
  conda env create -f environment.yml
  conda activate reads2variants
  samtools --version | head -n 1
  ```,
  [Creating and activating the environment],
)

Your prompt now starts with `(reads2variants)` and the last command prints `samtools 1.25`.

#watchout(title: [Every new terminal])[
  Each time you open a new terminal, run `conda activate reads2variants` before you start, and `cd ~/reads_to_variants`. Variables such as `BASE` are also forgotten when a terminal closes, so set them again if you need them.
]

== Apple Silicon (M1/M2/M3/M4) Macs

Every tool in this practical has a native Apple Silicon (`osx-arm64`) build on bioconda, so the steps above work as they are. We tested them on an Apple Silicon Mac.

Some older bioinformatics tools only have Intel (`osx-64`) builds. If conda ever tells you a package cannot be found for your Mac, you can install the Intel version and let Apple's Rosetta 2 translate it:

#shell(
  ```bash
  softwareupdate --install-rosetta --agree-to-license
  CONDA_SUBDIR=osx-64 conda env create -f environment.yml \
    -n reads2variants_intel
  conda activate reads2variants_intel
  conda config --env --set subdir osx-64
  ```,
  [Making an Intel environment on an Apple Silicon Mac],
)

The last line tells conda to keep using Intel packages in that environment from now on. (We tested this route too, and it gave exactly the same results, just a little slower.)

#question(title: [Question time])[
  + In your own words, what is a conda environment, and why is it a good idea to make a new one for each project?
  + Run `conda env list`. Which environments do you have, and how can you tell which one is active?
  + The versions in `environment.yml` are fixed (for example `samtools=1.25`). Why might that matter if you want someone else to repeat your analysis next year?
]

= Getting the data

== The reference genome

We will download the reference straight from the European Nucleotide Archive (ENA), which you met in the BLAST practical.

#shell(
  ```bash
  curl -o MN908947.3.fasta \
    https://www.ebi.ac.uk/ena/browser/api/fasta/MN908947.3
  head -n 2 MN908947.3.fasta
  ```,
  [Downloading the SARS-CoV-2 reference genome from ENA],
)

#output[
```text
>ENA|MN908947|MN908947.3 Severe acute respiratory syndrome coronavirus 2 isolate Wuhan-Hu-1, complete genome.
ATTAAAGGTTTATACCTTCCCAGGTAACAAACCAACCAACTTTCGATCTCTTGTAGATCT
```
]

Most tools use the first word of a FASTA header as the sequence name, which here would be `ENA|MN908947|MN908947.3`. The `|` characters are a nuisance at the command line (they mean "pipe"!), so let's make a copy called `reference.fasta` with a simple header, using commands you already know:

#shell(
  ```bash
  echo ">MN908947.3" > reference.fasta
  grep -v ">" MN908947.3.fasta >> reference.fasta
  head -n 2 reference.fasta
  ```,
  [Making a reference with a tidy header],
)

If ENA is ever unavailable, you can download our copy of the same file instead with `curl -O $BASE/data/MN908947.3.fasta`.

== The reads

#shell(
  ```bash
  curl -O $BASE/data/sample_R1.fastq.gz
  curl -O $BASE/data/sample_R2.fastq.gz
  curl -O $BASE/data/truth.tsv
  gunzip -c sample_R1.fastq.gz | head -n 4 | cut -c 1-60
  ```,
  [Downloading the reads and the list of planted variants],
)

#output[
```text
@sample_00001/1
ACTTACTGACAATGTATACATTAAAAATGCAGACATTGTGGAAGAAGCTAAAAAGGTAAA
+
DHIGIFFGGHEFFEIEICFGDHJECAGGDHEJEEHEFGAJCBBACIFABEHFFFHHDAFD
```
]

Each FASTQ record has four lines: a name, the bases, a `+`, and one quality character per base. We trimmed the lines to 60 characters with `cut` so they fit on the page; each read is really 150 bases long. This is *paired-end* data: read `sample_00001/1` in the `_R1` file and read `sample_00001/2` in the `_R2` file come from opposite ends of the same DNA fragment, about 300 bases long.

The quality characters encode a *Phred score*, $Q = -10 log_10 p$, where $p$ is the chance the base is wrong. Q20 means a 1 in 100 chance of an error, and Q30 means 1 in 1,000.

== The truth

`truth.tsv` lists the variants we planted (@truth). Have a look at it with `cat truth.tsv`. The columns `POS`, `REF` and `ALT` use the same conventions as a VCF file, so we can compare them with our results later. For the deletion and the insertion, the `REF` and `ALT` both start with the base just _before_ the change.

#figure(
  output(table(
    columns: 6,
    align: left,
    inset: 4pt,
    table.header([*POS*], [*REF*], [*ALT*], [*GENE*], [*EFFECT*], [*NOTE*]),
    [241], [C], [T], [5'UTR], [non-coding], [B.1 lineage marker],
    [3037], [C], [T], [ORF1ab], [nsp3 F106F], [synonymous; B.1],
    [14408], [C], [T], [ORF1ab], [RdRp P323L], [B.1 lineage marker],
    [21764], [ATACATG], [A], [S], [H69\_V70del], [6 bp deletion; Alpha],
    [22204], [T], [TGAGCCAGAA], [S], [ins214EPE], [9 bp insertion; Omicron BA.1],
    [23063], [A], [T], [S], [N501Y], [Alpha, Beta, Gamma, Omicron],
    [23403], [A], [G], [S], [D614G], [spread worldwide in 2020],
    [23604], [C], [A], [S], [P681H], [Alpha, Omicron],
    [27972], [C], [T], [ORF8], [Q27\*], [premature stop codon; Alpha],
    [28881], [G], [A], [N], [R203K], [B.1.1 (one of 3 adjacent changes)],
  )),
  caption: [The ten variants planted in our sample (`truth.tsv`; the first column, `CHROM`, is `MN908947.3` for every row). S is the spike gene and N the nucleocapsid gene.],
)<truth>

#further(title: [Where did the reads come from?])[
  The reads were made by `data/simulate_reads.py` in this tutorial's folder on GitHub. It is a short Python script that uses a fixed random seed, so it makes exactly the same files every time. Have a look if you are curious about how sequencing errors and base qualities were simulated.
]

= The pipeline, one step at a time

== Step 1: read quality control

First, how much data do we have?

#shell(
  ```bash
  seqkit stats sample_R1.fastq.gz sample_R2.fastq.gz
  ```,
  [Basic statistics for the reads with SeqKit @shen2016seqkit],
)

#output[
```text
file                format  type  num_seqs  sum_len  min_len  avg_len  max_len
sample_R1.fastq.gz  FASTQ   DNA      4,000  600,000      150      150      150
sample_R2.fastq.gz  FASTQ   DNA      4,000  600,000      150      150      150
```
]

Next we run `fastp` @chen2018fastp. It measures base quality, filters out poor reads and trims off *adapter*: the short synthetic DNA that is joined to each fragment during library preparation. If a DNA fragment is shorter than 150 bases, the sequencer reads straight through it and into the adapter, and those adapter bases will not match the genome.

#shell(
  ```bash
  fastp -i sample_R1.fastq.gz -I sample_R2.fastq.gz \
    -o trimmed_R1.fastq.gz -O trimmed_R2.fastq.gz \
    --html fastp.html --json fastp.json
  ```,
  [Quality control and trimming with fastp],
)

`fastp` prints a summary to the screen. Here are some of the lines:

#output[
```text
Read1 before filtering:
total reads: 4000
total bases: 600000
Q20 bases: 593977(98.9962%)
Q30 bases: 529773(88.2955%)
...
Filtering result:
reads passed filter: 8000
reads failed due to low quality: 0
...
reads with adapter trimmed: 112
bases trimmed due to adapters: 3200
```
]

The best part is the HTML report, with graphs of quality along the reads. Open `fastp.html` in your web browser: on a Mac type `open fastp.html`, on Linux `xdg-open fastp.html`, and in WSL `explorer.exe .` opens the folder in Windows so you can double-click it.

#question(title: [Question time])[
  + The genome is 29,903 bases long. Using the `sum_len` column from `seqkit stats`, roughly how many times is each base of the genome sequenced (the *coverage* or *depth*)?
  + Scroll through the "Read1" and "Read2" sections of the fastp output (or the report). Which read has the higher percentage of Q30 bases? Look at the quality graphs in `fastp.html`: where along the reads does the quality drop?
  + Run `seqkit stats` on the two trimmed files. What is the shortest read now, and why?
]

#further(title: [FastQC and MultiQC])[
  Another very popular quality-control tool is FastQC (#link("https://www.bioinformatics.babraham.ac.uk/projects/fastqc/")). When you have many samples, MultiQC gathers the reports from FastQC, fastp, samtools and many other tools into one web page.
]

== Step 2: index the reference

A mapper has to find the best place in the genome for millions of reads. Searching the whole genome letter by letter for each read would take far too long, so first we build an *index*, much like the index at the back of a textbook. `samtools faidx` makes a second, simpler index that lets other tools pull out any region of the reference quickly.

#shell(
  ```bash
  bwa index reference.fasta
  samtools faidx reference.fasta
  ls reference.fasta*
  cat reference.fasta.fai
  ```,
  [Indexing the reference genome],
)

#output[
```text
reference.fasta         reference.fasta.bwt     reference.fasta.sa
reference.fasta.amb     reference.fasta.fai
reference.fasta.ann     reference.fasta.pac
MN908947.3      29903   12      60      61
```
]

The `.fai` file says there is one sequence, `MN908947.3`, that it is 29,903 bases long, and how the bases are laid out in the file. You only index a reference once, no matter how many samples you map to it.

== Step 3: map the reads

We use `bwa mem` @li2009bwa @li2013bwamem, a standard mapper for short Illumina reads. We give it the reference and both read files, and it writes its alignments in SAM format to the screen, so we redirect them into a file.

#shell(
  ```bash
  bwa mem -t 2 -R '@RG\tID:sample\tSM:sample' reference.fasta \
    trimmed_R1.fastq.gz trimmed_R2.fastq.gz > sample.sam
  ```,
  [Mapping the reads with BWA-MEM],
)

`-t 2` uses two processor cores. `-R` adds a *read group*, a label saying which sample these reads came from (`SM:sample`); our variant file will use that name later. `bwa` prints progress messages, which go to standard error, so you still see them even though the SAM output went into the file. One of them reports the fragment (insert) size it measured from the read pairs: `mean and std.dev: (316.06, 62.33)`. We simulated fragments with a mean of 320 bases, so that looks right.

Let's look at the first two alignments, keeping just the first nine columns:

#shell(
  ```bash
  grep -v "^@" sample.sam | head -n 2 | cut -f 1-9
  ```,
  [The first two alignment records (header lines start with `@`)],
)

#output[
```text
sample_00001    99      MN908947.3      3364    60      150M    =       3462    248
sample_00001    147     MN908947.3      3462    60      150M    =       3364    -248
```
]

These are the two reads of our first pair. Reading across: the read name; the FLAG, a number that packs together several yes/no facts about the read (99 means "first read of a properly mapped pair, on the forward strand" and 147 means "second read of the pair, on the reverse strand"); the reference name; the leftmost position where the read aligns; the mapping quality (60 is the highest `bwa` gives, so it is sure the read belongs here); the CIGAR string (`150M`: all 150 bases aligned); where the mate maps; and the fragment length. The File formats tutorial explains every column.

#further(title: [minimap2])[
  `minimap2` @li2018minimap2 is a newer, very fast mapper by the author of `bwa`. It is the usual choice for long Oxford Nanopore and PacBio reads, and with the option `-ax sr` it also works well on short reads. It is already in your environment, and you will try it later.
]

== Step 4: sort and index the alignments

`bwa` writes alignments in the same order as the reads in the FASTQ files, which is random with respect to the genome. Variant callers and genome browsers need them in *genome order*, so we sort them. `samtools sort` @danecek2021twelve also converts the text SAM file into a compressed binary version called BAM. Then `samtools index` makes a `.bai` index so tools can jump straight to any position.

#shell(
  ```bash
  samtools sort -o sample.bam sample.sam
  samtools index sample.bam
  du -h sample.sam sample.bam
  ```,
  [Sorting, compressing and indexing the alignments],
)

#output[
```text
3.2M    sample.sam
916K    sample.bam
```
]

The BAM holds exactly the same information in less than a third of the space. For a human genome that is the difference between hundreds and tens of gigabytes. You can now delete the SAM file with `rm sample.sam`, and you can still read a BAM as text with `samtools view sample.bam | head`.

== Step 5: did the mapping work?

Never go on to variant calling without checking your alignments. `samtools flagstat` counts reads by their FLAG:

#shell(
  ```bash
  samtools flagstat sample.bam
  ```,
  [Summarising the alignments],
)

#output[
```text
8000 + 0 in total (QC-passed reads + QC-failed reads)
8000 + 0 primary
0 + 0 secondary
0 + 0 supplementary
0 + 0 duplicates
0 + 0 primary duplicates
7760 + 0 mapped (97.00% : N/A)
7760 + 0 primary mapped (97.00% : N/A)
8000 + 0 paired in sequencing
4000 + 0 read1
4000 + 0 read2
7760 + 0 properly paired (97.00% : N/A)
7760 + 0 with itself and mate mapped
0 + 0 singletons (0.00% : N/A)
0 + 0 with mate mapped to a different chr
0 + 0 with mate mapped to a different chr (mapQ>=5)
```
]

97% of reads mapped, and all of those as proper pairs. Now, how deep is the coverage?

#shell(
  ```bash
  samtools coverage sample.bam | column -t
  ```,
  [Breadth and depth of coverage],
)

#output[
```text
#rname      startpos  endpos  numreads  covbases  coverage  meandepth  meanbaseq  meanmapq
MN908947.3  1         29903   7760      29892     99.9632   38.7579    33.6       60
```
]

(`column -t` just lines the columns up neatly. If your computer says `column: command not found`, leave it off.) `coverage` is the percentage of the genome covered by at least one read (the *breadth*), and `meandepth` is the average number of reads covering each base (the *depth*): here about 39x. `samtools depth -a` gives the depth at every single position (`-a` includes positions with zero depth):

#shell(
  ```bash
  samtools depth -a -r MN908947.3:1-5 sample.bam
  samtools depth -a -r MN908947.3:15000-15004 sample.bam
  ```,
  [Depth at the start of the genome, and in the middle],
)

#output[
```text
MN908947.3      1       0
MN908947.3      2       0
MN908947.3      3       0
MN908947.3      4       0
MN908947.3      5       0
MN908947.3      15000   42
MN908947.3      15001   42
MN908947.3      15002   42
MN908947.3      15003   42
MN908947.3      15004   42
```
]

#question(title: [Question time])[
  + 3% of the reads did not map. Suggest some reasons why reads from a real virus sample might not map to the virus reference.
  + Print the sequence of one unmapped read with `samtools view -f 4 sample.bam | head -n 1 | cut -f 10` (`-f 4` keeps reads whose FLAG says "unmapped"). Search for it with BLAST, as in the BLAST practical. We added these reads to imitate contamination: what would you expect BLAST to find?
  + `samtools coverage` says 11 bases have no coverage at all. Find them with `samtools depth -a sample.bam | sort -k 3 -n | head -n 12` (`-k 3 -n` sorts numerically on the third column). Seven are at the very start of the genome. Look at `truth.tsv`: can you explain the other four? (Hint: try adding `-J` to `samtools depth`, which counts reads with a deletion.)
  + Why do you think the depth is so low at the very start, and also at the end, of the genome? (Try `-r MN908947.3:29899-29903`.)
]

== Step 6: call variants

Now the main event. Variant calling happens in two parts joined by a pipe. `bcftools mpileup` lines up ("piles up") every read base at each position of the genome and works out how likely each possible genotype is. `bcftools call` then decides which positions really differ from the reference @danecek2021twelve.

#shell(
  ```bash
  bcftools mpileup -f reference.fasta -a AD,DP sample.bam \
    | bcftools call --ploidy 1 -mv -Oz -o calls.vcf.gz
  ```,
  [Calling variants with BCFtools],
)

- `-f reference.fasta` gives the reference, and `-a AD,DP` records the depth (`DP`) and the number of reads supporting each allele (`AD`).
- `--ploidy 1` says our genome is *haploid*. A virus has one copy of its genome, whereas the default assumes a diploid organism like us, with two copies.
- `-m` uses BCFtools' recommended (multiallelic) calling model, and `-v` keeps only *variant* sites (without it you would get a line for every base).
- `-Oz -o calls.vcf.gz` writes a compressed VCF file.

A VCF file has a header (lines starting with `##`, then one column-names line starting with `#CHROM`) followed by one line per variant. `bcftools view` shows it: `-h` prints only the header and `-H` only the variants.

#shell(
  ```bash
  bcftools view -H calls.vcf.gz | wc -l
  bcftools view -H calls.vcf.gz | head -n 1 | tr '\t' '\n'
  ```,
  [Counting the variants, and printing one record column by column],
)

#output[
```text
10
MN908947.3
241
.
C
T
225.417
.
DP=33;VDB=0.82756;SGB=-0.693097;MQSBZ=0;MQ0F=0;AC=1;AN=1;DP4=0,0,28,2;MQ=60
GT:PL:DP:AD
1:255,0:30:0,30
```
]

We called ten variants. (On a Mac, `wc -l` puts some spaces in front of the number.) Turning each tab into a new line with `tr` makes one record easy to read. The columns are CHROM, POS, ID, REF, ALT, QUAL, FILTER, INFO, FORMAT, and then the values for our sample. So at position 241 the reference has `C`, our sample has `T`, and the call has a quality (QUAL) of 225. The sample's genotype (`GT`) is `1`, meaning "the first ALT allele", and its allele depths (`AD`) are `0,30`: no reads support C and 30 reads support T.

The INFO column is packed with detail. `bcftools query` pulls out just the fields you want, in the order you choose, to make a readable table. `%POS` means "the POS column", and fields from the sample columns go inside square brackets:

#shell(
  ```bash
  bcftools query -H \
    -f '%POS\t%REF\t%ALT\t%QUAL\t[%DP]\t[%AD]\n' calls.vcf.gz \
    | column -t
  ```,
  [A table of the variant calls],
)

#output[
```text
#[1]POS  [2]REF    [3]ALT        [4]QUAL  [5]sample:DP  [6]sample:AD
241      C         T             225.417  30            0,30
3037     C         T             225.417  30            0,30
14408    C         T             225.417  39            0,39
21764    ATACATGT  AT            228.374  49            4,45
22204    TGA       TGAGCCAGAAGA  228.268  29            8,21
23063    A         T             225.417  38            0,38
23403    A         G             225.417  35            0,35
23604    C         A             225.417  38            0,38
27972    C         T             225.422  35            0,34
28881    G         A             225.417  34            0,34
```
]

#question(title: [Question time])[
  + QUAL is a Phred score, just like base quality: it is $-10 log_10$ of the probability that the site is _not_ really a variant. What probability does a QUAL of 20 correspond to? And a QUAL of 225? (Values around 225 are the most BCFtools will report, which is why so many are identical.)
  + For the insertion at 22204, `AD` is `8,21`: eight reads look like the reference. Why might a read that really carries an insertion not show it? (Think about a read whose end falls in the middle of the insertion.)
  + Run the calling command again without `--ploidy 1`, writing to a different file. What message does `bcftools call` print, and what genotype (`GT`) do the variants get now?
]

== Step 7: did we find the right answer?

Let's compare our calls with `truth.tsv`. To do that, we turn each variant into a single label such as `241:C:T` and sort both lists. For the truth, `tail -n +2` skips the header line, `cut` keeps columns 2 to 4, and `tr` swaps the tabs for colons.

#shell(
  ```bash
  tail -n +2 truth.tsv | cut -f 2-4 | tr '\t' ':' | sort > truth.txt
  bcftools query -f '%POS:%REF:%ALT\n' calls.vcf.gz | sort > calls.txt
  comm truth.txt calls.txt
  ```,
  [Comparing the calls with the truth],
)

`comm` (short for "common") compares two sorted files and prints three columns: lines found *only in the first file* are not indented, lines *only in the second file* are indented once, and lines *in both* are indented twice.

#output[
```text
                14408:C:T
21764:ATACATG:A
        21764:ATACATGT:AT
22204:T:TGAGCCAGAA
        22204:TGA:TGAGCCAGAAGA
                23063:A:T
                23403:A:G
                23604:C:A
                241:C:T
                27972:C:T
                28881:G:A
                3037:C:T
```
]

All eight SNPs match. But the two indels appear to be missed _and_ to be false positives at the same time, because they are written differently. Look closely at the deletion. The truth says `ATACATG` became `A`, and our call says `ATACATGT` became `AT`. Both describe deleting the same six bases, `TACATG`; the call has just carried an extra, unchanged `T` along on both sides.

The same variant can often be written in several ways, so the field agrees on a standard form: as *short* as possible, and shifted as far *left* as possible @tan2015unified. This is called *normalisation*, and `bcftools norm` does it for us. Always normalise before comparing variants with another file or a database.

#shell(
  ```bash
  bcftools norm -f reference.fasta -Oz -o sample.vcf.gz calls.vcf.gz
  bcftools index -t sample.vcf.gz
  bcftools query -f '%POS:%REF:%ALT\n' sample.vcf.gz | sort > calls.txt
  comm truth.txt calls.txt
  ```,
  [Normalising the variants and comparing again],
)

Now every line is indented twice: all ten planted variants are found, and there are no false positives. `bcftools index -t` makes a `.tbi` index, which IGV needs in a moment. To count instead of look, add options to `comm` to hide columns: `comm -12` shows only lines in both files, `comm -23` only lines unique to the truth (missed variants) and `comm -13` only lines unique to the calls (false positives). Pipe each into `wc -l`.

#question(title: [Question time])[
  + Use `comm` and `wc -l` to count the recovered variants, missed variants and false positives in `sample.vcf.gz`.
  + Write out the normalised form of the insertion. Why is `T` to `TGAGCCAGAA` "shorter" than `TGA` to `TGAGCCAGAAGA`, even though both insert the same nine bases?
  + Look up D614G or N501Y. What does each one do to the spike protein, and why were scientists so interested in them?
]

== Step 8: look at the evidence in IGV

Numbers are great, but you should always *look* at your alignments too. The Integrative Genomics Viewer (IGV) @robinson2011igv is a genome browser that shows reads stacked against the reference. You can install IGV Desktop from #link("https://igv.org/download/"), or use IGV-Web in your browser at #link("https://igv.org/app") without installing anything.

In *IGV-Web*:
+ Choose *Genome* > *Local File* and select `reference.fasta` and `reference.fasta.fai` _together_ (hold down Cmd on a Mac or Ctrl on Windows to select two files).
+ Choose *Tracks* > *Local File* and select `sample.bam` and `sample.bam.bai` together.
+ Do the same for `sample.vcf.gz` and `sample.vcf.gz.tbi`.

In *IGV Desktop*, use *Genomes* > *Load Genome from File* for the reference, then *File* > *Load from File* for the BAM and VCF. IGV Desktop finds index files on its own if they are in the same folder.

WSL users: your Linux files are not in your normal Windows folders. Run `explorer.exe .` to open the current folder in Windows; from there you can drag the files into IGV or copy them to your Downloads folder.

Type a position into the search box, such as `MN908947.3:23380-23430`, and press Enter to jump to D614G. The coverage track at the top shows the depth, and the reads appear underneath as grey bars. Any base that differs from the reference is coloured, and the VCF track marks each of our calls with a coloured bar.

#question(title: [Question time])[
  + At D614G (position 23403), what colour is the variant base, and roughly what fraction of reads carry it? Find a single coloured base somewhere that appears in only one read. What is it likely to be, and why did `bcftools` not call it?
  + Go to `MN908947.3:21740-21790` (the deletion) and `MN908947.3:22180-22230` (the insertion). How does IGV draw each one?
  + Go to `MN908947.3:1-600`. Describe the coverage track. Does this match what you found with `samtools depth`?
]

= Automating the pipeline

You have now typed about twenty commands. Imagine doing that for 100 samples, without a single typo! Instead, we put the commands in a script, as you did in the #link("https://aru-life-sciences.github.io/bioinformatics/general/scripting/pdf/scripting.pdf")[scripting] tutorial. A script is also a precise record of exactly what you did, which makes your analysis *reproducible*.

#shell(
  ```bash
  curl -O $BASE/run_pipeline.sh
  less run_pipeline.sh
  ```,
  [Downloading the pipeline script and reading it (press `q` to quit `less`)],
)

Read the script from top to bottom: every step has a comment. Some things to notice:

- `set -euo pipefail` near the top makes the script *stop at the first error* (`-e`), treat a misspelt variable name as an error (`-u`), and notice when a command fails in the middle of a pipe (`pipefail`). Without it, bash happily carries on after a failure and you get a pile of empty or half-finished files.
- `SAMPLE="${1:-sample}"` takes the sample name from the first argument you give the script, or uses `sample` if you give none. The read files are expected to be called `SAMPLE_R1.fastq.gz` and `SAMPLE_R2.fastq.gz`, and the results go into a folder called `results_SAMPLE`.
- `bwa mem` is piped straight into `samtools sort`, so the large SAM file is never written to disk.
- The messages from each tool go into log files (`2> ...log`), which keeps the screen tidy but leaves a record if anything goes wrong.

Here is the heart of the script, the mapping and calling steps:

#shell(
  ```bash
  bwa mem -t "$THREADS" -R "@RG\tID:${SAMPLE}\tSM:${SAMPLE}" \
    "$REF" "$OUT/trimmed_R1.fastq.gz" "$OUT/trimmed_R2.fastq.gz" \
    2> "$OUT/bwa_mem.log" \
    | samtools sort -o "$OUT/$SAMPLE.bam" -
  samtools index "$OUT/$SAMPLE.bam"
  ...
  bcftools mpileup -f "$REF" -a AD,DP "$OUT/$SAMPLE.bam" \
    2> "$OUT/mpileup.log" \
    | bcftools call --ploidy 1 -mv \
    | bcftools norm -f "$REF" -Oz -o "$OUT/$SAMPLE.vcf.gz" \
    2> "$OUT/norm.log"
  ```,
  [An excerpt from `run_pipeline.sh`],
)

Make the script executable (remember the permissions tutorial?) and run it:

#shell(
  ```bash
  chmod +x run_pipeline.sh
  ./run_pipeline.sh
  ```,
  [Running the whole pipeline],
)

#output[
```text
Sample: sample (results will be in results_sample/)
1. Checking and trimming reads
2. Indexing the reference
3. Mapping reads
4. Summarising the mapping
5. Calling variants
6. Making a table of variants
7. Comparing calls with truth.tsv

Summary for sample
7760 + 0 primary mapped (97.00% : N/A)
Mean depth:      38.7579
Variants called: 10
Planted variants found:  10
Planted variants missed: 0
False positives:         0
Variant table: results_sample/variants.tsv
```
]

The whole pipeline takes a couple of seconds. Look inside `results_sample/` with `ls` to see every file it made. Now see what `set -e` does by giving it a sample that does not exist:

#shell(
  ```bash
  ./run_pipeline.sh typo
  ```,
  [The script stops at the first error],
)

#output[
```text
Sample: typo (results will be in results_typo/)
1. Checking and trimming reads
[ERRO] stat typo_R1.fastq.gz: no such file or directory
```
]

#question(title: [Question time])[
  + Which line would you change to make `bwa mem` use four processor cores?
  + Make a copy of the script called `run_pipeline_mm2.sh` and change it to map with `minimap2 -ax sr` instead of `bwa mem`. Run it. Do you get the same ten variants?
  + Why is it better to keep `reference.fasta` and the settings in variables at the top of the script, rather than typing the file name into every command?
]

= Extensions

== How much data do you need?

Sequencing costs money, so a common question is "how much sequencing is enough?". We can answer it by throwing reads away. `seqkit sample -p 0.1` keeps a random 10% of the reads; using the same seed (`-s 11`) for both files keeps the pairs together. This `for` loop makes smaller and smaller datasets and runs the pipeline on each:

#shell(
  ```bash
  for frac in 0.5 0.25 0.1 0.05 0.02; do
    seqkit sample -p $frac -s 11 sample_R1.fastq.gz \
      -o sub${frac}_R1.fastq.gz
    seqkit sample -p $frac -s 11 sample_R2.fastq.gz \
      -o sub${frac}_R2.fastq.gz
    ./run_pipeline.sh sub$frac
  done
  ```,
  [Downsampling the reads and rerunning the pipeline],
)

#question(title: [Question time])[
  + Fill in this table from the summaries the script prints.

    #table(
      columns: 5,
      inset: 5pt,
      table.header([*Fraction*], [*Mean depth*], [*Found*], [*Missed*], [*False positives*]),
      [1 (all)], [38.8], [10], [0], [0],
      [0.5], [], [], [], [],
      [0.25], [], [], [], [],
      [0.1], [], [], [], [],
      [0.05], [], [], [], [],
      [0.02], [], [], [], [],
    )
  + At what depth do variants start to be missed? Which kind of variant is lost first, and why might that be? (Look in `results_sub0.1/missed.txt`.)
  + At the lowest depth you should find some false positives. Look at their QUAL and DP in `results_sub0.02/variants.tsv`. What are they likely to be?
  + `bcftools view -H -i 'QUAL>=20' results_sub0.02/sub0.02.vcf.gz` keeps only calls with QUAL of at least 20. Does this remove the false positives? What else does it remove? What does this tell you about choosing a filter?
]

== More things to try

- *Plot the depth.* Save the depth at every position with `samtools depth -a sample.bam > depth.tsv`, then plot it in R: `d <- read.table("depth.tsv")` and `plot(d$V2, d$V3, type = "l")`. Can you see the low depth at the ends?
- *Real data.* Most SARS-CoV-2 genomes were sequenced from PCR *amplicons* (overlapping PCR products tiled along the genome) rather than random fragments. Have a think about how that would change the coverage pattern, and why the PCR primers would need trimming.

#further(title: [Where next?])[
  Real projects use the same steps at a larger scale. Other popular variant callers include GATK, FreeBayes and DeepVariant, and for SARS-CoV-2 amplicon data there are dedicated pipelines such as iVar. When you have hundreds of samples, *workflow managers* such as Snakemake and Nextflow run a pipeline like ours over every sample, in parallel, and restart cleanly if something fails. The nf-core project shares ready-made Nextflow pipelines, including `nf-core/viralrecon` for viral genomes.
]

#bibliography("./reads_to_variants.bib")
