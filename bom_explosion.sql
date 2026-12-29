-- BoM Explosion (PostgreSQL)
-- 1) Load the Excel source data into this staging table (e.g. via CSV import).
-- 2) Run this script to create a view with the annual, recursively expanded hierarchy.
-- Source data supplied in the task contains 2024 only; 2025 appears automatically
-- when 2025 rows are loaded.

CREATE TABLE IF NOT EXISTS bom_source (
    year integer NOT NULL,
    month integer,
    produced_material bigint NOT NULL,
    produced_material_production_type integer,
    produced_material_release_type varchar(10) NOT NULL,
    produced_material_quantity numeric(20, 6),
    component_material bigint NOT NULL,
    component_material_production_type integer,
    component_material_release_type varchar(10) NOT NULL,
    component_material_quantity numeric(20, 6),
    plant_id varchar(50) NOT NULL
);

CREATE OR REPLACE VIEW bom_explosion AS
WITH RECURSIVE annual_bom AS (
    SELECT
        year,
        plant_id,
        produced_material,
        produced_material_release_type,
        produced_material_production_type,
        SUM(produced_material_quantity) AS produced_material_quantity,
        component_material,
        component_material_release_type,
        component_material_production_type,
        SUM(component_material_quantity) AS component_material_quantity
    FROM bom_source
    GROUP BY
        year, plant_id, produced_material, produced_material_release_type,
        produced_material_production_type, component_material,
        component_material_release_type, component_material_production_type
),
hierarchy (
    plant,
    fin_material_id,
    fin_material_release_type,
    fin_material_production_type,
    fin_production_quantity,
    prod_material_id,
    prod_material_release_type,
    prod_material_production_type,
    prod_material_production_quantity,
    component_id,
    component_material_release_type,
    component_material_production_type,
    component_consumption_quantity,
    year,
    material_path
) AS (
    -- First production material below each FIN material
    SELECT
        fin.plant_id AS plant,
        fin.produced_material AS fin_material_id,
        fin.produced_material_release_type AS fin_material_release_type,
        fin.produced_material_production_type AS fin_material_production_type,
        fin.produced_material_quantity AS fin_production_quantity,
        edge.produced_material AS prod_material_id,
        edge.produced_material_release_type AS prod_material_release_type,
        edge.produced_material_production_type AS prod_material_production_type,
        edge.produced_material_quantity AS prod_material_production_quantity,
        edge.component_material AS component_id,
        edge.component_material_release_type AS component_material_release_type,
        edge.component_material_production_type AS component_material_production_type,
        edge.component_material_quantity AS component_consumption_quantity,
        fin.year,
        ARRAY[edge.produced_material]::bigint[] AS material_path
    FROM annual_bom fin
    JOIN annual_bom edge
      ON edge.plant_id = fin.plant_id
     AND edge.year = fin.year
     AND edge.produced_material = fin.component_material
     AND edge.produced_material_release_type = 'PROD'
    WHERE fin.produced_material_release_type = 'FIN'
      AND fin.component_material_release_type = 'PROD'

    UNION ALL

    -- Continue down the hierarchy only through PROD components.
    SELECT
        h.plant,
        h.fin_material_id,
        h.fin_material_release_type,
        h.fin_material_production_type,
        h.fin_production_quantity,
        edge.produced_material AS prod_material_id,
        edge.produced_material_release_type AS prod_material_release_type,
        edge.produced_material_production_type AS prod_material_production_type,
        edge.produced_material_quantity AS prod_material_production_quantity,
        edge.component_material AS component_id,
        edge.component_material_release_type AS component_material_release_type,
        edge.component_material_production_type AS component_material_production_type,
        edge.component_material_quantity AS component_consumption_quantity,
        h.year,
        h.material_path || edge.produced_material AS material_path
    FROM hierarchy h
    JOIN annual_bom edge
      ON edge.plant_id = h.plant
     AND edge.year = h.year
     AND edge.produced_material = h.component_id
     AND edge.produced_material_release_type = 'PROD'
    WHERE h.component_material_release_type = 'PROD'
      AND NOT edge.produced_material = ANY(h.material_path)
)
SELECT
    plant,
    fin_material_id,
    fin_material_release_type,
    fin_material_production_type,
    fin_production_quantity,
    prod_material_id,
    prod_material_release_type,
    prod_material_production_type,
    prod_material_production_quantity,
    component_id,
    component_material_release_type,
    component_material_production_type,
    component_consumption_quantity,
    year
FROM hierarchy;

-- Example:
-- SELECT * FROM bom_explosion ORDER BY year, plant, fin_material_id, prod_material_id, component_id;
