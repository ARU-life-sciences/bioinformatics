# ARU Bioinformatics

Teaching resources from Anglia Ruskin University for life-sciences undergraduates: using the terminal,
programming and statistics in R, and everyday bioinformatics.

**Website: <https://aru-life-sciences.github.io/bioinformatics/>**

Students should start at the website, not here. This README is for the people who maintain the site.

## What's here

| Folder | Contents | Format |
|--------|----------|--------|
| `index.html`, `site/` | The website: plain HTML using [Simple CSS](https://simplecss.org) plus `site/css/site.css` | HTML |
| `general/` | Terminal tutorials, 1–10: the basics → help → filesystem → viewing → redirection → file manipulation → fetch → permissions → shell → scripting | Typst → PDF |
| `fundamentals/` | Bioinformatics tutorials: file formats, BLAST, MSA and phylogenetics, reads to variants, and genome assembly (assessed, so not linked from the site) | Typst → PDF |
| `R/programming/` | Interactive R course, modules 0–6 (see its [README](R/programming/README.md)) | learnr `.Rmd` |
| `R/statistics/` | Statistics in R, modules 0–7 | R Markdown |
| `how_to/` | Worked examples written by lecturers | R Markdown |
| `typst/format.typ` | Shared Typst template (`conf`, `formatter`, `shell`, `question`, `watchout`, `further`, Punnett squares) | Typst |

The site is served by GitHub Pages straight from the `main` branch. `.nojekyll` turns off Jekyll
processing: without it, GitHub strips the YAML header from `.Rmd` files, and downloaded tutorials would no
longer run.

## Building

Generated files (PDFs and the `htmls/` pages) are committed, because GitHub Pages serves the repository as
it is. Rebuild them after editing a source file, then commit both.

### Typst tutorials (PDF)

Needs [typst](https://github.com/typst/typst).

```bash
bash general/compile.bash              # every tutorial in general/ and fundamentals/
bash general/compile.bash blast fetch  # just these
```

### R pages (HTML)

Needs R with `rmarkdown`, `knitr`, `htmltools`, `commonmark`, `ggplot2`, `dplyr`, `kableExtra`, `lsr` and
`meta`, plus an internet connection (the tutorials load their data from GitHub).

```bash
bash R/render_htmls.bash               # everything
bash R/render_htmls.bash glm           # only files whose path contains "glm"
```

This writes a page to the `htmls/` folder next to each `.Rmd`. learnr tutorials need a live R session, so
the website shows a **read-only** version: exercise code is shown but not run, hints and solutions are
folded away, and quiz answers are hidden behind a click. Students run the interactive version in RStudio.
See the comments in `R/render_site.R` for how this works.

## Adding a tutorial

1. **Terminal or bioinformatics:** create `general/<name>/<name>.typ` (or `fundamentals/…`) with `images/`
   and `pdf/` folders, starting from an existing tutorial so it uses the shared template. Compile it.
2. **R:** add the `.Rmd` to the right module folder. learnr tutorials should end each section with an
   exercise (with `-hint` and `-solution` chunks) and a `quiz()`. Load data from a URL so the file works
   on its own. Render it.
3. Add a card linking to it on the relevant page in `site/` (copy a neighbouring card). Add a line to
   `site/news.html`.

## Authors

Max Carter-Brown and Jason Hodgson, Anglia Ruskin University. Found a mistake? Please
[open an issue](https://github.com/ARU-life-sciences/bioinformatics/issues).
