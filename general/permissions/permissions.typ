#import "../../typst/format.typ": conf, formatter, shell, question, watchout, further, my_pagebreak

#show: doc => conf(
  title: [File permissions],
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

+ Read the permission string shown by `ls -l`
+ Explain the difference between the user, the group and others, and what read,
  write and execute permission allow
+ Change permissions with `chmod`, using letters (`u+x`) and numbers (`755`)
+ Work out why you are getting a `Permission denied` error
+ Make a script executable, give it a shebang line, and run it
+ Know what `sudo` does, and why to be careful with it

= Introduction

Computers are designed to be shared. Your laptop may only have one person using
it, but the computers used for big bioinformatics analyses (servers and
high-performance computing clusters) are shared by hundreds of people. So every
file and directory has an _owner_, and a set of rules saying who is allowed to
do what with it. These rules are called _permissions_.

Sooner or later you will see the message `Permission denied`. This tutorial
explains what it means, and how to fix it (and when _not_ to). Start by making
some files to experiment on.

#shell(
  ```bash
  mkdir permissions_tutorial
  cd permissions_tutorial
  echo ">seq1" > example.fasta
  echo "ACGTACGT" >> example.fasta
  mkdir results
  ```,
  [Make a folder with a small FASTA file and a directory inside it.],
)

= Reading permissions with `ls -l`

The `-l` (long) flag of `ls`, which you met in the first tutorial, shows the
permissions of each file. As in the fetching tutorial, the output of a command
is shown as a comment underneath it. You don't need to type the comments.

#shell(
  ```bash
  ls -l
  # total 8
  # -rw-r--r--@ 1 mc9148  staff  15 28 Nov 13:26 example.fasta
  # drwxr-xr-x@ 2 mc9148  staff  64 28 Nov 13:26 results
  ```,
  [A long listing. Your user name, group and dates will be different.],
)

The first ten characters of each line are the _permission string_. It is made of
four parts, shown in @perm_string.

#figure(
  table(
    columns: (auto, auto, 1fr),
    align: left,
    table.header([*Characters*], [*Example*], [*Meaning*]),
    [1st], [`-`], [The type of thing: `-` is a file, `d` is a directory],
    [2nd--4th], [`rw-`], [What the *user* (the owner) can do: here, read and write],
    [5th--7th], [`r--`], [What the *group* can do: here, only read],
    [8th--10th], [`r--`], [What *others* (everybody else) can do: here, only read],
  ),
  caption: [Breaking down the permission string `-rw-r--r--`.],
) <perm_string>

Each set of three is always written in the same order: `r` (read), `w` (write)
and `x` (execute). A dash means that permission is switched off. The other
columns are the number of links (you can ignore this), the owner (`mc9148`), the
group (`staff`), the size in bytes, the date it was last changed, and the name.

The letters mean slightly different things for files and for directories.

#figure(
  table(
    columns: (auto, 1fr, 1fr),
    align: left,
    table.header([*Letter*], [*For a file*], [*For a directory*]),
    [`r`], [Look at what is inside (e.g. `cat`)], [List what is inside (`ls`)],
    [`w`], [Change it (e.g. `>>`, `nano`)], [Create, rename or delete files inside it],
    [`x`], [Run it as a program], [Go into it (`cd`)],
  ),
  caption: [What read, write and execute permission allow.],
)

You are the _user_ for files you create. A _group_ is a named collection of
users, which makes it easy to share files with your lab, for example. Run
`whoami` to see your user name, and `groups` to see the groups you belong to.
On Ubuntu, your main group usually has the same name as your user name. On a Mac
it is usually `staff`. On a Mac you may also see an `@` or `+` straight after the
permission string. This just means macOS has attached some hidden extra
information to the file, and you can safely ignore it.

#question(
  [
    + Who can do what with a file whose permission string is `-rwxr-x---`?
    + Run `ls -l /bin/ls`. Who owns the `ls` program? Can you change it?
    + Run `ls -l ~`. What are the permissions on the directories in your home
      directory?
  ],
  title: [Questions],
)

= Changing permissions with `chmod`

`chmod` ('change mode') changes permissions. The simplest way to use it is with
letters, in three parts:

+ *who*: `u` (user), `g` (group), `o` (others) or `a` (all three)
+ *what to do*: `+` (add), `-` (take away) or `=` (set exactly)
+ *which permission*: `r`, `w` or `x`

So `u-w` means 'take away write permission from the user'. Let's try it.

#shell(
  ```bash
  chmod u-w example.fasta
  ls -l example.fasta
  # -r--r--r--@ 1 mc9148  staff  15 28 Nov 13:26 example.fasta
  # now try to add a line to the file
  echo "ACGT" >> example.fasta
  # zsh: permission denied: example.fasta
  # give write permission back
  chmod u+w example.fasta
  # take read permission away from the group and others
  chmod go-r example.fasta
  ls -l example.fasta
  # -rw-------@ 1 mc9148  staff  15 28 Nov 13:26 example.fasta
  # let everyone (all) read it again
  chmod a+r example.fasta
  # or set every permission exactly, in one go
  chmod u=rw,go=r example.fasta
  ```,
  [Using `chmod` with letters. In bash, the error reads
    `bash: example.fasta: Permission denied`.],
)

Removing your own write permission is a useful way of protecting an important
file, such as raw sequencing data, from accidental changes.

#question(
  [
    + Take away your own read permission from `example.fasta`, then try to
      `cat` it. What happens? Put the permission back afterwards.
    + Try `cd` into `results` after running `chmod u-x results`. What
      happens? Put the permission back afterwards.
    + Write a `chmod` command that lets the group write to `example.fasta`.
  ],
  title: [Questions],
)

= Why does `Permission denied` happen?

There are three common reasons.

+ *The permissions don't allow it.* You (or a program) changed them, as we just
  did. Check with `ls -l`.
+ *It isn't yours.* Files that belong to the operating system are owned by a
  special user called `root`, and ordinary users are only allowed to read them.
+ *You are trying to run something that is not executable.* We will see this in
  the next section.

#shell(
  ```bash
  ls -l /etc/hosts
  # -rw-r--r--  1 root  wheel  213  6 Nov 05:22 /etc/hosts
  touch /etc/hello.txt
  # touch: /etc/hello.txt: Permission denied
  ```,
  [You can read system files, but you cannot write to system folders. On Linux
    the error reads `touch: cannot touch '/etc/hello.txt': Permission denied`.],
)

When you see `Permission denied`, run `ls -l` on the file (or `ls -ld` on a
directory) and ask yourself three questions: who owns it, which set of three
letters applies to me, and should I really be changing this? If the answer to
the last question is no (it belongs to the system, or to someone else), then the
error is protecting you, and the fix is to work somewhere else, such as your
home directory.

= Running scripts

A _script_ is a text file full of commands. You will write lots of them in the
scripting tutorial, but here is a tiny one to show how permissions affect them.

#shell(
  ```bash
  # use single quotes, so the shell doesn't try to interpret the text
  echo '#!/bin/bash' > hello.sh
  echo 'echo "Hello from my first script!"' >> hello.sh
  cat hello.sh
  # #!/bin/bash
  # echo "Hello from my first script!"
  ```,
  [Make a two-line script called `hello.sh`. You could also do this in `nano`.],
)

There are two ways to run a script. The first is to ask `bash` to read it and run
the commands inside. This only needs read permission. The second is to run the
file directly, as a program in its own right. This needs execute permission,
which new files do not have.

#shell(
  ```bash
  # 1. ask bash to run it
  bash hello.sh
  # Hello from my first script!
  # 2. run it directly: ./ means 'the file in this directory'
  ./hello.sh
  # zsh: permission denied: ./hello.sh
  # make it executable for the user, and try again
  chmod u+x hello.sh
  ls -l hello.sh
  # -rwxr--r--@ 1 mc9148  staff  47 28 Nov 13:26 hello.sh
  ./hello.sh
  # Hello from my first script!
  ```,
  [Running a script with `bash`, and directly. In bash, the error reads
    `bash: ./hello.sh: Permission denied`.],
)

Why do we need the `./`? If you just type `hello.sh`, you get
`command not found`. The shell only looks for programs in a fixed list of
directories, and your current directory is not one of them, so we have to say
exactly where the file is. The shell environment tutorial explains this list,
which is called the `PATH`.

== The shebang line

The first line, `#!/bin/bash`, is called the _shebang_ (from 'hash' and 'bang',
nicknames for `#` and `!`). When you run a script directly, the computer reads
this line to find out which program should run the rest of the file, in this
case `/bin/bash`. It must be the very first line. When you run `bash hello.sh`,
you have already chosen the program, so the shebang is ignored.

You will also often see `#!/usr/bin/env bash`, which means 'use whichever bash
is found first'. Scripts in other languages work the same way; a Python script
might start with `#!/usr/bin/env python3`. If the shebang has a typo, such as
`#!/bin/bsh`, running the script directly gives a `bad interpreter` error.

#question(
  [
    + Add a third line to `hello.sh` that runs `date`. Run the script both
      ways.
    + Take away your own read permission (`chmod u-r hello.sh`) but keep
      execute permission. Can you still run it either way? Why?
    + What happens if you delete the shebang line and run `./hello.sh`?
  ],
  title: [Questions],
)

= Permissions as numbers

You will often see permissions written as three numbers, such as `chmod 755`.
Each permission has a value: `r` = 4, `w` = 2 and `x` = 1. Add up the values
for each set of three, and write the user, group and others totals side by side.

#figure(
  table(
    columns: (auto, auto, 1fr),
    align: left,
    table.header([*Number*], [*Letters*], [*Typical use*]),
    [`755`], [`rwxr-xr-x`], [Scripts, programs and directories: everyone can
      run or enter them, only you can change them],
    [`644`], [`rw-r--r--`], [Ordinary files: everyone can read, only you can
      change],
    [`700`], [`rwx------`], [Private scripts and directories],
    [`600`], [`rw-------`], [Private files],
  ),
  caption: [Common numeric permissions. For example, 7 = 4 + 2 + 1 = `rwx`,
    and 5 = 4 + 1 = `r-x`.],
)

#shell(
  ```bash
  chmod 755 hello.sh
  ls -l hello.sh
  # -rwxr-xr-x@ 1 mc9148  staff  47 28 Nov 13:26 hello.sh
  chmod 600 example.fasta
  ls -l example.fasta
  # -rw-------@ 1 mc9148  staff  15 28 Nov 13:26 example.fasta
  ```,
  [Setting permissions with numbers.],
)

#watchout(
  title: [Never use 777],
  [
    You will find advice online to 'fix' permission errors with `chmod 777`.
    This lets anyone on the computer change or delete the file. On a shared
    computer that is a real risk, so don't do it. Work out _why_ the error
    happened instead.
  ],
)

#question(
  [
    + Write out `750` and `640` as letters.
    + What number gives `rwxr--r--`?
    + Use numbers to make `results` private, so only you can list or enter it.
      Check with `ls -ld results`.
  ],
  title: [Questions],
)

= A careful word about `sudo`

`sudo` ('superuser do') runs a single command as `root`, the all-powerful
administrator account that owns the system files. It asks for your password
first, and as you type it _nothing appears on the screen_, not even dots. That
is normal; just type it and press `Enter`.

The main time you will need `sudo` is to install software on Ubuntu/WSL, for
example `sudo apt install unzip` from the fetching tutorial. On a Mac you will
rarely need it.

#watchout(
  title: [Think before you sudo],
  [
    `root` can delete anything, including the operating system itself, and
    `sudo` will not ask 'are you sure?'. Never use `sudo` just to get rid of a
    `Permission denied` error on your own files, and never copy and paste a
    `sudo` command from the internet unless you understand what it does. On
    university and shared computers you will not be allowed to use it at all.
  ],
)

#further(
  [
    - The manual pages: `man chmod` and `man ls` (look for 'long format').
    - #link("https://www.gnu.org/software/coreutils/manual/html_node/File-permissions.html")[The GNU guide to file permissions],
      which goes into more depth.
  ],
)
