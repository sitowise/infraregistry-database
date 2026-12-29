-- view_lighting_center_map_layer
--
-- Louhi map layer view for lighting centers (valaisinkeskus, equipment_type_id = 17).
-- Every code value is accompanied by its label in Finnish (*_label_fi) and
-- Swedish (*_label_sv).
--
-- TEMPORARY (INFRAREGISTRY-377):
--   * *_label_sv columns are NULL until Swedish labels exist (INFRAREGISTRY-376).
--   * Labels for code lists dropped in 069_drop_legacy_equipment_tables.sql are
--     hard-coded with CASE expressions, copied from 049_katuvalo_tables_and_code_lists.sql.
--     Replace them with joins once the code list issue is solved (INFRAREGISTRY-376).

CREATE OR REPLACE VIEW kohteet.view_lighting_center_map_layer AS
WITH src AS (
    SELECT
        e.*,
        (e.properties->>'nimi')::text                              AS name,
        (e.properties->>'kayttopaikanNumero')::text                AS usage_location_number,
        (e.properties->>'valaisinkeskusTyyppiId')::integer         AS lighting_center_type_id,
        (e.properties->>'valaisinkeskusLukitusId')::integer        AS locking_id,
        (e.properties->>'kilpiarvo')::text                         AS nameplate_value,
        (e.properties->>'valaisinkeskusPaasulakeId')::integer      AS main_fuse_id,
        (e.properties->>'valaisinkeskusPaasulakeTyyppiId')::integer AS main_fuse_type_id,
        (e.properties->>'mittarinumero')::text                     AS meter_number,
        (e.properties->>'yosammutus')::boolean                     AS has_night_shutdown,
        (e.properties->>'energiayhtio')::text                      AS energy_company,
        (e.properties->>'energiayhtionNumero')::text               AS energy_company_number,
        (e.properties->>'valaisinkeskusMittarointiId')::integer    AS metering_id,
        (e.properties->>'syottokaapelienLkm')::integer             AS supply_cable_count,
        (e.properties->>'valaisinkeskusOhjaustapaId')::integer     AS control_method_id,
        (e.properties->>'ohjaustunnus')::text                      AS control_identifier,
        (e.properties->>'maxLahtoja')::integer                     AS max_outgoing_circuits,
        (e.properties->>'mitattuOikosulkuvirta')::integer          AS measured_short_circuit_current,
        (e.properties->>'mittauspaiva')::timestamptz               AS measurement_date
    FROM kohteet.equipment e
    WHERE e.equipment_type_id = 17 AND NOT e.is_deleted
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

    -- Lighting center fields
    s.name,
    s.usage_location_number,
    s.lighting_center_type_id,
    CASE s.lighting_center_type_id
        WHEN 1 THEN 'ei tiedossa'
        WHEN 2 THEN 'jakokaappikeskus'
        WHEN 3 THEN 'pylväskeskus'
        WHEN 4 THEN 'muuntamo'
    END AS lighting_center_type_label_fi,
    NULL::text AS lighting_center_type_label_sv,
    s.locking_id,
    CASE s.locking_id
        WHEN 1 THEN 'ei tiedossa'
        WHEN 2 THEN 'kolmioavain'
        WHEN 3 THEN 'avain'
    END AS locking_label_fi,
    NULL::text AS locking_label_sv,
    s.nameplate_value,
    s.main_fuse_id,
    CASE s.main_fuse_id
        WHEN 1 THEN '3x25A'
        WHEN 2 THEN '3x35A'
        WHEN 3 THEN '3x50A'
        WHEN 4 THEN '3x63A'
        WHEN 5 THEN '3x80A'
        WHEN 6 THEN '3x100A'
    END AS main_fuse_label_fi,
    NULL::text AS main_fuse_label_sv,
    s.main_fuse_type_id,
    CASE s.main_fuse_type_id
        WHEN 1 THEN 'ei tiedossa'
        WHEN 2 THEN 'kahva 000'
        WHEN 3 THEN 'kahva 00'
        WHEN 4 THEN 'kahva 0'
        WHEN 5 THEN 'kahva 1'
        WHEN 6 THEN 'kahva 2'
        WHEN 7 THEN 'tulppa'
    END AS main_fuse_type_label_fi,
    NULL::text AS main_fuse_type_label_sv,
    s.meter_number,
    s.has_night_shutdown,
    s.energy_company,
    s.energy_company_number,
    s.metering_id,
    CASE s.metering_id
        WHEN 1 THEN 'mittaroitu'
        WHEN 2 THEN 'ei mittaroitu'
    END AS metering_label_fi,
    NULL::text AS metering_label_sv,
    s.supply_cable_count,
    s.control_method_id,
    CASE s.control_method_id
        WHEN 1 THEN 'ei tiedossa'
        WHEN 2 THEN 'ohjausjärjestelmä'
        WHEN 3 THEN 'kellokytkin'
        WHEN 4 THEN 'hämäräkytkin'
    END AS control_method_label_fi,
    NULL::text AS control_method_label_sv,
    s.control_identifier,
    s.max_outgoing_circuits,
    s.measured_short_circuit_current,
    s.measurement_date,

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
    LEFT JOIN kohteet.koodisto_varuste_kunto cd ON cd.id = s.condition_id;
