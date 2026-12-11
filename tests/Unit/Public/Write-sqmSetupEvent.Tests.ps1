#Requires -Modules Pester
<#
.SYNOPSIS
    Unit Tests fuer Write-sqmSetupEvent.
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

Describe 'Write-sqmSetupEvent' {

    It 'Funktion existiert' {
        Get-Command Write-sqmSetupEvent | Should -Not -BeNullOrEmpty
    }

    It 'Ist ein No-Op ohne -Path (kein Fehler, keine Datei)' {
        { Write-sqmSetupEvent -Phase 'install' -Title 'x' } | Should -Not -Throw
    }

    It 'Schreibt eine gueltige JSON-Zeile je Aufruf' {
        $f = Join-Path $script:TestDir 'a.jsonl'
        Write-sqmSetupEvent -Path $f -Phase 'copy' -Step 'copy-sources' -State 'start' -Title 'Quellen'
        Write-sqmSetupEvent -Path $f -Phase 'copy' -Step 'copy-sources' -State 'done' -Title 'Fertig'
        $lines = Get-Content $f
        $lines.Count | Should -Be 2
        foreach ($l in $lines) { { $l | ConvertFrom-Json -ErrorAction Stop } | Should -Not -Throw }
        ($lines[0] | ConvertFrom-Json).phase | Should -Be 'copy'
        ($lines[0] | ConvertFrom-Json).state | Should -Be 'start'
    }

    It 'Setzt eine Default-Visualisierung je Phase' {
        $f = Join-Path $script:TestDir 'b.jsonl'
        Write-sqmSetupEvent -Path $f -Phase 'copy' -Title 'x'
        Write-sqmSetupEvent -Path $f -Phase 'preinstall' -Title 'y'
        $ev = Get-Content $f | ForEach-Object { $_ | ConvertFrom-Json }
        $ev[0].viz | Should -Be 'flow-arrows'
        $ev[1].viz | Should -Be 'disk-format'
    }

    It 'Schluckt Fehler (ungueltiger Pfad bricht nicht ab)' {
        { Write-sqmSetupEvent -Path 'Z:\nonexistent\deep\path\evt.jsonl' -Phase 'install' -Title 'x' } | Should -Not -Throw
    }
}

Describe 'New-sqmAvailabilityGroup -EventLog' {
    BeforeAll {
        Mock -ModuleName sqmSQLTool Connect-DbaInstance { New-MockSqlInstance -Name 'SQL01' }
        Mock -ModuleName sqmSQLTool Get-WmiObject { $null }
        Mock -ModuleName sqmSQLTool Invoke-sqmLogging { }
        Mock -ModuleName sqmSQLTool Start-Sleep { }
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery {
            if ($Query -match 'hadr enabled')            { return [PSCustomObject]@{ value_in_use = 1 } }
            if ($Query -match 'sys.endpoints')           { return [PSCustomObject]@{ name = 'HADR_Endpoint' } }
            if ($Query -match 'sys.availability_groups') { return [PSCustomObject]@{ name = 'TestAG' } }
            return @()
        }
    }

    It 'Schreibt AlwaysOn-Events in die EventLog-Datei' {
        $f = Join-Path $script:TestDir 'ag.jsonl'
        New-sqmAvailabilityGroup -SqlInstance 'SQL01' -SecondaryReplica 'SQL02' `
            -AvailabilityGroupName 'TestAG' -EventLog $f -Confirm:$false | Out-Null
        Test-Path $f | Should -Be $true
        $ev = Get-Content $f | ForEach-Object { $_ | ConvertFrom-Json }
        ($ev | Where-Object { $_.phase -eq 'alwayson' }).Count | Should -BeGreaterThan 0
    }
}
