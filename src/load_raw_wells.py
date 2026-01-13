import zipfile
import pandas as pd
from sqlalchemy import create_engine, text
from dotenv import load_dotenv
import os

load_dotenv()  # reads .env from the project root folder

# CHANGE THIS to your ZIP path
ZIP_PATH = r"C:\Users\chawd\Downloads\Well Infrastructure-AB.csv.zip"

def main():
    host = os.getenv("DB_HOST", "localhost")
    port = os.getenv("DB_PORT", "5432")
    db   = os.getenv("DB_NAME", "wells_cleaning")
    user = os.getenv("DB_USER", "postgres")
    pwd  = os.getenv("DB_PASS")

    if not pwd:
        raise ValueError("DB_PASS missing. Create a .env file in the project root with DB_PASS=...")

    # connect to Postgres
    engine = create_engine(f"postgresql+psycopg2://{user}:{pwd}@{host}:{port}/{db}")

    # ensure schema exists
    with engine.begin() as conn:
        conn.execute(text("CREATE SCHEMA IF NOT EXISTS raw;"))

    # locate CSV inside ZIP
    with zipfile.ZipFile(ZIP_PATH, "r") as z:
        csv_files = [n for n in z.namelist() if n.lower().endswith(".csv")]
        if not csv_files:
            raise ValueError("No CSV found inside the ZIP.")
        csv_name = csv_files[0]
        print("Using CSV inside ZIP:", csv_name)

        with z.open(csv_name) as f:
            df = pd.read_csv(f)

    print("Rows:", len(df))
    print("Cols:", len(df.columns))
    print("First 12 columns:", list(df.columns)[:12])

    # load to raw schema (first run: replace is fine)
    df.to_sql(
        "well_infrastructure",
        engine,
        schema="raw",
        if_exists="replace",
        index=False,
        chunksize=5000,
        method="multi",
    )

    print("Loaded table: raw.well_infrastructure")

if __name__ == "__main__":
    main()
