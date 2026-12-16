-- ============================================================================
-- 071_rename_varuste_toimenpide_to_maintenance_action.sql
-- Renames kohteet.varuste_toimenpide and its columns, constraints and identity
-- sequence into English, and moves the date trigger to a new function.
--
-- Prerequisite: the equipment tables must exist, including
-- kohteet.equipment_maintenance_action.
--
-- Metadata only: no rows are changed. The script is a single DO block, so any
-- failure undoes every step. Running it again is a no-op.
--
-- Renamed objects (M = mandatory: the script fails when it is missing and not
-- already renamed; O = optional: skipped when missing):
--   M table       kohteet.varuste_toimenpide -> kohteet.maintenance_action
--   M column      yksilointitieto        -> uuid
--   M column      toimenpiteen_ajankohta -> performed_at
--   M column      toimenpidetyyppi_id    -> maintenance_action_type_id
--   M column      tietolahde_id          -> data_source_id
--   M column      luonti_pvm             -> created_at
--   M column      muokkaus_pvm           -> modified_at
--   M constraint  varuste_toimenpide_pkey                      -> maintenance_action_pkey
--   M constraint  varuste_toimenpide_yksilointitieto_key       -> maintenance_action_uuid_key
--   M constraint  varuste_toimenpide_toimenpidetyyppi_id_fk    -> maintenance_action_maintenance_action_type_id_fk
--   M constraint  varuste_toimenpide_tietolahde_id_fk          -> maintenance_action_data_source_id_fk
--   O constraint  varuste_toimenpide_<column>_not_null         -> maintenance_action_<new column>_not_null
--                 (PostgreSQL 18 and later only)
--   M sequence    kohteet.varuste_toimenpide_id_seq            -> kohteet.maintenance_action_id_seq
--   O index       other indexes of the table whose name starts with varuste_toimenpide
--   M function    kohteet.upsert_created_modified_at_to_table() is created, trigger
--                 upsert_date_metadata_trg uses it, and
--                 kohteet.upsert_date_metadata_to_table() is dropped when no trigger uses it
--
-- Manual rollback (DbUp only moves forward). Run the statements below in one
-- transaction, then delete this script's row from the DbUp journal table:
--
--   BEGIN;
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
--   -- PostgreSQL 18 and later only: rename the NOT NULL constraints back, for example
--   -- ALTER TABLE kohteet.varuste_toimenpide RENAME CONSTRAINT maintenance_action_id_not_null TO varuste_toimenpide_id_not_null;
--   -- (same for uuid, performed_at, maintenance_action_type_id, created_at, modified_at, is_deleted;
--   --  the old names use the old column names)
--   CREATE OR REPLACE FUNCTION kohteet.upsert_date_metadata_to_table()
--       RETURNS TRIGGER AS $function$
--   BEGIN
--       NEW.muokkaus_pvm := now();
--
--       IF TG_OP = 'INSERT' THEN
--           NEW.luonti_pvm := now();
--       ELSIF TG_OP = 'UPDATE' THEN
--           NEW.luonti_pvm := OLD.luonti_pvm;
--       END IF;
--
--       RETURN NEW;
--   END;
--   $function$ LANGUAGE plpgsql;
--   DROP TRIGGER upsert_date_metadata_trg ON kohteet.varuste_toimenpide;
--   CREATE TRIGGER upsert_date_metadata_trg BEFORE INSERT OR UPDATE ON kohteet.varuste_toimenpide
--       FOR EACH ROW EXECUTE FUNCTION kohteet.upsert_date_metadata_to_table();
--   DROP FUNCTION kohteet.upsert_created_modified_at_to_table();
--   COMMIT;
-- ============================================================================

DO $$
DECLARE
    c_new_tbl CONSTANT text := 'kohteet.maintenance_action';
    v_step    text := 'detect state';
    v_old     regclass := to_regclass('kohteet.varuste_toimenpide');
    v_new     regclass := to_regclass('kohteet.maintenance_action');
    v_link    regclass := to_regclass('kohteet.equipment_maintenance_action');
    v_tbl     regclass;
    v_rec     record;
    v_name    text;
    v_new_col text;
    v_seq     text;
    v_seq_rel text;
    v_msg     text;
    v_detail  text;
    v_hint    text;
    c_col_map CONSTANT jsonb := '{
        "yksilointitieto": "uuid",
        "toimenpiteen_ajankohta": "performed_at",
        "toimenpidetyyppi_id": "maintenance_action_type_id",
        "tietolahde_id": "data_source_id",
        "luonti_pvm": "created_at",
        "muokkaus_pvm": "modified_at"
    }';
BEGIN
    -- ------------------------------------------------------------------
    -- State detection and prerequisites
    -- ------------------------------------------------------------------
    IF v_link IS NULL THEN
        RAISE EXCEPTION 'kohteet.equipment_maintenance_action does not exist. The equipment tables have not been created.';
    END IF;
    IF v_old IS NULL AND v_new IS NULL THEN
        RAISE EXCEPTION 'Neither kohteet.varuste_toimenpide nor kohteet.maintenance_action exists.';
    END IF;
    IF v_old IS NOT NULL AND v_new IS NOT NULL THEN
        RAISE EXCEPTION 'Both kohteet.varuste_toimenpide and kohteet.maintenance_action exist. Manual intervention is needed.';
    END IF;

    v_tbl := COALESCE(v_old, v_new);

    v_step := 'check foreign keys from other tables';
    SELECT c.conrelid::regclass::text AS tbl, c.conname AS con
    INTO v_rec
    FROM pg_constraint c
    WHERE c.contype = 'f' AND c.confrelid = v_tbl AND c.conrelid <> v_link
    LIMIT 1;
    IF v_rec.tbl IS NOT NULL THEN
        RAISE EXCEPTION 'Table % has foreign key % that references the maintenance action table. Handle it before renaming.',
            v_rec.tbl, v_rec.con;
    END IF;

    IF v_old IS NOT NULL THEN
        v_step := 'check function bodies for the old table name';
        SELECT n.nspname || '.' || p.proname
        INTO v_name
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
          AND p.prokind IN ('f', 'p')
          AND lower(p.prosrc) ~ '(^|[^a-z0-9_])varuste_toimenpide([^a-z0-9_]|$)'
        LIMIT 1;
        IF v_name IS NOT NULL THEN
            RAISE EXCEPTION 'Function % mentions the old table name varuste_toimenpide. Update it before renaming.', v_name;
        END IF;
    END IF;

    -- ------------------------------------------------------------------
    -- Table (mandatory)
    -- ------------------------------------------------------------------
    IF v_old IS NOT NULL THEN
        v_step := 'rename table';
        ALTER TABLE kohteet.varuste_toimenpide RENAME TO maintenance_action;
    END IF;
    v_tbl := to_regclass(c_new_tbl);

    -- ------------------------------------------------------------------
    -- Columns (all mandatory)
    -- ------------------------------------------------------------------
    FOR v_rec IN SELECT key AS old_name, value AS new_name FROM jsonb_each_text(c_col_map) LOOP
        v_step := format('rename column %s', v_rec.old_name);
        IF EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = v_tbl AND attname = v_rec.old_name AND attnum > 0 AND NOT attisdropped) THEN
            EXECUTE format('ALTER TABLE %s RENAME COLUMN %I TO %I', c_new_tbl, v_rec.old_name, v_rec.new_name);
        ELSIF EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = v_tbl AND attname = v_rec.new_name AND attnum > 0 AND NOT attisdropped) THEN
            NULL; -- already renamed
        ELSE
            RAISE EXCEPTION 'Mandatory column % not found in %', v_rec.old_name, c_new_tbl;
        END IF;
    END LOOP;

    -- ------------------------------------------------------------------
    -- Constraints (all mandatory)
    -- ------------------------------------------------------------------
    FOR v_rec IN
        SELECT * FROM (VALUES
            ('varuste_toimenpide_pkey', 'maintenance_action_pkey'),
            ('varuste_toimenpide_yksilointitieto_key', 'maintenance_action_uuid_key'),
            ('varuste_toimenpide_toimenpidetyyppi_id_fk', 'maintenance_action_maintenance_action_type_id_fk'),
            ('varuste_toimenpide_tietolahde_id_fk', 'maintenance_action_data_source_id_fk')
        ) AS m(old_name, new_name)
    LOOP
        v_step := format('rename constraint %s', v_rec.old_name);
        IF EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid = v_tbl AND conname = v_rec.old_name) THEN
            EXECUTE format('ALTER TABLE %s RENAME CONSTRAINT %I TO %I', c_new_tbl, v_rec.old_name, v_rec.new_name);
        ELSIF EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid = v_tbl AND conname = v_rec.new_name) THEN
            NULL; -- already renamed
        ELSE
            RAISE EXCEPTION 'Mandatory constraint % not found on %', v_rec.old_name, c_new_tbl;
        END IF;
    END LOOP;

    -- NOT NULL constraints listed by the server (PostgreSQL 18 and later, all optional)
    FOR v_rec IN
        SELECT conname FROM pg_constraint
        WHERE conrelid = v_tbl AND contype = 'n' AND conname ~ '^varuste_toimenpide_.+_not_null$'
        ORDER BY conname
    LOOP
        v_step := format('rename constraint %s', v_rec.conname);
        v_name := regexp_replace(v_rec.conname, '^varuste_toimenpide_(.+)_not_null$', '\1');
        v_new_col := COALESCE(c_col_map ->> v_name, v_name);
        EXECUTE format('ALTER TABLE %s RENAME CONSTRAINT %I TO %I', c_new_tbl, v_rec.conname,
                       'maintenance_action_' || v_new_col || '_not_null');
    END LOOP;

    -- ------------------------------------------------------------------
    -- Identity sequence (mandatory)
    -- ------------------------------------------------------------------
    v_step := 'rename identity sequence';
    v_seq := pg_get_serial_sequence(c_new_tbl, 'id');
    IF v_seq IS NULL THEN
        RAISE EXCEPTION 'Mandatory identity sequence of column id not found on %', c_new_tbl;
    END IF;
    SELECT relname INTO v_seq_rel FROM pg_class WHERE oid = v_seq::regclass;
    IF v_seq_rel <> 'maintenance_action_id_seq' THEN
        EXECUTE format('ALTER SEQUENCE %s RENAME TO %I', v_seq, 'maintenance_action_id_seq');
    END IF;

    -- ------------------------------------------------------------------
    -- Other indexes (optional)
    -- ------------------------------------------------------------------
    FOR v_rec IN
        SELECT ic.relname AS idx
        FROM pg_index i
        JOIN pg_class ic ON ic.oid = i.indexrelid
        WHERE i.indrelid = v_tbl
          AND ic.relname LIKE 'varuste\_toimenpide%'
          AND NOT EXISTS (SELECT 1 FROM pg_constraint k WHERE k.conindid = i.indexrelid)
        ORDER BY ic.relname
    LOOP
        v_step := format('rename index %s', v_rec.idx);
        EXECUTE format('ALTER INDEX kohteet.%I RENAME TO %I', v_rec.idx,
                       replace(v_rec.idx, 'varuste_toimenpide', 'maintenance_action'));
    END LOOP;

    -- ------------------------------------------------------------------
    -- Trigger function and trigger
    -- ------------------------------------------------------------------
    v_step := 'create trigger function';
    EXECUTE $body$
        CREATE OR REPLACE FUNCTION kohteet.upsert_created_modified_at_to_table()
            RETURNS TRIGGER AS $function$
        BEGIN
            NEW.modified_at := now();

            IF TG_OP = 'INSERT' THEN
                NEW.created_at := now();
            ELSIF TG_OP = 'UPDATE' THEN
                NEW.created_at := OLD.created_at;
            END IF;

            RETURN NEW;
        END;
        $function$ LANGUAGE plpgsql
    $body$;
    ALTER FUNCTION kohteet.upsert_created_modified_at_to_table() OWNER TO $DatabaseOwner$;

    v_step := 'move trigger upsert_date_metadata_trg';
    IF NOT EXISTS (
        SELECT 1 FROM pg_trigger t
        JOIN pg_proc p ON p.oid = t.tgfoid
        WHERE t.tgrelid = v_tbl AND t.tgname = 'upsert_date_metadata_trg'
          AND p.pronamespace = 'kohteet'::regnamespace AND p.proname = 'upsert_created_modified_at_to_table'
    ) THEN
        DROP TRIGGER IF EXISTS upsert_date_metadata_trg ON kohteet.maintenance_action;
        CREATE TRIGGER upsert_date_metadata_trg
            BEFORE INSERT OR UPDATE ON kohteet.maintenance_action
            FOR EACH ROW EXECUTE FUNCTION kohteet.upsert_created_modified_at_to_table();
    END IF;

    v_step := 'drop old trigger function';
    IF to_regprocedure('kohteet.upsert_date_metadata_to_table()') IS NOT NULL
       AND NOT EXISTS (
           SELECT 1 FROM pg_trigger t
           JOIN pg_proc p ON p.oid = t.tgfoid
           WHERE p.pronamespace = 'kohteet'::regnamespace AND p.proname = 'upsert_date_metadata_to_table'
       )
    THEN
        DROP FUNCTION kohteet.upsert_date_metadata_to_table();
    END IF;

    -- ------------------------------------------------------------------
    -- Verification
    -- ------------------------------------------------------------------
    v_step := 'verify names';
    SELECT x.kind || ' ' || x.name INTO v_name FROM (
        SELECT 'constraint' AS kind, conname::text AS name FROM pg_constraint WHERE conrelid = v_tbl
        UNION ALL
        SELECT 'index', ic.relname::text FROM pg_index i JOIN pg_class ic ON ic.oid = i.indexrelid WHERE i.indrelid = v_tbl
        UNION ALL
        SELECT 'sequence', relname::text FROM pg_class WHERE oid = pg_get_serial_sequence(c_new_tbl, 'id')::regclass
        UNION ALL
        SELECT 'trigger', tgname::text FROM pg_trigger WHERE tgrelid = v_tbl AND NOT tgisinternal
    ) x
    WHERE x.name ~ 'varuste_toimenpide|yksilointitieto|toimenpidetyyppi_id|tietolahde_id'
    ORDER BY x.kind, x.name
    LIMIT 1;
    IF v_name IS NOT NULL THEN
        RAISE EXCEPTION 'Old name remains: %', v_name;
    END IF;

    v_step := 'verify link table foreign key';
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint c
        JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
        WHERE c.conrelid = v_link AND c.contype = 'f' AND c.confrelid = v_tbl
          AND array_length(c.conkey, 1) = 1 AND a.attname = 'maintenance_action_id'
          AND c.confdeltype = 'c' AND c.confupdtype = 'c'
          AND c.condeferrable AND c.condeferred
    ) THEN
        RAISE EXCEPTION 'Foreign key of kohteet.equipment_maintenance_action.maintenance_action_id does not reference % with ON DELETE CASCADE ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED', c_new_tbl;
    END IF;

    v_step := 'verify code list foreign keys';
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = v_tbl AND conname = 'maintenance_action_maintenance_action_type_id_fk'
          AND confrelid = to_regclass('kohteet.koodisto_varuste_toimenpidetyyppi')
          AND confmatchtype = 'f' AND confdeltype = 'r' AND confupdtype = 'c'
    ) OR NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = v_tbl AND conname = 'maintenance_action_data_source_id_fk'
          AND confrelid = to_regclass('kohteet.koodisto_tietolahde')
          AND confmatchtype = 'f' AND confdeltype = 'r' AND confupdtype = 'c'
    ) THEN
        RAISE EXCEPTION 'A code list foreign key of % has changed definition', c_new_tbl;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = v_tbl AND attname = 'maintenance_action_type_id' AND attnotnull)
       OR EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = v_tbl AND attname = 'data_source_id' AND attnotnull)
    THEN
        RAISE EXCEPTION 'Nullability of a code list column of % has changed', c_new_tbl;
    END IF;

EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT, v_detail = PG_EXCEPTION_DETAIL, v_hint = PG_EXCEPTION_HINT;
    RAISE EXCEPTION 'Rename failed at step "%": %', v_step, v_msg
        USING ERRCODE = SQLSTATE, DETAIL = COALESCE(v_detail, ''), HINT = COALESCE(v_hint, '');
END
$$;
