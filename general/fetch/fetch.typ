#import "../../typst/format.typ": conf, formatter, shell, question, watchout, further, my_pagebreak

#show: doc => conf(
  title: [Fetching and unpacking data],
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

= Outcomes

#text(weight: "bold")[By the end of this document, you should be able to]:

+ Download files from the internet using `curl` (and know that `wget` exists)
+ Fetch real sequences from public databases such as UniProt, ENA and NCBI
+ Compress and decompress files with `gzip` and `gunzip`, and look inside a
  compressed file without unpacking it
+ Bundle and unpack whole folders using `tar` and `zip`
+ Check that a download is complete and correct using checksums

= Introduction

So far, every file we have used is one we made ourselves. Real biological data
lives on the servers of public databases such as UniProt (proteins), the European
Nucleotide Archive (ENA) and NCBI (nucleotide sequences and whole genomes). The
first step in almost every bioinformatics analysis is to _fetch_ that data.

Biological data files are also big: a bacterial genome is a few million letters
long, a human genome about three billion, and raw sequencing reads are larger
still. So data is almost always _compressed_ before it is shared, and you will
constantly see file names ending in `.gz`, `.tar.gz` or `.zip`.

#shell(
  ```bash
  mkdir fetch_tutorial
  cd fetch_tutorial
  ```,
  [Make a folder for this tutorial and move into it.],
)

= Downloading with `curl`

`curl` ('client URL') fetches data from a web address (a URL), and is already
installed on macOS and Ubuntu/WSL. Given just a URL, it prints whatever is there
to the screen (STDOUT). To save it instead, use `-o` to choose a file name, or
`-O` to use the name at the end of the URL. (Redirecting with `>`, as in the
redirection tutorial, works too.)

#shell(
  ```bash
  # print human haemoglobin alpha (UniProt P69905) to the screen
  curl https://rest.uniprot.org/uniprotkb/P69905.fasta
  # -o (lower case) saves it with a name of your choice
  curl -o hba.fasta https://rest.uniprot.org/uniprotkb/P69905.fasta
  # -O (upper case) uses the name in the URL: P69905.fasta
  curl -O https://rest.uniprot.org/uniprotkb/P69905.fasta
  # count the amino acids, as in the file manipulation tutorial
  grep -v '>' hba.fasta | tr -d '\n' | wc -m
  # 142
  ```,
  [Fetching a protein sequence. From here on, the output of a command is shown
    as a comment underneath it.],
)

When `curl` saves a file it shows a small progress table; add `-s` (silent) to
hide it. Notice how readable the UniProt address is: you can build it yourself
from any accession.

#watchout(
  title: [Comments on a Mac],
  [
    Lines starting with `#` are comments: notes and output for you to read,
    not commands to type. If you paste them into zsh on a Mac, you will see
    `zsh: command not found: #`. This is harmless, but you can make zsh
    ignore comments (as bash does) by running `setopt interactivecomments`.
    The shell environment tutorial shows how to make this permanent.
  ],
)

Next, a whole viral genome: the first published SARS-CoV-2 genome, from ENA. The
command is too long for one line, so we split it with a backslash. The backslash
must be the very last character on the line, with no space after it.

#shell(
  ```bash
  # a backslash at the end of a line means 'carry on to the next line'
  curl -s -o sars_cov_2.fasta \
    https://www.ebi.ac.uk/ena/browser/api/fasta/MN908947.3
  grep -c '>' sars_cov_2.fasta
  # 1
  grep -v '>' sars_cov_2.fasta | tr -d '\n' | wc -m
  # 29903
  ```,
  [Download the SARS-CoV-2 reference genome (ENA accession MN908947.3): one
    sequence, 29,903 bases long.],
)

== Following redirects with `-L`

Websites reorganise, and old addresses are often _redirected_ to new ones. Your
web browser follows redirects without you noticing, but `curl` only does so if
you add `-L` (for 'location').

#shell(
  ```bash
  # an old-style UniProt address
  curl -o old.fasta https://www.uniprot.org/uniprot/P69905.fasta
  # wc -c counts the bytes (characters) in a file. It's empty!
  wc -c old.fasta
  # 0 old.fasta
  curl -L -o old.fasta https://www.uniprot.org/uniprot/P69905.fasta
  wc -c old.fasta
  # 233 old.fasta
  ```,
  [Without `-L`, `curl` saves an empty file. (Run `curl -I` on the old
    address to see the server's reply: `301`, meaning 'moved permanently'.)],
)

`curl` also doesn't complain when something goes wrong. If you mistype an
accession, the database sends back an error message, and `curl` happily saves
_that_ as your 'FASTA' file. Adding `-f` (fail) makes `curl` stop with an error
instead. A good habit is to use `curl -fL -o` for every download.

#shell(
  ```bash
  # a typo: MN90894.3 instead of MN908947.3
  curl -s -o oops.fasta \
    https://www.ebi.ac.uk/ena/browser/api/fasta/MN90894.3
  cat oops.fasta
  # timestamp=1795872189809
  # status=404
  # error=Not Found
  # message=MN90894.3 not found.
  # path=/ena/browser/api/fasta/MN90894.3
  curl -f -o oops2.fasta \
    https://www.ebi.ac.uk/ena/browser/api/fasta/MN90894.3
  # curl: (56) The requested URL returned error: 404
  ```,
  [`404` means 'not found'. With `-f`, no file is saved. (The number in
    brackets may be different on your computer.)],
)

You will also see `wget` in other tutorials. It does a similar job (`wget URL`
saves the file and follows redirects automatically) and comes with Ubuntu, but it
is _not_ installed on macOS. `curl` works on both.

#question(
  [
    + Human haemoglobin beta has the UniProt accession P68871. Download it as
      `hbb.fasta`. How many amino acids long is it?
    + ENA accession J01415.2 is the human mitochondrial genome. Download it
      and count its bases.
    + What would `curl -O` have called the SARS-CoV-2 file? Why is `-o` more
      helpful here?
  ],
  title: [Questions],
)

= Compressed files: `gzip` and `gunzip`

Let's download a complete bacterial genome, _Escherichia coli_ K-12, from NCBI,
along with NCBI's list of checksums (more on those later). The address is very
long, so we save the start of it in _variables_ and reuse them (variables are
explained properly in the shell environment tutorial).

#shell(
  ```bash
  NCBI=https://ftp.ncbi.nlm.nih.gov/genomes/all/GCF/000/005/845
  DIR=$NCBI/GCF_000005845.2_ASM584v2
  # $DIR is replaced by the address we saved
  curl -O $DIR/GCF_000005845.2_ASM584v2_genomic.fna.gz
  curl -O $DIR/md5checksums.txt
  ```,
  [Download the _E. coli_ K-12 genome. Use tab completion for long names!],
)

`.fna` means 'FASTA nucleic acid', and `.gz` means the file is compressed with
`gzip`. If you `cat` a `.gz` file you will only see gibberish. Instead,
`gunzip -c` unpacks it on the fly and sends the text to STDOUT, leaving the file
untouched, so we can pipe it into the commands we already know. Many
bioinformatics programs can also read `.gz` files directly, so you often never
need to unpack them, which saves a lot of disk space.

#shell(
  ```bash
  gunzip -c GCF_000005845.2_ASM584v2_genomic.fna.gz | head -n 1
  # >NC_000913.3 Escherichia coli str. K-12 substr. MG1655, complete genome
  gunzip -c GCF_000005845.2_ASM584v2_genomic.fna.gz | grep -v '>' \
    | tr -d '\n' | wc -m
  # 4641652
  ```,
  [Looking inside a compressed file, without unpacking it.],
)

To unpack a file, use `gunzip`; to compress one, use `gzip`. Both replace the
original file, unless you add `-k` (keep).

#shell(
  ```bash
  # unpack, keeping the .gz file too
  gunzip -k GCF_000005845.2_ASM584v2_genomic.fna.gz
  # compare the sizes: about 1.3M compressed, 4.5M unpacked
  ls -lh
  # compress: sars_cov_2.fasta is replaced by sars_cov_2.fasta.gz
  gzip sars_cov_2.fasta
  # ...and unpack it again
  gunzip sars_cov_2.fasta.gz
  ```,
  [Unpacking and compressing files.],
)

#watchout(
  title: [zcat on a Mac],
  [
    On Linux, `zcat` does the same job as `gunzip -c`. On macOS, `zcat`
    expects old-style `.Z` files and gives a confusing error:
    ```
    zcat: can't stat: hba.fasta.gz (hba.fasta.gz.Z): No such file or directory
    ```
    Use `gunzip -c` (works everywhere) or `gzcat` (macOS only) instead.
  ],
)

= Bundles of files: `tar` and `zip`

`gzip` compresses a single file. To share a whole folder, it is first bundled into
one _archive_ file with `tar`, and then compressed. This is why so much data comes
as `.tar.gz` (or `.tgz`).

#shell(
  ```bash
  mkdir sequences
  cp hba.fasta sars_cov_2.fasta sequences/
  # c = create, z = gzip it, f = the archive's file name
  tar -czf sequences.tar.gz sequences
  # t = list what is inside, without unpacking
  tar -tzf sequences.tar.gz
  # sequences/
  # sequences/sars_cov_2.fasta
  # sequences/hba.fasta
  # x = extract. -C says which folder to unpack into
  mkdir unpacked
  tar -xzf sequences.tar.gz -C unpacked
  ```,
  [Creating, listing and extracting a `.tar.gz` archive.],
)

To remember the letters: #strong[c]reate a #strong[z]ipped #strong[f]ile, and
e#strong[x]tract a #strong[z]ipped #strong[f]ile. Add `v` (verbose) to see more
detail. The `f` must come last, because the file name follows it:
`tar -cfz data.tar.gz data` makes an archive called `z`! Always list an archive
from someone else before extracting it, as some unpack hundreds of files straight
into your current folder.

`.zip` files are common on Windows. On Ubuntu/WSL, `zip` and `unzip` may not be
installed; if you get `command not found`, install them with
`sudo apt install zip unzip` (`sudo` is explained in the permissions tutorial).

#shell(
  ```bash
  # -r (recursive) includes everything inside the folder
  zip -r sequences.zip sequences
  # list the contents, then unpack into a folder called unzipped
  unzip -l sequences.zip
  unzip sequences.zip -d unzipped
  ```,
  [Creating, listing and extracting a `.zip` archive.],
)

#question(
  [
    + Roughly how many times smaller is the compressed _E. coli_ genome?
    + Use `gunzip -c` and `grep` to count the sequences in the compressed
      genome.
    + What extra information does `tar -tvzf` give you?
    + Make `my_sequences.tar.gz` containing `hbb.fasta` and the
      mitochondrial genome, then list its contents.
  ],
  title: [Questions],
)

= Checking downloads with checksums

Downloads can go wrong without telling you: a wobbly Wi-Fi connection can leave
you with a file that is cut short but looks fine. A _checksum_ is a short
'fingerprint' calculated from every byte of a file. Change one letter and the
fingerprint is completely different. Databases publish checksums next to their
files so you can check your copy. MD5 is the most common type.

#shell(
  ```bash
  # Linux (and recent macOS). On any Mac, md5 also works.
  md5sum GCF_000005845.2_ASM584v2_genomic.fna.gz
  # c13d459b5caa702ff7e1f26fe44b8ad7  GCF_000005845.2_ASM584v2_genomic.fna.gz
  # look up the expected checksum in NCBI's list
  grep ASM584v2_genomic.fna.gz md5checksums.txt
  # c13d459b5caa702ff7e1f26fe44b8ad7  ./GCF_000005845.2_ASM584v2_genomic.fna.gz
  # or save that line, and let md5sum compare them for you
  grep ASM584v2_genomic.fna.gz md5checksums.txt > genome.md5
  md5sum -c genome.md5
  # ./GCF_000005845.2_ASM584v2_genomic.fna.gz: OK
  ```,
  [The fingerprints match, so the download is perfect. SHA-256 is a stronger
    type of checksum: use `shasum -a 256 FILE` on either system.],
)

#watchout(
  title: [Check straight away],
  [
    Check checksums _immediately_ after downloading. If you unpack a `.gz`
    file and compress it again, its checksum changes, even though the
    sequence inside is identical, because `gzip` stores the file's name and
    time inside it.
  ],
)

#question(
  [
    + Copy `hba.fasta` to `hba_copy.fasta`, add one letter with
      `echo "A" >> hba_copy.fasta`, and compare their checksums.
    + Run `md5sum *.fasta` (or `md5 *.fasta`). Which of your files are
      identical, even though they have different names?
    + Two students download the same file but get different checksums.
      Suggest what might have happened.
  ],
  title: [Questions],
)

#further(
  [
    - The #link("https://curl.se/docs/manpage.html")[`curl` manual], or `man curl`.
    - #link("https://www.uniprot.org/help/api")[UniProt's] and
      #link("https://ena-docs.readthedocs.io/en/latest/retrieval/programmatic-access/browser-api.html")[ENA's]
      guides to downloading data.
    - #link("https://ftp.ncbi.nlm.nih.gov/genomes/")[NCBI's genome download area]:
      have a look around in your web browser.
  ],
)
