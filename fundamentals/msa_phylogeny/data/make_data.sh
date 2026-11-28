#!/usr/bin/env bash
# Rebuild the fallback files for the "Multiple sequence alignment and
# phylogenetic trees" tutorial (msa_phylogeny.typ).
#
#   globins.fasta     10 globins downloaded from UniProt (raw headers)
#   globins.aln       Clustal Omega alignment (Clustal format, the
#                     EMBL-EBI web defaults: residue numbers, sequences
#                     in "aligned" order)
#   globins_nj.nwk    neighbour-joining tree from ClustalW, with the
#                     same defaults as EMBL-EBI Simple Phylogeny
#                     (no distance correction, gaps kept)
#
# Needs: curl, clustalo (1.2.4) and clustalw2 (2.1), e.g. from
#   conda create -n msa -c conda-forge -c bioconda clustalo clustalw
# Run from inside the data/ directory.
set -euo pipefail

# 9 vertebrate beta-globins + human alpha-globin (the outgroup)
IDS="P68871,P68873,P02088,P02070,P02062"
IDS="$IDS,P02106,P02112,P02132,Q90486,P69905"
URL="https://rest.uniprot.org/uniprotkb/accessions"
curl -s "$URL?accessions=$IDS&format=fasta" > globins.fasta

# keep just the UniProt entry name (e.g. HBB_HUMAN) as the header
sed 's/^>sp|[^|]*|\([^ ]*\).*/>\1/' globins.fasta > globins_short.fasta

clustalo -i globins_short.fasta --outfmt=clu --resno \
  --output-order=tree-order --force -o globins.aln

# clustalw2 writes its tree next to the input, so work on a copy
cp globins.aln tmp_nj.aln
clustalw2 -INFILE=tmp_nj.aln -TREE -OUTPUTTREE=phylip \
  -CLUSTERING=NJ > /dev/null
tr -d '\n' < tmp_nj.ph > globins_nj.nwk
echo >> globins_nj.nwk

rm -f globins_short.fasta tmp_nj.aln tmp_nj.ph
