<#
Scenario tests for script 071 (rename of varuste_toimenpide to maintenance_action).

Every migration run goes through the real DbUp runner, so atomicity is verified end to end.
Run against a SCRATCH database that already has scripts 000 to 070 applied (script 071 may or
may not be applied). The script rolls 071 back with tests/rollback_071.sql between scenarios
and removes its own test data. Never point it at a database that holds real data.

Usage:
  $env:PGPASSWORD = '<password>'
  ./tests/migration_071_scenarios.ps1 -Database my_scratch_db -User my_user
#>
param(
    [Parameter(Mandatory = $true)][string]$Database,
    [Parameter(Mandatory = $true)][string]$User,
    [string]$DbHost = 'localhost',
    [int]$Srid = 3877,
    [string]$MunicipalityCode = '91',
    [string]$Psql = 'psql'
)

$ErrorActionPreference = 'Continue'
if (-not $env:PGPASSWORD) { throw 'Set $env:PGPASSWORD before running this script.' }

$repoRoot = Split-Path -Parent $PSScriptRoot
$projectPath = Join-Path $repoRoot 'InfraRegistry.DbUp.csproj'
$scriptPath = Join-Path $repoRoot 'Scripts/071_rename_varuste_toimenpide_to_maintenance_action.sql'
$rollbackPath = Join-Path $PSScriptRoot 'rollback_071.sql'
$connectionString = "Server=$DbHost;Database=$Database;Username=$User;Password=$($env:PGPASSWORD);Include Error Detail=True"

$script:failures = 0

function Invoke-Sql([string]$Sql) {
    $out = & $Psql -h $DbHost -U $User -d $Database -q -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
    if ($LASTEXITCODE -ne 0) { throw "SQL failed: $Sql`n$out" }
    return ($out | Out-String).Trim()
}

function Invoke-SqlFile([string]$Path) {
    $out = & $Psql -h $DbHost -U $User -d $Database -q -At -v ON_ERROR_STOP=1 -f $Path 2>&1
    if ($LASTEXITCODE -ne 0) { throw "SQL file failed: $Path`n$out" }
    return ($out | Out-String).Trim()
}

function Invoke-DbUp {
    $out = & dotnet run --project $projectPath -- update $connectionString $Srid $MunicipalityCode 2>&1 | Out-String
    return [pscustomobject]@{ Succeeded = ($out -match 'Upgrade successful'); Output = $out }
}

function Assert-That([bool]$Condition, [string]$Message) {
    if ($Condition) { Write-Host "  PASS  $Message" }
    else { Write-Host "  FAIL  $Message" -ForegroundColor Red; $script:failures++ }
}

function Reset-To070 {
    # Remove test data, then undo script 071 if it is applied.
    if ((Invoke-Sql "select to_regclass('kohteet.maintenance_action') is not null") -eq 't') {
        Invoke-Sql 'delete from kohteet.equipment_maintenance_action'
        Invoke-Sql 'delete from kohteet.maintenance_action'
        Invoke-SqlFile $rollbackPath | Out-Null
    }
    elseif ((Invoke-Sql "select to_regclass('kohteet.varuste_toimenpide') is not null") -eq 't') {
        Invoke-Sql 'delete from kohteet.equipment_maintenance_action'
        Invoke-Sql 'delete from kohteet.varuste_toimenpide'
    }
    Invoke-Sql "delete from kohteet.equipment where created_by = 'migration-test'"
    Invoke-Sql "delete from public.schemaversions where scriptname like '%071_rename_varuste_toimenpide_to_maintenance_action%'"
}

function Get-FunctionHash {
    Invoke-Sql "select md5(pg_get_functiondef('kohteet.upsert_date_metadata_to_table()'::regprocedure))"
}

Write-Host '== Scenario 1: empty database after scripts 059 to 070'
Reset-To070
$r = Invoke-DbUp
Assert-That $r.Succeeded 'migration succeeds'
Assert-That ((Invoke-Sql "select to_regclass('kohteet.maintenance_action') is not null") -eq 't') 'maintenance_action exists'
Assert-That ((Invoke-Sql "select to_regclass('kohteet.varuste_toimenpide') is null") -eq 't') 'varuste_toimenpide is gone'

Write-Host '== Scenario 2: one linked and one unlinked maintenance action'
Reset-To070
Invoke-Sql "insert into kohteet.equipment (equipment_type_id, created_by, modified_by) select min(id), 'migration-test', 'migration-test' from kohteet.equipment_type"
Invoke-Sql "insert into kohteet.varuste_toimenpide (toimenpiteen_ajankohta, toimenpidetyyppi_id, luonti_pvm, muokkaus_pvm) values (now(), 1, now(), now()), (now(), 2, now(), now())"
Invoke-Sql "insert into kohteet.equipment_maintenance_action (equipment_id, maintenance_action_id) select (select id from kohteet.equipment where created_by = 'migration-test'), min(id) from kohteet.varuste_toimenpide"
$before = Invoke-Sql "select string_agg(id || ':' || yksilointitieto || ':' || toimenpidetyyppi_id, ',' order by id) from kohteet.varuste_toimenpide"
$linksBefore = Invoke-Sql "select string_agg(equipment_id || ':' || maintenance_action_id, ',') from kohteet.equipment_maintenance_action"
$r = Invoke-DbUp
Assert-That $r.Succeeded 'migration succeeds'
$after = Invoke-Sql "select string_agg(id || ':' || uuid || ':' || maintenance_action_type_id, ',' order by id) from kohteet.maintenance_action"
$linksAfter = Invoke-Sql "select string_agg(equipment_id || ':' || maintenance_action_id, ',') from kohteet.equipment_maintenance_action"
Assert-That ($before -eq $after) 'ids, uuid values and types are preserved'
Assert-That ($linksBefore -eq $linksAfter) 'link rows are preserved'
Assert-That ((Invoke-Sql "select count(*) from kohteet.equipment_maintenance_action l join kohteet.maintenance_action m on m.id = l.maintenance_action_id") -eq '1') 'link integrity holds'

Write-Host '== Scenario 3: second run is a no-op'
$r = Invoke-DbUp
Assert-That $r.Succeeded 'DbUp run with nothing pending succeeds'
$sqlText = (Get-Content -Raw $scriptPath).Replace('$DatabaseOwner$', $User)
$tmp = Join-Path ([IO.Path]::GetTempPath()) 'migration_071_direct.sql'
[IO.File]::WriteAllText($tmp, $sqlText)
$direct = & $Psql -h $DbHost -U $User -d $Database -q -At -v ON_ERROR_STOP=1 -f $tmp 2>&1 | Out-String
Remove-Item $tmp
Assert-That ($LASTEXITCODE -eq 0 -and $direct -match 'already exists') 'executing the script again changes nothing and raises no error'
Assert-That ($after -eq (Invoke-Sql "select string_agg(id || ':' || uuid || ':' || maintenance_action_type_id, ',' order by id) from kohteet.maintenance_action")) 'data is unchanged after the second run'

Write-Host '== Scenario 4: equipment_maintenance_action is missing'
Reset-To070
Invoke-Sql 'alter table kohteet.equipment_maintenance_action rename to equipment_maintenance_action_hidden'
$r = Invoke-DbUp
Invoke-Sql 'alter table kohteet.equipment_maintenance_action_hidden rename to equipment_maintenance_action'
Assert-That (-not $r.Succeeded) 'migration fails'
Assert-That ($r.Output -match 'equipment_maintenance_action is missing') 'message names the missing prerequisite'
Assert-That ((Invoke-Sql "select to_regclass('kohteet.varuste_toimenpide') is not null and to_regclass('kohteet.maintenance_action') is null") -eq 't') 'nothing was changed'

Write-Host '== Scenario 5: unexpected extra foreign key to varuste_toimenpide'
Reset-To070
Invoke-Sql 'create table kohteet.zz_migration_test_extra (a integer references kohteet.varuste_toimenpide (id))'
$r = Invoke-DbUp
Assert-That (-not $r.Succeeded) 'migration fails'
Assert-That ($r.Output -match 'zz_migration_test_extra') 'message names the referencing table and constraint'
Assert-That ((Invoke-Sql "select to_regclass('kohteet.varuste_toimenpide') is not null and to_regclass('kohteet.maintenance_action') is null") -eq 't') 'nothing was changed'
Invoke-Sql 'drop table kohteet.zz_migration_test_extra'

Write-Host '== Scenario 6: late failure after renames and function replacement'
Reset-To070
Invoke-Sql "insert into kohteet.varuste_toimenpide (toimenpiteen_ajankohta, toimenpidetyyppi_id, luonti_pvm, muokkaus_pvm) values (now(), 1, now(), now())"
Invoke-Sql 'create index varuste_toimenpide_migration_test_idx on kohteet.varuste_toimenpide (id)'
$hashBefore = Get-FunctionHash
$constraintsBefore = Invoke-Sql "select string_agg(conname, ',' order by conname) from pg_constraint where conrelid = 'kohteet.varuste_toimenpide'::regclass"
$r = Invoke-DbUp
Assert-That (-not $r.Succeeded) 'migration fails'
Assert-That ($r.Output -match 'Objects with old names remain') 'the final check reports the leftover old name'
Assert-That ((Invoke-Sql "select to_regclass('kohteet.varuste_toimenpide') is not null and to_regclass('kohteet.maintenance_action') is null") -eq 't') 'table is back to its old name'
Assert-That ((Invoke-Sql 'select count(*) from kohteet.varuste_toimenpide') -eq '1') 'row count is unchanged'
Assert-That ($constraintsBefore -eq (Invoke-Sql "select string_agg(conname, ',' order by conname) from pg_constraint where conrelid = 'kohteet.varuste_toimenpide'::regclass")) 'constraint names are unchanged'
Assert-That ($hashBefore -eq (Get-FunctionHash)) 'trigger function body is unchanged'
Invoke-Sql 'drop index kohteet.varuste_toimenpide_migration_test_idx'

Write-Host '== Cleanup: apply 071 so the database ends in the migrated state'
Reset-To070
$r = Invoke-DbUp
Assert-That $r.Succeeded 'final migration succeeds'

if ($script:failures -gt 0) { Write-Host "$($script:failures) check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All scenario checks passed'
