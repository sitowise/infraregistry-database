-- view_street_light_map_layer
--
-- Louhi map layer view for street lights (valaisin / katuvalo, equipment_type_id = 3).
-- Every code value is accompanied by its label in Finnish (*_label_fi) and
-- Swedish (*_label_sv).
--
-- TEMPORARY (INFRAREGISTRY-377):
--   * *_label_sv columns are NULL until Swedish labels exist (INFRAREGISTRY-376).
--   * Labels for code lists dropped in 069_drop_legacy_equipment_tables.sql are
--     hard-coded with CASE expressions, copied from 049_katuvalo_tables_and_code_lists.sql.
--     Replace them with joins once the code list issue is solved (INFRAREGISTRY-376).

CREATE OR REPLACE VIEW kohteet.view_street_light_map_layer AS
WITH src AS (
    SELECT
        e.*,
        (e.properties->>'valaisintyyppiId')::integer               AS luminaire_type_id,
        (e.properties->>'pylvastyyppiId')::integer                 AS pole_type_id,
        (e.properties->>'polttimotyyppiId')::integer               AS bulb_type_id,
        (e.properties->>'kaapelityyppiId')::integer                AS cable_type_id,
        (e.properties->>'pylvaskorkeus')::double precision         AS pole_height,
        (e.properties->>'asennuskorkeus')::double precision        AS installation_height,
        (e.properties->>'valaisinvarrenPituus')::double precision  AS arm_length,
        (e.properties->>'pylvaanTuentaId')::integer                AS pole_support_id,
        (e.properties->>'varsityyppiId')::integer                  AS arm_type_id,
        (e.properties->>'yhteiskayttopylvas')::boolean             AS is_shared_use_pole,
        (e.properties->>'valaisinmaara')::integer                  AS luminaire_count,
        (e.properties->>'lamppujenMaara')::integer                 AS lamp_count,
        (e.properties->>'valaistusluokkaId')::integer              AS lighting_class_id,
        (e.properties->>'valaisinAsennustapaId')::integer          AS installation_method_id,
        (e.properties->>'valaisinTakuuperusteetId')::integer       AS warranty_basis_id,
        (e.properties->>'valaisinTakuunPaattymispvm')::timestamptz AS warranty_end_date,
        (e.properties->>'valaisinTakuunVastaaja')::text            AS warranty_responsible,
        (e.properties->>'pylvaanMaadoitus')::boolean               AS has_pole_grounding,
        (e.properties->>'maadoitusarvo')::integer                  AS grounding_value,
        (e.properties->>'pylvasValmistaja')::text                  AS pole_manufacturer,
        (e.properties->>'jalusta')::text                           AS base,
        (e.properties->>'valaisinValmistaja')::text                AS luminaire_manufacturer,
        (e.properties->>'valaisinMalli')::text                     AS luminaire_model,
        (e.properties->>'valaisinTeho')::integer                   AS luminaire_power,
        (e.properties->>'valaisinOptiikka')::text                  AS luminaire_optics,
        (e.properties->>'himmennysprofiili')::boolean              AS has_dimming_profile,
        (e.properties->>'lampunValmistaja')::text                  AS lamp_manufacturer,
        (e.properties->>'tarkenne')::text                          AS specification
    FROM kohteet.equipment e
    WHERE e.equipment_type_id = 3 AND NOT e.is_deleted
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

    -- Street light fields
    s.luminaire_type_id,
    CASE s.luminaire_type_id
        WHEN 1 THEN 'katuvalaisin'
        WHEN 2 THEN 'puistovalaisin'
        WHEN 3 THEN 'valonheitin'
        WHEN 4 THEN 'kiskovalaisin'
        WHEN 5 THEN 'muu'
    END AS luminaire_type_label_fi,
    NULL::text AS luminaire_type_label_sv,
    s.pole_type_id,
    CASE s.pole_type_id
        WHEN 1 THEN 'ei tiedossa'
        WHEN 2 THEN 'puupylväs'
        WHEN 3 THEN 'kartiopylväs'
        WHEN 4 THEN 'olakepylväs'
        WHEN 5 THEN 'valaisinmasto'
        WHEN 6 THEN 'turvapylväs'
        WHEN 7 THEN 'erikoispylväs'
    END AS pole_type_label_fi,
    NULL::text AS pole_type_label_sv,
    s.bulb_type_id,
    CASE s.bulb_type_id
        WHEN 1 THEN 'elohopea'
        WHEN 2 THEN 'LED'
        WHEN 3 THEN 'suurpainenatrium'
        WHEN 4 THEN 'monimetalli'
        WHEN 5 THEN 'muu'
    END AS bulb_type_label_fi,
    NULL::text AS bulb_type_label_sv,
    s.cable_type_id,
    CASE s.cable_type_id
        WHEN 1 THEN 'maakaapeli'
        WHEN 2 THEN 'ilmakaapeli'
        WHEN 3 THEN 'yhteiskäyttökaapeli'
    END AS cable_type_label_fi,
    NULL::text AS cable_type_label_sv,
    s.pole_height,
    s.installation_height,
    s.arm_length,
    s.pole_support_id,
    CASE s.pole_support_id
        WHEN 1 THEN 'ei tiedossa'
        WHEN 2 THEN 'harus'
        WHEN 3 THEN 'tukipylväs'
        WHEN 4 THEN 'ei tuentaa'
    END AS pole_support_label_fi,
    NULL::text AS pole_support_label_sv,
    s.arm_type_id,
    CASE s.arm_type_id
        WHEN 1 THEN 'pystyvarsi'
        WHEN 2 THEN 'yksipuolinen'
        WHEN 3 THEN 'kaksipuolinen'
        WHEN 4 THEN 'orsi'
        WHEN 5 THEN 'varreton'
    END AS arm_type_label_fi,
    NULL::text AS arm_type_label_sv,
    s.is_shared_use_pole,
    s.luminaire_count,
    s.lamp_count,
    s.lighting_class_id,
    CASE s.lighting_class_id
        WHEN 1 THEN 'M1'
        WHEN 2 THEN 'M2'
        WHEN 3 THEN 'M3a'
        WHEN 4 THEN 'M3b'
        WHEN 5 THEN 'M4'
        WHEN 6 THEN 'M5'
        WHEN 7 THEN 'M6'
        WHEN 8 THEN 'P1'
        WHEN 9 THEN 'P2'
        WHEN 10 THEN 'P3'
        WHEN 11 THEN 'P4'
        WHEN 12 THEN 'P5'
        WHEN 13 THEN 'P6'
    END AS lighting_class_label_fi,
    NULL::text AS lighting_class_label_sv,
    s.installation_method_id,
    CASE s.installation_method_id
        WHEN 1 THEN 'ei tiedossa'
        WHEN 2 THEN 'vaakaorsi'
        WHEN 3 THEN 'pystyorsi'
        WHEN 4 THEN 'ripustettava'
        WHEN 5 THEN 'muu'
    END AS installation_method_label_fi,
    NULL::text AS installation_method_label_sv,
    s.warranty_basis_id,
    CASE s.warranty_basis_id
        WHEN 1 THEN 'ei tiedossa'
        WHEN 2 THEN '1'
        WHEN 3 THEN '2'
        WHEN 4 THEN '3'
        WHEN 5 THEN '4'
        WHEN 6 THEN '5'
        WHEN 7 THEN '6'
        WHEN 8 THEN '7'
        WHEN 9 THEN '8'
        WHEN 10 THEN '9'
        WHEN 11 THEN '10'
    END AS warranty_basis_label_fi,
    NULL::text AS warranty_basis_label_sv,
    s.warranty_end_date,
    s.warranty_responsible,
    s.has_pole_grounding,
    s.grounding_value,
    s.pole_manufacturer,
    s.base,
    s.luminaire_manufacturer,
    s.luminaire_model,
    s.luminaire_power,
    s.luminaire_optics,
    s.has_dimming_profile,
    s.lamp_manufacturer,
    s.specification,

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
