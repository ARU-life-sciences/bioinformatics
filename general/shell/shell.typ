#import "../../typst/format.typ": conf, formatter, shell, question, watchout, further, my_pagebreak

#show: doc => conf(
  title: [The shell environment],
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

+ Explain what a shell is, and find out whether you are using bash or zsh
+ Use environment variables such as `HOME`, `USER` and `PATH`, and create your
  own with `export`
+ Explain how the shell finds commands using `PATH`, and check with `which` and
  `type`
+ Create aliases, and make your settings permanent in `~/.zshrc` or `~/.bashrc`
+ Work faster using your command history and keyboard shortcuts
+ Work out why you are getting a `command not found` error

= What is a shell?

In the first tutorial we opened a _terminal_. The terminal is just the window.
The program running inside it, which reads what you type, runs it and shows you
the result, is called the _shell_. If the terminal is a telephone, the shell is
the person on the other end of the line.

There are several shells. The two you are most likely to meet are:

- *bash* (the 'Bourne Again SHell'), the default on Ubuntu/WSL and on most
  servers and computing clusters used for bioinformatics.
- *zsh* ('Z shell'), the default on Macs since 2019.

For everyday use they are almost identical, and everything in this series works
in both. Where they differ, we will point it out. To see which shell you use, ask
for the value of the `SHELL` variable.

#shell(
  ```bash
  echo $SHELL
  # /bin/zsh
  ```,
  [On a Mac this prints `/bin/zsh`. On Ubuntu/WSL it prints `/bin/bash`.],
)

You can start a different shell by typing its name (e.g. `bash`), and leave it
again with `exit`. On a Mac, starting `bash` prints a message saying that the
default shell is now zsh, which you can ignore.

= Variables

A _variable_ is a name that stores a piece of text, so you can reuse it later.
You create one with `name=value` and get its value back by putting a `$` in front
of the name.

#shell(
  ```bash
  gene=BRCA2
  echo $gene
  # BRCA2
  echo "My favourite gene is $gene"
  # My favourite gene is BRCA2
  ```,
  [Creating and using a variable. There must be no spaces around the `=`.],
)

== Environment variables

Some variables are set for you every time a shell starts. These are called
_environment variables_, and by convention their names are in capitals. Here are
some of the most useful.

#shell(
  ```bash
  # your home directory (the ~ symbol is a shortcut for this)
  echo $HOME
  # /Users/mc9148
  # your user name
  echo $USER
  # mc9148
  # list every environment variable
  env
  ```,
  [Some useful environment variables. Yours will show your own details.],
)

== Passing variables on with `export`

A plain variable only exists in the shell where you made it. Programs and
scripts you run start a new shell of their own, which will not see your variable
unless you `export` it. Here, `bash -c` starts a brand new bash shell, runs the
command in quotes, and exits.

#shell(
  ```bash
  GENE=BRCA2
  bash -c 'echo "In a new shell: $GENE"'
  # In a new shell:
  export GENE
  bash -c 'echo "In a new shell: $GENE"'
  # In a new shell: BRCA2
  ```,
  [The new shell only sees `GENE` once it has been exported. You can also
    create and export in one go with `export GENE=BRCA2`.],
)

Variables you create disappear when you close the terminal. We will see how to
make them permanent later on.

#question(
  [
    + Create a variable called `organism` containing your favourite organism
      (use quotes if it has a space in it), and print a sentence using it.
    + What is the difference between the output of `pwd` and `echo $PWD`?
    + Count how many environment variables you have, using `env` and `wc`.
  ],
  title: [Questions],
)

= How the shell finds commands: `PATH`

When you type `ls`, how does the shell know where the `ls` program is? It looks
through a list of directories, in order, until it finds a file called `ls`. That
list is stored in the `PATH` variable, with a colon (`:`) between each directory.
It is easier to read if we use `tr` to put each one on its own line.

#shell(
  ```bash
  echo $PATH | tr ':' '\n'
  # /usr/local/bin
  # /System/Cryptexes/App/usr/bin
  # /usr/bin
  # /bin
  # /usr/sbin
  # /sbin
  # ...
  ```,
  [The start of a new Mac's `PATH`. Yours may well be different.],
)

On Ubuntu you will see a similar list, such as `/usr/local/bin`, `/usr/bin` and
`/bin`. On WSL, you will also see lots of Windows folders starting with `/mnt/c/`.
To find out _which_ file the shell will run for a command, use `which`, or the
more informative `type`.

#shell(
  ```bash
  which ls
  # /bin/ls
  type ls
  # ls is /bin/ls
  type cd
  # cd is a shell builtin
  ```,
  [`ls` is a program in `/bin` (on Ubuntu it is in `/usr/bin`). `cd` is not a
    file at all: it is built into the shell itself.],
)

== Adding your own directory to `PATH`

This is why, in the permissions tutorial, we had to type `./hello.sh` rather than
`hello.sh`: your current directory is not in the `PATH`. A common habit is to
make a `bin` directory ('bin' is short for 'binaries', meaning programs) in your
home directory for your own scripts, and add it to the start of your `PATH`.

#shell(
  ```bash
  mkdir -p ~/bin
  echo '#!/bin/bash' > ~/bin/hello
  echo 'echo "Hello from my bin folder!"' >> ~/bin/hello
  chmod u+x ~/bin/hello
  hello
  # zsh: command not found: hello
  # put ~/bin in front of the existing PATH
  export PATH="$HOME/bin:$PATH"
  hello
  # Hello from my bin folder!
  which hello
  # /Users/mc9148/bin/hello
  ```,
  [Making a personal `bin` directory and adding it to the `PATH`. `mkdir -p`
    makes the directory only if it doesn't exist already.],
)

#watchout(
  title: [Don't forget the old PATH],
  [
    The `:$PATH` at the end keeps all the directories that were already there.
    If you leave it out, the shell can no longer find anything (even `ls` gives
    `command not found`)! If this happens, close the terminal and open a new
    one, and everything will be back to normal.
  ],
)

#question(
  [
    + Where do `grep`, `curl` and `python3` live on your computer?
    + Use `type` on `echo`. Then try `type -a echo`. What does this tell you?
    + How many directories are in your `PATH`? Hint: use `tr` and `wc -l`.
  ],
  title: [Questions],
)

= Aliases

An _alias_ is a nickname for a command, which saves typing. It is ideal for long
commands you use all the time.

#shell(
  ```bash
  # make ll a shortcut for a long, human readable listing
  alias ll='ls -lh'
  ll
  # check what ll really runs
  type ll
  # ll is an alias for ls -lh
  # list all your aliases
  alias
  # remove the alias
  unalias ll
  ```,
  [Creating and removing an alias. In bash, `type ll` prints
    #raw("ll is aliased to `ls -lh'").],
)

A good alias for beginners is `alias rm='rm -i'`, which makes `rm` ask for
confirmation before deleting each file. On Ubuntu, you may find that `ll` already
exists, and `type ls` shows that `ls` is itself an alias that adds colours.

= Making changes permanent: configuration files

Everything we have done so far is forgotten when you close the terminal. To keep
your settings, put them in your shell's _configuration file_. The shell reads
this file every time it starts.

- zsh (Mac) reads `~/.zshrc`
- bash (Ubuntu/WSL) reads `~/.bashrc`

The dot at the start of the name makes these _hidden_ files, so plain `ls` will
not show them; use `ls -a ~` instead. On a Mac, `~/.zshrc` may not exist yet,
but `nano` will create it for you.

#shell(
  ```bash
  # make a backup first (use ~/.bashrc instead on Ubuntu/WSL)
  cp ~/.zshrc ~/.zshrc.backup
  nano ~/.zshrc
  ```,
  [Open your configuration file in `nano`. If `cp` says the file doesn't exist,
    that's fine: you don't have one to back up yet.],
)

Go to the bottom of the file and add these lines, then save and exit (`Ctrl + X`,
then `Y`, then `Enter`).

#shell(
  ```bash
  # my aliases
  alias ll='ls -lh'
  alias rm='rm -i'
  # my own scripts
  export PATH="$HOME/bin:$PATH"
  # zsh only: ignore comments typed or pasted at the prompt
  setopt interactivecomments
  ```,
  [Lines to add to the end of `~/.zshrc` or `~/.bashrc`. Leave out the last
    line in `~/.bashrc`, because bash doesn't understand `setopt`.],
)

That last line fixes an annoyance on Macs. By default, zsh treats a `#` that you
type or paste at the prompt as a command, and complains
`zsh: command not found: #`. With `interactivecomments` set, it ignores comments,
just like bash.

The changes will apply to every new terminal you open. To apply them to the
terminal you are already in, run `source ~/.zshrc` (or `source ~/.bashrc`).
`source` runs the commands in a file in your current shell.

#watchout(
  title: [Be gentle with your configuration file],
  [
    Edit it with `nano`, rather than `echo`. A single `>` instead of `>>` would
    wipe the whole file! If your terminal starts behaving strangely after an
    edit, open the file again, undo your change (or copy your backup back), and
    open a new terminal.
  ],
)

#question(
  [
    + Make an alias called `countseqs` that runs `grep -c '>'`. Test it on a
      FASTA file from an earlier tutorial, e.g. `countseqs example.fasta`.
    + Add `countseqs` to your configuration file. Close your terminal, open a
      new one, and check that it still works.
  ],
  title: [Questions],
)

= History and keyboard shortcuts

The shell remembers the commands you type. Press the up arrow to step back
through them, and the down arrow to go forwards again. The `history` command
lists them, so `history | grep curl` finds every `curl` command you have run.
(In zsh, `history` only shows recent commands; use `history 1` to see them all.)

These keyboard shortcuts work in both bash and zsh. On a Mac, use the `control`
key, not `command`.

#figure(
  table(
    columns: (auto, 1fr),
    align: left,
    table.header([*Keys*], [*What they do*]),
    [`Ctrl + C`], [Stop the command that is running, or abandon the line you
      are typing. Your first move whenever the terminal seems stuck.],
    [`Ctrl + R`], [Search backwards through your history. Start typing part of a
      command; press `Ctrl + R` again for older matches, and `Enter` to run it.],
    [`Ctrl + A`], [Jump to the start of the line.],
    [`Ctrl + E`], [Jump to the end of the line.],
    [`Ctrl + U`], [Delete the line you are typing (in bash, only the part
      before the cursor).],
    [`Ctrl + L`], [Clear the screen (the same as typing `clear`).],
    [`Ctrl + D`], [On an empty line, exit the shell. Careful: this closes
      your terminal!],
    [`Tab`], [Complete a command or file name. Press it twice to list the
      options.],
    [Up / down], [Step through your previous commands.],
  ),
  caption: [Useful keyboard shortcuts.],
)

Tab completion (from the first tutorial) is also a great way to check for
mistakes. If `Tab` won't complete a file name, the file is not where you think it
is.

#watchout(
  title: [Is the terminal stuck?],
  [
    If you forget to close a quote, e.g. `echo "hello`, the prompt changes to
    `dquote>` (zsh) or `>` (bash) because the shell is waiting for the rest.
    Similarly, `cat` or `grep` with no file name will sit waiting for you to
    type something. In both cases, press `Ctrl + C` to get back to normal.
  ],
)

#question(
  [
    + Run `sleep 60` (which does nothing for 60 seconds), then stop it early.
    + Use `Ctrl + R` to find a `curl` command from the fetching tutorial.
    + Type a long command, then use `Ctrl + A` and `Ctrl + E` to jump around
      it, and `Ctrl + U` to delete it.
  ],
  title: [Questions],
)

= Debugging `command not found`

This is one of the most common errors you will see. The message is
`zsh: command not found: NAME` in zsh, or `bash: NAME: command not found` in bash.
Work through these possible causes in order.

+ *A typo.* `gerp` instead of `grep`, or a capital letter where there shouldn't
  be one. Use tab completion to avoid this.
+ *It isn't installed.* `which` will find nothing: zsh prints
  `samtools not found`, and bash prints nothing at all. Install it first (later
  in the course we will install bioinformatics tools).
+ *It isn't in your `PATH`.* For a script in your current directory, run it as
  `./script.sh`, use its full path, or move it into a directory that is in your
  `PATH`, such as `~/bin`.
+ *You have just installed it or edited your configuration file.* Run
  `source ~/.zshrc` (or `~/.bashrc`), or open a new terminal.
+ *Your `PATH` is broken.* If even `ls` is not found, see the 'Don't forget the
  old PATH' box above.
+ *The 'command' is `#`.* You pasted a comment into zsh. See the configuration
  file section above.

On Ubuntu, the error message may also suggest a package to install, which is
handy for standard tools.

#further(
  [
    - #link("https://www.gnu.org/software/bash/manual/")[The bash manual] and
      #link("https://zsh.sourceforge.io/Doc/")[the zsh manual]. Both are huge;
      dip in rather than reading them from start to finish.
    - #link("https://support.apple.com/en-us/102360")[Apple's guide] to zsh
      becoming the default shell on Macs.
  ],
)
