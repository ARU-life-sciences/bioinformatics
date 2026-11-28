# Statistics in R

Learning to carry out statistical analyses in R using RStudio and R Markdown. Each folder contains one
R Markdown document that explains an analysis and works through it on the class data in `data/`.

| Module | Topic |
|--------|-------|
| `0_study_design` | Hypotheses, variables, study types, confounding, power, p-values |
| `0_which_test` | Quick-reference guide to choosing, checking and reporting a test |
| `1_descriptive_statistics` | Means, SDs, tables and histograms |
| `2_standard_error_and_CI` | Standard error and confidence intervals |
| `3_Chi-square_test` | Categorical × categorical: chi-squared and Fisher's exact test |
| `4_t-test_ANOVA_Mann-Whitney_Kruskal-Wallis` | Numerical × categorical |
| `5_correlation_regression` | Numerical × numerical: correlation and `lm()` |
| `6_glm` | Generalised linear models and AIC |
| `7_meta-analysis` | Meta-analysis with the `meta` package |

The documents knit to Word (`output: word_document`). The website shows HTML versions from each module's
`htmls/` folder, built by `bash R/render_htmls.bash` from the repository root.

Website: <https://aru-life-sciences.github.io/bioinformatics/site/statistics_in_r.html>
