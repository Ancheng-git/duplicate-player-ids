# find_dupes.R
# Find player IDs that probably belong to the same person.
#
# Usage:
#   Rscript find_dupes.R players.csv
#
# Input: a CSV with one row per player-season and the columns
# person_id, year_id, school_id, level_id, conf_id, class, g, gs, mp.
#
# Idea: each person_id should be one player's whole college career, so a
# duplicate shows up as two IDs whose careers fit together into one.
#   1. Build one row per ID: name parts, first/last season, first/last school.
#   2. Pair IDs that share a last name or a first initial.
#   3. Drop pairs that cannot be one person (hard checks).
#   4. Score the rest on name and school evidence; keep score >= 4.

suppressPackageStartupMessages(library(dplyr))
library(stringr)

class_rank <- c(FR = 1, SO = 2, JR = 3, SR = 4)
max_span <- 6   # seasons a merged career may span: 4 + a redshirt + the COVID year
min_score <- 4  # pairs at or above this go to manual review

args <- commandArgs(trailingOnly = TRUE)
players <- readr::read_csv(if (length(args)) args[1] else "players.csv", show_col_types = FALSE) |>
  mutate(cls = unname(class_rank[class]),
         # Parse the name out of the ID: "kristine-fuller-1" -> "kristine", "fuller"
         base = str_remove(person_id, "-[0-9]+$"),
         first_name = word(base, 1, sep = "-"),
         last_name = str_extract(base, "[^-]+$"))

# Step 1: one row per ID with its career summary
career <- players |>
  arrange(year_id) |>
  group_by(person_id) |>
  summarise(first_name = first(first_name), last_name = first(last_name),
            y0 = min(year_id), y1 = max(year_id),
            first_school = first(school_id), last_school = last(school_id))

# Step 3: TRUE if the two IDs' seasons could be one player's career
careers_fit <- function(id_a, id_b) {
  both <- players |> filter(person_id %in% c(id_a, id_b)) |> arrange(year_id)
  !anyDuplicated(both$year_id) &&                          # no shared season
    diff(range(both$year_id)) + 1 <= max_span &&
    !is.unsorted(both$cls)                                 # class never goes backwards
}

# Name evidence: same first name 3, nickname/prefix 2, same initial 1
first_name_points <- function(a, b) {
  case_when(a == b ~ 3,
            str_starts(a, fixed(b)) | str_starts(b, fixed(a)) ~ 2,   # sam / samuel
            str_sub(a, 1, 1) == str_sub(b, 1, 1) ~ 1,
            TRUE ~ 0)
}

pairs <- cross_join(career, career, suffix = c("_a", "_b")) |>
  # Step 2: each pair once, with some name overlap
  filter(person_id_a < person_id_b,
         last_name_a == last_name_b | str_sub(first_name_a, 1, 1) == str_sub(first_name_b, 1, 1)) |>
  # Step 3: hard checks
  rowwise() |>
  filter(careers_fit(person_id_a, person_id_b)) |>
  ungroup() |>
  # Step 4: score the evidence
  mutate(score = 3 * (last_name_a == last_name_b)
               + first_name_points(first_name_a, first_name_b)
               # +2 when one career picks up at the school where the other ends (or starts)
               + 2 * (last_school_a == first_school_b | last_school_b == first_school_a |
                      first_school_a == first_school_b)) |>
  filter(score >= min_score) |>
  arrange(desc(score), person_id_a) |>
  select(id_a = person_id_a, id_b = person_id_b,
         a_from = y0_a, a_to = y1_a, b_from = y0_b, b_to = y1_b, score)

# Candidates for a person to check against outside sources, strongest first
print(as.data.frame(pairs))
