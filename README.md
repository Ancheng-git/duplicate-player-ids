# Duplicate Player IDs

Finds college basketball player IDs that probably belong to the same person, for example after a transfer or a name change. Written for the Sports Reference 2027 Data Internship application prompt.

The same method is implemented three times: SQL (PostgreSQL), Python (pandas), and R (dplyr). All three return the same result.

## Method

Each `person_id` should cover one player's whole career, so a duplicate shows up as two IDs whose careers fit together into one.

1. Build one row per ID: first and last name (parsed from the ID), first and last season, first and last school.
2. Pair IDs that share a last name or a first initial.
3. Drop pairs that cannot be one person:
   - the two IDs play in the same season;
   - merged by year, class moves backward (FR → SO → JR → SR; repeats are allowed for redshirts and the 2020–21 COVID year);
   - the merged career spans more than six seasons.
4. Score the pairs that remain, and review every pair scoring 4 or more:

| Evidence | Points |
| --- | --- |
| Same last name | +3 |
| Same first name | +3 |
| First name is a prefix of the other (sam / samuel) | +2 |
| Only the same first initial | +1 |
| One ID's last school is the other's first school (or both start at the same school) | +2 |

The first-name points do not stack: a pair gets the highest one that applies.

## Result on the sample (311 rows, 92 IDs)

| id_a | id_b | a seasons | b seasons | score |
| --- | --- | --- | --- | --- |
| kristine-fuller-1 | kristine-nielson-1 | 2014–2015 | 2016–2017 | 5 |
| tj-taylor-3 | trevon-taylor-1 | 2021 | 2019–2023 | 4 |

- **kristine-fuller-1 / kristine-nielson-1:** both at BYU; FR–SO, then JR–SR. Likely a name change.
- **tj-taylor-3 / trevon-taylor-1:** tj-taylor-3's only season falls in the one gap in trevon-taylor-1's career. Weaker; needs checking.

The prompt's own example, `sam-johnson-1` / `samuel-johnson-1`, scores 5.

## Running it

The sample data comes from the [prompt's sample sheet](https://docs.google.com/spreadsheets/d/1awsOjRDnGjFj48zjBiOJl8x89j9yDrXtZ_wBhhh9LBE/edit?gid=0#gid=0) and is not included here. Download it as CSV and save it as `players.csv`.

```bash
python find_dupes.py players.csv      # needs pandas
Rscript find_dupes.R players.csv      # needs dplyr, stringr, readr
```

For SQL, load the CSV into a PostgreSQL table named `players` and run `find_dupes.sql`.

## Author

Ancheng Li
