# Alberta Well Infrastructure Cleaning Pipeline (Python + Postgres)
## Project Overview
This project implements a data cleaning and transformation pipeline for Alberta well infrastructure data using **Python** and **PostgreSQL**. The pipeline follows a **Medallion-style / layered architecture** (Raw → Staging → Mart) to make the dataset reliable, consistent, and ready for analytics.

The pipeline:
- ingests a **ZIP-compressed CSV** file into Postgres
- stores the data “as-is” in a **raw** layer for traceability
- transforms and standardizes fields in a **staging** layer (typing, cleaning, deduping)
- produces an **analytics-ready mart** table for easy querying and reporting
- includes basic **data quality checks** (uniqueness, date logic, range checks)

---

## Architecture Diagram (conceptual)

Wells ZIP (.csv.zip)
        |
        v
[Python Ingest Script]
        |
        v
raw.well_infrastructure   (as-ingested landing table)
        |
        v
stg.well_event            (cleaned + typed + deduplicated)
        |
        v
mart.well_event_current   (analytics-ready curated table)
        |
        v
SQL data quality tests (uniqueness, validity checks)

---

## Components

### 1. Raw Layer (`raw`)
**Purpose:** Raw ingestion layer for well infrastructure data.  
**Why:** Preserves the original source data for auditing, reproducibility, and “before vs after” comparison.  
**Implementation:** Python reads the ZIP file, loads the CSV into Postgres as:
- `raw.well_infrastructure`

Notes:
- This layer is intentionally minimally transformed (mostly just column/row ingestion).
- The raw table may contain mixed types (e.g., numeric + text in the same column), which is handled in staging.

---

### 2. Staging Layer (`stg`)
**Purpose:** Cleaned and standardized layer for downstream analytics.  
**Why:** Applies consistent typing, trimming/standardizing text, parsing dates, handling nulls, and deduplicating records.  
**Implementation:** SQL transforms `raw.*` into typed tables such as:
- `stg.well_event` (core cleaned table)

Typical staging transformations include:
- casting numeric fields to `NUMERIC`
- parsing date columns into `DATE`
- normalizing code/text fields (trim, uppercase where appropriate)
- deduplication using a stable business key (e.g., `(WellIdentifier, WellEventSequence)`)

---

### 3. Mart Layer (`mart`)
**Purpose:** Curated, analytics-ready tables optimized for querying and reporting.  
**Why:** Provides a clean “one-stop” table(s) for common questions with consistent keys and business-ready fields.  
**Implementation:** SQL builds curated outputs such as:
- `mart.well_event_current`

Example use cases:
- counts of wells by status/type/region
- well activity trends over time (by spud/finish dates if available)
- data quality monitoring (missingness, invalid values)

---

### 4. Data Quality Checks (`sql/tests`)
**Purpose:** Validate that the dataset meets basic expectations after cleaning.  
**Why:** Ensures reliability and flags breaking changes when new data is ingested.  
**Implementation:** SQL assertions such as:
- uniqueness of key fields (no duplicate `(WellIdentifier, WellEventSequence)`)
- date logic checks (e.g., spud date ≤ finish drill date where both exist)
- numeric range checks (e.g., depths > 0)
- required field completeness thresholds

---

## Tech Stack
- **Language:** Python
- **Database:** PostgreSQL (pgAdmin 4 for inspection)
- **Python Libraries:** pandas, SQLAlchemy, psycopg2-binary, python-dotenv
- **SQL:** Postgres DDL/DML for transformations and tests
- **Version Control:** Git + GitHub

---

## How to Run

### 1) Prerequisites
- PostgreSQL installed and running locally
- A database created (default name used here: `wells_cleaning`)
- Python installed

### 2) Configure environment variables
Copy `.env.example` → `.env` and fill in your local settings:

