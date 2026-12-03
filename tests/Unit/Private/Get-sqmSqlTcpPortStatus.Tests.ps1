#Requires -Modules Pester
<#
.SYNOPSIS
    Tests fuer Get-sqmSqlTcpPortStatus (TCP-Port im Setup-Report, Warnung bei dynamischem Port).
.DESCRIPTION
    Die Zeilen bilden sys.dm_server_registry einer Windows-Instanz nach (SuperSocketNetLib\Tcp).
#>

BeforeAll {
    . "$PSScriptRoot\..\..\TestHelpers.ps1"
    Import-sqmTestModule

    $script:Base = 'HKLM\Software\Microsoft\Microsoft SQL Server\MSSQL16.INST1\MSSQLServer\SuperSocketNetLib\Tcp'
    function New-PortRow([string]$Sub, [string]$Name, [string]$Value)
    {
        $key = if ($Sub) { "$script:Base\$Sub" } else { $script:Base }
        [pscustomobject]@{ registry_key = $key; value_name = $Name; value_data = $Value }
    }
}

AfterAll {
    if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
}

Describe 'Get-sqmSqlTcpPortStatus' {
    It 'meldet einen festen Port auf IPAll als OK' {
        $rows = @(
            New-PortRow '' 'Enabled' '1'
            New-PortRow '' 'ListenOnAllIPs' '1'
            New-PortRow 'IPAll' 'TcpPort' '1433'
            New-PortRow 'IPAll' 'TcpDynamicPorts' ''
            New-PortRow 'IP1' 'TcpDynamicPorts' '0'
        )
        $r = InModuleScope sqmSQLTool -Parameters @{ Rows = $rows } { param($Rows) Get-sqmSqlTcpPortStatus -RegistryRows $Rows -ConnectionPort 1433 }
        $r.IsDynamic | Should -BeFalse
        $r.Color | Should -Be 'green'
        $r.StaticPorts | Should -Be @('1433')
        $r.Status | Should -BeLike 'OK: fester Port 1433*'
    }

    It 'warnt bei dynamischem Port auf IPAll und nennt den vergebenen Port' {
        $rows = @(
            New-PortRow '' 'Enabled' '1'
            New-PortRow '' 'ListenOnAllIPs' '1'
            New-PortRow 'IPAll' 'TcpPort' ''
            New-PortRow 'IPAll' 'TcpDynamicPorts' '49823'
        )
        $r = InModuleScope sqmSQLTool -Parameters @{ Rows = $rows } { param($Rows) Get-sqmSqlTcpPortStatus -RegistryRows $Rows -ConnectionPort 49823 }
        $r.IsDynamic | Should -BeTrue
        $r.Color | Should -Be 'orange'
        $r.DynamicPorts | Should -Be @('49823')
        $r.Status | Should -BeLike 'WARNUNG: dynamischer Port 49823*'
    }

    It 'warnt auch, wenn der dynamische Port noch nicht vergeben ist (0)' {
        $rows = @(
            New-PortRow '' 'ListenOnAllIPs' '1'
            New-PortRow 'IPAll' 'TcpDynamicPorts' '0'
        )
        $r = InModuleScope sqmSQLTool -Parameters @{ Rows = $rows } { param($Rows) Get-sqmSqlTcpPortStatus -RegistryRows $Rows }
        $r.IsDynamic | Should -BeTrue
        $r.Status | Should -BeLike '*noch nicht vergeben*'
    }

    It 'wertet bei ListenOnAllIPs = 0 nur aktive, eingeschaltete IPs aus' {
        $rows = @(
            New-PortRow '' 'ListenOnAllIPs' '0'
            New-PortRow 'IPAll' 'TcpDynamicPorts' '50000'
            New-PortRow 'IP1' 'Active' '1'
            New-PortRow 'IP1' 'Enabled' '1'
            New-PortRow 'IP1' 'TcpPort' '1500'
            New-PortRow 'IP1' 'TcpDynamicPorts' ''
            New-PortRow 'IP2' 'Active' '1'
            New-PortRow 'IP2' 'Enabled' '0'
            New-PortRow 'IP2' 'TcpDynamicPorts' '0'
        )
        $r = InModuleScope sqmSQLTool -Parameters @{ Rows = $rows } { param($Rows) Get-sqmSqlTcpPortStatus -RegistryRows $Rows }
        $r.IsDynamic | Should -BeFalse
        $r.StaticPorts | Should -Be @('1500')
        $r.Status | Should -BeLike '*einzelne IPs*'
    }

    It 'warnt, wenn TCP/IP deaktiviert ist' {
        $rows = @(New-PortRow '' 'Enabled' '0'; New-PortRow 'IPAll' 'TcpPort' '1433')
        $r = InModuleScope sqmSQLTool -Parameters @{ Rows = $rows } { param($Rows) Get-sqmSqlTcpPortStatus -RegistryRows $Rows }
        $r.Color | Should -Be 'orange'
        $r.Status | Should -BeLike 'WARNUNG: TCP/IP-Protokoll deaktiviert*'
    }

    It 'meldet ohne Registry-Zeilen nur den Verbindungsport (Linux, fehlende Rechte)' {
        $r = InModuleScope sqmSQLTool { Get-sqmSqlTcpPortStatus -RegistryRows @() -ConnectionPort 1433 }
        $r.IsDynamic | Should -BeNullOrEmpty
        $r.ConnectionPort | Should -Be 1433
        $r.Status | Should -Be 'Nicht ermittelbar (Netzwerkkonfiguration nicht lesbar), Verbindung ueber Port 1433'
    }

    It 'nennt feste und dynamische Ports, wenn beides gesetzt ist' {
        $rows = @(
            New-PortRow 'IPAll' 'TcpPort' '1433'
            New-PortRow 'IPAll' 'TcpDynamicPorts' '49823'
        )
        $r = InModuleScope sqmSQLTool -Parameters @{ Rows = $rows } { param($Rows) Get-sqmSqlTcpPortStatus -RegistryRows $Rows }
        $r.IsDynamic | Should -BeTrue
        $r.Status | Should -BeLike '*zusaetzlich fest: 1433*'
    }
}
