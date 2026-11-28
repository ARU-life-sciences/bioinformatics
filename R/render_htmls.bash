#!/usr/bin/env bash
# Render every R Markdown file (R tutorials, statistics, how-tos) to the static
# HTML pages the website links to. All the work happens in R/render_site.R;
# see the comments at the top of that file.
#
#   bash R/render_htmls.bash            # everything
#   bash R/render_htmls.bash glm        # only files whose path contains "glm"

set -euo pipefail
cd "$(dirname "$0")/.."
Rscript R/render_site.R "$@"
