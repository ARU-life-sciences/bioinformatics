# =============================================================================
# Render every R Markdown file in this repository to a static HTML page for
# the website (https://aru-life-sciences.github.io/bioinformatics/).
#
#   Rscript R/render_site.R            # render everything
#   Rscript R/render_site.R variables  # only files whose path matches "variables"
#
# Run from the repository root. Output goes to an `htmls/` folder next to each
# .Rmd, which is where the website links point.
#
# learnr tutorials need a live R session to run, so GitHub Pages cannot host
# them. Instead we make a *read-only* version of each one:
#   - exercise chunks are shown but not run (students try them in RStudio)
#   - hints and solutions are folded away in "Show hint"/"Show solution" boxes
#   - quizzes are shown with the answer hidden until the student clicks
# The .Rmd files themselves are not changed.
#
# Needs: rmarkdown, knitr, htmltools, commonmark, and the packages the
# tutorials use (ggplot2, dplyr, kableExtra, lsr, meta). learnr itself is not
# needed to build the static pages.
# =============================================================================

suppressPackageStartupMessages({
  library(rmarkdown)
  library(htmltools)
})

repo_blob <- "https://github.com/ARU-life-sciences/bioinformatics/blob/main"
site_root <- "https://aru-life-sciences.github.io/bioinformatics"

# Every Rmd that should appear on the website, with the site section that
# links to it (used for the "back" link at the top of each page).
targets <- c(
  list.files("R/programming", pattern = "\\.Rmd$", recursive = TRUE, full.names = TRUE),
  list.files("R/statistics", pattern = "\\.Rmd$", recursive = TRUE, full.names = TRUE),
  list.files("how_to", pattern = "\\.Rmd$", recursive = TRUE, full.names = TRUE)
)

section_for <- function(path) {
  if (startsWith(path, "R/programming")) return(c("Using R", "site/using_r.html"))
  if (startsWith(path, "R/statistics")) return(c("Statistics in R", "site/statistics_in_r.html"))
  c("How do I..?", "site/howto.html")
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args)) targets <- targets[grepl(args[1], targets)]

# --- Static stand-ins for learnr's quiz functions ------------------------------

md_inline <- function(x) {
  html <- commonmark::markdown_html(x, extensions = TRUE)
  # drop the wrapping <p>...</p> so answers sit nicely inside list items
  HTML(sub("^<p>(.*)</p>\n?$", "\\1", html))
}

static_quiz_env <- function() {
  env <- new.env(parent = globalenv())

  env$answer <- function(text, correct = FALSE, message = NULL, ...) {
    structure(list(text = text, correct = correct, message = message),
              class = "static_answer")
  }

  env$question <- function(text, ..., correct = "Correct!", incorrect = NULL,
                           allow_retry = FALSE, random_answer_order = FALSE,
                           type = NULL, caption = NULL) {
    answers <- Filter(function(a) inherits(a, "static_answer"), list(...))
    right <- Filter(function(a) isTRUE(a$correct), answers)
    feedback <- Filter(Negate(is.null), lapply(answers, function(a) {
      if (is.null(a$message)) return(NULL)
      tags$li(md_inline(a$text), ": ", md_inline(a$message))
    }))
    many <- length(right) > 1
    tags$div(
      class = "static-question",
      tags$p(class = "static-question-text", md_inline(text),
             if (many) tags$em(" (select all that apply)")),
      tags$ol(type = "A", lapply(answers, function(a) tags$li(md_inline(a$text)))),
      tags$details(
        tags$summary(if (many) "Show answers" else "Show answer"),
        tags$p(tags$strong(if (many) "Correct answers: " else "Correct answer: "),
               lapply(seq_along(right), function(i) {
                 tagList(if (i > 1) ", ", md_inline(right[[i]]$text))
               })),
        if (length(feedback)) tags$ul(feedback)
      )
    )
  }

  env$quiz <- function(..., caption = "Quiz") {
    tags$div(class = "static-quiz", tags$p(class = "static-quiz-caption", caption), ...)
  }

  # harmless no-ops if a tutorial calls these
  env$tutorial_options <- function(...) invisible(NULL)
  env$question_text <- env$question
  env$question_numeric <- env$question
  env$question_checkbox <- env$question
  env$question_radio <- env$question
  env
}

# --- Rewrite a learnr Rmd into a plain, static Rmd ----------------------------

chunk_label <- function(header) {
  # ```{r label, opt=...}  ->  label  (or "" when unlabelled)
  inner <- sub("^```\\{r\\s*", "", sub("\\}\\s*$", "", header))
  lab <- trimws(strsplit(inner, ",")[[1]][1])
  if (is.na(lab) || grepl("=", lab)) "" else lab
}

add_opts <- function(header, opts) sub("\\}\\s*$", paste0(", ", opts, "}"), header)

staticise <- function(lines) {
  # learnr refuses to attach outside a Shiny document; the stand-ins in
  # static_quiz_env() provide everything the tutorials use from it.
  lines <- sub("^(\\s*)library\\(learnr\\)", "\\1# library(learnr)", lines)
  out <- character()
  i <- 1
  while (i <= length(lines)) {
    line <- lines[i]
    if (grepl("^```\\{r", line)) {
      label <- chunk_label(line)
      # find the end of the chunk
      j <- i + 1
      while (j <= length(lines) && !grepl("^```\\s*$", lines[j])) j <- j + 1
      body <- lines[(i + 1):(j - 1)]
      if (j == i + 1) body <- character()

      if (grepl("-hint(-[0-9]+)?$", label) || grepl("-solution$", label)) {
        summary <- if (grepl("-solution$", label)) "Show solution" else {
          n <- sub(".*-hint-?", "", label)
          if (nzchar(n) && n != label) paste("Show hint", n) else "Show hint"
        }
        cls <- if (grepl("-solution$", label)) "solution" else "hint"
        out <- c(out, "", sprintf('<details class="%s"><summary>%s</summary>', cls, summary), "",
                 add_opts(line, "eval=FALSE"), body, "```", "", "</details>", "")
      } else if (grepl("-(check|code-check|error-check|tests)$", label)) {
        # grading code: not useful on a static page
      } else if (grepl("exercise\\s*=\\s*TRUE", line)) {
        out <- c(out, '<div class="exercise-label">Your turn &mdash; try this in RStudio</div>', "",
                 add_opts(line, "eval=FALSE"), body, "```")
      } else {
        out <- c(out, line, body, "```")
      }
      i <- j + 1
    } else {
      out <- c(out, line)
      i <- i + 1
    }
  }
  out
}

strip_yaml_output <- function(lines) {
  # learnr YAML (output: learnr::tutorial, runtime: shiny_prerendered) would
  # force a Shiny document; drop output/runtime and let render() decide.
  if (lines[1] != "---") return(lines)
  end <- which(lines == "---")[2]
  yaml <- lines[2:(end - 1)]
  keep <- character()
  skipping <- FALSE
  for (l in yaml) {
    if (grepl("^(output|runtime):", l)) { skipping <- TRUE; next }
    if (skipping && grepl("^\\s", l)) next
    skipping <- FALSE
    keep <- c(keep, l)
  }
  c("---", keep, "---", lines[(end + 1):length(lines)])
}

# --- Page furniture ----------------------------------------------------------

banner <- function(rmd, is_learnr) {
  sec <- section_for(rmd)
  # Link to the copy served by GitHub Pages (same origin, so the browser
  # honours `download`). The repo has a .nojekyll file: without it Jekyll
  # would strip the YAML header from the .Rmd and learnr would not run.
  raw <- paste0("../", basename(rmd))
  blob <- paste0(repo_blob, "/", rmd)
  note <- if (is_learnr) {
    sprintf(paste(
      "This is the <strong>read-only</strong> version of an interactive tutorial.",
      "To run the exercises and quizzes, <a href=\"%s\" download>download the .Rmd</a>,",
      "open it in RStudio and click <strong>Run Document</strong>",
      "(<a href=\"%s/site/getting_started.html#run-tutorials\">how?</a>)."), raw, site_root)
  } else {
    sprintf(paste(
      "Want to run this yourself? <a href=\"%s\" download>Download the .Rmd</a>",
      "and open it in RStudio (<a href=\"%s\">view source on GitHub</a>)."), raw, blob)
  }
  sprintf('
<div class="aru-banner">
  <a href="%s/index.html">ARU Bioinformatics</a> &rsaquo; <a href="%s/%s">%s</a>
  <p>%s</p>
</div>', site_root, site_root, sec[2], sec[1], note)
}

# Pages use the same Simple CSS as the rest of the website, plus a few extras
# for exercises and quizzes (site/css/rmd.css). Everything is embedded in the
# page when it is built, so each HTML file stands alone.
head_html <- '<link rel="stylesheet" href="https://cdn.simplecss.org/simple.min.css">'
extra_css <- normalizePath("site/css/rmd.css")

# --- Render ------------------------------------------------------------------

render_one <- function(rmd) {
  lines <- readLines(rmd, warn = FALSE)
  is_learnr <- any(grepl("learnr::tutorial", lines, fixed = TRUE))
  dir <- dirname(rmd)
  base <- tools::file_path_sans_ext(basename(rmd))
  out_dir <- file.path(dir, "htmls")
  dir.create(out_dir, showWarnings = FALSE)

  # write a temporary copy next to the original so relative paths still work
  tmp <- file.path(dir, paste0(".site_", base, ".Rmd"))
  furniture <- tempfile(fileext = ".html")
  on.exit(unlink(c(tmp, furniture)), add = TRUE)

  src <- strip_yaml_output(lines)
  # pages need a <title>; fall back to the first heading if the YAML has none
  yaml_end <- if (lines[1] == "---") which(lines == "---")[2] else 0
  has_title <- yaml_end > 0 && any(grepl("^title:", lines[seq_len(yaml_end)]))
  if (!has_title) {
    h1 <- grep("^# ", lines, value = TRUE)[1]
    title <- if (is.na(h1)) base else sub("^# +", "", h1)
    fmt_args <- c("--metadata", paste0("pagetitle=", title))
  } else {
    fmt_args <- NULL
  }
  if (is_learnr) src <- staticise(src)
  writeLines(src, tmp)
  writeLines(banner(rmd, is_learnr), furniture)
  header <- tempfile(fileext = ".html")
  writeLines(head_html, header)
  on.exit(unlink(header), add = TRUE)

  # theme = NULL drops Bootstrap/jQuery, which keeps pages small (they are
  # committed to git, so every re-render adds their full size to the history).
  fmt <- html_document(
    toc = TRUE, toc_depth = 3,
    theme = NULL, highlight = "tango", css = extra_css,
    pandoc_args = fmt_args,
    includes = includes(in_header = header, before_body = furniture)
  )

  message(sprintf("Rendering %s -> %s/%s.html", rmd, out_dir, base))
  render(tmp, output_format = fmt, output_file = paste0(base, ".html"),
         output_dir = out_dir, envir = static_quiz_env(), quiet = TRUE,
         runtime = "static", intermediates_dir = tempdir())
}

failed <- character()
for (rmd in targets) {
  ok <- tryCatch({ render_one(rmd); TRUE }, error = function(e) {
    message("  FAILED: ", conditionMessage(e)); FALSE
  })
  if (!ok) failed <- c(failed, rmd)
}

if (length(failed)) {
  message("\nThese files failed to render:\n  ", paste(failed, collapse = "\n  "))
  quit(status = 1)
}
message("\nAll done.")
