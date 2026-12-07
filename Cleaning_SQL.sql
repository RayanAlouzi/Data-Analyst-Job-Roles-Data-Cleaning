-- =============================================================
-- Cleaning Canadian job listings data (PostgreSQL)
-- Raw data stays in jobs_raw, all the cleaning happens on a copy
-- =============================================================


-- ---------- 1. Setup ----------

-- everything as text for now since the data is messy
-- no primary key because some job ids repeat
CREATE TABLE IF NOT EXISTS jobs_raw (
    job_id          TEXT,
    job_title       TEXT,
    company_name    TEXT,
    languages_tools TEXT,
    job_salary      TEXT,
    city            TEXT,
    province        TEXT,
    job_link        TEXT
);

-- import the CSV here (pgAdmin > Import/Export Data, header on, UTF8)

-- copy to work on
DROP TABLE IF EXISTS jobs_cleaned;
CREATE TABLE jobs_cleaned AS
SELECT * FROM jobs_raw;


-- ---------- 2. Duplicates ----------

-- same title, company, tools, city and province = same job
-- even if the link or salary is different
WITH job_dupes AS (
    SELECT ctid AS row_address,
           ROW_NUMBER() OVER (
               PARTITION BY job_title, company_name, languages_tools, city, province
           ) AS rn
    FROM jobs_cleaned
)
DELETE FROM jobs_cleaned
WHERE ctid IN (SELECT row_address FROM job_dupes WHERE rn > 1);


-- ---------- 3. Broken characters (the Ã stuff) ----------

-- extra spaces and stray apostrophes in titles
UPDATE jobs_cleaned
SET job_title = LTRIM(TRIM(regexp_replace(job_title, '\s+', ' ', 'g')), '''');

-- one title had Chinese text mixed in, kept the English
UPDATE jobs_cleaned
SET job_title = 'Remote Project Training Tutor (Business Intelligence)'
WHERE job_title LIKE '%Remote Project Training Tutor%';

-- accented letters
UPDATE jobs_cleaned SET job_title = REPLACE(REPLACE(job_title, 'ÃƒÆ’Ã‚Â©', 'é'), 'ÃƒÂ©', 'é');
UPDATE jobs_cleaned SET job_title = REPLACE(REPLACE(job_title, 'ÃƒÆ’Ã‚Â¨', 'è'), 'ÃƒÂ¨', 'è');
UPDATE jobs_cleaned SET job_title = REPLACE(REPLACE(job_title, 'ÃƒÆ’Ã‚Â®', 'î'), 'ÃƒÂ®', 'î');
UPDATE jobs_cleaned SET job_title = REPLACE(REPLACE(job_title, 'ÃƒÆ’Ã‚Â¶', 'ö'), 'ÃƒÂ¶', 'ö');

-- dashes and apostrophes
UPDATE jobs_cleaned SET job_title = REPLACE(REPLACE(job_title, 'ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Å“', '-'), 'Ã¢â‚¬â€œ', '-');
UPDATE jobs_cleaned SET job_title = REPLACE(job_title, 'Ã¢â‚¬â„¢', '''');

-- à has to go last or it breaks the other patterns
UPDATE jobs_cleaned
SET job_title = regexp_replace(job_title, '(ÃƒÆ’Ã‚Â|ÃƒÂ)[\s ]+', 'à ', 'g');

-- company names
UPDATE jobs_cleaned
SET company_name = REPLACE(REPLACE(REPLACE(company_name,
        'ÃƒÆ’Ã‚Â©', 'é'),
        'ÃƒÂ©', 'é'),
        'ÃƒÆ’Ã¢â‚¬Â°', 'É')
WHERE company_name LIKE '%Ã%';

-- cities
UPDATE jobs_cleaned
SET city = REPLACE(REPLACE(city, 'ÃƒÆ’Ã‚Â©', 'é'), 'ÃƒÂ©', 'é')
WHERE city LIKE '%Ã%';

-- salaries
UPDATE jobs_cleaned SET job_salary = regexp_replace(job_salary, 'Ã¢â‚¬[\s ]*â€œ', '-', 'g');
UPDATE jobs_cleaned SET job_salary = regexp_replace(job_salary, 'Ãƒâ€šÃ‚Â[\s ]*', ' ', 'g');
UPDATE jobs_cleaned SET job_salary = regexp_replace(job_salary, 'Ã¢â‚¬â€\u009D?', '-', 'g');
UPDATE jobs_cleaned SET job_salary = regexp_replace(job_salary, 'Ãƒ[\s ]*Â[\s ]*', 'à ', 'g');
UPDATE jobs_cleaned SET job_salary = REPLACE(job_salary, 'Ã¢â‚¬', '');


-- ---------- 4. Standardizing text ----------

-- same capitalization everywhere
-- (acronyms like IT become It, I'm ok with that here)
UPDATE jobs_cleaned
SET job_title = INITCAP(job_title),
    company_name = INITCAP(company_name);

-- drop dots, commas and endings like Inc / Ltd / Corp from company names
UPDATE jobs_cleaned
SET company_name = INITCAP(TRIM(regexp_replace(
    regexp_replace(
      regexp_replace(company_name, '[.,]', '', 'g'),
      '(\s+(inc|incorporated|corp|corporation|ltd|limited|limitee|llc|llp|ulc|lp|pvt)\M)+\s*$', '', 'i'),
    '\s+', ' ', 'g')));

-- remove accents so Montreal and Montréal count as one
CREATE EXTENSION IF NOT EXISTS unaccent;

UPDATE jobs_cleaned
SET job_title = unaccent(job_title),
    company_name = unaccent(company_name),
    city = unaccent(city);

UPDATE jobs_cleaned
SET city = INITCAP(city);

-- "Remote in Toronto" etc. just becomes Remote
UPDATE jobs_cleaned
SET city = 'Remote'
WHERE city ILIKE 'Remote%';


-- ---------- 5. Grouping job titles ----------

ALTER TABLE jobs_cleaned ADD COLUMN job_title_short TEXT;

-- main categories first, order matters
UPDATE jobs_cleaned
SET job_title_short =
    CASE
        WHEN job_title ILIKE '%business intelligence%'
          OR job_title ~* '\mBI\M'              THEN 'BI'
        WHEN job_title ILIKE '%database%'       THEN 'Database Analyst'
        WHEN job_title ILIKE '%system%'         THEN 'Systems Analyst'
        WHEN job_title ILIKE '%pricing%'        THEN 'Pricing Analyst'
        WHEN job_title ILIKE '%supply chain%'   THEN 'Supply Chain Analyst'
        WHEN job_title ILIKE '%marketing%'      THEN 'Marketing Analyst'
        WHEN job_title ILIKE '%data%'           THEN 'Data Analyst'
        WHEN job_title ILIKE '%business%'       THEN 'Business Analyst'
        ELSE 'Other'
    END;

-- lots ended up in Other, so a second pass on just those
UPDATE jobs_cleaned
SET job_title_short =
    CASE
        WHEN job_title ~* 'policy'                          THEN 'Policy Analyst'
        WHEN job_title ~* 'research|statistic|economic'     THEN 'Research Analyst'
        WHEN job_title ~* 'quality|\mQA\M'                  THEN 'Quality Analyst'
        WHEN job_title ~* 'risk|compliance|audit|fraud|crime'
            THEN 'Risk & Compliance Analyst'
        WHEN job_title ~* '\mHR|human resources|payroll|compensation|benefits|rewards|people|workforce'
            THEN 'HR Analyst'
        WHEN job_title ~* 'financ|account|cost|invest|treasury|revenue|FP&A|capital|tax|pension|portfolio|banking|equity'
            THEN 'Finance Analyst'
        WHEN job_title ~* 'logistic|inventory|procurement|sourcing|freight|allocation|demand'
            THEN 'Supply Chain Analyst'
        WHEN job_title ~* 'operations|process|improvement|planning'
            THEN 'Operations Analyst'
        WHEN job_title ~* 'sales|market|media|category|commerc|merchandis'
            THEN 'Sales & Marketing Analyst'
        WHEN job_title ~* 'project|program|product'
            THEN 'Project & Product Analyst'
        ELSE 'Other'
    END
WHERE job_title_short = 'Other';

-- level from the title
ALTER TABLE jobs_cleaned ADD COLUMN seniority TEXT;

UPDATE jobs_cleaned
SET seniority =
    CASE
        WHEN job_title ~* '\m(intern|internship|student|co-?op)\M'   THEN 'Intern/Student'
        WHEN job_title ~* '\m(director|manager|avp)\M'               THEN 'Manager/Director'
        WHEN job_title ~* '\m(lead|principal|chief|supervisor)\M'    THEN 'Lead'
        WHEN job_title ~* '\m(senior|senor|sr)\M'                    THEN 'Senior'
        WHEN job_title ~* '\mintermediate\M'                         THEN 'Intermediate'
        WHEN job_title ~* '\m(junior|jr|associate)\M'                THEN 'Junior'
        ELSE 'Not specified'
    END;


-- ---------- 6. Salary ----------

-- values starting with # are just hashtags
UPDATE jobs_cleaned
SET job_salary = NULL
WHERE TRIM(job_salary) LIKE '#%';

-- remove the (Glassdoor Est.) / (Employer Est.) labels
UPDATE jobs_cleaned
SET job_salary = TRIM(regexp_replace(job_salary, '\((Glassdoor|Employer) Est\.\)', '', 'gi'))
WHERE job_salary ILIKE '%Est.)%';

UPDATE jobs_cleaned
SET job_salary = 'Undisclosed'
WHERE job_salary IS NULL OR TRIM(job_salary) = '';

-- hourly, yearly etc. (only look at the first part, the rest is repeats/junk)
ALTER TABLE jobs_cleaned ADD COLUMN salary_period TEXT;

UPDATE jobs_cleaned
SET salary_period = CASE
  WHEN split_part(job_salary, ', ', 1) ~* '(per hour|an hour)'  THEN 'hour'
  WHEN split_part(job_salary, ', ', 1) ~* '(per day|a day)'     THEN 'day'
  WHEN split_part(job_salary, ', ', 1) ~* '(per week|a week)'   THEN 'week'
  WHEN split_part(job_salary, ', ', 1) ~* '(per month|a month)' THEN 'month'
  WHEN split_part(job_salary, ', ', 1) ~* '(per year|a year)'   THEN 'year'
  WHEN split_part(job_salary, ', ', 1) ~* '^\$?\d+K'            THEN 'year'
  WHEN split_part(job_salary, ', ', 1) ~  '^\$?\d{2,3},\d{3}'   THEN 'year'
END;

-- nobody makes 95k a day, that's a yearly salary
UPDATE jobs_cleaned
SET salary_period = 'year'
WHERE salary_period = 'day'
  AND split_part(job_salary, ', ', 1) ~ '^\$?\d{2,3},\d{3}';

-- pull the numbers out into min and max (K = thousand)
ALTER TABLE jobs_cleaned
  ADD COLUMN salary_min NUMERIC,
  ADD COLUMN salary_max NUMERIC;

UPDATE jobs_cleaned AS j
SET (salary_min, salary_max) = (
  SELECT MIN(v), MAX(v)
  FROM (
    SELECT REPLACE(REPLACE(UPPER(n[1]), ',', ''), 'K', '')::numeric
           * CASE WHEN UPPER(n[1]) LIKE '%K' THEN 1000 ELSE 1 END AS v
    FROM regexp_matches(split_part(j.job_salary, ', ', 1),
                        '\d[\d,]*(?:\.\d+)?[Kk]?', 'g') AS n
  ) AS x
)
WHERE salary_period IS NOT NULL
  AND job_salary NOT ILIKE 'up to%';

-- a few real salaries the rules missed, fixed by hand
-- ($50,00 is assumed to mean 50,000, small decimals assumed hourly)
UPDATE jobs_cleaned AS j
SET salary_period = m.period,
    salary_min = m.lo,
    salary_max = m.hi
FROM (VALUES
  ('13 - $%84,813%108,463%',        'year', 84813, 108463),
  ('11 - $%75,223%96,196%',         'year', 75223, 96196),
  ('15 - $%95,627%122,290%',        'year', 95627, 122290),
  ('%trillion%68,250.00%113,750%',  'year', 68250, 113750),
  ('%trillion%59,570.00%110,630%',  'year', 59570, 110630),
  ('up to $20k%102,000%154,000%',   'year', 102000, 154000),
  ('up to $20k%93,000%139,000%',    'year', 93000, 139000),
  ('$50,00 -%80,000%',              'year', 50000, 80000),
  ('$%92701%107185%',               'year', 92701, 107185),
  ('2,345.14%61,208%80,291%',       'year', 61208, 80291),
  ('56,000 - $%84,000%',            'year', 56000, 84000),
  ('6 - $%41.55%49.55%',            'hour', 41.55, 49.55),
  ('23.76 -%25.90%',                'hour', 23.76, 25.90),
  ('43.35%57.96',                   'hour', 43.35, 57.96)
) AS m(pattern, period, lo, hi)
WHERE j.job_salary LIKE m.pattern;

-- anything without numbers counts as undisclosed
-- min and max stay NULL so averages skip them
UPDATE jobs_cleaned
SET salary_period = 'Undisclosed'
WHERE salary_min IS NULL;


-- ---------- 7. Blank text fields ----------

UPDATE jobs_cleaned
SET job_title       = COALESCE(NULLIF(TRIM(job_title), ''), 'Unknown'),
    company_name    = COALESCE(NULLIF(TRIM(company_name), ''), 'Unknown'),
    languages_tools = COALESCE(NULLIF(TRIM(languages_tools), ''), 'Not specified'),
    city            = COALESCE(NULLIF(TRIM(city), ''), 'Unknown'),
    province        = COALESCE(NULLIF(TRIM(province), ''), 'Unknown');


-- ---------- 8. Checks ----------

SELECT COUNT(*) AS total_jobs,
       COUNT(salary_min) AS jobs_with_salary
FROM jobs_cleaned;

SELECT salary_period, COUNT(*),
       MIN(salary_min) AS lowest,
       MAX(salary_max) AS highest
FROM jobs_cleaned
GROUP BY salary_period;

SELECT job_title_short, COUNT(*)
FROM jobs_cleaned
GROUP BY job_title_short
ORDER BY COUNT(*) DESC;
