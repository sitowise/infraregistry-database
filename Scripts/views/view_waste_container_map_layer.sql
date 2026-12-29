-- view_waste_container_map_layer
--
-- Louhi map layer view for waste containers (jäte, equipment_type_id = 2).
-- Every code value is accompanied by its label in Finnish (*_label_fi) and
-- Swedish (*_label_sv).
--
-- TEMPORARY (INFRAREGISTRY-377):
--   * *_label_sv columns are NULL until Swedish labels exist (INFRAREGISTRY-376).
--   * Labels for code lists dropped in 069_drop_legacy_equipment_tables.sql are
--     hard-coded with CASE expressions, copied from 040_jate_additions.sql.
--     Replace them with joins once the code list issue is solved (INFRAREGISTRY-376).

CREATE OR REPLACE VIEW kohteet.view_waste_container_map_layer AS
WITH src AS (
    SELECT
        e.*,
        (e.properties->>'jatetyyppiId')::integer                 AS waste_type_id,
        (e.properties->>'koko')::integer                         AS size,
        (e.properties->>'putkikeraysjarjestelmaKytkin')::boolean AS is_pipe_collection_system,
        (e.properties->>'sijaintiMaanPinnallaKytkin')::boolean   AS is_above_ground,
        (e.properties->>'vaarallistenJateastiaKytkin')::boolean  AS is_hazardous_waste_container,
        (e.properties->>'tarkastusvaliId')::integer              AS inspection_interval_id,
        (e.properties->>'tyhjennysvaliViikkoinaKesa')::integer   AS emptying_interval_weeks_summer,
        (e.properties->>'tyhjennysvaliViikkoinaTalvi')::integer  AS emptying_interval_weeks_winter
    FROM kohteet.equipment e
    WHERE e.equipment_type_id = 2 AND NOT e.is_deleted
)
SELECT
    s.id,
    s.uuid,
    s.metadata,
    s.valid_from,
    s.valid_to,
    s.municipality_id,
    ST_SetSRID(ST_Collect(array_remove(ARRAY[s.geom_polygon::geometry, s.geom_point::geometry, s.geom_line::geometry], NULL::geometry)), $Srid$)::geometry(Geometry, $Srid$) AS geom,

    -- Common equipment fields
    s.model,
    s.manufacturer,
    s.manufacture_year,
    s.renovation_year,
    s.direction,
    s.owner,
    s.holder,
    s.maintainer,
    s.additional_info,
    s.surveyor,
    s.address_id,
    s.green_area_part_id,
    s.street_area_part_id,
    s.material_id,
    mat.selite::text AS material_label_fi,
    NULL::text AS material_label_sv,
    s.creation_method_id,
    cm.selite::text AS creation_method_label_fi,
    NULL::text AS creation_method_label_sv,
    s.location_uncertainty_id,
    lu.selite::text AS location_uncertainty_label_fi,
    NULL::text AS location_uncertainty_label_sv,
    s.lifecycle_id,
    lc.selite::text AS lifecycle_label_fi,
    NULL::text AS lifecycle_label_sv,
    s.status_id,
    st.selite::text AS status_label_fi,
    NULL::text AS status_label_sv,
    s.condition_id,
    cd.selite::text AS condition_label_fi,
    NULL::text AS condition_label_sv,

    -- Waste container fields
    s.waste_type_id,
    wt.selite::text AS waste_type_label_fi,
    NULL::text AS waste_type_label_sv,
    s.size,
    s.is_pipe_collection_system,
    s.is_above_ground,
    s.is_hazardous_waste_container,
    s.inspection_interval_id,
    CASE s.inspection_interval_id
        WHEN 1 THEN 'päivittäin'
        WHEN 2 THEN 'kerran viikossa'
        WHEN 3 THEN 'kahden viikon välein'
        WHEN 4 THEN 'muu'
        WHEN 5 THEN 'ei määritetty'
    END AS inspection_interval_label_fi,
    NULL::text AS inspection_interval_label_sv,
    s.emptying_interval_weeks_summer,
    s.emptying_interval_weeks_winter,

    -- Audit
    s.created_at,
    s.modified_at,
    s.created_by,
    s.modified_by
FROM src s
    LEFT JOIN kohteet.varustemateriaali mat ON mat.id = s.material_id
    LEFT JOIN kohteet.luontitapatyyppi cm ON cm.id = s.creation_method_id
    LEFT JOIN kohteet.sijaintiepavarmuustyyppi lu ON lu.id = s.location_uncertainty_id
    LEFT JOIN kohteet.koodisto_varuste_elinkaari lc ON lc.id = s.lifecycle_id
    LEFT JOIN kohteet.koodisto_varuste_tila st ON st.id = s.status_id
    LEFT JOIN kohteet.koodisto_varuste_kunto cd ON cd.id = s.condition_id
    LEFT JOIN kohteet.jatetyyppi wt ON wt.id = s.waste_type_id;
