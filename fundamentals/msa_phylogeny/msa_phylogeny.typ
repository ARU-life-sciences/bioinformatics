#import "../../typst/format.typ": conf, formatter, shell, watchout, question, my_pagebreak, further

#show: doc => conf(
  title: [Multiple sequence alignment and phylogenetic trees],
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

= Outcomes

#text(weight: "bold")[By the end of this document, you should be able to]:

+ Download protein sequences from UniProt by accession, using `curl`
+ Align several sequences with Clustal Omega at EMBL-EBI
+ Interpret an alignment: conservation symbols, gaps and invariant residues
+ Read a tree written in Newick format and view it in a browser
+ Build a neighbour-joining tree and interpret its topology, branch lengths and root
+ Explain why a guide tree is not a phylogeny, and what bootstrap support means

= Introduction

In the BLAST tutorial you compared *one* sequence against a database, two sequences at a time. A *multiple sequence alignment* (MSA) lines up three or more related sequences so that each column holds residues descended from the same position in a common ancestor. Once sequences are aligned you can see which positions never change (and so are probably essential), and you can measure how different the sequences are, which is the raw material for a *phylogenetic tree*.

We will work with haemoglobin. Each haemoglobin molecule in your red blood cells is made of two alpha and two beta chains, and each chain holds a haem group whose iron atom carries oxygen. We will align beta chains from nine vertebrates, from human to zebrafish. Genes like these, separated by speciation, are called *orthologues*. We add one *paralogue*: human alpha-globin. Alpha and beta globin come from a gene duplication that happened before these vertebrates diverged, so alpha-globin is more distant from every beta-globin than they are from each other. That makes it a useful *outgroup* for rooting the tree.

= Getting the sequences

#align(center, table(
  columns: 4, align: left,
  [*Accession*], [*Entry name*], [*Species*], [*Common name*],
  [`P68871`], [`HBB_HUMAN`], [_Homo sapiens_], [human],
  [`P68873`], [`HBB_PANTR`], [_Pan troglodytes_], [chimpanzee],
  [`P02088`], [`HBB1_MOUSE`], [_Mus musculus_], [house mouse],
  [`P02070`], [`HBB_BOVIN`], [_Bos taurus_], [cow],
  [`P02062`], [`HBB_HORSE`], [_Equus caballus_], [horse],
  [`P02106`], [`HBB_MACGI`], [_Macropus giganteus_], [eastern grey kangaroo],
  [`P02112`], [`HBB_CHICK`], [_Gallus gallus_], [chicken],
  [`P02132`], [`HBB1_XENLA`], [_Xenopus laevis_], [African clawed frog],
  [`Q90486`], [`HBB1_DANRE`], [_Danio rerio_], [zebrafish],
  [`P69905`], [`HBA_HUMAN`], [_Homo sapiens_], [human (*alpha*-globin)],
))

UniProt @uniprot2025 is the main database of protein sequences and their functions. Every entry has a stable *accession* (such as `P68871`) and a more readable *entry name* (`HBB_HUMAN`). Mouse, frog and zebrafish have several beta-globin genes, hence the `1` in their names. As well as the website, UniProt has a REST interface: a set of URLs that return data instead of web pages, which is perfect for `curl`. Try one entry first:

#shell(
  ```bash
  curl -s https://rest.uniprot.org/uniprotkb/P68871.fasta
  ```,
  [Fetch a single UniProt entry in FASTA format],
)

```
>sp|P68871|HBB_HUMAN Hemoglobin subunit beta OS=Homo sapiens
OX=9606 GN=HBB PE=1 SV=2
MVHLTPEEKSAVTALWGKVNVDEVGGEALGRLLVVYPWTQRFFESFGDLSTPDAVMGNPK
VKAHGKKVLGAFSDGLAHLDNLKGTFATLSELHCDKLHVDPENFRLLGNVLVCVLAHHFG
KEFTPPVQAAYQKVVAGVANALAHKYH
```

The header (really one line) packs in a lot: `sp` (a reviewed Swiss-Prot entry), the accession, the entry name, the protein name, the organism (`OS`), its NCBI taxonomy ID (`OX`) and the gene name (`GN`). Now fetch all ten at once. The accessions are stored in a variable, `IDS`, in two steps to keep the lines short:

#shell(
  ```bash
  mkdir globins
  cd globins
  IDS="P68871,P68873,P02088,P02070,P02062"
  IDS="$IDS,P02106,P02112,P02132,Q90486,P69905"
  URL="https://rest.uniprot.org/uniprotkb/accessions"
  curl -s "$URL?accessions=$IDS&format=fasta" > globins.fasta
  grep -c ">" globins.fasta
  ```,
  [Download all ten sequences into one FASTA file],
)

You should get `10`. The course repository has backup copies of everything we use, so set a second variable, `REPO`, pointing at them:

#shell(
  ```bash
  BASE="https://raw.githubusercontent.com/ARU-life-sciences"
  REPO="$BASE/bioinformatics/main/fundamentals/msa_phylogeny/data"
  ```,
  [A shortcut to the backup files],
)

Those long headers will make the tree hard to read, so keep just the entry name. The `sed` command below finds header lines, captures the text between the second `|` and the first space, and replaces the whole line with `>` plus that text:

#shell(
  ```bash
  sed 's/^>sp|[^|]*|\([^ ]*\).*/>\1/' globins.fasta > globins_short.fasta
  grep ">" globins_short.fasta
  ```,
  [Shorten the headers to `>HBB_HUMAN` and so on],
)

#watchout(
  title: [If UniProt is unavailable],
  [Download our copy with `curl -s -O "$REPO/globins.fasta"`, then run the `sed` command above.],
)

= Aligning with Clustal Omega

Clustal Omega @sievers2011fast is one of the most widely used alignment programs. It works in three stages: it estimates how similar every pair of sequences is; it clusters them into a *guide tree*; then it aligns *progressively*, joining the most similar sequences first and adding more distant ones (or groups) step by step, following the guide tree. EMBL-EBI runs it for free through its Job Dispatcher service @madeira2024jdispatcher, which you met in the BLAST tutorial.

+ Go to #strong[https://www.ebi.ac.uk/jdispatcher/msa/clustalo]
+ Make sure the sequence type is set to *protein*.
+ Paste in your sequences (run `cat globins_short.fasta` and copy the output), or use the file upload option.
+ Leave the other parameters at their defaults, and *Submit*.

After a few seconds the results page appears, with tabs including *Tool Output*, *Alignments*, *Guide Tree*, *Phylogenetic Tree*, *Results Viewers* and *Result Files*. Look at the *Alignments* tab first. Note that the sequences are no longer in the order you gave them: by default they are listed in guide-tree order, so similar sequences sit next to each other.

== Reading the alignment

Here is one block of the alignment (columns 81 to 120). The web page shows 60 columns per block; we re-wrapped it to 40 to fit the page.

```
HBA_HUMAN       VDDMPNALSALSDLHAHKLRVDPVNFKLLSHCLLVTLAAH 113
HBB1_XENLA      MDDIKGYYAQLSKYHSETLHVDPLNFKRFGGCLSIALARH 117
HBB1_DANRE      MDNVKNTYAALSVMHSEKLHVDPDNFRLLADCITVCAAMK 118
HBB_CHICK       LDNIKNTFSQLSELHCDKLHVDPENFRLLGDILIIVLAAH 118
HBB_MACGI       LDNLKGTFAKLSELHCDKLHVDPENFKLLGNIIVICLAEH 117
HBB1_MOUSE      LDSLKGTFASLSELHCDKLHVDPENFRLLGNMIVIVLGHH 118
HBB_HORSE       LDNLKGTFAALSELHCDKLHVDPENFRLLGNVLVVVLARH 117
HBB_HUMAN       LDNLKGTFATLSELHCDKLHVDPENFRLLGNVLVCVLAHH 118
HBB_PANTR       LDNLKGTFATLSELHCDKLHVDPENFRLLGNVLVCVLAHH 118
HBB_BOVIN       LDDLKGTFAALSELHCDKLHVDPENFKLLGNVLVVVLARN 116
                :*.: .  : **  *...*:*** **: :.  :    . :
```

The number at the end of each line is how many residues of that sequence you have passed. The bottom line summarises each column:

- `*` (asterisk): *fully conserved*, the same residue in every sequence
- `:` (colon): conserved between residues with *strongly* similar properties (for example the hydrophobic `I`, `L`, `V` and `M`)
- `.` (full stop): conserved between residues with *weakly* similar properties
- a space: no useful conservation

A `-` inside a sequence is a *gap*: that sequence has no residue matching this column, so either it lost residues or the others gained some during evolution. Gaps cost a penalty in the alignment score, so the program only adds them where they make the rest of the alignment much better.

#question(
  [
    + Look at the first block on the web page. `HBA_HUMAN` has a run of six gaps. Alpha chains lack one short helix found in beta chains. Which do you think the gap represents: a deletion in alpha, an insertion in beta, or can't you tell?
    + `HBB_HORSE` and `HBB_MACGI` start with `V` where most others start with `M`. These two sequences were read from purified, mature protein. What happens to the first methionine of many proteins after translation?
    + Human and chimpanzee beta-globins are identical. What does that suggest about how fast this protein changes?
  ],
  title: [Question time],
)

== Invariant residues

Download the alignment in Clustal format from the *Result Files* tab and save it as `globins.aln` in your `globins` folder, or fetch our copy with `curl -s -O "$REPO/globins.aln"`. Conservation lines are the only lines starting with a space, so you can count the fully conserved columns:

#shell(
  ```bash
  grep "^ " globins.aln | tr -cd '*' | wc -c
  ```,
  [Count the `*` columns in the alignment],
)

This gives 26 invariant columns out of 150. Two of them are histidines: `H` at position 64 and position 93 of human beta-globin (in the block above, the `H` under the fourth `*`). Biochemists number haemoglobin without its first methionine, so you will see them in textbooks as His63 and His92.

#question(
  [
    + Find both invariant histidines in the alignment. Using a textbook or UniProt (the "Function" and "Features" sections of `P68871`), find out what they do. Why might natural selection never have let them change, in more than 400 million years since these lineages separated?
    + The sickle-cell mutation changes the glutamate at column 7 (Glu6 in textbook numbering) to valine. What do the other species have in this column? Does that mean a change here must be harmless? Explain.
    + Most of the other invariant columns are hydrophobic residues (`L`, `V`, `F`, `W`, `A`), plus a couple of glycines (`G`) and prolines (`P`). Suggest why, thinking about how the chain folds and where the haem sits.
  ],
  title: [Question time],
)

= Trees and Newick format

Trees are stored as text in *Newick format*. Here is a small example:

```
((human:0.01,chimp:0.01):0.06,mouse:0.12,(cow:0.10,horse:0.09):0.02);
```

- Brackets enclose a *clade*: a group of tips that share a common ancestor.
- Commas separate the members of a clade.
- A number after a colon is a *branch length*. In our trees, it is the estimated number of amino-acid changes per site along that branch.
- A label or number straight after a closing bracket names that internal node; programs often put *bootstrap support* there.
- The semicolon ends the tree.

The top level here has three members (the human-chimp clade, mouse and the cow-horse clade), which is how programs write *unrooted* trees.

To view a tree, open #link("https://icytree.org")[IcyTree] @vaughan2017icytree, choose *File* then *Enter trees directly*, and paste in the Newick text. (#link("https://itol.embl.de")[iTOL] is a more powerful alternative.) In IcyTree, holding *Shift* and clicking a branch re-roots the tree on that branch, and the *Style* menu lets you choose what text to show at the tips and internal nodes.

#question(
  [
    + Paste the example into IcyTree. Which tip has the longest branch?
    + Write the Newick string for a tree that adds `kangaroo` (branch length 0.2) as the closest relative of the five other mammals together.
    + Look at the *Guide Tree* tab of your Clustal Omega results (the guide tree file, in Newick format, can also be downloaded from *Result Files*). Which two sequences does it join first, and why does that make sense for building an alignment?
  ],
  title: [Question time],
)

= Building a phylogenetic tree

The *Phylogenetic Tree* tab shows a tree built from the *finished* alignment by the neighbour-joining (NJ) method @saitou1987neighbor. NJ turns the alignment into a table of distances between every pair of sequences, then repeatedly joins the closest pair. For more control, go to the *Results Viewers* tab and click *Send to Simple Phylogeny*. This sends your alignment to EMBL-EBI's #link("https://www.ebi.ac.uk/jdispatcher/phylogeny/simple_phylogeny")[Simple Phylogeny] tool, which has a few options:

- *Distance correction*: corrects for several changes having happened at the same site, which simple counts underestimate. It stretches long branches.
- *Exclude gaps*: ignores every column that has a gap in any sequence.
- *Clustering method*: neighbour-joining or UPGMA. UPGMA assumes every lineage evolves at the same rate (a "molecular clock"); NJ does not.
- *Percent Identity Matrix*: also reports the percentage of identical residues for every pair.

Run it once with the defaults, then again with *distance correction* and *exclude gaps* switched on. For each run, copy the tree from the results (Newick, also called PHYLIP tree format) into IcyTree and re-root it by Shift-clicking the branch leading to `HBA_HUMAN`, our outgroup.

#watchout(
  title: [Root before you read],
  [Neighbour-joining trees are *unrooted*: they show relationships, not which node is oldest. Viewers still have to draw them from somewhere, so whatever "root" you first see is arbitrary. Only read the tree as a history (who branched off first) after rooting it on an outgroup.],
)

To compare your trees with what we know about these animals, fetch the tree we would *expect* if beta-globin had simply evolved along with the species (from TimeTree @kumar2017timetree), and open it in IcyTree too:

#shell(
  ```bash
  curl -s -O "$REPO/expected_tree.nwk"
  cat expected_tree.nwk
  ```,
  [Download the expected tree],
)

Here is how identical human beta-globin is to each of the others (calculated with Clustal Omega), alongside how long ago each species shared a common ancestor with us, according to TimeTree:

#align(center, table(
  columns: 3, align: (left, center, center),
  [*Compared with* `HBB_HUMAN`], [*Identity (%)*], [*Split from human (million years ago)*],
  [chimpanzee], [100.0], [6.5],
  [cow], [84.1], [89],
  [horse], [83.6], [89],
  [mouse], [80.3], [84],
  [kangaroo], [74.0], [159],
  [chicken], [69.4], [319],
  [frog], [45.2], [352],
  [zebrafish], [49.7], [435],
  [human alpha-globin], [38.7], [(gene duplication)],
))

#question(
  [
    + In your rooted default tree, are the mammals grouped together? Are human, chimp and mouse (Euarchontoglires) grouped apart from cow and horse (Laurasiatheria), as in the expected tree?
    + Where are the frog and the zebrafish? Did switching on distance correction and exclude gaps change this?
    + From the table, does identity fall steadily with time since divergence? Find two pairs where it does not. What might make one lineage's protein change faster than another's?
    + Which branches in your tree are longest? Relate this to your answer above.
    + Why are the human and chimpanzee branches of length zero?
  ],
  title: [Question time],
)

= How much should you trust a tree?

*A guide tree is not a phylogeny.* Clustal Omega builds its guide tree quickly from rough similarity scores, *before* the sequences are aligned, and only to decide the order in which to align them. It uses no model of how proteins evolve and gives no measure of confidence. It is a useful by-product, not a result.

Even a tree built from the final alignment is an *estimate* from limited data: here, one gene of about 147 residues. Two common problems are *rate variation*, where some lineages (such as rodents) change faster than others, and *long-branch attraction*, where fast-evolving sequences are wrongly drawn together because they have independently picked up similar changes. Gene trees can also differ from species trees for real biological reasons: the globin family has duplicated and been lost many times, and the "beta-globin" of a frog or a fish may not be the exact counterpart of ours.

The usual way to measure confidence is the *bootstrap* @felsenstein1985confidence. The program makes a new alignment of the same length by picking columns at random from the real one (some picked twice, some not at all), builds a tree from it, and repeats this, say, 1,000 times. The bootstrap value of a clade is the percentage of those trees that contain it. Values above about 70% are usually taken as reasonable support and above 95% as strong. Bootstrap measures whether the *data consistently* point to a clade, not whether the clade is *true*. When we bootstrapped our default NJ tree 1,000 times with ClustalW (the program behind Simple Phylogeny), human plus chimp appeared in every replicate, but a clade of human, chimp, cow and horse that leaves out mouse, which contradicts the species tree, still appeared in 82% of them.

#question(
  [
    + In your own words, why can a wrong clade have high bootstrap support?
    + Suggest two ways to get a more reliable tree of these animals. (Think about the data and the method.)
    + Clustal Omega's guide tree and the NJ tree in the *Phylogenetic Tree* tab were built from the same sequences. Compare them. Where do they disagree?
  ],
  title: [Question time],
)

#further(
  [
    - Model-based methods such as maximum likelihood (for example the #link("http://iqtree.cibiv.univie.ac.at/")[IQ-TREE web server]) choose a model of protein evolution and can compute bootstrap support, and are the standard for publishable trees.
    - #link("https://timetree.org")[TimeTree] lets you look up when any two species diverged.
    - Fallback copies of the alignment (`globins.aln`) and default NJ tree (`globins_nj.nwk`) are in the same `data` folder, in case EMBL-EBI is unavailable.
  ],
)

#bibliography("./msa_phylogeny.bib")
