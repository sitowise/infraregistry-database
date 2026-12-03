-- Rollback of script 071 (maintenance_action back to varuste_toimenpide).
-- Run manually with psql. After running it, delete the journal row of script 071
-- from public.schemaversions so that DbUp applies the script again.
DO $$
DECLARE
    v_not_null record;
BEGIN
    ALTER TABLE kohteet.maintenance_action RENAME TO varuste_toimenpide;
    ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN uuid TO yksilointitieto;
    ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN performed_at TO toimenpiteen_ajankohta;
    ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN maintenance_action_type_id TO toimenpidetyyppi_id;
    ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN data_source_id TO tietolahde_id;
    ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN created_at TO luonti_pvm;
    ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN modified_at TO muokkaus_pvm;
    ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT maintenance_action_pkey TO varuste_toimenpide_pkey;
    ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT maintenance_action_uuid_key TO varuste_toimenpide_yksilointitieto_key;
    ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT maintenance_action_maintenance_action_type_id_fk TO varuste_toimenpide_toimenpidetyyppi_id_fk;
    ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT maintenance_action_data_source_id_fk TO varuste_toimenpide_tietolahde_id_fk;
    ALTER SEQUENCE kohteet.maintenance_action_id_seq RENAME TO varuste_toimenpide_id_seq;

    FOR v_not_null IN
        SELECT c.conname::text AS old_name, a.attname::text AS column_name
          FROM pg_constraint c
          JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
         WHERE c.conrelid = 'kohteet.varuste_toimenpide'::regclass
           AND c.contype = 'n'
           AND c.conname LIKE 'maintenance\_action\_%'
    LOOP
        EXECUTE format('ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT %I TO %I',
                       v_not_null.old_name, 'varuste_toimenpide_' || v_not_null.column_name || '_not_null');
    END LOOP;

    CREATE OR REPLACE FUNCTION kohteet.upsert_date_metadata_to_table()
        RETURNS TRIGGER AS $body$
    BEGIN
        NEW.muokkaus_pvm := now();
        IF TG_OP = 'INSERT' THEN
            NEW.luonti_pvm := now();
        ELSIF TG_OP = 'UPDATE' THEN
            NEW.luonti_pvm := OLD.luonti_pvm;
        END IF;
        RETURN NEW;
    END;
    $body$ LANGUAGE plpgsql;
END
$$;
