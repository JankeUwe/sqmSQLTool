#Requires -Modules Pester
<#
.SYNOPSIS
    Unit Tests fuer Repair-sqmTempDbStartup (Vertrag und Abbruch vor jeder Dienstaktion)
#>

BeforeAll {
    . "$PSScriptRoot\..\..\..\tests\TestHelpers.ps1"
    Import-sqmTestModule
}

AfterAll {
    if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
    $env:MSSQLTOOLS_SKIP_AUTO_UPDATE = $null
}

Describe 'Repair-sqmTempDbStartup' {

    It 'Funktion existiert und ist exportiert' {
        Get-Command Repair-sqmTempDbStartup -Module sqmSQLTool | Should -Not -BeNullOrEmpty
    }

    It 'unterstuetzt -WhatIf (ShouldProcess)' {
        (Get-Command Repair-sqmTempDbStartup).Parameters.ContainsKey('WhatIf') | Should -BeTrue
    }

    It 'lehnt einen fremden Rechner ab, ohne den Dienst anzufassen' {
        Mock Stop-Service {} -ModuleName sqmSQLTool
        Mock Get-CimInstance {} -ModuleName sqmSQLTool
        { Repair-sqmTempDbStartup -SqlInstance 'OTHERHOST-XYZ\INST' -Confirm:$false } | Should -Throw '*nur lokal*'
        Should -Invoke Stop-Service -ModuleName sqmSQLTool -Times 0
    }
}
