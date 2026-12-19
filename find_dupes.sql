-- find_dupes.sql
-- Find player IDs that probably belong to the same person (PostgreSQL).
--
-- Input table:
--   players(person_id, year_id, school_id, level_id, conf_id, class, g, gs, mp)
--   One row per player-season. person_id looks like "first-last-N".
--
-- Idea: each person_id should be one player's whole college career, so a
-- duplicate shows up as two IDs whose careers fit together into one.
--   1. Build one row per ID: name parts, first/last season, first/last school.
--   2. Pair IDs that share a last name or a first initial.
--   3. Drop pairs that cannot be one person (hard checks).
--   4. Score the rest on name and school evidence; keep score >= 4.

WITH p AS (
  -- One row per player-season, with class as a number and the name parsed
  -- out of the ID ("kristine-fuller-1" -> first "kristine", last "fuller").
  SELECT person_id, year_id, school_id,
         CASE class WHEN 'FR' THEN 1 WHEN 'SO' THEN 2
                    WHEN 'JR' THEN 3 WHEN 'SR' THEN 4 END AS cls,
         split_part(person_id, '-', 1) AS first_name,
         -- drop the "-N" suffix, then keep the text after the last hyphen
         regexp_replace(regexp_replace(person_id, '-[0-9]+$', ''), '^.*-', '') AS last_name
  FROM players
),

career AS (
  -- One row per ID: the career summary used for pairing and scoring.
  SELECT person_id,
         MIN(first_name) AS first_name,
         MIN(last_name)  AS last_name,
         MIN(year_id)    AS y0,          -- first season
         MAX(year_id)    AS y1,          -- last season
         (array_agg(school_id ORDER BY year_id))[1]      AS first_school,
         (array_agg(school_id ORDER BY year_id DESC))[1] AS last_school
  FROM p
  GROUP BY person_id
),

pairs AS (
  SELECT a.person_id AS id_a, b.person_id AS id_b,
         a.y0 AS a_from, a.y1 AS a_to, b.y0 AS b_from, b.y1 AS b_to,
         -- Score: how much evidence says these are the same person
           CASE WHEN a.last_name = b.last_name THEN 3 ELSE 0 END       -- same last name
         + CASE WHEN a.first_name = b.first_name THEN 3                 -- same first name
                WHEN a.first_name LIKE b.first_name || '%'
                  OR b.first_name LIKE a.first_name || '%' THEN 2       -- nickname: sam / samuel
                WHEN left(a.first_name, 1) = left(b.first_name, 1) THEN 1  -- same first initial
                ELSE 0 END
         + CASE WHEN a.last_school = b.first_school                    -- one career picks up
                  OR b.last_school = a.first_school                    -- where the other ends
                  OR a.first_school = b.first_school THEN 2 ELSE 0 END AS score
  FROM career a
  JOIN career b ON a.person_id < b.person_id                           -- each pair once
  -- Only compare IDs with some name overlap
  WHERE (a.last_name = b.last_name OR left(a.first_name, 1) = left(b.first_name, 1))
    -- Hard check: merged career fits in 6 seasons (4 + redshirt + COVID year)
    AND GREATEST(a.y1, b.y1) - LEAST(a.y0, b.y0) + 1 <= 6
    -- Hard checks on the season rows of both IDs
    AND NOT EXISTS (
      SELECT 1
      FROM p ra JOIN p rb ON ra.person_id = a.person_id AND rb.person_id = b.person_id
      WHERE ra.year_id = rb.year_id                            -- same season twice
         OR (ra.year_id < rb.year_id AND ra.cls > rb.cls)      -- class goes backwards
         OR (ra.year_id > rb.year_id AND ra.cls < rb.cls))
)

-- Candidates for a person to check against outside sources, strongest first
SELECT *
FROM pairs
WHERE score >= 4
ORDER BY score DESC, id_a;
