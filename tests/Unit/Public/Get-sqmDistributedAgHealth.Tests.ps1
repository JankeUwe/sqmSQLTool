#Requires -Modules Pester
<#
.SYNOPSIS
    Unit Tests fuer Get-sqmDistributedAgHealth.
    Invoke-DbaQuery wird gemockt. Regression 1.9.249.0: die DAG-Abfrage verwies auf einen nicht
    gejointen Alias (dag.*) und lieferte auf jedem Server einen Fehler statt eines Berichts.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\..\tests\TestHelpers.ps1"
    Import-sqmTestModule
    $script:TestDir = New-TempTestDirectory
}

AfterAll {
    if (Test-Path $script:TestDir) { Remove-Item $script:TestDir -Recurse -Force }
    if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
    $env:MSSQLTOOLS_SKIP_AUTO_UPDATE = $null
}

Describe 'Get-sqmDistributedAgHealth' {
    BeforeAll {
        Mock -ModuleName sqmSQLTool Invoke-sqmLogging { }
        Mock -ModuleName sqmSQLTool Invoke-sqmOpenReport { }
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery {
            if ($Query -match 'ProductMajorVersion') { return [PSCustomObject]@{ V = 16 } }
            @(
                [PSCustomObject]@{ PrimaryAgName = 'DAG1'; IsDistributed = $true; ReplicaName = 'AG1'; AvailabilityMode = 'ASYNCHRONOUS_COMMIT'; FailoverMode = 'MANUAL'
                    Role = 'PRIMARY'; ConnectionState = 'CONNECTED'; SyncHealth = 'HEALTHY'; SecondaryAgName = 'AG2'; SecondaryReplicaName = 'TCP://n2:5022'
                    LastHardenedLsn = [System.DBNull]::Value; LastRedoneLsn = [System.DBNull]::Value; LastSentLsn = [System.DBNull]::Value
                    DagSyncState = ''; DatabaseName = [System.DBNull]::Value; DbSyncState = [System.DBNull]::Value }
                [PSCustomObject]@{ PrimaryAgName = 'DAG1'; IsDistributed = $true; ReplicaName = 'AG2'; AvailabilityMode = 'ASYNCHRONOUS_COMMIT'; FailoverMode = 'MANUAL'
                    Role = 'SECONDARY'; ConnectionState = 'CONNECTED'; SyncHealth = 'HEALTHY'; SecondaryAgName = 'AG2'; SecondaryReplicaName = 'TCP://n2:5022'
                    LastHardenedLsn = 1; LastRedoneLsn = 1; LastSentLsn = 1; DagSyncState = 'Synchronizing'; DatabaseName = 'Db1'; DbSyncState = 'SYNCHRONIZING' }
            )
        }
    }

    It 'fragt nur gejointe Tabellen ab (kein Alias dag.)' {
        $null = Get-sqmDistributedAgHealth -SqlInstance 'SRV1' -OutputPath $script:TestDir -NoOpen
        Should -Invoke -ModuleName sqmSQLTool Invoke-DbaQuery -ParameterFilter {
            $Query -match 'OUTER APPLY' -and $Query -notmatch '\bdag\.'
        } -Scope It -Times 1 -Exactly
    }

    It 'zaehlt DBNull-Zeilen nicht als Datenbank und schreibt die DAG-Anzahl als Zahl' {
        $r = Get-sqmDistributedAgHealth -SqlInstance 'SRV1' -OutputPath $script:TestDir -NoOpen
        $r.Status | Should -Be 'OK'
        $r.DatabaseCount | Should -Be 1
        $txt = Get-Content -LiteralPath $r.TxtFile -Raw
        $txt | Should -Match 'DAGs present  : 1'
        $txt | Should -Not -Match 'GenericMeasureInfo'
        $txt | Should -Match 'Db1  \[SYNCHRONIZING\]'
        $txt | Should -Not -Match '(?m)^\s*\[\]\s*$'
    }
}
