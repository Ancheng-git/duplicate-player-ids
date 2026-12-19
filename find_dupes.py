"""Find player IDs that probably belong to the same person.

Usage:
    python find_dupes.py players.csv

Input: a CSV with one row per player-season and the columns
person_id, year_id, school_id, level_id, conf_id, class, g, gs, mp.

Idea: each person_id should be one player's whole college career, so a
duplicate shows up as two IDs whose careers fit together into one.
  1. Build one row per ID: name parts, first/last season, first/last school.
  2. Pair IDs that share a last name or a first initial.
  3. Drop pairs that cannot be one person (hard checks).
  4. Score the rest on name and school evidence; keep score >= 4.
"""
import sys

import pandas as pd

CLASS_RANK = {"FR": 1, "SO": 2, "JR": 3, "SR": 4}
MAX_SPAN = 6     # seasons a merged career may span: 4 + a redshirt + the COVID year
MIN_SCORE = 4    # pairs at or above this go to manual review

df = pd.read_csv(sys.argv[1] if len(sys.argv) > 1 else "players.csv")
df["cls"] = df["class"].map(CLASS_RANK)

# Parse the name out of the ID: "kristine-fuller-1" -> "kristine", "fuller"
base = df["person_id"].str.replace(r"-[0-9]+$", "", regex=True)
df["first_name"] = base.str.split("-").str[0]
df["last_name"] = base.str.split("-").str[-1]

# Step 1: one row per ID with its career summary
career = (df.sort_values("year_id").groupby("person_id")
            .agg(first_name=("first_name", "first"), last_name=("last_name", "first"),
                 y0=("year_id", "min"), y1=("year_id", "max"),
                 first_school=("school_id", "first"), last_school=("school_id", "last"))
            .reset_index())

# Step 2: every pair of IDs (each pair once) with some name overlap
pairs = career.merge(career, how="cross", suffixes=("_a", "_b"))
pairs = pairs[(pairs.person_id_a < pairs.person_id_b)
              & ((pairs.last_name_a == pairs.last_name_b)
                 | (pairs.first_name_a.str[0] == pairs.first_name_b.str[0]))]


def careers_fit(id_a, id_b):
    """Step 3: True if the two IDs' seasons could be one player's career."""
    both = df[df.person_id.isin([id_a, id_b])].sort_values("year_id")
    return (not both.year_id.duplicated().any()                        # no shared season
            and both.year_id.max() - both.year_id.min() + 1 <= MAX_SPAN
            and both.cls.is_monotonic_increasing)                      # class never goes backwards


pairs = pairs[[careers_fit(a, b) for a, b in zip(pairs.person_id_a, pairs.person_id_b)]]


def first_name_points(a, b):
    """Name evidence: same first name 3, nickname/prefix 2, same initial 1."""
    if a == b:
        return 3
    if a.startswith(b) or b.startswith(a):   # sam / samuel
        return 2
    return 1 if a[0] == b[0] else 0


# Step 4: score the evidence
pairs["score"] = (
    (pairs.last_name_a == pairs.last_name_b) * 3
    + [first_name_points(a, b) for a, b in zip(pairs.first_name_a, pairs.first_name_b)]
    # +2 when one career picks up at the school where the other ends (or starts)
    + ((pairs.last_school_a == pairs.first_school_b)
       | (pairs.last_school_b == pairs.first_school_a)
       | (pairs.first_school_a == pairs.first_school_b)) * 2)

# Candidates for a person to check against outside sources, strongest first
result = (pairs[pairs.score >= MIN_SCORE]
          .rename(columns={"person_id_a": "id_a", "person_id_b": "id_b",
                           "y0_a": "a_from", "y1_a": "a_to", "y0_b": "b_from", "y1_b": "b_to"})
          .sort_values(["score", "id_a"], ascending=[False, True])
          [["id_a", "id_b", "a_from", "a_to", "b_from", "b_to", "score"]])
print(result.to_string(index=False))
