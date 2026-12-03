-- 071_rename_varuste_toimenpide_to_maintenance_action.sql
--
-- Renames table kohteet.varuste_toimenpide and its columns, constraints,
-- sequence and trigger function to English names.
-- All renames are metadata only: rows, ids and uuid values are not changed.
-- The code list tables koodisto_varuste_toimenpidetyyppi and koodisto_tietolahde
-- keep their names.
--
-- The whole migration is one DO block (one SQL statement), so it is atomic:
-- any failure inside the block leaves the database as it was before the run.
-- There are no optional objects: a missing object aborts the block and names the object.
-- The script is idempotent: when kohteet.maintenance_action already exists it does nothing.
--
-- Rollback description (run manually, in this order):
--   ALTER TABLE kohteet.maintenance_action RENAME TO varuste_toimenpide;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN uuid TO yksilointitieto;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN performed_at TO toimenpiteen_ajankohta;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN maintenance_action_type_id TO toimenpidetyyppi_id;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN data_source_id TO tietolahde_id;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN created_at TO luonti_pvm;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME COLUMN modified_at TO muokkaus_pvm;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT maintenance_action_pkey TO varuste_toimenpide_pkey;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT maintenance_action_uuid_key TO varuste_toimenpide_yksilointitieto_key;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT maintenance_action_maintenance_action_type_id_fk TO varuste_toimenpide_toimenpidetyyppi_id_fk;
--   ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT maintenance_action_data_source_id_fk TO varuste_toimenpide_tietolahde_id_fk;
--   ALTER SEQUENCE kohteet.maintenance_action_id_seq RENAME TO varuste_toimenpide_id_seq;
--   On PostgreSQL 18 and later, also rename each constraint maintenance_action_<column>_not_null
--   back to varuste_toimenpide_<old column>_not_null.
--   Restore kohteet.upsert_date_metadata_to_table() with the body from script 029
--   (sets muokkaus_pvm and luonti_pvm).
DO $$
DECLARE
    v_count_before integer;
    v_count_after integer;
    v_links_before integer;
    v_links_after integer;
    v_orphans integer;
    v_other_fk text;
    v_leftover text;
    v_not_null record;
BEGIN
    -- Idempotency: already migrated.
    IF to_regclass('kohteet.maintenance_action') IS NOT NULL THEN
        RAISE NOTICE 'kohteet.maintenance_action already exists, nothing to do';
        RETURN;
    END IF;

    -- Guard 1: prerequisite scripts (059 and later) must have been applied.
    IF to_regclass('kohteet.equipment_maintenance_action') IS NULL THEN
        RAISE EXCEPTION 'Table kohteet.equipment_maintenance_action is missing: apply scripts 059 to 070 before this script';
    END IF;
    IF to_regclass('kohteet.varuste_toimenpide') IS NULL THEN
        RAISE EXCEPTION 'Table kohteet.varuste_toimenpide is missing: apply scripts 029 and 058 before this script';
    END IF;

    -- Guard 2: only equipment_maintenance_action may reference the table.
    SELECT c.conrelid::regclass::text || ' (' || c.conname || ')'
      INTO v_other_fk
      FROM pg_constraint c
     WHERE c.contype = 'f'
       AND c.confrelid = 'kohteet.varuste_toimenpide'::regclass
       AND c.conrelid <> 'kohteet.equipment_maintenance_action'::regclass
     LIMIT 1;
    IF v_other_fk IS NOT NULL THEN
        RAISE EXCEPTION 'Unexpected foreign key to kohteet.varuste_toimenpide from %', v_other_fk;
    END IF;

    EXECUTE 'SELECT count(*) FROM kohteet.varuste_toimenpide' INTO v_count_before;
    SELECT count(*) INTO v_links_before FROM kohteet.equipment_maintenance_action;
    RAISE NOTICE 'Before: % rows in varuste_toimenpide, % rows in equipment_maintenance_action', v_count_before, v_links_before;

    -- Table (mandatory)
    ALTER TABLE kohteet.varuste_toimenpide RENAME TO maintenance_action;

    -- Columns (mandatory); id and is_deleted keep their names
    ALTER TABLE kohteet.maintenance_action RENAME COLUMN yksilointitieto TO uuid;
    ALTER TABLE kohteet.maintenance_action RENAME COLUMN toimenpiteen_ajankohta TO performed_at;
    ALTER TABLE kohteet.maintenance_action RENAME COLUMN toimenpidetyyppi_id TO maintenance_action_type_id;
    ALTER TABLE kohteet.maintenance_action RENAME COLUMN tietolahde_id TO data_source_id;
    ALTER TABLE kohteet.maintenance_action RENAME COLUMN luonti_pvm TO created_at;
    ALTER TABLE kohteet.maintenance_action RENAME COLUMN muokkaus_pvm TO modified_at;

    -- Constraints (mandatory); renaming a constraint also renames its index
    ALTER TABLE kohteet.maintenance_action RENAME CONSTRAINT varuste_toimenpide_pkey TO maintenance_action_pkey;
    ALTER TABLE kohteet.maintenance_action RENAME CONSTRAINT varuste_toimenpide_yksilointitieto_key TO maintenance_action_uuid_key;
    ALTER TABLE kohteet.maintenance_action RENAME CONSTRAINT varuste_toimenpide_toimenpidetyyppi_id_fk TO maintenance_action_maintenance_action_type_id_fk;
    ALTER TABLE kohteet.maintenance_action RENAME CONSTRAINT varuste_toimenpide_tietolahde_id_fk TO maintenance_action_data_source_id_fk;

    -- Named NOT NULL constraints (PostgreSQL 18 and later list them in pg_constraint;
    -- on earlier versions the loop finds nothing)
    FOR v_not_null IN
        SELECT c.conname::text AS old_name, a.attname::text AS column_name
          FROM pg_constraint c
          JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
         WHERE c.conrelid = 'kohteet.maintenance_action'::regclass
           AND c.contype = 'n'
           AND c.conname LIKE 'varuste\_toimenpide\_%'
    LOOP
        EXECUTE format('ALTER TABLE kohteet.maintenance_action RENAME CONSTRAINT %I TO %I',
                       v_not_null.old_name, 'maintenance_action_' || v_not_null.column_name || '_not_null');
    END LOOP;

    -- Identity sequence (mandatory)
    ALTER SEQUENCE kohteet.varuste_toimenpide_id_seq RENAME TO maintenance_action_id_seq;

    -- Trigger function (mandatory): the trigger upsert_date_metadata_trg stays bound to the renamed table
    CREATE OR REPLACE FUNCTION kohteet.upsert_date_metadata_to_table()
        RETURNS TRIGGER AS $function$
    BEGIN
        IF TG_TABLE_NAME = 'maintenance_action' THEN
            NEW.modified_at := now();
            IF TG_OP = 'INSERT' THEN
                NEW.created_at := now();
            ELSIF TG_OP = 'UPDATE' THEN
                NEW.created_at := OLD.created_at;
            END IF;
        ELSE
            NEW.muokkaus_pvm := now();
            IF TG_OP = 'INSERT' THEN
                NEW.luonti_pvm := now();
            ELSIF TG_OP = 'UPDATE' THEN
                NEW.luonti_pvm := OLD.luonti_pvm;
            END IF;
        END IF;
        RETURN NEW;
    END;
    $function$ LANGUAGE plpgsql;
    ALTER FUNCTION kohteet.upsert_date_metadata_to_table() OWNER TO $DatabaseOwner$;

    -- Final checks: any failure rolls back everything above
    SELECT count(*) INTO v_count_after FROM kohteet.maintenance_action;
    SELECT count(*) INTO v_links_after FROM kohteet.equipment_maintenance_action;
    RAISE NOTICE 'After: % rows in maintenance_action, % rows in equipment_maintenance_action', v_count_after, v_links_after;
    IF v_count_after <> v_count_before THEN
        RAISE EXCEPTION 'Row count mismatch in maintenance_action: % before, % after', v_count_before, v_count_after;
    END IF;
    IF v_links_after <> v_links_before THEN
        RAISE EXCEPTION 'Row count mismatch in equipment_maintenance_action: % before, % after', v_links_before, v_links_after;
    END IF;

    SELECT count(*) INTO v_orphans
      FROM kohteet.equipment_maintenance_action l
     WHERE NOT EXISTS (SELECT 1 FROM kohteet.maintenance_action m WHERE m.id = l.maintenance_action_id);
    IF v_orphans > 0 THEN
        RAISE EXCEPTION '% rows in equipment_maintenance_action refer to a missing maintenance_action', v_orphans;
    END IF;

    SELECT string_agg(name, ', ') INTO v_leftover
      FROM (
          SELECT a.attname::text AS name
            FROM pg_attribute a
           WHERE a.attrelid = 'kohteet.maintenance_action'::regclass
             AND a.attnum > 0 AND NOT a.attisdropped
             AND a.attname IN ('yksilointitieto', 'toimenpiteen_ajankohta', 'toimenpidetyyppi_id',
                               'tietolahde_id', 'luonti_pvm', 'muokkaus_pvm')
          UNION ALL
          SELECT c.conname::text
            FROM pg_constraint c
           WHERE c.conrelid = 'kohteet.maintenance_action'::regclass
             AND c.conname LIKE '%varuste_toimenpide%'
          UNION ALL
          SELECT i.indexrelid::regclass::text
            FROM pg_index i
           WHERE i.indrelid = 'kohteet.maintenance_action'::regclass
             AND i.indexrelid::regclass::text LIKE '%varuste_toimenpide%'
          UNION ALL
          SELECT s.relname::text
            FROM pg_class s
           WHERE s.relkind = 'S'
             AND s.relnamespace = 'kohteet'::regnamespace
             AND s.relname LIKE '%varuste_toimenpide\_id\_seq'
      ) t;
    IF v_leftover IS NOT NULL THEN
        RAISE EXCEPTION 'Objects with old names remain: %', v_leftover;
    END IF;
END
$$;
