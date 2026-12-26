#Requires -Modules Pester
<#
.SYNOPSIS
    Unit Tests fuer Get-sqmSetOptionRisk (Invoke-DbaQuery gemockt; die Abfrage ist live geprueft).
#>

BeforeAll {
    . "$PSScriptRoot\..\..\..\tests\TestHelpers.ps1"
    Import-sqmTestModule
}

AfterAll {
    if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
    $env:MSSQLTOOLS_SKIP_AUTO_UPDATE = $null
}

Describe 'Get-sqmSetOptionRisk' {
    BeforeEach {
        Mock -ModuleName sqmSQLTool Invoke-sqmLogging { }
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery -ParameterFilter { $Query -match 'sys\.databases' } {
            [PSCustomObject]@{ name = 'Shop' }
            [PSCustomObject]@{ name = 'Arch' }
            [PSCustomObject]@{ name = 'Locked' }
        }
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery -ParameterFilter { $Database -eq 'Shop' } {
            [PSCustomObject]@{ SchemaName = 'dbo'; ObjectName = 'p'; ObjectType = 'SQL_STORED_PROCEDURE'; AnsiNullsOn = 1; QuotedIdentifierOn = 0; FeatureInDatabase = 1 }
        }
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery -ParameterFilter { $Database -eq 'Arch' } {
            [PSCustomObject]@{ SchemaName = 'dbo'; ObjectName = 't'; ObjectType = 'USER_TABLE'; AnsiNullsOn = 0; QuotedIdentifierOn = [System.DBNull]::Value; FeatureInDatabase = 0 }
        }
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery -ParameterFilter { $Database -eq 'Locked' } { throw 'access denied' }
    }

    It 'Bewertet nach vorhandenen abhaengigen Features' {
        $r = @(Get-sqmSetOptionRisk -SqlInstance 'SQL01' -Database 'Shop', 'Arch' -NoReport)
        $r.Count | Should -Be 2
        ($r | Where-Object Database -eq 'Shop').Severity | Should -Be 'Warning'
        ($r | Where-Object Database -eq 'Shop').Detail | Should -Match 'QUOTED_IDENTIFIER OFF'
        ($r | Where-Object Database -eq 'Arch').Severity | Should -Be 'Info'
        ($r | Where-Object Database -eq 'Arch').QuotedIdentifierOn | Should -BeNullOrEmpty
    }

    It 'Meldet eine nicht lesbare Datenbank, statt sie als sauber zu zaehlen' {
        $r = @(Get-sqmSetOptionRisk -SqlInstance 'SQL01' -Database 'Lock*' -NoReport)
        $r[0].ObjectType | Should -Be 'Database'
        $r[0].Detail | Should -Match 'access denied'
    }

    It 'Schreibt CSV und HTML' {
        Mock -ModuleName sqmSQLTool Invoke-sqmOpenReport { }
        Mock -ModuleName sqmSQLTool Copy-sqmToCentralPath { }
        $out = Join-Path $TestDrive 'so'
        Get-sqmSetOptionRisk -SqlInstance 'SQL01\INST' -Database 'Shop' -OutputPath $out -NoOpen | Out-Null
        @(Get-ChildItem $out -Filter '*.csv').Count | Should -Be 1
        @(Get-ChildItem $out -Filter '*.html').Count | Should -Be 1
    }

    It 'Wirft mit -EnableException, wenn die Instanz nicht erreichbar ist' {
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery -ParameterFilter { $Query -match 'sys\.databases' } { throw 'network path not found' }
        { Get-sqmSetOptionRisk -SqlInstance 'SQL01' -NoReport -EnableException } | Should -Throw -ExpectedMessage '*network path not found*'
    }
}
