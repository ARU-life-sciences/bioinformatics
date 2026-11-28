#import "../../typst/format.typ": conf, formatter, shell, question, watchout, further, my_pagebreak

#show: doc => conf(
  title: [Writing shell scripts],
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

+ Write, save and run a bash script
+ Use variables, quoting and command substitution (`$(...)`)
+ Repeat a task for many files with a `for` loop
+ Give a script information when you run it (`$1`), and make decisions with `if`
+ Make your scripts safer with `set -euo pipefail`
+ Put all of this together to summarise a folder of FASTA files

= Introduction

A _script_ is a text file of commands, which the shell runs one after another
from top to bottom. Anything you can type at the prompt can go in a script.
Scripts _save time_ (write the steps once, run them on 2 files or 2,000), they
are _reproducible_ (an exact record of what you did, like the methods section of
your analysis), and they _reduce mistakes_ (no more retyping long commands).

We will write our scripts for bash, even on a Mac where your shell is zsh. Bash is
installed on every Mac and Linux computer, and almost all bioinformatics scripts
are written for it. This is the last tutorial in the series, and it uses ideas
from all of the earlier ones.

= Setting up

We need some FASTA files to work on. Rather than building them line by line with
`echo`, we will use a _here document_ ('heredoc'): everything between the first
line and the line containing only `EOF` is written into the file.

#shell(
  ```bash
  mkdir scripting_tutorial
  cd scripting_tutorial
  mkdir fasta
  cat > fasta/sample_A.fasta << 'EOF'
  >A_seq1
  ATGGCGTACGTTAGCTAA
  >A_seq2
  ATGCCGTTAGGCTAA
  >A_seq3
  ATGAAACCCGGGTTTTAG
  EOF
  cat > fasta/sample_B.fasta << 'EOF'
  >B_seq1
  ATGTTTGGGCCCAAATAA
  >B_seq2
  ATGCGCGCGTAG
  EOF
  cat > fasta/sample_C.fasta << 'EOF'
  >C_seq1
  ATGGGGCCCCAAAATTTTGGGGCCCC
  AAAATTTTGGGGCCCCAAAATAA
  >C_seq2
  ATGTGTGTGTGTTAG
  >C_seq3
  ATGCATCATCATCATTGA
  >C_seq4
  ATGAAAAAAAAATAA
  EOF
  ```,
  [Make a folder of three FASTA files. While you type, the prompt changes to
    `heredoc>` (zsh) or `>` (bash) until you type `EOF`. Notice that `C_seq1`
    is split over two lines.],
)

= Your first script

Open a new file called `first_script.sh` in `nano` (see the viewing tutorial),
type in these lines, then save and exit.

#shell(
  ```bash
  #!/bin/bash
  # My first script: print a greeting and the date
  echo "Hello! Today is:"
  date
  ```,
  [The contents of `first_script.sh`.],
)

The first line is the shebang from the permissions tutorial. Any other line
starting with `#` is a _comment_, which the shell ignores. Use comments to
explain what your script does and why; your future self will thank you! Run it
with `bash first_script.sh` (or make it executable with `chmod u+x` and use
`./first_script.sh`), and it prints the greeting followed by today's date. As in
the earlier tutorials, the output of commands below is shown as comments, which
you don't need to type.

= Variables, quoting and command substitution

We met variables in the shell environment tutorial. In scripts they are used
everywhere, to store file names, settings and results. Inside *double quotes*,
a variable is replaced by its value; inside *single quotes*, everything is
printed exactly as written. Always put double quotes around a variable when you
use it. To see why, save this as `variables.sh` and run it.

#shell(
  ```bash
  #!/bin/bash
  # store some information in variables
  gene="BRCA2"
  file="my sequences.fasta"
  echo "Gene: $gene"
  echo 'Single quotes print $gene literally'
  # make an empty file whose name contains a space
  touch "$file"
  # without quotes, bash splits the name at the space
  ls $file
  # with quotes, it is kept in one piece
  ls "$file"
  ```,
  [The contents of `variables.sh`.],
)

#shell(
  ```bash
  bash variables.sh
  # Gene: BRCA2
  # Single quotes print $gene literally
  # ls: my: No such file or directory
  # ls: sequences.fasta: No such file or directory
  # my sequences.fasta
  ```,
  [Without quotes, `ls` looked for two files, `my` and `sequences.fasta`. On
    Linux the error reads `ls: cannot access 'my'`.],
)

There must be no spaces around the `=`: with `gene = "BRCA2"`, bash tries to run a
command called `gene`. Names can contain letters, numbers and underscores. Use
lower case for your own variables, so you never accidentally replace an
environment variable such as `PATH`.

Often we want to store the _output_ of a command. Wrapping a command in `$( )`
runs it and swaps in whatever it prints. This is called _command substitution_.

#shell(
  ```bash
  #!/bin/bash
  today=$(date +%Y-%m-%d)
  n_seqs=$(grep -c '>' fasta/sample_A.fasta)
  echo "On $today, sample_A had $n_seqs sequences"
  ```,
  [The contents of `substitution.sh`. Running it prints
    `On 2026-11-28, sample_A had 3 sequences` (with today's date).],
)

#question(
  [
    + Write a script that stores your name and your course in two variables,
      and prints a sentence using both.
    + In `variables.sh`, change the single quotes to double quotes. What
      changes, and why?
    + Use command substitution and `ls fasta | wc -l` to print the sentence
      'There are 3 FASTA files'.
  ],
  title: [Questions],
)

= Loops

A `for` loop repeats some commands once for every item in a list. Try this
straight at the prompt; it works in zsh and bash.

#shell(
  ```bash
  for file in fasta/*.fasta; do echo "$file"; done
  # fasta/sample_A.fasta
  # fasta/sample_B.fasta
  # fasta/sample_C.fasta
  ```,
  [A loop that prints the name of each FASTA file.],
)

The `*` is a _wildcard_ that matches anything, so `fasta/*.fasta` becomes a list
of every file in `fasta` ending in `.fasta`. The loop stores each name in turn in
the variable `file`, and runs the commands between `do` and `done`. In a script,
we spread a loop over several lines and indent the middle, which makes it much
easier to read.

#shell(
  ```bash
  #!/bin/bash
  # count the sequences in every FASTA file in the fasta folder
  for file in fasta/*.fasta; do
      n_seqs=$(grep -c '>' "$file")
      echo "$file: $n_seqs sequences"
  done
  ```,
  [The contents of `count_all.sh`. Running it with `bash count_all.sh` prints
    one line per file, starting with `fasta/sample_A.fasta: 3 sequences`.],
)

#watchout(
  title: [When nothing matches],
  [
    If no files match the wildcard (try `fasta/*.fa`), bash runs the loop once
    with the pattern itself, `fasta/*.fa`, as the 'file name'. zsh stops with
    the error `no matches found`. We will guard against this later.
  ],
)

= Arguments and `if`

It is much more useful to tell a script which file to work on when you run it.
Anything you type after the script's name is an _argument_. Inside the script,
the first argument is `$1`, the second is `$2` and so on, and `$#` holds how many
there are. An `if` statement runs some commands only when a test is true. The
test goes inside square brackets, and `-f` checks whether a file exists.

#shell(
  ```bash
  #!/bin/bash
  # count_seqs.sh: count the sequences in one FASTA file
  # Usage: bash count_seqs.sh <fasta file>

  file="$1"

  if [ -f "$file" ]; then
      n_seqs=$(grep -c '>' "$file")
      echo "$file contains $n_seqs sequences"
  else
      echo "Error: cannot find the file '$file'"
      exit 1
  fi
  ```,
  [The contents of `count_seqs.sh`. The spaces inside the square brackets are
    essential: `[-f "$file"]` gives the error `[-f: command not found`.],
)

#shell(
  ```bash
  bash count_seqs.sh fasta/sample_C.fasta
  # fasta/sample_C.fasta contains 4 sequences
  bash count_seqs.sh fasta/sample_D.fasta
  # Error: cannot find the file 'fasta/sample_D.fasta'
  # $? holds the exit status of the last command
  echo $?
  # 1
  ```,
  [Running `count_seqs.sh` on a file that exists, and one that doesn't.],
)

`exit` stops the script. By convention, an exit status of `0` means success, and
anything else means something went wrong (remember error codes from the
redirection tutorial). Some other useful tests are shown in @tests.

#figure(
  table(
    columns: (auto, 1fr),
    align: left,
    table.header([*Test*], [*True when...*]),
    [`[ -d "$dir" ]`], [`$dir` exists and is a directory],
    [`[ -s "$file" ]`], [`$file` exists and is not empty],
    [`[ ! -f "$file" ]`], [`$file` does _not_ exist (`!` means 'not')],
    [`[ $# -ne 1 ]`], [The number of arguments is not equal to 1],
  ),
  caption: [Some other tests. For numbers, `-eq` means equal, `-ne` not equal,
    `-lt` less than and `-gt` greater than.],
) <tests>

#question(
  [
    + Run `count_seqs.sh` with no arguments at all. What happens?
    + Add an extra `if` at the start of `count_seqs.sh` that checks `$#` and
      prints a 'Usage' message if there isn't exactly one argument.
    + Write a loop that prints the first line of every FASTA file in `fasta`.
  ],
  title: [Questions],
)

= Safer scripts: `set -euo pipefail`

By default, bash carries on running a script even after a command fails, which
can lead to strange results.

#shell(
  ```bash
  #!/bin/bash
  cd not_a_folder
  echo "Still running, but in the wrong folder!"
  gene="BRCA2"
  echo "Gene is: $gnee"
  ```,
  [The contents of `no_safety.sh`. Notice the typo in the last line.],
)

#shell(
  ```bash
  bash no_safety.sh
  # no_safety.sh: line 2: cd: not_a_folder: No such file or directory
  # Still running, but in the wrong folder!
  # Gene is:
  ```,
  [The script carries on after the error, and the misspelt variable is
    silently empty.],
)

Adding the line `set -euo pipefail` near the top of a script makes bash much
stricter. `-e` stops the script as soon as any command fails. `-u` stops it if
you use a variable that doesn't exist (catching typos like `$gnee`).
`-o pipefail` means a pipeline counts as failed if _any_ command in it fails,
not just the last one. Add it as the second line of `no_safety.sh` and run it
again: the script now stops at the `cd`.

#watchout(
  title: [A grep gotcha],
  [
    `grep` reports 'failure' when it finds _no_ matches. So with `set -e`, a
    line like `n=$(grep -c '>' empty.fasta)` stops the whole script, without
    any message, if the file has no sequences. If a script stops
    unexpectedly, this is a good thing to check.
  ],
)

= A mini bioinformatics routine

Now let's put everything together. This script takes a folder as its argument,
and for every FASTA file inside it, counts the sequences and the bases (using the
pipeline from the file manipulation tutorial). It writes the results into a
table, saved as a CSV (comma-separated values) file that you can open in Excel or
read into R. Save it as `fasta_summary.sh`.

#shell(
  ```bash
  #!/bin/bash
  # fasta_summary.sh: summarise every FASTA file in a folder
  # Usage: bash fasta_summary.sh <folder>

  set -euo pipefail

  # 1. check we were given exactly one argument
  if [ $# -ne 1 ]; then
      echo "Usage: bash fasta_summary.sh <folder>"
      exit 1
  fi

  folder="$1"
  output="summary.csv"

  # 2. check the folder really exists
  if [ ! -d "$folder" ]; then
      echo "Error: '$folder' is not a folder"
      exit 1
  fi

  # 3. write the header row of the table
  echo "file,sequences,bases" > "$output"

  # 4. loop over every FASTA file and add one row per file
  for file in "$folder"/*.fasta; do
      # skip anything that is not a real file
      if [ ! -f "$file" ]; then
          continue
      fi
      name=$(basename "$file")
      n_seqs=$(grep -c '>' "$file")
      # remove headers and newlines, count characters,
      # then strip the padding spaces that macOS wc adds
      n_bases=$(grep -v '>' "$file" | tr -d '\n' | wc -m | tr -d ' ')
      echo "$name,$n_seqs,$n_bases" >> "$output"
      echo "Processed $name"
  done

  echo "Done! Summary written to $output"
  ```,
  [The contents of `fasta_summary.sh`.],
)

Two commands are new. `basename` removes the folder from a path, so
`fasta/sample_A.fasta` becomes `sample_A.fasta`. `continue` skips to the next
item in the loop; here it protects us from the 'nothing matches' problem.

#shell(
  ```bash
  bash fasta_summary.sh fasta
  # Processed sample_A.fasta
  # Processed sample_B.fasta
  # Processed sample_C.fasta
  # Done! Summary written to summary.csv
  cat summary.csv
  # file,sequences,bases
  # sample_A.fasta,3,51
  # sample_B.fasta,2,30
  # sample_C.fasta,4,97
  ```,
  [Running the routine. The bases in `C_seq1`, which is split over two lines,
    are counted correctly.],
)

Try running it with no argument, or with a folder that doesn't exist, to check
the error messages. This is the pattern behind much bigger bioinformatics
pipelines: check the inputs, loop over the samples, and collect the results in a
table.

#question(
  [
    + Add a fourth file, `fasta/sample_D.fasta`, using a heredoc, and run the
      script again.
    + Add a `mean_length` column. Hint: bash can do whole-number arithmetic
      with `$(( n_bases / n_seqs ))`.
    + Let the user choose the name of the output file with a second argument.
    + Make the script executable and move it into `~/bin` (see the shell
      environment tutorial), so that you can run it from any folder.
    + Open `summary.csv` in Excel, or in R with `read.csv("summary.csv")`.
  ],
  title: [Questions],
)

#further(
  [
    - The Software Carpentry lessons on
      #link("https://swcarpentry.github.io/shell-novice/05-loop.html")[loops]
      and #link("https://swcarpentry.github.io/shell-novice/06-script.html")[shell scripts].
    - #link("https://www.shellcheck.net/")[ShellCheck]: paste in a script and
      it will point out bugs and bad habits. Highly recommended.
  ],
)
