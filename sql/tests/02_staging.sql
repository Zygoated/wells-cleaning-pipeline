-- 02_staging.sql (SILVER LAYER - FULLY SELF-CONTAINED + FOREIGN KEYS)
-- Normalized Silver model built entirely from raw.well_infrastructure
-- Tables created:
--   stg.dim_well, stg.dim_licensee, stg.dim_licence, stg.dim_status, stg.dim_geography
--   stg.well_event_core, stg.well_event_linked_facility
-- Includes foreign key constraints from well_event_core to the dimension tables.

CREATE SCHEMA IF NOT EXISTS stg;

-- Clean up legacy/old staging table from earlier iterations
DROP TABLE IF EXISTS stg.well_event;

-- IMPORTANT: drop fact/bridge first so re-runs don't fail due to FK dependencies
DROP TABLE IF EXISTS stg.well_event_linked_facility;
DROP TABLE IF EXISTS stg.well_event_core;

-- Drop dimensions (safe after dropping fact)
DROP TABLE IF EXISTS stg.dim_geography;
DROP TABLE IF EXISTS stg.dim_status;
DROP TABLE IF EXISTS stg.dim_licence;
DROP TABLE IF EXISTS stg.dim_licensee;
DROP TABLE IF EXISTS stg.dim_well;


-- 1) DIMENSIONS


-- 1A) dim_well (well identity + location)
CREATE TABLE stg.dim_well AS
WITH base AS (
    SELECT
        NULLIF(BTRIM("WellIdentifier"::text), '')        AS well_identifier,
        NULLIF(BTRIM("WellID"::text), '')                AS well_id_raw,
        NULLIF(BTRIM("WellProvinceState"::text), '')     AS well_province_state,
        NULLIF(BTRIM("WellType"::text), '')              AS well_type,
        NULLIF(BTRIM("WellName"::text), '')              AS well_name,
        NULLIF(BTRIM("WellLocationException"::text), '') AS well_location_exception,
        "WellLegalSubdivision"::bigint                   AS well_legal_subdivision,
        "WellSection"::bigint                            AS well_section,
        "WellTownship"::bigint                           AS well_township,
        "WellRange"::bigint                              AS well_range,
        "WellMeridian"::bigint                           AS well_meridian
    FROM raw.well_infrastructure
)
SELECT DISTINCT
    well_identifier,
    well_id_raw,
    well_province_state,
    well_type,
    well_name,
    well_location_exception,
    well_legal_subdivision,
    well_section,
    well_township,
    well_range,
    well_meridian
FROM base
WHERE well_identifier IS NOT NULL;

ALTER TABLE stg.dim_well
  ADD CONSTRAINT pk_dim_well PRIMARY KEY (well_identifier);

CREATE INDEX IF NOT EXISTS ix_dim_well_type ON stg.dim_well (well_type);


-- 1B) dim_licensee
CREATE TABLE stg.dim_licensee AS
WITH base AS (
    SELECT
        NULLIF(BTRIM("LicenseeID"::text), '')   AS licensee_id,
        NULLIF(BTRIM("LicenseeName"::text), '') AS licensee_name
    FROM raw.well_infrastructure
)
SELECT DISTINCT
    licensee_id,
    licensee_name
FROM base
WHERE licensee_id IS NOT NULL;

ALTER TABLE stg.dim_licensee
  ADD CONSTRAINT pk_dim_licensee PRIMARY KEY (licensee_id);

CREATE INDEX IF NOT EXISTS ix_dim_licensee_name ON stg.dim_licensee (licensee_name);


-- 1C) dim_licence
CREATE TABLE stg.dim_licence AS
WITH base AS (
    SELECT
        NULLIF(BTRIM("LicenceNumber"::text), '') AS licence_number,
        NULLIF(BTRIM("LicenceType"::text), '')   AS licence_type,
        NULLIF(BTRIM("LicenceStatus"::text), '') AS licence_status,

        CASE
            WHEN NULLIF(BTRIM("LicenceIssueDate"::text), '') ~ '^\d{4}-\d{2}-\d{2}$'
                THEN (NULLIF(BTRIM("LicenceIssueDate"::text), ''))::date
            WHEN NULLIF(BTRIM("LicenceIssueDate"::text), '') ~ '^\d{8}$'
                THEN to_date(NULLIF(BTRIM("LicenceIssueDate"::text), ''), 'YYYYMMDD')
            WHEN NULLIF(BTRIM("LicenceIssueDate"::text), '') ~ '^\d{2}/\d{2}/\d{4}$'
                THEN to_date(NULLIF(BTRIM("LicenceIssueDate"::text), ''), 'MM/DD/YYYY')
        END AS licence_issue_date,

        CASE
            WHEN NULLIF(BTRIM("LicenceStatusDate"::text), '') ~ '^\d{4}-\d{2}-\d{2}$'
                THEN (NULLIF(BTRIM("LicenceStatusDate"::text), ''))::date
            WHEN NULLIF(BTRIM("LicenceStatusDate"::text), '') ~ '^\d{8}$'
                THEN to_date(NULLIF(BTRIM("LicenceStatusDate"::text), ''), 'YYYYMMDD')
            WHEN NULLIF(BTRIM("LicenceStatusDate"::text), '') ~ '^\d{2}/\d{2}/\d{4}$'
                THEN to_date(NULLIF(BTRIM("LicenceStatusDate"::text), ''), 'MM/DD/YYYY')
        END AS licence_status_date
    FROM raw.well_infrastructure
)
SELECT DISTINCT
    licence_number,
    licence_type,
    licence_status,
    licence_issue_date,
    licence_status_date
FROM base
WHERE licence_number IS NOT NULL;

ALTER TABLE stg.dim_licence
  ADD CONSTRAINT pk_dim_licence PRIMARY KEY (licence_number);

CREATE INDEX IF NOT EXISTS ix_dim_licence_status ON stg.dim_licence (licence_status);


-- 1D) dim_status
CREATE TABLE stg.dim_status AS
WITH base AS (
    SELECT
        NULLIF(BTRIM("WellStatusFluid"::text), '')       AS well_status_fluid,
        NULLIF(BTRIM("WellStatusMode"::text), '')        AS well_status_mode,
        NULLIF(BTRIM("WellStatusType"::text), '')        AS well_status_type,
        NULLIF(BTRIM("WellStatusStructure"::text), '')   AS well_status_structure,
        "WellStatusFluidCode"::bigint                    AS well_status_fluid_code,
        "WellStatusModeCode"::bigint                     AS well_status_mode_code,
        "WellStatusTypeCode"::bigint                     AS well_status_type_code,
        "WellStatusStructureCode"::bigint                AS well_status_structure_code
    FROM raw.well_infrastructure
)
SELECT DISTINCT
    (
      COALESCE(well_status_fluid_code::text, 'NA') || '-' ||
      COALESCE(well_status_mode_code::text,  'NA') || '-' ||
      COALESCE(well_status_type_code::text,  'NA') || '-' ||
      COALESCE(well_status_structure_code::text, 'NA')
    ) AS status_key,
    well_status_fluid,
    well_status_mode,
    well_status_type,
    well_status_structure,
    well_status_fluid_code,
    well_status_mode_code,
    well_status_type_code,
    well_status_structure_code
FROM base;

ALTER TABLE stg.dim_status
  ADD CONSTRAINT pk_dim_status PRIMARY KEY (status_key);

CREATE INDEX IF NOT EXISTS ix_dim_status_type ON stg.dim_status (well_status_type);


-- 1E) dim_geography
CREATE TABLE stg.dim_geography AS
WITH base AS (
    SELECT
        "Field"::bigint                               AS field,
        NULLIF(BTRIM("FieldName"::text), '')           AS field_name,
        NULLIF(BTRIM("Area"::text), '')                AS area,
        NULLIF(BTRIM("AreaName"::text), '')            AS area_name,
        NULLIF(BTRIM("PoolDeposit"::text), '')         AS pool_deposit,
        NULLIF(BTRIM("PoolDepositName"::text), '')     AS pool_deposit_name,
        NULLIF(BTRIM("PoolDepositDensity"::text), '')  AS pool_deposit_density
    FROM raw.well_infrastructure
)
SELECT DISTINCT
    (
      COALESCE(field::text,'NA') || '|' ||
      COALESCE(area,'NA') || '|' ||
      COALESCE(pool_deposit,'NA')
    ) AS geography_key,
    field,
    field_name,
    area,
    area_name,
    pool_deposit,
    pool_deposit_name,
    pool_deposit_density
FROM base;

ALTER TABLE stg.dim_geography
  ADD CONSTRAINT pk_dim_geography PRIMARY KEY (geography_key);

CREATE INDEX IF NOT EXISTS ix_dim_geography_area  ON stg.dim_geography (area);
CREATE INDEX IF NOT EXISTS ix_dim_geography_field ON stg.dim_geography (field);



-- 2) FACT-LIKE TABLE: stg.well_event_core


CREATE TABLE stg.well_event_core AS
WITH base AS (
    SELECT
        NULLIF(BTRIM("WellIdentifier"::text), '') AS well_identifier,
        "WellEventSequence"::bigint               AS well_event_sequence,

        NULLIF(BTRIM("LicenseeID"::text), '')     AS licensee_id,
        NULLIF(BTRIM("LicenceNumber"::text), '')  AS licence_number,

        (
          COALESCE("WellStatusFluidCode"::bigint::text, 'NA') || '-' ||
          COALESCE("WellStatusModeCode"::bigint::text,  'NA') || '-' ||
          COALESCE("WellStatusTypeCode"::bigint::text,  'NA') || '-' ||
          COALESCE("WellStatusStructureCode"::bigint::text, 'NA')
        ) AS status_key,

        (
          COALESCE("Field"::bigint::text,'NA') || '|' ||
          COALESCE(NULLIF(BTRIM("Area"::text), ''),'NA') || '|' ||
          COALESCE(NULLIF(BTRIM("PoolDeposit"::text), ''),'NA')
        ) AS geography_key,

        CASE
            WHEN NULLIF(BTRIM("WellStatusDate"::text), '') ~ '^\d{4}-\d{2}-\d{2}$'
                THEN (NULLIF(BTRIM("WellStatusDate"::text), ''))::date
            WHEN NULLIF(BTRIM("WellStatusDate"::text), '') ~ '^\d{8}$'
                THEN to_date(NULLIF(BTRIM("WellStatusDate"::text), ''), 'YYYYMMDD')
            WHEN NULLIF(BTRIM("WellStatusDate"::text), '') ~ '^\d{2}/\d{2}/\d{4}$'
                THEN to_date(NULLIF(BTRIM("WellStatusDate"::text), ''), 'MM/DD/YYYY')
        END AS well_status_date,

        CASE
            WHEN NULLIF(BTRIM("SpudDate"::text), '') ~ '^\d{4}-\d{2}-\d{2}$'
                THEN (NULLIF(BTRIM("SpudDate"::text), ''))::date
            WHEN NULLIF(BTRIM("SpudDate"::text), '') ~ '^\d{8}$'
                THEN to_date(NULLIF(BTRIM("SpudDate"::text), ''), 'YYYYMMDD')
            WHEN NULLIF(BTRIM("SpudDate"::text), '') ~ '^\d{2}/\d{2}/\d{4}$'
                THEN to_date(NULLIF(BTRIM("SpudDate"::text), ''), 'MM/DD/YYYY')
        END AS spud_date,

        CASE
            WHEN NULLIF(BTRIM("FinishedDrillDate"::text), '') ~ '^\d{4}-\d{2}-\d{2}$'
                THEN (NULLIF(BTRIM("FinishedDrillDate"::text), ''))::date
            WHEN NULLIF(BTRIM("FinishedDrillDate"::text), '') ~ '^\d{8}$'
                THEN to_date(NULLIF(BTRIM("FinishedDrillDate"::text), ''), 'YYYYMMDD')
            WHEN NULLIF(BTRIM("FinishedDrillDate"::text), '') ~ '^\d{2}/\d{2}/\d{4}$'
                THEN to_date(NULLIF(BTRIM("FinishedDrillDate"::text), ''), 'MM/DD/YYYY')
        END AS finished_drill_date,

        "FinalTotalDepth"::double precision      AS final_total_depth,
        "MaxTrueVerticalDepth"::double precision AS max_true_vertical_depth,

        CASE
            WHEN UPPER(NULLIF(BTRIM("HorizontalDrill"::text), '')) IN ('Y','YES','TRUE','T','1') THEN TRUE
            WHEN UPPER(NULLIF(BTRIM("HorizontalDrill"::text), '')) IN ('N','NO','FALSE','F','0') THEN FALSE
        END AS horizontal_drill,

        CASE
            WHEN UPPER(NULLIF(BTRIM("OrphanWellFlg"::text), '')) IN ('Y','YES','TRUE','T','1') THEN TRUE
            WHEN UPPER(NULLIF(BTRIM("OrphanWellFlg"::text), '')) IN ('N','NO','FALSE','F','0') THEN FALSE
        END AS orphan_well_flg,

        NULLIF(BTRIM("AllowableType"::text), '')         AS allowable_type,
        NULLIF(BTRIM("RecoveryMechanismType"::text), '') AS recovery_mechanism_type,
        NULLIF(BTRIM("PreviousWellID"::text), '')        AS previous_well_id,

        ROW_NUMBER() OVER (
            PARTITION BY NULLIF(BTRIM("WellIdentifier"::text), ''), "WellEventSequence"::bigint
            ORDER BY (CASE WHEN NULLIF(BTRIM("WellID"::text), '') IS NULL THEN 1 ELSE 0 END),
                     NULLIF(BTRIM("WellID"::text), '') DESC
        ) AS rn
    FROM raw.well_infrastructure
    WHERE NULLIF(BTRIM("WellIdentifier"::text), '') IS NOT NULL
      AND "WellEventSequence" IS NOT NULL
)
SELECT
    (well_identifier || '-' || well_event_sequence::text) AS well_event_key,
    well_identifier,
    well_event_sequence,
    licensee_id,
    licence_number,
    status_key,
    geography_key,
    well_status_date,
    spud_date,
    finished_drill_date,
    final_total_depth,
    max_true_vertical_depth,
    horizontal_drill,
    orphan_well_flg,
    allowable_type,
    recovery_mechanism_type,
    previous_well_id
FROM base
WHERE rn = 1;

ALTER TABLE stg.well_event_core
  ADD CONSTRAINT pk_well_event_core PRIMARY KEY (well_identifier, well_event_sequence);

CREATE INDEX IF NOT EXISTS ix_event_core_key      ON stg.well_event_core (well_event_key);
CREATE INDEX IF NOT EXISTS ix_event_core_licensee ON stg.well_event_core (licensee_id);
CREATE INDEX IF NOT EXISTS ix_event_core_licence  ON stg.well_event_core (licence_number);
CREATE INDEX IF NOT EXISTS ix_event_core_status   ON stg.well_event_core (status_key);
CREATE INDEX IF NOT EXISTS ix_event_core_geo      ON stg.well_event_core (geography_key);
CREATE INDEX IF NOT EXISTS ix_event_core_spud     ON stg.well_event_core (spud_date);


-- 2B) FOREIGN KEY CONSTRAINTS (integrity)


ALTER TABLE stg.well_event_core
  ADD CONSTRAINT fk_core_well
  FOREIGN KEY (well_identifier) REFERENCES stg.dim_well(well_identifier);

ALTER TABLE stg.well_event_core
  ADD CONSTRAINT fk_core_licensee
  FOREIGN KEY (licensee_id) REFERENCES stg.dim_licensee(licensee_id);

ALTER TABLE stg.well_event_core
  ADD CONSTRAINT fk_core_licence
  FOREIGN KEY (licence_number) REFERENCES stg.dim_licence(licence_number);

ALTER TABLE stg.well_event_core
  ADD CONSTRAINT fk_core_status
  FOREIGN KEY (status_key) REFERENCES stg.dim_status(status_key);

ALTER TABLE stg.well_event_core
  ADD CONSTRAINT fk_core_geo
  FOREIGN KEY (geography_key) REFERENCES stg.dim_geography(geography_key);


-- 3) BRIDGE/RELATIONSHIP: stg.well_event_linked_facility


CREATE TABLE stg.well_event_linked_facility AS
WITH lf AS (
    SELECT
        NULLIF(BTRIM("WellIdentifier"::text), '') AS well_identifier,
        "WellEventSequence"::bigint               AS well_event_sequence,

        NULLIF(BTRIM("LinkedFacilityID"::text), '') AS linked_facility_id,
        NULLIF(BTRIM("LinkedFacilityProvinceState"::text), '') AS linked_facility_province_state,
        NULLIF(BTRIM("LinkedFacilityType"::text), '') AS linked_facility_type,

        -- LinkedFacilityIdentifier is double precision in your raw -> keep as cleaned text
        NULLIF(BTRIM(regexp_replace("LinkedFacilityIdentifier"::text, '\.0+$', '')), '') AS linked_facility_identifier,

        NULLIF(BTRIM("LinkedFacilityName"::text), '') AS linked_facility_name,
        NULLIF(BTRIM("LinkedFacilitySubType"::text), '') AS linked_facility_sub_type,
        NULLIF(BTRIM("LinkedFacilitySubTypeDesc"::text), '') AS linked_facility_sub_type_desc,

        CASE
            WHEN NULLIF(BTRIM("LinkedStartDate"::text), '') ~ '^\d{4}-\d{2}-\d{2}$'
                THEN (NULLIF(BTRIM("LinkedStartDate"::text), ''))::date
            WHEN NULLIF(BTRIM("LinkedStartDate"::text), '') ~ '^\d{8}$'
                THEN to_date(NULLIF(BTRIM("LinkedStartDate"::text), ''), 'YYYYMMDD')
            WHEN NULLIF(BTRIM("LinkedStartDate"::text), '') ~ '^\d{2}/\d{2}/\d{4}$'
                THEN to_date(NULLIF(BTRIM("LinkedStartDate"::text), ''), 'MM/DD/YYYY')
        END AS linked_start_date
    FROM raw.well_infrastructure
    WHERE NULLIF(BTRIM("WellIdentifier"::text), '') IS NOT NULL
      AND "WellEventSequence" IS NOT NULL
      AND (
           NULLIF(BTRIM("LinkedFacilityID"::text), '') IS NOT NULL
        OR NULLIF(BTRIM("LinkedFacilityName"::text), '') IS NOT NULL
        OR "LinkedFacilityIdentifier" IS NOT NULL
      )
)
SELECT
    (well_identifier || '-' || well_event_sequence::text) AS well_event_key,
    well_identifier,
    well_event_sequence,
    linked_facility_id,
    linked_facility_province_state,
    linked_facility_type,
    linked_facility_identifier,
    linked_facility_name,
    linked_facility_sub_type,
    linked_facility_sub_type_desc,
    linked_start_date
FROM lf;

CREATE INDEX IF NOT EXISTS ix_welfac_eventkey ON stg.well_event_linked_facility (well_event_key);
CREATE INDEX IF NOT EXISTS ix_welfac_facid    ON stg.well_event_linked_facility (linked_facility_id);
CREATE INDEX IF NOT EXISTS ix_welfac_factype  ON stg.well_event_linked_facility (linked_facility_type);
