#Requires -Modules Pester
<#
.SYNOPSIS
    Tests for Test-sqmEncryptionStatus (rating logic, recommendations, error handling, report).

.DESCRIPTION
    Invoke-DbaQuery is mocked and answers by the marker comment at the start of each query
    (/* enc:instance */ ...). The catalog values used here (endpoint algorithm strings such as
    'NONE, AES', encryptor_type 'CERTIFICATE_OAEP_256') were read from a SQL Server 2025 container.
    Cases the lab cannot produce (Triple DES, Express edition, Standard before 2019, EKM, OS
    certificate problems) exist only here. The OS collection block was run separately under
    Windows PowerShell 5.1 against temporary certificates.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\TestHelpers.ps1"
    Import-sqmTestModule

    # Healthy Windows SQL Server 2022 with TDE on one database, encrypted backups and no findings above Info.
    function global:New-EncFake {
        @{
            instance     = [PSCustomObject]@{
                ServerName = 'SQL01'; ProductVersion = '16.0.4100.1'; MajorVersion = 16; Edition = 'Enterprise Edition (64-bit)'
                EngineEdition = 3; IntegratedOnly = 1; ForceEncryption = '1'; ForceStrictEncryption = [DBNull]::Value
                Certificate = 'aabbccddeeff00112233445566778899aabbccdd'; RegistryRows = 1; HasViewServerState = 1
            }
            host         = [PSCustomObject]@{ HostPlatform = 'Windows' }
            connections  = @([PSCustomObject]@{ NetTransport = 'TCP'; AuthScheme = 'KERBEROS'; EncryptOption = 'TRUE'; IsLocal = 0; ProgramName = 'App'; Cnt = 5 })
            endpoints    = @()
            linked       = @()
            databases    = @(
                [PSCustomObject]@{ DatabaseName = 'master'; DatabaseId = 1; StateDesc = 'ONLINE'; IsEncrypted = 0; EncryptionState = [DBNull]::Value; PercentComplete = [DBNull]::Value; KeyAlgorithm = [DBNull]::Value; KeyLength = [DBNull]::Value; EncryptorType = [DBNull]::Value; EncryptorThumbprint = [DBNull]::Value }
                [PSCustomObject]@{ DatabaseName = 'Sales'; DatabaseId = 5; StateDesc = 'ONLINE'; IsEncrypted = 1; EncryptionState = 3; PercentComplete = 0; KeyAlgorithm = 'AES'; KeyLength = 256; EncryptorType = 'CERTIFICATE'; EncryptorThumbprint = 'AA11' }
            )
            certificates = @([PSCustomObject]@{ CertName = 'TDECert'; Thumbprint = 'AA11'; ExpiryDate = (Get-Date).AddDays(400); PvtKeyLastBackup = (Get-Date).AddDays(-10) })
            backups      = @([PSCustomObject]@{ DatabaseName = 'Sales'; Backups = 4; EncryptedBackups = 0; LastBackup = (Get-Date) })
            columns      = [PSCustomObject]@{ CekCount = 0; EncryptedColumns = 0; SymmetricKeys = 0 }
            os           = $null
        }
    }

    function global:New-EncDb {
        param ([string]$Name, [int]$Id = 6, [int]$Encrypted = 0, [string]$State = 'ONLINE', [string]$Algorithm = 'AES', [int]$Length = 256,
               [string]$Type = 'CERTIFICATE', [string]$Thumb = 'AA11', [int]$EncState = 3)
        [PSCustomObject]@{
            DatabaseName = $Name; DatabaseId = $Id; StateDesc = $State; IsEncrypted = $Encrypted
            EncryptionState = $(if ($Encrypted) { $EncState } else { [DBNull]::Value }); PercentComplete = 0
            KeyAlgorithm = $(if ($Encrypted) { $Algorithm } else { [DBNull]::Value }); KeyLength = $(if ($Encrypted) { $Length } else { [DBNull]::Value })
            EncryptorType = $(if ($Encrypted) { $Type } else { [DBNull]::Value }); EncryptorThumbprint = $(if ($Encrypted -and $Thumb) { $Thumb } else { [DBNull]::Value })
        }
    }

    function global:Get-EncFinding {
        param ($Result, [string]$Check)
        @($Result.Findings | Where-Object { $_.Check -like $Check })
    }

    Mock -ModuleName sqmSQLTool Invoke-sqmLogging { }
    Mock -ModuleName sqmSQLTool Invoke-sqmOpenReport { }
    $script:DefaultOut = Join-Path ([System.IO.Path]::GetTempPath()) ('encdef_{0}' -f [guid]::NewGuid().ToString('N'))
    Mock -ModuleName sqmSQLTool Get-sqmDefaultOutputPath { $script:DefaultOut } -ParameterFilter { $true }
    Mock -ModuleName sqmSQLTool Invoke-DbaQuery {
        $key = if ($Query -match '/\* enc:(\w+) \*/') { $Matches[1] } else { 'unknown' }
        $value = $global:EncFake[$key]
        if ($value -is [string] -and $value.StartsWith('THROW:')) { throw $value.Substring(6) }
        $value
    }
}

AfterAll {
    Remove-Variable -Name EncFake -Scope Global -ErrorAction SilentlyContinue
    foreach ($f in 'New-EncFake', 'New-EncDb', 'Get-EncFinding') { Remove-Item "Function:\$f" -ErrorAction SilentlyContinue }
    if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
}

Describe 'Test-sqmEncryptionStatus' {

    BeforeEach { $global:EncFake = New-EncFake }

    It 'has the expected parameters' {
        $c = Get-Command Test-sqmEncryptionStatus
        foreach ($p in 'SqlInstance', 'SqlCredential', 'Database', 'ExcludeDatabase', 'BackupDays', 'CertWarnDays', 'IncludeColumnEncryption',
            'CheckOperatingSystem', 'ComputerName', 'Credential', 'AsFindings', 'OutputPath', 'NoOpen', 'EnableException') {
            $c.Parameters.Keys | Should -Contain $p
        }
    }

    Context 'healthy instance' {
        It 'reports OK without warnings or critical findings' {
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            $r.Status | Should -Be 'OK'
            $r.CriticalCount | Should -Be 0
            $r.WarningCount | Should -Be 0
            $r.ServerName | Should -Be 'SQL01'
            $r.HostPlatform | Should -Be 'Windows'
            (Get-EncFinding $r 'Force Encryption').Status | Should -Be 'OK'
            (Get-EncFinding $r 'TDE coverage').Status | Should -Be 'OK'
            (Get-EncFinding $r 'Authentication scheme').Status | Should -Be 'OK'
        }

        It 'treats a TDE database as protected even though its backups carry no key information' {
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            (Get-EncFinding $r 'Backup encryption').Status | Should -Be 'OK'
        }
    }

    Context 'Force Encryption and certificate' {
        It 'warns when Force Encryption is off and names the thumbprint in the command' {
            $global:EncFake.instance.ForceEncryption = '0'
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            $f = Get-EncFinding $r 'Force Encryption'
            $f.Status | Should -Be 'Warning'
            $f.Fix | Should -Match 'Set-sqmSqlTlsCertificate .*AABBCCDDEEFF00112233445566778899AABBCCDD.* -ForceEncryption'
            $r.Status | Should -Be 'Warning'
        }

        It 'warns about the self-signed certificate when none is bound' {
            $global:EncFake.instance.Certificate = [DBNull]::Value
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            $f = Get-EncFinding $r 'Server certificate'
            $f.Status | Should -Be 'Warning'
            $f.Detail | Should -Match 'self-signed'
        }

        It 'only notes the bound certificate when the OS is not checked' {
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            $f = Get-EncFinding $r 'Server certificate'
            $f.Status | Should -Be 'Info'
            $f.Detail | Should -Match 'CheckOperatingSystem'
        }

        It 'recommends strict encryption on SQL Server 2022 and later, and notes older versions' {
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Strict Encryption*').Detail | Should -Match 'supports strict'
            $global:EncFake.instance.ForceStrictEncryption = '1'
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Strict Encryption*').Status | Should -Be 'OK'
            $global:EncFake.instance.MajorVersion = 15
            $global:EncFake.instance.ProductVersion = '15.0.4000.1'
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Strict Encryption*').Detail | Should -Match 'needs SQL Server 2022'
        }

        It 'reports Force Encryption as unknown on Linux and skips the certificate finding' {
            $global:EncFake.instance.ForceEncryption = [DBNull]::Value
            $global:EncFake.instance.Certificate = [DBNull]::Value
            $global:EncFake.host.HostPlatform = 'Linux'
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            (Get-EncFinding $r 'Force Encryption').Status | Should -Be 'Info'
            (Get-EncFinding $r 'Force Encryption').Detail | Should -Match 'Linux'
            (Get-EncFinding $r 'Server certificate') | Should -BeNullOrEmpty
        }

        It 'says why Force Encryption is unreadable on Windows without permission' {
            $global:EncFake.instance.ForceEncryption = [DBNull]::Value
            $global:EncFake.instance.HasViewServerState = 0
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            (Get-EncFinding $r 'Force Encryption').Detail | Should -Match 'VIEW SERVER STATE'
        }
    }

    Context 'open connections' {
        It 'warns about unencrypted remote connections and lists the top programs; local ones do not count' {
            $global:EncFake.connections = @(
                [PSCustomObject]@{ NetTransport = 'TCP'; AuthScheme = 'SQL'; EncryptOption = 'FALSE'; IsLocal = 0; ProgramName = 'LegacyApp'; Cnt = 7 }
                [PSCustomObject]@{ NetTransport = 'TCP'; AuthScheme = 'SQL'; EncryptOption = 'FALSE'; IsLocal = 0; ProgramName = 'Excel'; Cnt = 2 }
                [PSCustomObject]@{ NetTransport = 'TCP'; AuthScheme = 'KERBEROS'; EncryptOption = 'TRUE'; IsLocal = 0; ProgramName = 'App'; Cnt = 3 }
                [PSCustomObject]@{ NetTransport = 'Shared memory'; AuthScheme = 'NTLM'; EncryptOption = 'FALSE'; IsLocal = 1; ProgramName = 'Agent'; Cnt = 40 }
            )
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Unencrypted remote connections'
            $f.Status | Should -Be 'Warning'
            $f.Detail | Should -Match '9 of 12 remote connections'
            $f.Detail | Should -Match 'LegacyApp x7'
            $f.Fix | Should -Match 'Get-sqmUnencryptedConnection'
        }

        It 'says nothing is judged when no remote connection exists' {
            $global:EncFake.connections = @()
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Unencrypted remote connections').Status | Should -Be 'Info'
        }

        It 'points to NTLM as Info and recommends the SPN report' {
            $global:EncFake.connections = @(
                [PSCustomObject]@{ NetTransport = 'TCP'; AuthScheme = 'NTLM'; EncryptOption = 'TRUE'; IsLocal = 0; ProgramName = 'App'; Cnt = 4 }
                [PSCustomObject]@{ NetTransport = 'TCP'; AuthScheme = 'KERBEROS'; EncryptOption = 'TRUE'; IsLocal = 0; ProgramName = 'App'; Cnt = 1 }
            )
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Authentication scheme'
            $f.Status | Should -Be 'Info'
            $f.Fix | Should -Be 'Get-sqmSpnReport'
        }

        It 'does not blame the permission when the registry value is simply not set' {
            $global:EncFake.instance.ForceEncryption = $null
            $global:EncFake.instance.RegistryRows = 0
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Force Encryption'
            $f.Status | Should -Be 'Info'
            $f.Detail | Should -Match 'No ForceEncryption value is set'
            $f.Detail | Should -Not -Match 'VIEW SERVER STATE'
        }

        It 'falls back to xp_instance_regread when the DMV has no row' {
            $global:EncFake.instance.ForceEncryption = $null
            $global:EncFake['regread'] = [PSCustomObject]@{ ForceEncryption = '1' }
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Force Encryption').Status | Should -Be 'OK'
        }

        It 'warns about missing VIEW SERVER STATE and does not read the connections' {
            $global:EncFake.instance.HasViewServerState = 0
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            (Get-EncFinding $r 'Permissions').Status | Should -Be 'Warning'
            (Get-EncFinding $r 'Unencrypted remote connections') | Should -BeNullOrEmpty
            Should -Invoke -ModuleName sqmSQLTool Invoke-DbaQuery -Times 0 -ParameterFilter { $Query -match 'enc:connections' }
        }
    }

    Context 'endpoints' {
        It 'rates the endpoint encryption modes as read from SQL Server 2025' -ForEach @(
            @{ Alg = 'NONE';      Status = 'Critical'; Text = 'disabled' }
            @{ Alg = 'NONE, AES'; Status = 'Warning';  Text = 'only supported' }
            @{ Alg = 'RC4';       Status = 'Warning';  Text = 'RC4' }
            @{ Alg = 'AES, RC4';  Status = 'Warning';  Text = 'RC4' }
            @{ Alg = 'RC4, AES';  Status = 'Warning';  Text = 'RC4' }
            @{ Alg = 'AES';       Status = 'OK';       Text = 'AES' }
        ) {
            $global:EncFake.endpoints = @([PSCustomObject]@{ EndpointName = 'Hadr_endpoint'; EndpointType = 'DATABASE_MIRRORING'; StateDesc = 'STARTED'; ConnectionAuth = 'WINDOWS NEGOTIATE'; EncryptionAlgorithm = $Alg; IsEncryptionEnabled = $true })
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Endpoint Hadr_endpoint*'
            $f.Status | Should -Be $Status
            $f.Detail | Should -Match $Text
            if ($Status -ne 'OK') { $f.Fix | Should -Be 'ALTER ENDPOINT [Hadr_endpoint] FOR DATABASE_MIRRORING (ENCRYPTION = REQUIRED ALGORITHM AES);' }
        }

        It 'uses the SERVICE_BROKER syntax in the command for a broker endpoint' {
            $global:EncFake.endpoints = @([PSCustomObject]@{ EndpointName = 'Broker'; EndpointType = 'SERVICE_BROKER'; StateDesc = 'STARTED'; ConnectionAuth = 'WINDOWS NEGOTIATE'; EncryptionAlgorithm = 'RC4'; IsEncryptionEnabled = [DBNull]::Value })
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Endpoint Broker*').Fix | Should -Match 'FOR SERVICE_BROKER'
        }
    }

    Context 'linked servers' {
        It 'warns about deprecated providers' {
            $global:EncFake.linked = @(
                [PSCustomObject]@{ ServerName = 'OLD1'; Provider = 'SQLOLEDB'; ProviderString = '' }
                [PSCustomObject]@{ ServerName = 'OLD2'; Provider = 'SQLNCLI11'; ProviderString = '' }
                [PSCustomObject]@{ ServerName = 'NEW1'; Provider = 'MSOLEDBSQL'; ProviderString = '' }
            )
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Linked servers'
            $f.Status | Should -Be 'Warning'
            $f.Detail | Should -Match '2 of 3'
            $f.Detail | Should -Match 'OLD1 \(SQLOLEDB\)'
        }

        It 'only informs when the providers are current' {
            $global:EncFake.linked = @([PSCustomObject]@{ ServerName = 'NEW1'; Provider = 'MSOLEDBSQL'; ProviderString = '' })
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Linked servers').Status | Should -Be 'Info'
        }
    }

    Context 'TDE' {
        It 'warns about unencrypted user databases, names them and gives a TDE template with the certificate backup first' {
            $global:EncFake.databases += New-EncDb -Name 'Plain1' -Id 7
            $global:EncFake.databases += New-EncDb -Name 'Plain2' -Id 8
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE coverage'
            $f.Status | Should -Be 'Warning'
            $f.Detail | Should -Match '2 of 3 user databases'
            $f.Detail | Should -Match 'Plain1, Plain2'
            $f.Fix | Should -Match 'CREATE DATABASE ENCRYPTION KEY WITH ALGORITHM = AES_256'
            $f.Fix.IndexOf('BACKUP CERTIFICATE') | Should -BeLessThan $f.Fix.IndexOf('SET ENCRYPTION ON')
        }

        It 'ignores system databases' {
            $global:EncFake.databases += New-EncDb -Name 'msdb' -Id 4
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE coverage').Status | Should -Be 'OK'
        }

        It 'honours -Database and -ExcludeDatabase' {
            $global:EncFake.databases += New-EncDb -Name 'Plain1' -Id 7
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -ExcludeDatabase Plain1) 'TDE coverage').Status | Should -Be 'OK'
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -Database Sales) 'TDE coverage').Status | Should -Be 'OK'
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -Database Plain1) 'TDE coverage').Status | Should -Be 'Warning'
        }

        It 'does not judge offline databases and says so' {
            $global:EncFake.databases += New-EncDb -Name 'Off1' -Id 9 -State 'OFFLINE'
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE coverage'
            $f.Status | Should -Be 'OK'
            $f.Detail | Should -Match '1 databases are not online'
        }

        It 'is only Info on editions without TDE' -ForEach @(
            @{ Engine = 4; Major = 16; Text = 'Express' }
            @{ Engine = 2; Major = 14; Text = 'before SQL Server 2019' }
        ) {
            $global:EncFake.instance.EngineEdition = $Engine
            $global:EncFake.instance.MajorVersion = $Major
            $global:EncFake.databases = @($global:EncFake.databases[0], (New-EncDb -Name 'Plain1' -Id 7))
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE coverage'
            $f.Status | Should -Be 'Info'
            $f.Detail | Should -Match $Text
            $f.Recommendation | Should -Match 'BitLocker'
        }

        It 'does not treat Standard edition 2019 as unsupported' {
            $global:EncFake.instance.EngineEdition = 2
            $global:EncFake.instance.MajorVersion = 15
            $global:EncFake.databases += New-EncDb -Name 'Plain1' -Id 7
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE coverage').Status | Should -Be 'Warning'
        }

        It 'warns about Triple DES and informs about AES_128' {
            $global:EncFake.databases += New-EncDb -Name 'Old3des' -Id 7 -Encrypted 1 -Algorithm 'TRIPLE_DES_3KEY' -Length 192
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE key algorithm'
            $f.Status | Should -Be 'Warning'
            $f.Detail | Should -Match 'Old3des'
            $global:EncFake.databases = @($global:EncFake.databases[0], (New-EncDb -Name 'Short' -Id 7 -Encrypted 1 -Length 128))
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE key algorithm').Status | Should -Be 'Info'
        }

        It 'reports a running encryption as Info' {
            $global:EncFake.databases += New-EncDb -Name 'Busy' -Id 7 -Encrypted 1 -EncState 2
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE progress').Status | Should -Be 'Info'
        }

        It 'recognises the SQL Server 2025 certificate protector type' {
            $global:EncFake.databases = @($global:EncFake.databases[0], (New-EncDb -Name 'Sales' -Id 5 -Encrypted 1 -Type 'CERTIFICATE_OAEP_256'))
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE certificate*'
            $f.Check | Should -Be 'TDE certificate TDECert'
            $f.Status | Should -Be 'OK'
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE protector') | Should -BeNullOrEmpty
        }

        It 'is Critical when SQL Server has no record of a private key backup' {
            $global:EncFake.certificates[0].PvtKeyLastBackup = [DBNull]::Value
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            $f = Get-EncFinding $r 'TDE certificate TDECert'
            $f.Status | Should -Be 'Critical'
            $f.Fix | Should -Match 'BACKUP CERTIFICATE \[TDECert\]'
            $r.Status | Should -Be 'Critical'
        }

        It 'warns about an expired and informs about an expiring TDE certificate' {
            $global:EncFake.certificates[0].ExpiryDate = (Get-Date).AddDays(-3)
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE certificate TDECert'
            $f.Status | Should -Be 'Warning'
            $f.Detail | Should -Match 'expired 3 days ago'
            $global:EncFake.certificates[0].ExpiryDate = (Get-Date).AddDays(20)
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE certificate TDECert').Status | Should -Be 'Info'
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -CertWarnDays 10) 'TDE certificate TDECert').Status | Should -Be 'OK'
        }

        It 'puts a missing backup date ahead of an expired certificate' {
            $global:EncFake.certificates[0].PvtKeyLastBackup = [DBNull]::Value
            $global:EncFake.certificates[0].ExpiryDate = (Get-Date).AddDays(-3)
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE certificate TDECert'
            $f.Status | Should -Be 'Critical'
            $f.Detail | Should -Match 'expired'
        }

        It 'treats an asymmetric key protector as EKM' {
            $global:EncFake.databases = @($global:EncFake.databases[0], (New-EncDb -Name 'Sales' -Id 5 -Encrypted 1 -Type 'ASYMMETRIC KEY' -Thumb ''))
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            (Get-EncFinding $r 'TDE protector').Detail | Should -Match 'EKM'
            (Get-EncFinding $r 'TDE certificate*') | Should -BeNullOrEmpty
        }

        It 'says when the certificate is not visible to the login' {
            $global:EncFake.certificates = @()
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'TDE certificate AA11').Status | Should -Be 'Info'
        }
    }

    Context 'backup encryption' {
        It 'warns about databases with unencrypted backups and exempts TDE databases' {
            $global:EncFake.databases += New-EncDb -Name 'Plain1' -Id 7
            $global:EncFake.backups = @(
                [PSCustomObject]@{ DatabaseName = 'Sales'; Backups = 4; EncryptedBackups = 0; LastBackup = (Get-Date) }
                [PSCustomObject]@{ DatabaseName = 'Plain1'; Backups = 5; EncryptedBackups = 2; LastBackup = (Get-Date) }
                [PSCustomObject]@{ DatabaseName = 'master'; Backups = 3; EncryptedBackups = 3; LastBackup = (Get-Date) }
            )
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Backup encryption'
            $f.Status | Should -Be 'Warning'
            $f.Detail | Should -Match '1 of 3 databases'
            $f.Detail | Should -Match 'Plain1 \(3/5\)'
            $f.Detail | Should -Not -Match 'Sales \('
            $f.Fix | Should -Match 'ENCRYPTION \(ALGORITHM = AES_256'
        }

        It 'is OK when all backups are encrypted' {
            $global:EncFake.backups = @([PSCustomObject]@{ DatabaseName = 'master'; Backups = 3; EncryptedBackups = 3; LastBackup = (Get-Date) })
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Backup encryption').Status | Should -Be 'OK'
        }

        It 'is Info without backup history' {
            $global:EncFake.backups = @()
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01) 'Backup encryption').Status | Should -Be 'Info'
        }

        It 'does not fail the check when the backup history is unreadable' {
            $global:EncFake.backups = 'THROW:Invalid column name key_algorithm'
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            $r.Status | Should -Not -Be 'Error'
            (Get-EncFinding $r 'Backup encryption').Status | Should -Be 'Info'
            (Get-EncFinding $r 'Backup encryption').Detail | Should -Match 'key_algorithm'
        }

        It 'passes -BackupDays as a query parameter' {
            Test-sqmEncryptionStatus -SqlInstance SQL01 -BackupDays 7 | Out-Null
            Should -Invoke -ModuleName sqmSQLTool Invoke-DbaQuery -ParameterFilter { $Query -match 'enc:backups' -and $SqlParameter.Days -eq 7 }
        }
    }

    Context 'column encryption' {
        It 'is not read unless requested' {
            Test-sqmEncryptionStatus -SqlInstance SQL01 | Out-Null
            Should -Invoke -ModuleName sqmSQLTool Invoke-DbaQuery -Times 0 -ParameterFilter { $Query -match 'enc:columns' }
        }

        It 'reports Always Encrypted columns as OK and none as Info' {
            $global:EncFake.columns = [PSCustomObject]@{ CekCount = 1; EncryptedColumns = 3; SymmetricKeys = 0 }
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -IncludeColumnEncryption) 'Always Encrypted'
            $f.Status | Should -Be 'OK'
            $f.Detail | Should -Match '3 Always Encrypted columns'
            $global:EncFake.columns = [PSCustomObject]@{ CekCount = 0; EncryptedColumns = 0; SymmetricKeys = 2 }
            $g = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -IncludeColumnEncryption) 'Always Encrypted'
            $g.Status | Should -Be 'Info'
            $g.Detail | Should -Match '2 user-created symmetric keys'
        }

        It 'does not query before SQL Server 2016' {
            $global:EncFake.instance.MajorVersion = 12
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -IncludeColumnEncryption) 'Always Encrypted').Detail | Should -Match '2016'
            Should -Invoke -ModuleName sqmSQLTool Invoke-DbaQuery -Times 0 -ParameterFilter { $Query -match 'enc:columns' }
        }
    }

    Context 'operating system check' {
        BeforeEach {
            $global:EncFake.os = @{
                Protocols = @{ 'TLS 1.0' = 'Disabled'; 'TLS 1.1' = 'Disabled'; 'TLS 1.2' = 'Enabled'; 'TLS 1.3' = 'NotConfigured' }
                Fqdn      = 'sql01.corp.test'
                Error     = ''
                Cert      = @{
                    Subject = 'CN=sql01.corp.test'; NotAfter = (Get-Date).AddDays(300); HasPrivKey = $true
                    DnsNames = @('sql01.corp.test', 'listener.corp.test'); Ekus = @('1.3.6.1.5.5.7.3.1'); KeySize = 2048
                    SignatureAlg = 'sha256RSA'; ChainOk = $true; SelfSigned = $false
                }
            }
            Mock -ModuleName sqmSQLTool Invoke-Command { $global:EncFake.os }
        }

        It 'is OK for a modern setup and a valid certificate' {
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01 -CheckOperatingSystem
            (Get-EncFinding $r 'Operating system (TLS protocols)').Status | Should -Be 'OK'
            $c = Get-EncFinding $r 'Server certificate'
            $c.Status | Should -Be 'OK'
            $c.Detail | Should -Match '2048 bit'
            Should -Invoke -ModuleName sqmSQLTool Invoke-Command -ParameterFilter { $ComputerName -eq 'SQL01' }
        }

        It 'uses -ComputerName for the remoting target' {
            Test-sqmEncryptionStatus -SqlInstance 'SQL01\INST1,1433' -CheckOperatingSystem -ComputerName host9 | Out-Null
            Should -Invoke -ModuleName sqmSQLTool Invoke-Command -ParameterFilter { $ComputerName -eq 'host9' }
        }

        It 'derives the host from an instance string with name and port' {
            Test-sqmEncryptionStatus -SqlInstance 'tcp:db7.corp.test\INST1,1433' -CheckOperatingSystem | Out-Null
            Should -Invoke -ModuleName sqmSQLTool Invoke-Command -ParameterFilter { $ComputerName -eq 'db7.corp.test' }
        }

        It 'warns when TLS 1.0 is enabled and is Critical when TLS 1.2 is disabled' {
            $global:EncFake.os.Protocols['TLS 1.0'] = 'Enabled'
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -CheckOperatingSystem) 'Operating system (TLS protocols)').Status | Should -Be 'Warning'
            $global:EncFake.os.Protocols['TLS 1.2'] = 'Disabled'
            (Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -CheckOperatingSystem) 'Operating system (TLS protocols)').Status | Should -Be 'Critical'
        }

        It 'is only Info when the legacy protocols are not configured' {
            $global:EncFake.os.Protocols['TLS 1.0'] = 'NotConfigured'
            $global:EncFake.os.Protocols['TLS 1.1'] = 'NotConfigured'
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -CheckOperatingSystem) 'Operating system (TLS protocols)'
            $f.Status | Should -Be 'Info'
            $f.Detail | Should -Match 'depends on the Windows version'
        }

        It 'is Critical when the bound certificate is not in the store' {
            $global:EncFake.os.Cert = $null
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -CheckOperatingSystem) 'Server certificate'
            $f.Status | Should -Be 'Critical'
            $f.Detail | Should -Match 'not in Cert:\\LocalMachine\\My'
        }

        It 'collects all certificate problems and rates by the worst one' {
            $global:EncFake.os.Cert.NotAfter = (Get-Date).AddDays(-2)
            $global:EncFake.os.Cert.DnsNames = @('other.corp.test')
            $global:EncFake.os.Cert.KeySize = 1024
            $global:EncFake.os.Cert.SignatureAlg = 'sha1RSA'
            $global:EncFake.os.Cert.ChainOk = $false
            $global:EncFake.os.Cert.SelfSigned = $true
            $global:EncFake.os.Cert.Ekus = @('1.3.6.1.5.5.7.3.2')
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -CheckOperatingSystem) 'Server certificate'
            $f.Status | Should -Be 'Critical'
            foreach ($t in 'expired 2 days ago', 'is not in the certificate names', 'RSA key only 1024', 'weak signature sha1RSA', 'self-signed', 'Server Authentication') {
                $f.Detail | Should -Match $t
            }
        }

        It 'accepts a wildcard certificate for the host and warns shortly before expiry' {
            $global:EncFake.os.Cert.DnsNames = @('*.corp.test')
            $global:EncFake.os.Cert.NotAfter = (Get-Date).AddDays(10)
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -CheckOperatingSystem) 'Server certificate'
            $f.Status | Should -Be 'Warning'
            $f.Detail | Should -Match 'expires in'
            $f.Detail | Should -Not -Match 'certificate names'
        }

        It 'reports a failing remote check as Warning and still returns the other findings' {
            Mock -ModuleName sqmSQLTool Invoke-Command { throw 'WinRM cannot process the request' }
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01 -CheckOperatingSystem
            $r.Status | Should -Not -Be 'Error'
            $f = Get-EncFinding $r 'Operating system (TLS)'
            $f.Status | Should -Be 'Warning'
            $f.Detail | Should -Match 'WinRM'
            (Get-EncFinding $r 'TDE coverage') | Should -Not -BeNullOrEmpty
        }

        It 'skips the OS check on Linux hosts' {
            $global:EncFake.host.HostPlatform = 'Linux'
            $f = Get-EncFinding (Test-sqmEncryptionStatus -SqlInstance SQL01 -CheckOperatingSystem) 'Operating system (TLS)'
            $f.Status | Should -Be 'Info'
            Should -Invoke -ModuleName sqmSQLTool Invoke-Command -Times 0
        }

        It 'runs the collection block locally on the real machine for a local instance' {
            $global:EncFake.instance.Certificate = [DBNull]::Value
            $r = Test-sqmEncryptionStatus -SqlInstance 'localhost' -CheckOperatingSystem
            (Get-EncFinding $r 'Operating system (TLS protocols)').Status | Should -BeIn 'OK', 'Warning', 'Info', 'Critical'
            Should -Invoke -ModuleName sqmSQLTool Invoke-Command -Times 0
        }
    }

    Context 'result shape, recommendations and errors' {
        It 'orders recommendations by severity' {
            $global:EncFake.instance.ForceEncryption = '0'
            $global:EncFake.certificates[0].PvtKeyLastBackup = [DBNull]::Value
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            $r.Recommendations[0] | Should -Match '^\[Critical\]'
            $ranks = @($r.Recommendations | ForEach-Object { if ($_ -match '^\[Critical\]') { 3 } elseif ($_ -match '^\[Warning\]') { 2 } else { 1 } })
            $ranks | Should -Be @($ranks | Sort-Object -Descending)
            $r.CriticalCount | Should -Be 1
            $r.Status | Should -Be 'Critical'
        }

        It 'counts the findings by status' {
            $global:EncFake.instance.ForceEncryption = '0'
            $r = Test-sqmEncryptionStatus -SqlInstance SQL01
            ($r.CriticalCount + $r.WarningCount + $r.InfoCount + $r.OkCount) | Should -Be $r.Findings.Count
        }

        It 'returns one object per finding with -AsFindings' {
            $r = @(Test-sqmEncryptionStatus -SqlInstance SQL01 -AsFindings)
            $r.Count | Should -BeGreaterThan 3
            $r[0].SqlInstance | Should -Be 'SQL01'
            $r[0].PSObject.Properties.Name | Should -Contain 'Recommendation'
            $r[0].PSObject.Properties.Name | Should -Not -Contain 'Findings'
        }

        It 'returns one result per instance from the pipeline' {
            $r = @('SQL01', 'SQL02' | Test-sqmEncryptionStatus)
            $r.Count | Should -Be 2
            $r.SqlInstance | Should -Be @('SQL01', 'SQL02')
        }

        It 'returns Status Error for an unreachable instance and continues with the next' {
            $global:EncFake.instance = 'THROW:Login failed for user'
            $r = @(Test-sqmEncryptionStatus -SqlInstance SQL01)
            $r.Status | Should -Be 'Error'
            $r.Message | Should -Match 'Login failed'
            $r.Findings[0].Status | Should -Be 'Critical'
        }

        It 'throws with -EnableException' {
            $global:EncFake.instance = 'THROW:Login failed for user'
            { Test-sqmEncryptionStatus -SqlInstance SQL01 -EnableException } | Should -Throw -ExpectedMessage '*Login failed*'
        }

        It 'refuses Azure SQL Database' {
            $global:EncFake.instance.EngineEdition = 5
            { Test-sqmEncryptionStatus -SqlInstance SQL01 -EnableException } | Should -Throw -ExpectedMessage '*Azure SQL Database*'
            (Test-sqmEncryptionStatus -SqlInstance SQL01).Status | Should -Be 'Error'
        }
    }

    Context 'report' {
        BeforeAll {
            $script:Tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("enc_{0}" -f [guid]::NewGuid().ToString('N'))
        }
        AfterAll {
            Remove-Item -LiteralPath $script:Tmp -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $script:DefaultOut -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'writes the report by default, into the default output folder' {
            Test-sqmEncryptionStatus -SqlInstance SQL01 | Out-Null
            $dir = Join-Path $script:DefaultOut 'EncryptionStatus'
            @(Get-ChildItem $dir -Filter 'EncryptionStatus_*.html').Count | Should -BeGreaterThan 0
            Should -Invoke -ModuleName sqmSQLTool Invoke-sqmOpenReport -ParameterFilter { -not $NoOpen }
        }

        It 'writes nothing with -WhatIf' {
            Test-sqmEncryptionStatus -SqlInstance SQL01 -OutputPath $script:Tmp -WhatIf | Out-Null
            Test-Path $script:Tmp | Should -BeFalse
        }

        It 'writes HTML, TXT and CSV and does not open them with -NoOpen' {
            $global:EncFake.instance.ForceEncryption = '0'
            Test-sqmEncryptionStatus -SqlInstance SQL01 -OutputPath $script:Tmp -NoOpen | Out-Null
            $html = Get-ChildItem $script:Tmp -Filter 'EncryptionStatus_*.html'
            $html.Count | Should -Be 1
            (Get-ChildItem $script:Tmp -Filter 'EncryptionStatus_*.txt').Count | Should -Be 1
            $csv = @(Import-Csv (Get-ChildItem $script:Tmp -Filter 'EncryptionStatus_*.csv').FullName)
            $csv.Count | Should -BeGreaterThan 3
            $csv.Check | Should -Contain 'Force Encryption'
            (Get-Content $html.FullName -Raw) | Should -Match 'Force Encryption'
            Should -Invoke -ModuleName sqmSQLTool Invoke-sqmOpenReport -ParameterFilter { $NoOpen }
        }

        It 'HTML-encodes values in the report' {
            $global:EncFake.databases += New-EncDb -Name 'Evil<script>' -Id 7
            $dir = Join-Path $script:Tmp 'enc2'
            Test-sqmEncryptionStatus -SqlInstance SQL01 -OutputPath $dir -NoOpen | Out-Null
            $raw = Get-Content (Get-ChildItem $dir -Filter '*.html').FullName -Raw
            $raw | Should -Not -Match 'Evil<script>'
            $raw | Should -Match 'Evil&lt;script&gt;'
        }
    }
}
