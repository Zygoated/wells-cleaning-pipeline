# Wells Cleaning Pipeline (Python + Postgres)

A small data-cleaning project that loads Alberta well infrastructure data into Postgres and transforms it through:
- raw (as ingested)
- stg (cleaned/typed)
- mart (analytics-ready)

## Setup
1. Create a Postgres database named `wells_cleaning`
2. Create schemas using `sql/01_schemas.sql`
3. Copy `.env.example` to `.env` and fill in your DB password
4. Install requirements:
   `pip install -r requirements.txt`

## Run
- Load raw data:
  `python src/load_raw_wells.py`