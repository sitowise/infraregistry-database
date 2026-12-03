-- pgTAP trigger test for script 071: kohteet.upsert_date_metadata_to_table().
BEGIN;
SELECT plan(7);

-- maintenance_action: insert sets created_at and modified_at
INSERT INTO kohteet.maintenance_action (performed_at, maintenance_action_type_id, created_at, modified_at)
    VALUES (now(), 1, '1999-01-01', '1999-01-01');

SELECT is(
    (SELECT created_at FROM kohteet.maintenance_action ORDER BY id DESC LIMIT 1),
    now(),
    'insert sets created_at');
SELECT is(
    (SELECT modified_at FROM kohteet.maintenance_action ORDER BY id DESC LIMIT 1),
    now(),
    'insert sets modified_at');

-- maintenance_action: update keeps created_at and sets modified_at
UPDATE kohteet.maintenance_action
   SET created_at = '1999-01-01', modified_at = '1999-01-01', is_deleted = true
 WHERE id = (SELECT max(id) FROM kohteet.maintenance_action);

SELECT is(
    (SELECT created_at FROM kohteet.maintenance_action ORDER BY id DESC LIMIT 1),
    now(),
    'update preserves created_at');
SELECT is(
    (SELECT modified_at FROM kohteet.maintenance_action ORDER BY id DESC LIMIT 1),
    now(),
    'update sets modified_at');

-- Another table that uses the function keeps the old column behaviour
CREATE TEMPORARY TABLE legacy_dates_test (
    id serial PRIMARY KEY,
    luonti_pvm timestamptz NOT NULL,
    muokkaus_pvm timestamptz NOT NULL,
    note text
);
CREATE TRIGGER upsert_date_metadata_trg BEFORE INSERT OR UPDATE ON legacy_dates_test
    FOR EACH ROW EXECUTE FUNCTION kohteet.upsert_date_metadata_to_table();

INSERT INTO legacy_dates_test (luonti_pvm, muokkaus_pvm) VALUES ('1999-01-01', '1999-01-01');
SELECT is((SELECT luonti_pvm FROM legacy_dates_test), now(), 'other table: insert sets luonti_pvm');
SELECT is((SELECT muokkaus_pvm FROM legacy_dates_test), now(), 'other table: insert sets muokkaus_pvm');

UPDATE legacy_dates_test SET luonti_pvm = '1999-01-01', muokkaus_pvm = '1999-01-01', note = 'x';
SELECT ok(
    (SELECT luonti_pvm = now() AND muokkaus_pvm = now() FROM legacy_dates_test),
    'other table: update preserves luonti_pvm and sets muokkaus_pvm');

SELECT * FROM finish();
ROLLBACK;
