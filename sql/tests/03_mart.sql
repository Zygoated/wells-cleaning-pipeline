-- 03_mart.sql (GOLD LAYER - FULLY SELF-CONTAINED)
-- Builds denormalized and summary tables for analytics / Power BI
-- Requires Silver tables from 02_staging.sql:
--   stg.well_event_core, stg.dim_*, stg.well_event_linked_facility

CREATE SCHEMA IF NOT EXISTS mart;

-- Drop in dependency order so re-runs are painless
DROP TABLE IF EXISTS mart.well_event_linked_facility_analytics;
DROP TABLE IF EXISTS mart.drilling_activity_monthly;
DROP TABLE IF EXISTS mart.wells_by_licensee;
DROP TABLE IF EXISTS mart.wells_by_geography;
DROP TABLE IF EXISTS mart.well_current_status;
DROP TABLE IF EXISTS mart.well_event_analytics;


-- 1) mart.well_event_analytics
--    Denormalized “one big table” dataset for Power BI


CREATE TABLE mart.well_event_analytics AS
SELECT
    c.well_event_key,
    c.well_identifier,
    c.well_event_sequence,

    -- Well (dim_well)
    w.well_id_raw,
    w.well_province_state,
    w.well_type,
    w.well_name,
    w.well_location_exception,
    w.well_legal_subdivision,
    w.well_section,
    w.well_township,
    w.well_range,
    w.well_meridian,

    -- Licensee (dim_licensee)
    c.licensee_id,
    lse.licensee_name,

    -- Licence (dim_licence)
    c.licence_number,
    lic.licence_type,
    lic.licence_status,
    lic.licence_issue_date,
    lic.licence_status_date,

    -- Status (dim_status)
    c.status_key,
    st.well_status_fluid,
    st.well_status_mode,
    st.well_status_type,
    st.well_status_structure,
    st.well_status_fluid_code,
    st.well_status_mode_code,
    st.well_status_type_code,
    st.well_status_structure_code,

    -- Geography (dim_geography)
    c.geography_key,
    geo.field,
    geo.field_name,
    geo.area,
    geo.area_name,
    geo.pool_deposit,
    geo.pool_deposit_name,
    geo.pool_deposit_density,

    -- Event dates / numerics / flags
    c.well_status_date,
    c.spud_date,
    c.finished_drill_date,
    CASE
        WHEN c.spud_date IS NOT NULL AND c.finished_drill_date IS NOT NULL
            THEN (c.finished_drill_date - c.spud_date)
    END AS drill_days,

    c.final_total_depth,
    c.max_true_vertical_depth,
    c.horizontal_drill,
    c.orphan_well_flg,

    -- Extra event attrs
    c.allowable_type,
    c.recovery_mechanism_type,
    c.previous_well_id

FROM stg.well_event_core c
LEFT JOIN stg.dim_well w
  ON w.well_identifier = c.well_identifier
LEFT JOIN stg.dim_licensee lse
  ON lse.licensee_id = c.licensee_id
LEFT JOIN stg.dim_licence lic
  ON lic.licence_number = c.licence_number
LEFT JOIN stg.dim_status st
  ON st.status_key = c.status_key
LEFT JOIN stg.dim_geography geo
  ON geo.geography_key = c.geography_key;

ALTER TABLE mart.well_event_analytics
  ADD CONSTRAINT pk_mart_well_event_analytics PRIMARY KEY (well_event_key);

CREATE INDEX IF NOT EXISTS ix_mart_event_area     ON mart.well_event_analytics (area);
CREATE INDEX IF NOT EXISTS ix_mart_event_field    ON mart.well_event_analytics (field);
CREATE INDEX IF NOT EXISTS ix_mart_event_licensee ON mart.well_event_analytics (licensee_id);
CREATE INDEX IF NOT EXISTS ix_mart_event_statusdt ON mart.well_event_analytics (well_status_date);
CREATE INDEX IF NOT EXISTS ix_mart_event_spud     ON mart.well_event_analytics (spud_date);


-- 2) mart.well_current_status
--    Snapshot: latest event per well_identifier


CREATE TABLE mart.well_current_status AS
WITH ranked AS (
    SELECT
        e.*,
        ROW_NUMBER() OVER (
            PARTITION BY e.well_identifier
            ORDER BY
                e.well_status_date DESC NULLS LAST,
                e.well_event_sequence DESC
        ) AS rn
    FROM mart.well_event_analytics e
)
SELECT
    -- exclude rn column by selecting explicitly if you prefer; keeping it is fine too
    *
FROM ranked
WHERE rn = 1;

ALTER TABLE mart.well_current_status
  ADD CONSTRAINT pk_mart_well_current_status PRIMARY KEY (well_identifier);

CREATE INDEX IF NOT EXISTS ix_mart_current_area     ON mart.well_current_status (area);
CREATE INDEX IF NOT EXISTS ix_mart_current_field    ON mart.well_current_status (field);
CREATE INDEX IF NOT EXISTS ix_mart_current_licensee ON mart.well_current_status (licensee_id);
CREATE INDEX IF NOT EXISTS ix_mart_current_status   ON mart.well_current_status (well_status_type);


-- 3) mart.wells_by_geography
--    Aggregates for a Geographic dashboard


CREATE TABLE mart.wells_by_geography AS
SELECT
    area,
    area_name,
    field,
    field_name,
    pool_deposit,
    pool_deposit_name,

    COUNT(*) AS well_count,
    COUNT(*) FILTER (WHERE orphan_well_flg IS TRUE) AS orphan_well_count,
    COUNT(*) FILTER (WHERE horizontal_drill IS TRUE) AS horizontal_well_count,
    AVG(final_total_depth) AS avg_final_total_depth,
    AVG(drill_days) AS avg_drill_days
FROM mart.well_current_status
GROUP BY
    area, area_name, field, field_name, pool_deposit, pool_deposit_name;

CREATE INDEX IF NOT EXISTS ix_mart_geo_area  ON mart.wells_by_geography (area);
CREATE INDEX IF NOT EXISTS ix_mart_geo_field ON mart.wells_by_geography (field);


-- 4) mart.wells_by_licensee
--    Aggregates for an Operator/Licensee dashboard


CREATE TABLE mart.wells_by_licensee AS
SELECT
    licensee_id,
    licensee_name,
    COUNT(*) AS well_count,
    COUNT(*) FILTER (WHERE orphan_well_flg IS TRUE) AS orphan_well_count,
    COUNT(*) FILTER (WHERE horizontal_drill IS TRUE) AS horizontal_well_count,
    AVG(final_total_depth) AS avg_final_total_depth
FROM mart.well_current_status
GROUP BY licensee_id, licensee_name;

CREATE INDEX IF NOT EXISTS ix_mart_licensee_name ON mart.wells_by_licensee (licensee_name);


-- 5) mart.drilling_activity_monthly
--    Trend table for “spud vs finished” by month


CREATE TABLE mart.drilling_activity_monthly AS
WITH spud AS (
    SELECT date_trunc('month', spud_date)::date AS month, COUNT(*) AS spud_count
    FROM mart.well_event_analytics
    WHERE spud_date IS NOT NULL
    GROUP BY 1
),
finish AS (
    SELECT date_trunc('month', finished_drill_date)::date AS month, COUNT(*) AS finish_count
    FROM mart.well_event_analytics
    WHERE finished_drill_date IS NOT NULL
    GROUP BY 1
)
SELECT
    COALESCE(s.month, f.month) AS month,
    COALESCE(s.spud_count, 0) AS spud_count,
    COALESCE(f.finish_count, 0) AS finish_count
FROM spud s
FULL OUTER JOIN finish f
  ON f.month = s.month
ORDER BY month;

CREATE INDEX IF NOT EXISTS ix_mart_drill_month ON mart.drilling_activity_monthly (month);


-- 6) mart.well_event_linked_facility_analytics
--    Bridge table to analyze facility links with event context


CREATE TABLE mart.well_event_linked_facility_analytics AS
SELECT
    lf.well_event_key,
    lf.well_identifier,
    lf.well_event_sequence,

    lf.linked_facility_id,
    lf.linked_facility_province_state,
    lf.linked_facility_type,
    lf.linked_facility_identifier,
    lf.linked_facility_name,
    lf.linked_facility_sub_type,
    lf.linked_facility_sub_type_desc,
    lf.linked_start_date,

    -- bring a few high-value event fields for filtering in BI
    e.well_province_state,
    e.well_type,
    e.area,
    e.field,
    e.pool_deposit,
    e.licensee_id,
    e.licensee_name,
    e.licence_number,
    e.licence_status,
    e.well_status_type,
    e.well_status_date
FROM stg.well_event_linked_facility lf
LEFT JOIN mart.well_event_analytics e
  ON e.well_event_key = lf.well_event_key;

CREATE INDEX IF NOT EXISTS ix_mart_lf_eventkey ON mart.well_event_linked_facility_analytics (well_event_key);
CREATE INDEX IF NOT EXISTS ix_mart_lf_facid    ON mart.well_event_linked_facility_analytics (linked_facility_id);
