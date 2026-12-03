-- pgTAP schema test for script 071 (rename of varuste_toimenpide to maintenance_action).
BEGIN;
SELECT plan(30);

SELECT has_table('kohteet', 'maintenance_action', 'table kohteet.maintenance_action exists');
SELECT hasnt_table('kohteet', 'varuste_toimenpide', 'table kohteet.varuste_toimenpide no longer exists');

SELECT has_column('kohteet', 'maintenance_action', 'id', 'column id');
SELECT has_column('kohteet', 'maintenance_action', 'uuid', 'column uuid');
SELECT has_column('kohteet', 'maintenance_action', 'performed_at', 'column performed_at');
SELECT has_column('kohteet', 'maintenance_action', 'maintenance_action_type_id', 'column maintenance_action_type_id');
SELECT has_column('kohteet', 'maintenance_action', 'data_source_id', 'column data_source_id');
SELECT has_column('kohteet', 'maintenance_action', 'created_at', 'column created_at');
SELECT has_column('kohteet', 'maintenance_action', 'modified_at', 'column modified_at');
SELECT has_column('kohteet', 'maintenance_action', 'is_deleted', 'column is_deleted');

SELECT hasnt_column('kohteet', 'maintenance_action', 'yksilointitieto', 'old column yksilointitieto is gone');
SELECT hasnt_column('kohteet', 'maintenance_action', 'toimenpiteen_ajankohta', 'old column toimenpiteen_ajankohta is gone');
SELECT hasnt_column('kohteet', 'maintenance_action', 'toimenpidetyyppi_id', 'old column toimenpidetyyppi_id is gone');
SELECT hasnt_column('kohteet', 'maintenance_action', 'tietolahde_id', 'old column tietolahde_id is gone');
SELECT hasnt_column('kohteet', 'maintenance_action', 'luonti_pvm', 'old column luonti_pvm is gone');
SELECT hasnt_column('kohteet', 'maintenance_action', 'muokkaus_pvm', 'old column muokkaus_pvm is gone');

SELECT is(
    (SELECT count(*)::int FROM pg_constraint
      WHERE conrelid = 'kohteet.maintenance_action'::regclass
        AND conname IN ('maintenance_action_pkey', 'maintenance_action_uuid_key',
                        'maintenance_action_maintenance_action_type_id_fk',
                        'maintenance_action_data_source_id_fk')),
    4,
    'the four renamed constraints exist');

SELECT is(
    (SELECT count(*)::int FROM (
        SELECT conname::text AS name FROM pg_constraint
         WHERE conrelid = 'kohteet.maintenance_action'::regclass
        UNION ALL
        SELECT indexrelid::regclass::text FROM pg_index
         WHERE indrelid = 'kohteet.maintenance_action'::regclass
        UNION ALL
        SELECT relname::text FROM pg_class
         WHERE relkind = 'S' AND relnamespace = 'kohteet'::regnamespace
     ) t WHERE name LIKE '%varuste_toimenpide%'
          OR name LIKE '%yksilointitieto%'
          OR name LIKE '%toimenpidetyyppi_id%'
          OR name LIKE '%tietolahde_id%'),
    0,
    'no constraint, index or sequence of the table carries an old name');

SELECT ok(to_regclass('kohteet.maintenance_action_id_seq') IS NOT NULL, 'identity sequence has the new name');
SELECT ok(to_regclass('kohteet.varuste_toimenpide_id_seq') IS NULL, 'identity sequence with the old name is gone');

SELECT has_table('kohteet', 'koodisto_varuste_toimenpidetyyppi', 'code list koodisto_varuste_toimenpidetyyppi is unchanged');
SELECT has_table('kohteet', 'koodisto_tietolahde', 'code list koodisto_tietolahde is unchanged');
SELECT is((SELECT count(*)::int FROM kohteet.koodisto_varuste_toimenpidetyyppi), 6, 'maintenance action type code list has 6 rows');
SELECT is(
    (SELECT array_agg(selite ORDER BY id) FROM kohteet.koodisto_varuste_toimenpidetyyppi),
    ARRAY['tarkastus', 'korjaus', 'puhdistus', 'korvaus', 'poisto', 'tyhjennys']::text[],
    'maintenance action type code list values are unchanged');
SELECT is((SELECT count(*)::int FROM kohteet.koodisto_tietolahde), 2, 'data source code list has 2 rows');

SELECT ok(
    EXISTS (SELECT 1 FROM pg_constraint
             WHERE conname = 'maintenance_action_maintenance_action_type_id_fk'
               AND confrelid = 'kohteet.koodisto_varuste_toimenpidetyyppi'::regclass
               AND confmatchtype = 'f' AND confdeltype = 'r' AND confupdtype = 'c'),
    'type foreign key keeps MATCH FULL ON DELETE RESTRICT ON UPDATE CASCADE');
SELECT ok(
    EXISTS (SELECT 1 FROM pg_constraint
             WHERE conname = 'maintenance_action_data_source_id_fk'
               AND confrelid = 'kohteet.koodisto_tietolahde'::regclass
               AND confmatchtype = 'f' AND confdeltype = 'r' AND confupdtype = 'c'),
    'data source foreign key keeps MATCH FULL ON DELETE RESTRICT ON UPDATE CASCADE');
SELECT ok(
    EXISTS (SELECT 1 FROM pg_constraint
             WHERE conrelid = 'kohteet.equipment_maintenance_action'::regclass
               AND confrelid = 'kohteet.maintenance_action'::regclass
               AND contype = 'f' AND confdeltype = 'c' AND confupdtype = 'c'
               AND condeferrable AND condeferred),
    'equipment_maintenance_action foreign key references maintenance_action with ON DELETE CASCADE ON UPDATE CASCADE DEFERRABLE INITIALLY DEFERRED');

SELECT col_not_null('kohteet', 'maintenance_action', 'maintenance_action_type_id', 'maintenance_action_type_id is NOT NULL');
SELECT col_is_null('kohteet', 'maintenance_action', 'data_source_id', 'data_source_id is nullable');

SELECT * FROM finish();
ROLLBACK;
