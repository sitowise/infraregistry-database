-- view_traffic_sign_map_layer
--
-- Louhi map layer view for traffic signs (liikennemerkki, equipment_type_id = 4).
-- Every code value is accompanied by its label in Finnish (*_label_fi) and
-- Swedish (*_label_sv).
--
-- TEMPORARY (INFRAREGISTRY-377):
--   * *_label_sv columns are NULL until Swedish labels exist (INFRAREGISTRY-376).
--   * Labels for code lists dropped in 069_drop_legacy_equipment_tables.sql are
--     hard-coded with CASE expressions, copied from 044_liikennemerkki_codelist_additions.sql.
--     Replace them with joins once the code list issue is solved (INFRAREGISTRY-376).

CREATE OR REPLACE VIEW kohteet.view_traffic_sign_map_layer AS
WITH src AS (
    SELECT
        e.*,
        (e.properties->>'liikennemerkkityyppiId')::integer      AS traffic_sign_type_id,
        (e.properties->>'liikennemerkkityyppi2020Id')::integer  AS traffic_sign_type_2020_id,
        (e.properties->>'teksti')::text                         AS sign_text,
        (e.properties->>'arvo')::integer                        AS sign_value,
        (e.properties->>'rakenneId')::integer                   AS structure_id,
        (e.properties->>'kokoId')::integer                      AS size_id,
        (e.properties->>'korkeus')::integer                     AS height,
        (e.properties->>'kalvonTyyppiId')::integer              AS film_type_id,
        (e.properties->>'sijaintitarkenneId')::integer          AS location_detail_id,
        (e.properties->>'kaistanTyyppiId')::integer             AS lane_type_id,
        (e.properties->>'kaistanNumeroId')::integer             AS lane_number_id,
        (e.properties->>'kaksipuoleinenKytkin')::boolean        AS is_double_sided,
        (e.properties->>'suuntima')::integer                    AS bearing,
        (e.properties->>'lisakilvenVariId')::integer            AS additional_sign_color_id
    FROM kohteet.equipment e
    WHERE e.equipment_type_id = 4 AND NOT e.is_deleted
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

    -- Traffic sign fields
    s.traffic_sign_type_id,
    tst.selite::text AS traffic_sign_type_label_fi,
    NULL::text AS traffic_sign_type_label_sv,
    s.traffic_sign_type_2020_id,
    tst2020.selite::text AS traffic_sign_type_2020_label_fi,
    NULL::text AS traffic_sign_type_2020_label_sv,
    -- Sign number parsed from the label (e.g. 'A1.1. Mutka' -> 'A1.1').
    -- '0' when the label is missing or does not start with a sign number (e.g. 'ei tiedossa').
    CASE WHEN tc.code ~ '^[A-Z]?[0-9]+' THEN tc.code ELSE '0' END AS traffic_sign_type_2020_code,
    s.sign_text,
    s.sign_value,
    s.structure_id,
    CASE s.structure_id
        WHEN 1 THEN 'pylväs'
        WHEN 2 THEN 'seinä'
        WHEN 3 THEN 'silta'
        WHEN 4 THEN 'portaali'
        WHEN 5 THEN 'puoliportaali'
        WHEN 6 THEN 'puomi tai muu esterakennelma'
        WHEN 7 THEN 'muu'
    END AS structure_label_fi,
    NULL::text AS structure_label_sv,
    s.size_id,
    CASE s.size_id
        WHEN 1 THEN 'pieni'
        WHEN 2 THEN 'normaali'
        WHEN 3 THEN 'suuri'
    END AS size_label_fi,
    NULL::text AS size_label_sv,
    s.height,
    s.film_type_id,
    CASE s.film_type_id
        WHEN 1 THEN 'r1'
        WHEN 2 THEN 'r2'
        WHEN 3 THEN 'r3'
    END AS film_type_label_fi,
    NULL::text AS film_type_label_sv,
    s.location_detail_id,
    CASE s.location_detail_id
        WHEN 1 THEN 'väylän oikea puoli'
        WHEN 2 THEN 'väylän vasen puoli'
        WHEN 3 THEN 'kaistan yläpuolella'
        WHEN 4 THEN 'keskisaareke tai liikenteenjakaja'
        WHEN 5 THEN 'pitkittäin ajosuuntaan nähden'
        WHEN 6 THEN 'tie- ja katuverkon ulkopuolella, esimerkiksi parkkialue tai piha'
    END AS location_detail_label_fi,
    NULL::text AS location_detail_label_sv,
    s.lane_type_id,
    CASE s.lane_type_id
        WHEN 1 THEN 'pääkaista'
        WHEN 2 THEN 'ohituskaista'
        WHEN 3 THEN 'kääntymiskaista oikealle'
        WHEN 4 THEN 'kääntymiskaista vasemmalle'
        WHEN 5 THEN 'lisäkaista suoraan ajaville'
        WHEN 6 THEN 'liittymiskaista'
        WHEN 7 THEN 'erkanemiskaista'
        WHEN 8 THEN 'sekoittumiskaista'
        WHEN 9 THEN 'joukkoliikenteen kaista / taksikaista'
        WHEN 10 THEN 'raskaan liikenteen kaista'
        WHEN 11 THEN 'vaihtuvasuuntainen kaista'
        WHEN 12 THEN 'pyöräkaista'
        WHEN 20 THEN 'yhdistetty pyörätie ja jalkakäytävä'
        WHEN 21 THEN 'jalkakäytävä'
        WHEN 22 THEN 'pyörätie'
        WHEN 23 THEN 'kävelykatu'
        WHEN 24 THEN 'pyöräkatu'
    END AS lane_type_label_fi,
    NULL::text AS lane_type_label_sv,
    s.lane_number_id,
    CASE s.lane_number_id
        WHEN 1 THEN '11 - pääkaista'
        WHEN 2 THEN '21 - pääkaista'
        WHEN 3 THEN '31 - molempiin suuntiin liikenteen salliva kaista'
        WHEN 4 THEN 'X2 - ensimmäinen lisäkaista pääkaistan vasemmalla puolella'
        WHEN 5 THEN 'X3 - ensimmäinen lisäkaista pääkaistan oikealla puolella'
        WHEN 6 THEN 'X4 - toinen lisäkaista pääkaistan vasemmalla puolella'
        WHEN 7 THEN 'X5 - toinen lisäkaistan pääkaistan oikealla puolella'
        WHEN 8 THEN 'X6 - kolmas lisäkaista pääkaistan vasemmalla puolella'
        WHEN 9 THEN 'X7 - kolmas lisäkaistan pääkaistan oikealla puolella'
        WHEN 10 THEN 'X8 - neljäs lisäkaista pääkaistan vasemmalla puolella'
        WHEN 11 THEN 'X9 - neljäs lisäkaista pääkaistan oikealla puolella'
    END AS lane_number_label_fi,
    NULL::text AS lane_number_label_sv,
    s.is_double_sided,
    s.bearing,
    s.additional_sign_color_id,
    CASE s.additional_sign_color_id
        WHEN 1 THEN 'sininen'
        WHEN 2 THEN 'keltainen'
    END AS additional_sign_color_label_fi,
    NULL::text AS additional_sign_color_label_sv,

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
    LEFT JOIN kohteet.liikennemerkkityyppi tst ON tst.id = s.traffic_sign_type_id
    LEFT JOIN kohteet.liikennemerkkityyppi2020 tst2020 ON tst2020.id = s.traffic_sign_type_2020_id
    LEFT JOIN LATERAL (
        SELECT upper(rtrim(split_part(split_part(split_part(tst2020.selite, ' ', 1), '–', 1), '-', 1), '.')) AS code
    ) tc ON true;
