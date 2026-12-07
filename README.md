# Cleaning Canadian Job Listings with SQL

This project takes a messy set of Canadian analyst job listings (with links to Indeed and Glassdoor) and cleans it in PostgreSQL so it can be used for analysis. The raw file had duplicates, broken characters, inconsistent names and a salary column full of things that weren't salaries.

Original Link of Database: https://www.kaggle.com/datasets/amanbhattarai695/data-analyst-job-roles-in-canada
**Tools:** PostgreSQL, pgAdmin

**Files:** `Cleaning_SQL.sql`

## Getting started

I loaded everything as text into `jobs_raw` and did all the work on a copy, `jobs_cleaned`, so I could always go back to the original.

The first import failed because I had `job_id` as a primary key and some IDs repeat, so I dropped it. I also had the header row come in as data the first time.

## Duplicates

I wanted to understand this part before deleting anything, so I started with `SELECT` queries to see what would count as a duplicate. It wasn't obvious. Some listings had different IDs but looked like the same job, and some differed only slightly, like "Remote in Toronto" and "Toronto".

I settled on treating rows as duplicates if they had the same title, company, tools, city and province. Some of these had different salaries, but I didn't think a different salary meant it was a different job.

## Broken characters

A lot of text looked like `MontrÃƒÂ©al`. My first thought was that I had imported it with the wrong settings, but it showed up the same way in Excel and Notepad, so it was already in the file. I fixed these by replacing each broken pattern with the character it should have been.

## Titles and companies

There were too many job titles to compare directly, so I added two columns:

- `job_title_short` for the main type of role (Data Analyst, Business Analyst and so on). My first version left a lot in "Other", so I did a second pass on those.
- `seniority`, based on words like Senior, Junior or Intern in the title.

For capitalization, I noticed `INITCAP` turns acronyms like IT into "It". I tried going back to the original capitalization, but in the end I chose consistency. For analysis it matters more that the same value is written the same way every time, even if "Fort McMurray" becomes "Fort Mcmurray".

I also removed accents, punctuation and endings like Inc and Ltd, and changed every "Remote in ..." city to just "Remote".

One thing I kept asking myself was whether a fix would still work with a million rows. Typing out values one at a time wouldn't, so I tried to use rules where I could.

## Salary

This was the hardest column. It mixed hourly, weekly, monthly and yearly pay, ranges and single values, and text like "$3 billion in sales".

I first thought about using the middle of each range. After comparing approaches, I kept the original text and split it into separate columns instead:

- `salary_period` (hour, week, month, year or Undisclosed)
- `salary_min`
- `salary_max`

Some judgment calls:

- A large amount with no period, like 109,000 - 159,000, is yearly.
- "95,000 - 105,000 per day" is clearly a mistake, so I counted it as yearly.
- "Up to" amounts were generally left out, since they only give a maximum.
- A few real salaries that the rules missed, I fixed by hand.
- Missing salaries stay `NULL`. Using 0 or an average would distort the results.

## Results

|                          |       |
| ------------------------ | ----- |
| Raw rows                 | 1,796 |
| Rows after cleaning      | 1,644 |
| Rows with salary numbers | 1,085 |

## What's still not perfect

- Some low "salaries", like 2,000 a year, are probably benefits.
- Acronyms lost their capitals.
- Some companies still appear under more than one name.
- The tools column has repeats, such as "Database, Database".
- A few hand-fixed salaries are assumptions, for example treating 43.35 - 57.96 as hourly.
- Some listings may have the wrong province.
- About 135 titles are still grouped as "Other".

## How to run it

1. Run the setup section of `job_listings_cleaning.sql` to create `jobs_raw`.
2. Import the CSV into `jobs_raw` (header on, UTF8).
3. Run the rest of the script.
