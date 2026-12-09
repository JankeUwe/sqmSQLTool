#Requires -Modules Pester
<#
.SYNOPSIS
    Unit Tests fuer den Distributed-AG-Migrationsassistenten: Fehlerklassifizierung, Eingabepruefung,
    Zustand und Sperre, Vorabpruefung, Schritt-Executor, Failover-Ablauf und Trockenlauf.
    dbatools (Invoke-DbaQuery) wird vollstaendig gemockt, es wird nie ein Server angesprochen.
#>

BeforeAll {
    . "$PSScriptRoot\..\..\..\tests\TestHelpers.ps1"
    Import-sqmTestModule
    $script:StateDir = Join-Path ([System.IO.Path]::GetTempPath()) ("dagwiz-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:StateDir -Force | Out-Null
}

AfterAll {
    if ($script:StateDir -and (Test-Path $script:StateDir)) { Remove-Item $script:StateDir -Recurse -Force }
    if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
    $env:MSSQLTOOLS_SKIP_AUTO_UPDATE = $null
}

Describe 'Resolve-sqmDagError' {
    It 'erkennt <Category>' -ForEach @(
        @{ Msg = "Login failed for user 'x'. (18456)"; Category = 'Auth' }
        @{ Msg = 'A network-related or instance-specific error occurred'; Category = 'Unreachable' }
        @{ Msg = 'Timeout expired.'; Category = 'Timeout' }
        @{ Msg = 'The server principal does not have permission. permission was denied'; Category = 'Permission' }
        @{ Msg = 'Msg 35250 The connection to the primary replica is not active'; Category = 'EndpointConnection' }
        @{ Msg = 'Cannot open backup device. Operating system error 5(Access is denied.)'; Category = 'BackupPath' }
        @{ Msg = 'Database X already exists'; Category = 'AlreadyExists' }
    ) {
        $r = InModuleScope sqmSQLTool -Parameters @{ m = $Msg } { param ($m) Resolve-sqmDagError -Message $m }
        $r.Category | Should -Be $Category
        $r.CauseDe | Should -Not -BeNullOrEmpty
        $r.FixEn | Should -Not -BeNullOrEmpty
    }
    It 'liefert fuer Unbekanntes immer ein Objekt mit Originaltext' {
        $r = InModuleScope sqmSQLTool { Resolve-sqmDagError -Message 'voellig unbekannt xyz' }
        $r.Category | Should -Be 'Unknown'
        $r.Raw | Should -Be 'voellig unbekannt xyz'
    }
    It 'akzeptiert eine leere Meldung' {
        $r = InModuleScope sqmSQLTool { Resolve-sqmDagError -Message '' }
        $r.Category | Should -Be 'Unknown'
    }
}

Describe 'Test-sqmDagInputValue' {
    It 'akzeptiert <Kind> <Value>' -ForEach @(
        @{ Kind = 'Instance'; Value = 'SQL01' }
        @{ Kind = 'Instance'; Value = 'SQL01\INST1' }
        @{ Kind = 'Instance'; Value = 'SQL01,1433' }
        @{ Kind = 'AgName'; Value = 'ProdAG' }
        @{ Kind = 'Fqdn'; Value = 'sql01.corp.local' }
        @{ Kind = 'Port'; Value = '5022' }
        @{ Kind = 'Path'; Value = '\\fileserver\backup' }
        @{ Kind = 'Path'; Value = 'D:\Backup\SQL' }
        @{ Kind = 'ServiceAccount'; Value = 'CORP\svc-sql' }
        @{ Kind = 'ServiceAccount'; Value = 'CORP\SQL01$' }
    ) {
        InModuleScope sqmSQLTool -Parameters @{ k = $Kind; v = $Value } { param ($k, $v) Test-sqmDagInputValue -Kind $k -Value $v } | Should -BeNullOrEmpty
    }
    It 'lehnt <Kind> <Value> ab' -ForEach @(
        @{ Kind = 'Instance'; Value = '' }
        @{ Kind = 'Instance'; Value = 'SQL 01' }
        @{ Kind = 'Instance'; Value = 'SQL01,99999' }
        @{ Kind = 'AgName'; Value = 'Bad]Name' }
        @{ Kind = 'AgName'; Value = "Bad'Name" }
        @{ Kind = 'DagName'; Value = 'a;DROP' }
        @{ Kind = 'Fqdn'; Value = 'sql01' }
        @{ Kind = 'Port'; Value = '80' }
        @{ Kind = 'Port'; Value = 'abc' }
        @{ Kind = 'Path'; Value = 'relative\path' }
        @{ Kind = 'ServiceAccount'; Value = 'nodomain' }
    ) {
        InModuleScope sqmSQLTool -Parameters @{ k = $Kind; v = $Value } { param ($k, $v) Test-sqmDagInputValue -Kind $k -Value $v } | Should -Not -BeNullOrEmpty
    }
    It 'liefert die Meldung in der gewaehlten Sprache' {
        $de = InModuleScope sqmSQLTool { Test-sqmDagInputValue -Kind Port -Value '1' -Lang de }
        $en = InModuleScope sqmSQLTool { Test-sqmDagInputValue -Kind Port -Value '1' -Lang en }
        $de | Should -Match 'Port'
        $en | Should -Match 'must be a number'
    }
}

Describe 'Zustand und Sperre' {
    It 'speichert Zustand ohne Geheimnisse und liest ihn zurueck' {
        InModuleScope sqmSQLTool -Parameters @{ d = $script:StateDir } {
            param ($d)
            $st = @{ SourceAgName = 'A1'; TargetAgName = 'B1'; Page = 5; Password = 'geheim'; SqlCredential = 'x'; Config = @{ DistributedAgName = 'A1_B1' } }
            $f = Save-sqmDagMigrationState -State $st -BasePath $d
            Test-Path $f | Should -BeTrue
            (Get-Content $f -Raw) | Should -Not -Match 'geheim'
            $r = Get-sqmDagMigrationState -SourceAgName 'A1' -TargetAgName 'B1' -BasePath $d
            $r.Page | Should -Be 5
            $r.Config.DistributedAgName | Should -Be 'A1_B1'
            $r.Corrupt | Should -BeFalse
        }
    }
    It 'meldet eine beschaedigte Zustandsdatei statt zu werfen' {
        InModuleScope sqmSQLTool -Parameters @{ d = $script:StateDir } {
            param ($d)
            Set-Content -Path (Join-Path $d 'kaputt.json') -Value '{ das ist kein json'
            $all = @(Get-sqmDagMigrationState -BasePath $d)
            ($all | Where-Object { $_.Corrupt }).Count | Should -BeGreaterThan 0
        }
    }
    It 'sperrt doppelten Zugriff und uebernimmt verwaiste Sperren' {
        InModuleScope sqmSQLTool -Parameters @{ d = $script:StateDir } {
            param ($d)
            $a = Enter-sqmDagMigrationLock -SourceAgName 'L1' -TargetAgName 'L2' -BasePath $d
            $a.Acquired | Should -BeTrue
            $b = Enter-sqmDagMigrationLock -SourceAgName 'L1' -TargetAgName 'L2' -BasePath $d
            $b.Acquired | Should -BeFalse
            $b.OwnerPid | Should -Be $PID
            Exit-sqmDagMigrationLock -LockFile $a.LockFile
            # verwaiste Sperre: Prozess-ID gibt es nicht mehr
            $lock = [System.IO.Path]::ChangeExtension((Get-sqmDagStateFile -SourceAgName 'L1' -TargetAgName 'L2' -BasePath $d), '.lock')
            @{ Pid = 999999; Host = $env:COMPUTERNAME; User = 'x'; Started = '2020-01-01T00:00:00' } | ConvertTo-Json | Set-Content $lock
            $c = Enter-sqmDagMigrationLock -SourceAgName 'L1' -TargetAgName 'L2' -BasePath $d
            $c.Acquired | Should -BeTrue
            $c.StaleTakeover | Should -BeTrue
            Exit-sqmDagMigrationLock -LockFile $c.LockFile
        }
    }
}

Describe 'Test-sqmDagFailoverReady' {
    It 'ist bereit, wenn alles synchronisiert und die Queues klein sind' {
        $snap = @([PSCustomObject]@{ DatabaseName = 'a'; IsLocal = $true; SyncState = 'SYNCHRONIZED'; Suspended = $false; SendQueueKB = 0; RedoQueueKB = 0 },
            [PSCustomObject]@{ DatabaseName = 'a'; IsLocal = $false; SyncState = 'SYNCHRONIZING'; Suspended = $false; SendQueueKB = 10; RedoQueueKB = 5 })
        $r = InModuleScope sqmSQLTool -Parameters @{ s = $snap } { param ($s) Test-sqmDagFailoverReady -Snapshot $s }
        $r.Ready | Should -BeTrue
    }
    It 'sperrt bei <Why>' -ForEach @(
        @{ Why = 'suspendierter Datenbank'; Row = @{ SyncState = 'SYNCHRONIZING'; Suspended = $true; SendQueueKB = 0; RedoQueueKB = 0 } }
        @{ Why = 'NOT SYNCHRONIZING'; Row = @{ SyncState = 'NOT SYNCHRONIZING'; Suspended = $false; SendQueueKB = 0; RedoQueueKB = 0 } }
        @{ Why = 'grosser Send-Queue'; Row = @{ SyncState = 'SYNCHRONIZING'; Suspended = $false; SendQueueKB = 999999; RedoQueueKB = 0 } }
    ) {
        $row = [PSCustomObject]($Row + @{ DatabaseName = 'x'; IsLocal = $false })
        $r = InModuleScope sqmSQLTool -Parameters @{ s = @($row) } { param ($s) Test-sqmDagFailoverReady -Snapshot $s }
        $r.Ready | Should -BeFalse
        $r.Reasons.Count | Should -BeGreaterThan 0
    }
    It 'sperrt ohne Daten der Gegenseite' {
        $r = InModuleScope sqmSQLTool { Test-sqmDagFailoverReady -Snapshot @() }
        $r.Ready | Should -BeFalse
    }
}

Describe 'Invoke-sqmDagMigrationUnit' {
    BeforeEach {
        $script:cfg = @{ SourceInstance = 'S1'; TargetInstance = 'T1'; SourceAgName = 'AG1'; TargetAgName = 'AG2'; DistributedAgName = 'DAG1'
            SourceFqdn = 's1.x.local'; TargetFqdn = 't1.x.local'; EndpointPort = 5023; SeedingMode = 'Automatic' }
    }
    It 'reicht DAG-Name und Port an New-sqmDistributedAvailabilityGroup durch' {
        Mock New-sqmDistributedAvailabilityGroup -ModuleName sqmSQLTool { [PSCustomObject]@{ Status = 'SUCCESS'; Steps = @() } }
        $r = InModuleScope sqmSQLTool -Parameters @{ c = $script:cfg } { param ($c) Invoke-sqmDagMigrationUnit -Unit CreateDag -Config $c }
        $r.Ok | Should -BeTrue
        Should -Invoke New-sqmDistributedAvailabilityGroup -ModuleName sqmSQLTool -Times 1 -ParameterFilter { $DistributedAgName -eq 'DAG1' -and $EndpointPort -eq 5023 -and $PrimaryInstance -eq 'S1' }
    }
    It 'meldet Status FAILED als Fehler mit Klassifizierung' {
        Mock New-sqmDistributedAvailabilityGroup -ModuleName sqmSQLTool { [PSCustomObject]@{ Status = 'FAILED'; Error = 'Login failed for user x' } }
        $r = InModuleScope sqmSQLTool -Parameters @{ c = $script:cfg } { param ($c) Invoke-sqmDagMigrationUnit -Unit CreateDag -Config $c }
        $r.Ok | Should -BeFalse
        $r.Error.Category | Should -Be 'Auth'
    }
    It 'faengt Ausnahmen ab und wirft nie' {
        Mock New-sqmDistributedAvailabilityGroup -ModuleName sqmSQLTool { throw 'Timeout expired' }
        $r = InModuleScope sqmSQLTool -Parameters @{ c = $script:cfg } { param ($c) Invoke-sqmDagMigrationUnit -Unit CreateDag -Config $c }
        $r.Ok | Should -BeFalse
        $r.Error.Retryable | Should -BeTrue
    }
    It 'fuehrt den Rollback in umgekehrter Richtung aus' {
        Mock Invoke-sqmDistributedFailover -ModuleName sqmSQLTool { [PSCustomObject]@{ Status = 'SUCCESS' } }
        $null = InModuleScope sqmSQLTool -Parameters @{ c = $script:cfg } { param ($c) Invoke-sqmDagMigrationUnit -Unit Rollback -Config $c }
        Should -Invoke Invoke-sqmDistributedFailover -ModuleName sqmSQLTool -Times 1 -ParameterFilter { "$SqlInstance" -eq 'T1' -and $TargetInstance -eq 'S1' -and $Rollback }
    }
    It 'gibt im Trockenlauf WhatIf weiter' {
        Mock New-sqmDistributedAvailabilityGroup -ModuleName sqmSQLTool { [PSCustomObject]@{ Status = 'WHATIF'; Steps = @() } }
        $r = InModuleScope sqmSQLTool -Parameters @{ c = $script:cfg } { param ($c) Invoke-sqmDagMigrationUnit -Unit CreateDag -Config $c -DryRun }
        $r.Status | Should -Be 'WHATIF'
        Should -Invoke New-sqmDistributedAvailabilityGroup -ModuleName sqmSQLTool -Times 1 -ParameterFilter { $PesterBoundParameters.WhatIf -eq $true }
    }
}

Describe 'New-sqmDistributedAvailabilityGroup' {
    BeforeEach {
        $global:DagStmts = [System.Collections.Generic.List[string]]::new()
        Mock Invoke-sqmLogging -ModuleName sqmSQLTool { }
        Mock Start-Sleep -ModuleName sqmSQLTool { }
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
            $global:DagStmts.Add([string]$Query)
            if ($Query -match 'SELECT COUNT\(\*\) AS C FROM sys.availability_groups WHERE is_distributed = 1 AND name') { return [PSCustomObject]@{ C = $(if ($global:DagCreated) { 1 } else { 0 }) } }
            if ($Query -match 'CREATE AVAILABILITY GROUP') { $global:DagCreated = $true }
            if ($Query -match 'role_desc') { return [PSCustomObject]@{ name = 'x'; role_desc = 'PRIMARY'; synchronization_health_desc = 'HEALTHY'; ReplicaCount = 2; DatabaseCount = 1 } }
            return $null
        }
        $global:DagCreated = $false
        $script:args1 = @{ PrimaryInstance = 'S1'; PrimaryAgName = 'AG1'; SecondaryInstance = 'T1'; SecondaryAgName = 'AG2'
            PrimaryFqdn = 's1.x.local'; SecondaryFqdn = 't1.x.local'; OutputPath = $script:StateDir; EnableException = $true }
    }
    AfterEach { Remove-Variable DagStmts, DagCreated -Scope Global -ErrorAction SilentlyContinue }

    It 'veraendert im Trockenlauf nichts' {
        $r = New-sqmDistributedAvailabilityGroup @script:args1 -WhatIf
        $r.Status | Should -Be 'WHATIF'
        Should -Invoke Invoke-DbaQuery -ModuleName sqmSQLTool -Times 0
    }
    It 'verwendet freien DAG-Namen und Endpoint-Port in der LISTENER_URL' {
        $r = New-sqmDistributedAvailabilityGroup @script:args1 -DistributedAgName 'MeineDag' -EndpointPort 5099 -Confirm:$false
        $r.Status | Should -Be 'SUCCESS'
        $r.DistributedAgName | Should -Be 'MeineDag'
        ($global:DagStmts | Where-Object { $_ -match 'CREATE AVAILABILITY GROUP \[MeineDag\]' }).Count | Should -Be 1
        ($global:DagStmts | Where-Object { $_ -match 'TCP://s1.x.local:5099' }).Count | Should -BeGreaterThan 0
        ($global:DagStmts | Where-Object { $_ -match ':5022' }).Count | Should -Be 0
    }
    It 'lehnt unzulaessige Zeichen im DAG-Namen ab' {
        { New-sqmDistributedAvailabilityGroup @script:args1 -DistributedAgName 'a];DROP' -Confirm:$false } | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
    }
    It 'legt eine bereits vorhandene DAG nicht erneut an (Wiederaufnahme)' {
        $global:DagCreated = $true
        $r = New-sqmDistributedAvailabilityGroup @script:args1 -Confirm:$false
        ($global:DagStmts | Where-Object { $_ -match '^CREATE AVAILABILITY GROUP' }).Count | Should -Be 0
        ($r.Steps | Where-Object { $_.Step -eq 'Create Distributed AG' }).Status | Should -Be 'SKIPPED'
    }
}

Describe 'Invoke-sqmDistributedFailover' {
    BeforeEach {
        $global:FoStmts = [System.Collections.Generic.List[string]]::new()
        Mock Invoke-sqmLogging -ModuleName sqmSQLTool { }
        Mock Start-Sleep -ModuleName sqmSQLTool { }
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
            $global:FoStmts.Add("$("$SqlInstance")|$Query")
            if ($Query -match 'ar.replica_server_name AS AgName') { return @([PSCustomObject]@{ AgName = 'AG1'; IsLocal = 1 }, [PSCustomObject]@{ AgName = 'AG2'; IsLocal = $null }) }
            if ($Query -match 'ars.role_desc, ars.synchronization_health_desc') { return @([PSCustomObject]@{ name = 'DAG1'; replica_server_name = 'AG2'; role_desc = 'PRIMARY'; synchronization_health_desc = 'HEALTHY' }) }
            return $null
        }
        $script:snapOk = @([PSCustomObject]@{ DatabaseName = 'a'; IsLocal = $true; SyncState = 'SYNCHRONIZED'; Suspended = $false; SendQueueKB = 0; RedoQueueKB = 0 },
            [PSCustomObject]@{ DatabaseName = 'a'; IsLocal = $false; SyncState = 'SYNCHRONIZED'; Suspended = $false; SendQueueKB = 0; RedoQueueKB = 0 })
        $script:foArgs = @{ SqlInstance = 'S1'; TargetInstance = 'T1'; AvailabilityGroupName = 'DAG1'; OutputPath = $script:StateDir; EnableException = $true }
        # Standard: beide Seiten auf demselben Stand
        Mock Get-sqmDagCommitLsn -ModuleName sqmSQLTool { @{ a = '4200000032' } }
    }
    AfterEach { Remove-Variable FoStmts -Scope Global -ErrorAction SilentlyContinue }

    It 'fuehrt den dokumentierten Ablauf in der richtigen Reihenfolge aus' {
        Mock Get-sqmDagSyncSnapshot -ModuleName sqmSQLTool { $script:snapOk }
        $r = Invoke-sqmDistributedFailover @script:foArgs -Force
        $r.Status | Should -Be 'SUCCESS'
        $r.NewPrimaryAg | Should -Be 'AG2'
        $order = $global:FoStmts | Where-Object { $_ -match 'SYNCHRONOUS_COMMIT|ROLE = SECONDARY|FORCE_FAILOVER_ALLOW_DATA_LOSS' }
        $order[0] | Should -Match '^S1\|.*SYNCHRONOUS_COMMIT'
        $order[1] | Should -Match '^T1\|.*SYNCHRONOUS_COMMIT'
        $order[2] | Should -Match '^S1\|.*ROLE = SECONDARY'
        $order[3] | Should -Match '^T1\|.*FORCE_FAILOVER_ALLOW_DATA_LOSS'
        ($global:FoStmts | Where-Object { $_ -match '\] FAILOVER$' }).Count | Should -Be 0
        # Commit-LSN beider Seiten vor und nach SET ROLE gelesen (je 2 Abfragen)
        Should -Invoke Get-sqmDagCommitLsn -ModuleName sqmSQLTool -Times 4 -Exactly
        Should -Invoke Get-sqmDagCommitLsn -ModuleName sqmSQLTool -Times 2 -Exactly -ParameterFilter { $SqlInstance -eq 'T1' -and $AgName -eq 'AG2' }
    }
    It 'schaltet nicht um, wenn die Commit-LSN schon vor SET ROLE abweicht' {
        Mock Get-sqmDagSyncSnapshot -ModuleName sqmSQLTool { $script:snapOk }
        Mock Get-sqmDagCommitLsn -ModuleName sqmSQLTool { if ($SqlInstance -eq 'T1') { @{ a = '4200000031' } } else { @{ a = '4200000032' } } }
        { Invoke-sqmDistributedFailover @script:foArgs -Force -LsnTimeoutSeconds 10 } | Should -Throw '*commit LSN*Nothing was switched*'
        ($global:FoStmts | Where-Object { $_ -match 'ROLE = SECONDARY|FORCE_FAILOVER' }).Count | Should -Be 0
        ($global:FoStmts | Where-Object { $_ -match 'ASYNCHRONOUS_COMMIT' }).Count | Should -Be 2
    }
    It 'holt den alten Primary zurueck, wenn die Commit-LSN nach SET ROLE abweicht' {
        Mock Get-sqmDagSyncSnapshot -ModuleName sqmSQLTool { $script:snapOk }
        $global:LsnCalls = 0
        Mock Get-sqmDagCommitLsn -ModuleName sqmSQLTool {
            $global:LsnCalls++
            if ($global:LsnCalls -le 2 -or $SqlInstance -eq 'S1') { @{ a = '4200000032' } } else { @{ a = '4200000031' } }
        }
        { Invoke-sqmDistributedFailover @script:foArgs -Force -LsnTimeoutSeconds 10 } | Should -Throw '*after SET ROLE*was restored*'
        $alter = @($global:FoStmts | Where-Object { $_ -match 'ROLE = SECONDARY|FORCE_FAILOVER|ASYNCHRONOUS_COMMIT' })
        $alter[0] | Should -Match '^S1\|.*ROLE = SECONDARY'
        $alter[1] | Should -Match '^S1\|.*FORCE_FAILOVER_ALLOW_DATA_LOSS'
        ($global:FoStmts | Where-Object { $_ -match '^T1\|.*FORCE_FAILOVER' }).Count | Should -Be 0
        ($global:FoStmts | Where-Object { $_ -match 'ASYNCHRONOUS_COMMIT' }).Count | Should -Be 2
        Remove-Variable LsnCalls -Scope Global -ErrorAction SilentlyContinue
    }
    It 'schaltet im Trockenlauf nichts um' {
        Mock Get-sqmDagSyncSnapshot -ModuleName sqmSQLTool { $script:snapOk }
        $r = Invoke-sqmDistributedFailover @script:foArgs -WhatIf
        $r.Status | Should -Be 'WHATIF'
        ($global:FoStmts | Where-Object { $_ -match 'ALTER AVAILABILITY GROUP' }).Count | Should -Be 0
    }
    It 'bricht bei nicht bereiten Datenbanken ab, ohne etwas zu aendern' {
        Mock Get-sqmDagSyncSnapshot -ModuleName sqmSQLTool { @([PSCustomObject]@{ DatabaseName = 'a'; IsLocal = $false; SyncState = 'NOT SYNCHRONIZING'; Suspended = $false; SendQueueKB = 0; RedoQueueKB = 0 }) }
        { Invoke-sqmDistributedFailover @script:foArgs -Force } | Should -Throw '*NOT recommended*'
        ($global:FoStmts | Where-Object { $_ -match 'ALTER AVAILABILITY GROUP' }).Count | Should -Be 0
    }
    It 'verlangt die Ziel-Instanz' {
        Mock Get-sqmDagSyncSnapshot -ModuleName sqmSQLTool { $script:snapOk }
        $a = $script:foArgs.Clone(); $a.Remove('TargetInstance')
        { Invoke-sqmDistributedFailover @a -Force } | Should -Throw '*TargetInstance*'
    }
    It 'setzt bei ausbleibender Synchronisation auf ASYNCHRONOUS_COMMIT zurueck und schaltet nicht um' {
        $global:Polls = 0
        Mock Get-sqmDagSyncSnapshot -ModuleName sqmSQLTool {
            $global:Polls++
            if ($global:Polls -le 1) { return $script:snapOk }   # Bereitschaftspruefung
            @([PSCustomObject]@{ DatabaseName = 'a'; IsLocal = $false; SyncState = 'SYNCHRONIZING'; Suspended = $false; SendQueueKB = 0; RedoQueueKB = 0 })
        }
        { Invoke-sqmDistributedFailover @script:foArgs -Force -SyncTimeoutSeconds 30 } | Should -Throw '*did not reach SYNCHRONIZED*'
        ($global:FoStmts | Where-Object { $_ -match 'ROLE = SECONDARY|FORCE_FAILOVER' }).Count | Should -Be 0
        ($global:FoStmts | Where-Object { $_ -match 'ASYNCHRONOUS_COMMIT' }).Count | Should -BeGreaterThan 0
        Remove-Variable Polls -Scope Global -ErrorAction SilentlyContinue
    }
}

Describe 'Compare-sqmDagCommitLsn' {
    It 'ist gleich bei identischen LSNs' {
        $r = InModuleScope sqmSQLTool { Compare-sqmDagCommitLsn -Source @{ a = '10'; b = '20' } -Target @{ a = '10'; b = '20' } }
        $r.Equal | Should -BeTrue
    }
    It 'meldet abweichende, fehlende und leere Werte' {
        $r = InModuleScope sqmSQLTool { Compare-sqmDagCommitLsn -Source @{ a = '10'; b = '20'; c = '' } -Target @{ a = '9'; c = '' } }
        $r.Equal | Should -BeFalse
        ($r.Differences -join ' ') | Should -Match '\[a\] source 10, target 9'
        ($r.Differences -join ' ') | Should -Match '\[b\] is missing on the target side'
        ($r.Differences -join ' ') | Should -Match '\[c\] has no commit LSN'
    }
    It 'ist nie gleich ohne Datenbanken' {
        $r = InModuleScope sqmSQLTool { Compare-sqmDagCommitLsn -Source @{} -Target @{} }
        $r.Equal | Should -BeFalse
    }
}

Describe 'Test-sqmDistributedAgMigrationPrerequisite' {
    BeforeEach {
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
            switch -Regex ($Query)
            {
                'AS ReplicaName' { return [PSCustomObject]@{ ReplicaName = "$SqlInstance"; ServerName = "$SqlInstance" } }
                'AS EndpointName' { return [PSCustomObject]@{ EndpointName = 'Hadr_endpoint'; Port = 5022; State = 'STARTED'; RoleDesc = 'ALL'; ServiceAccount = 'CORP\svc'; DomainName = 'CORP'; HostName = "$SqlInstance" } }
                'AS Grantee' { return [PSCustomObject]@{ Grantee = 'CORP\svc' } }
                'SERVERPROPERTY' { return [PSCustomObject]@{ ProductVersion = $(if ("$SqlInstance" -eq 'T1' -and $global:PreTgtVer) { $global:PreTgtVer } else { '16.0.4135.4' }); Edition = 'Enterprise Edition (64-bit)'; IsHadrEnabled = 1; Collation = 'Latin1_General_CI_AS'; IsSysadmin = 1 } }
                'dm_database_encryption_keys' { return @($global:PreTde) }
                'FROM sys.certificates' { return @($global:PreCerts) }
                'seeding_mode_desc' { if ($global:PreReplicas) { return @($global:PreReplicas) } else { return [PSCustomObject]@{ replica_server_name = 'T1'; seeding_mode_desc = 'AUTOMATIC' } } }
                'dm_hadr_automatic_seeding' { return @($global:PreSeedFail) }
                'dm_hadr_availability_group_states' { return [PSCustomObject]@{ name = $SqlParameters.n; is_distributed = 0; primary_replica = "$SqlInstance"; role_desc = $(if ($global:PreRole) { $global:PreRole } else { 'PRIMARY' }); synchronization_health_desc = 'HEALTHY' } }
                'replica_server_name IN' { return @() }
                'WHERE name = @n' { return @() }
                'database_mirroring_endpoints' { return [PSCustomObject]@{ name = 'Hadr_endpoint'; state_desc = 'STARTED'; port = 5022; role_desc = 'ALL'; encryption_algorithm_desc = 'AES' } }
                'dm_hadr_database_replica_states' { return @([PSCustomObject]@{ DatabaseName = 'AppDb'; synchronization_state_desc = 'SYNCHRONIZED'; synchronization_health_desc = 'HEALTHY'; is_suspended = 0 }) }
                'sys.master_files mf\s+JOIN' { return @([PSCustomObject]@{ DatabaseName = 'AppDb'; physical_name = 'D:\Data\AppDb.mdf'; SizeMB = 100 }) }
                'FROM sys.databases' { return @() }
                'adc.database_name AS name' { return @() }
                'xp_fileexist' { return [PSCustomObject]@{ IsDir = $(if ($global:PreNoPath) { 0 } else { 1 }) } }
                'dm_os_volume_stats' { return @([PSCustomObject]@{ volume_mount_point = 'D:\'; AvailableMB = 500000 }) }
                'dm_server_services' { return [PSCustomObject]@{ service_account = 'CORP\svc' } }
                'server_permissions' { return [PSCustomObject]@{ Grantee = 'CORP\svc' } }
                default { return @() }
            }
        }
        $script:pre = @{ SourceInstance = 'S1'; SourceAgName = 'AG1'; TargetInstance = 'T1'; TargetAgName = 'AG2' }
    }
    AfterEach { Remove-Variable PreRole, PreTgtVer, PreTde, PreCerts, PreReplicas, PreSeedFail, PreNoPath -Scope Global -ErrorAction SilentlyContinue }

    It 'erlaubt die Migration bei gesunder Ausgangslage' {
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        $r.CanProceed | Should -BeTrue
        $r.Blockers.Count | Should -Be 0
        $r.SourceDatabases | Should -Contain 'AppDb'
        $r.DistributedAgName | Should -Be 'AG1_AG2'
    }
    It 'liefert englische Namen und Gruppen fuer jede Pruefung' {
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        ($r.Checks | Where-Object { -not $_.NameEn -or -not $_.CategoryEn }).Count | Should -Be 0
        ($r.Checks | Where-Object { $_.Id -eq 'src.hadr' }).NameEn | Should -Be 'Always On enabled'
        ($r.Checks | Where-Object { $_.Id -eq 'src.connect' }).CategoryEn | Should -Be 'Source (S1)'
        ($r.Checks | Where-Object { $_.NameEn -match 'Verbindung|vorhanden|Datenbanken|Rechte' }).Count | Should -Be 0
    }
    It 'blockiert, wenn der Knoten nicht PRIMARY ist' {
        $global:PreRole = 'SECONDARY'
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        $r.CanProceed | Should -BeFalse
        ($r.Blockers | Where-Object { $_.Id -like '*.primary' }).Count | Should -BeGreaterThan 0
        $b = $r.Blockers | Where-Object { $_.Id -like '*.primary' } | Select-Object -First 1
        $b.MessageDe | Should -Match 'nicht PRIMARY'
        $b.MessageEn | Should -Match 'not PRIMARY'
        $b.RemedyDe | Should -Not -BeNullOrEmpty
    }
    It 'blockiert nicht wegen NOT_HEALTHY einer leeren Ziel-AG, wohl aber bei Ziel-AG mit Datenbank' {
        foreach ($tgtDbs in 0, 1)
        {
            $global:PreTgtDbs = $tgtDbs
            Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
                switch -Regex ($Query)
                {
                    'SERVERPROPERTY' { return [PSCustomObject]@{ ProductVersion = '16.0.4135.4'; Edition = 'Enterprise Edition (64-bit)'; IsHadrEnabled = 1; Collation = 'x'; IsSysadmin = 1 } }
                    'dm_hadr_availability_group_states' { return [PSCustomObject]@{ name = $SqlParameters.n; is_distributed = 0; primary_replica = "$SqlInstance"; role_desc = 'PRIMARY'; synchronization_health_desc = $(if ("$SqlInstance" -eq 'T1') { 'NOT_HEALTHY' } else { 'HEALTHY' }) } }
                    'availability_databases_cluster adc JOIN' { if ($global:PreTgtDbs -gt 0) { return @([PSCustomObject]@{ database_name = 'AppDb' }) } else { return @() } }
                    'dm_hadr_database_replica_states' { return @([PSCustomObject]@{ DatabaseName = 'AppDb'; synchronization_state_desc = 'SYNCHRONIZED'; synchronization_health_desc = 'HEALTHY'; is_suspended = 0 }) }
                    default { return @() }
                }
            }
            $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
            $failed = @($r.Blockers | Where-Object { $_.Id -eq 'tgt.health' }).Count
            if ($tgtDbs -eq 0) { $failed | Should -Be 0 } else { $failed | Should -Be 1 }
        }
        Remove-Variable PreTgtDbs -Scope Global -ErrorAction SilentlyContinue
    }
    It 'blockiert bei Standard Edition' {
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
            if ($Query -match 'SERVERPROPERTY') { return [PSCustomObject]@{ ProductVersion = '16.0.4135.4'; Edition = 'Standard Edition (64-bit)'; IsHadrEnabled = 1; Collation = 'x'; IsSysadmin = 1 } }
            return $null
        }
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        ($r.Blockers | Where-Object { $_.Id -like '*.edition' }).Count | Should -Be 2
    }
    It 'blockiert, wenn das Ziel eine aeltere Version hat' {
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
            if ($Query -match 'SERVERPROPERTY') { return [PSCustomObject]@{ ProductVersion = $(if ("$SqlInstance" -eq 'T1') { '14.0.3500.1' } else { '16.0.4135.4' }); Edition = 'Enterprise Edition'; IsHadrEnabled = 1; Collation = 'x'; IsSysadmin = 1 } }
            return $null
        }
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        ($r.Blockers | Where-Object { $_.Id -eq 'x.version' }).Count | Should -Be 1
    }
    It 'meldet eine nicht erreichbare Instanz als Blocker mit Loesung, statt zu werfen' {
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool { throw 'A network-related or instance-specific error occurred' }
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        $r.CanProceed | Should -BeFalse
        ($r.Blockers | Where-Object { $_.Id -eq 'src.connect' }).RemedyDe | Should -Not -BeNullOrEmpty
    }
    It 'blockiert bei Namenskollision von Datenbanken auf dem Ziel' {
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
            switch -Regex ($Query)
            {
                'SERVERPROPERTY' { return [PSCustomObject]@{ ProductVersion = '16.0.4135.4'; Edition = 'Enterprise'; IsHadrEnabled = 1; Collation = 'x'; IsSysadmin = 1 } }
                'dm_hadr_availability_group_states' { return [PSCustomObject]@{ name = 'x'; is_distributed = 0; primary_replica = 'p'; role_desc = 'PRIMARY'; synchronization_health_desc = 'HEALTHY' } }
                'dm_hadr_database_replica_states' { return @([PSCustomObject]@{ DatabaseName = 'AppDb'; synchronization_state_desc = 'SYNCHRONIZED'; synchronization_health_desc = 'HEALTHY'; is_suspended = 0 }) }
                'FROM sys.databases' { return @([PSCustomObject]@{ name = 'AppDb' }) }
                'replica_server_name IN' { return @() }
                'WHERE name = @n' { return @() }
                default { return $null }
            }
        }
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        ($r.Blockers | Where-Object { $_.Id -eq 'tgt.dbclash' }).Count | Should -Be 1
    }
    It 'blockiert, wenn ein TDE-Zertifikat auf dem Ziel fehlt' {
        $global:PreTde = @([PSCustomObject]@{ DatabaseName = 'AppDb'; Thumbprint = 'AAAA' })
        $global:PreCerts = @([PSCustomObject]@{ Thumbprint = 'BBBB' })
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        $b = $r.Blockers | Where-Object { $_.Id -eq 'src.tde' }
        $b.MessageDe | Should -Match 'AppDb'
        $r.CanProceed | Should -BeFalse
    }
    It 'akzeptiert TDE, wenn das Zertifikat auf dem Ziel vorhanden ist' {
        $global:PreTde = @([PSCustomObject]@{ DatabaseName = 'AppDb'; Thumbprint = 'AAAA' })
        $global:PreCerts = @([PSCustomObject]@{ Thumbprint = 'AAAA' })
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        ($r.Checks | Where-Object { $_.Id -eq 'src.tde' }).Status | Should -Be 'Pass'
    }
    It 'blockiert bei einem Ziel-Replikat ohne AUTOMATIC Seeding' {
        $global:PreReplicas = @([PSCustomObject]@{ replica_server_name = 'T1'; seeding_mode_desc = 'AUTOMATIC' }, [PSCustomObject]@{ replica_server_name = 'T2'; seeding_mode_desc = 'MANUAL' })
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        ($r.Blockers | Where-Object { $_.Id -eq 'tgt.seedmode' }).MessageDe | Should -Match 'T2'
    }
    It 'meldet bei mehreren Ziel-Replikaten CREATE ANY DATABASE als nicht abfragbar, aber automatisch gesetzt (kein Warn)' {
        $global:PreReplicas = @([PSCustomObject]@{ replica_server_name = 'T1'; seeding_mode_desc = 'AUTOMATIC' }, [PSCustomObject]@{ replica_server_name = 'T2'; seeding_mode_desc = 'AUTOMATIC' })
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        $c = $r.Checks | Where-Object { $_.Id -eq 'tgt.createany' }
        $c.Status | Should -Be 'Pass'
        $c.MessageEn | Should -Match 'every replica'
    }
    It 'warnt vor frueheren Seeding-Fehlern auf dem Ziel' {
        $global:PreSeedFail = @([PSCustomObject]@{ DatabaseName = 'AppDb' }, [PSCustomObject]@{ DatabaseName = 'FremdDb' })
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        $w = $r.Warnings | Where-Object { $_.Id -eq 'tgt.seedfail' }
        $w.MessageDe | Should -Match 'AppDb'
        $w.MessageDe | Should -Not -Match 'FremdDb'
    }
    It 'prueft die Seeding-Zusatzpunkte bei manuellem Seeding nicht' {
        $global:PreReplicas = @([PSCustomObject]@{ replica_server_name = 'T2'; seeding_mode_desc = 'MANUAL' })
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre -SeedingMode Manual -BackupPath '\\fs\bak'
        ($r.Checks | Where-Object { $_.Id -eq 'tgt.seedmode' }).Count | Should -Be 0
    }
    It 'fehlende Pfade sind unter SQL 2016 ein Blocker, sonst eine Warnung' {
        $global:PreNoPath = $true
        $r22 = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        ($r22.Checks | Where-Object { $_.Id -eq 'tgt.paths' }).Status | Should -Be 'Warn'
        $global:PreTgtVer = '13.0.6300.2'
        $r16 = Test-sqmDistributedAgMigrationPrerequisite @script:pre
        ($r16.Checks | Where-Object { $_.Id -eq 'tgt.paths' }).Status | Should -Be 'Fail'
    }
    It 'verlangt bei manuellem Seeding einen Backup-Pfad' {
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:pre -SeedingMode Manual
        ($r.Blockers | Where-Object { $_.Id -eq 'seed.path' }).Count | Should -Be 1
    }
}

Describe 'Andere Laufwerksbuchstaben auf dem Ziel' {
    It 'PreCheck: fehlende Quellpfade sind ab 2017 kein Problem, wenn die Standardpfade des Ziels existieren; Platz wird am Zielpfad geprueft' {
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
            switch -Regex ($Query)
            {
                'InstanceDefaultDataPath' { return [PSCustomObject]@{ D = 'H:\Data\'; L = 'I:\Log\' } }
                'xp_fileexist' { return [PSCustomObject]@{ IsDir = $(if ($SqlParameter.d -match '^(E|F):') { 0 } else { 1 }) } }
                'xp_fixeddrives' { return @([PSCustomObject]@{ drive = 'H'; mb = 100 }, [PSCustomObject]@{ drive = 'I'; mb = 500000 }) }
                'SERVERPROPERTY' { return [PSCustomObject]@{ ProductVersion = '16.0.4135.4'; Edition = 'Enterprise Edition (64-bit)'; IsHadrEnabled = 1; Collation = 'x'; IsSysadmin = 1 } }
                'dm_hadr_availability_group_states' { return [PSCustomObject]@{ name = $SqlParameters.n; is_distributed = 0; primary_replica = "$SqlInstance"; role_desc = 'PRIMARY'; synchronization_health_desc = 'HEALTHY' } }
                'dm_hadr_database_replica_states' { return @([PSCustomObject]@{ DatabaseName = 'AppDb'; synchronization_state_desc = 'SYNCHRONIZED'; synchronization_health_desc = 'HEALTHY'; is_suspended = 0 }) }
                'sys.master_files mf\s+JOIN' { return @([PSCustomObject]@{ DatabaseName = 'AppDb'; physical_name = 'E:\Data\AppDb.mdf'; FileType = 'ROWS'; SizeMB = 5000 }, [PSCustomObject]@{ DatabaseName = 'AppDb'; physical_name = 'F:\Log\AppDb.ldf'; FileType = 'LOG'; SizeMB = 100 }) }
                'dm_os_volume_stats' { return @([PSCustomObject]@{ volume_mount_point = 'C:\'; AvailableMB = 900000 }) }
                default { return @() }
            }
        }
        $r = Test-sqmDistributedAgMigrationPrerequisite -SourceInstance 'S1' -SourceAgName 'AG1' -TargetInstance 'T1' -TargetAgName 'AG2'
        ($r.Checks | Where-Object { $_.Id -eq 'tgt.paths' }).Status | Should -Be 'Pass'
        ($r.Checks | Where-Object { $_.Id -eq 'tgt.paths' }).MessageEn | Should -Match 'default paths'
        $space = $r.Checks | Where-Object { $_.Id -eq 'tgt.space' }
        $space.Status | Should -Be 'Warn'
        $space.MessageEn | Should -BeLike '*H:*'
    }
    It 'Add-sqmDatabaseToDistributedAg: Manual Seeding restauriert mit MOVE in die Standardpfade, wenn das Quellverzeichnis fehlt' {
        $global:RestoreSql = [System.Collections.Generic.List[string]]::new()
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
            if ($Query -match '^RESTORE DATABASE') { $global:RestoreSql.Add($Query) }
            switch -Regex ($Query)
            {
                'COUNT\(\*\) AS C' { return [PSCustomObject]@{ C = 1 } }
                'InstanceDefaultDataPath' { return [PSCustomObject]@{ D = 'H:\Data\'; L = 'I:\Log\' } }
                'FILELISTONLY' { return @([PSCustomObject]@{ LogicalName = 'AppDb'; PhysicalName = 'E:\Data\AppDb.mdf'; Type = 'D' }, [PSCustomObject]@{ LogicalName = 'AppDb_log'; PhysicalName = 'F:\Log\AppDb_log.ldf'; Type = 'L' }) }
                'xp_fileexist' { return [PSCustomObject]@{ IsDir = 0 } }
                default { return @() }
            }
        }
        $bk = Join-Path $TestDrive 'bk'
        $r = Add-sqmDatabaseToDistributedAg -SqlInstance 'S1' -AvailabilityGroupName 'DAG1' -DatabaseName 'AppDb' -SecondaryInstance 'T1' `
            -SourceAvailabilityGroupName 'AG1' -TargetAvailabilityGroupName 'AG2' -SeedingMode Manual -BackupPath $bk -Confirm:$false
        $r.Status | Should -Be 'SUCCESS'
        $global:RestoreSql.Count | Should -Be 1
        $global:RestoreSql[0] | Should -BeLike "*MOVE N'AppDb' TO N'H:\Data\AppDb.mdf'*"
        $global:RestoreSql[0] | Should -BeLike "*MOVE N'AppDb_log' TO N'I:\Log\AppDb_log.ldf'*"
        Remove-Variable RestoreSql -Scope Global -ErrorAction SilentlyContinue
    }
}

Describe 'GUI-Oberflaeche' {
    It 'Show-sqmDistributedAgGui ist exportiert und hat Sprach- und Statusparameter' {
        $c = Get-Command Show-sqmDistributedAgGui
        $c.Parameters.ContainsKey('Language') | Should -BeTrue
        $c.Parameters.ContainsKey('StatePath') | Should -BeTrue
    }
    It 'baut das Fenster, zeigt alle Seiten ohne Fehler und schliesst sauber' {
        $script:guiErr = @()
        Show-sqmDistributedAgGui -Language en -StatePath $script:StateDir -OnShown {
            param ($api)
            try
            {
                $api.State.PJob = 1
                $api.State.Config = @{ SourceInstance = 'a'; TargetInstance = 'b'; SourceAgName = 'x'; TargetAgName = 'y'; DistributedAgName = 'x_y'; SeedingMode = 'Automatic'; ListenerPort = 1433 }
                $api.State.PreflightRan = $true
                foreach ($p in 0..9) { & $api.Go $p; $pid2 = $api.State.Flow[$p]; if (-not $api.Pages[$pid2].Visible) { throw "Seite $p nicht sichtbar" } }
                if (($api.State.Flow -join ',') -ne '0,1,2,3,4,5,6,8,7,9') { throw 'Reihenfolge Failover vor Listener fehlt' }
                & $api.Apply
                if (-not $api.Controls.chkO3) { throw 'Checkbox Logins fehlt' }
                & $api.Go 7
                if ($api.Controls.btnFailover.Enabled) { throw 'Failover darf ohne Bestaetigungen nicht aktiv sein' }
            }
            catch { $script:guiErr += $_.Exception.Message }
            $api.State.PJob = $null; $api.State.Started = $false
            $api.Form.Close()
        }
        $script:guiErr | Should -BeNullOrEmpty
    }
}

Describe 'Distributed AG: unterschiedliche Ports und Dienstkonten je Seite' {
    BeforeEach {
        $global:DagSql = [System.Collections.Generic.List[string]]::new()
        $global:DagGrantees = @{ S1 = @('CORP\svcA'); T1 = @('CORP\svcB') }
        Mock Invoke-sqmLogging -ModuleName sqmSQLTool { }
        Mock Start-Sleep -ModuleName sqmSQLTool { }
        Mock Invoke-DbaQuery -ModuleName sqmSQLTool {
            $inst = "$SqlInstance"
            switch -Regex ($Query)
            {
                'AS ReplicaName' { return [PSCustomObject]@{ ReplicaName = $inst; ServerName = $inst } }
                'AS EndpointName' { return [PSCustomObject]@{ EndpointName = 'HADR_Endpoint'; Port = $(if ($inst -eq 'S1') { 5023 } else { 5022 }); State = 'STARTED'; RoleDesc = 'ALL'; ServiceAccount = $(if ($inst -eq 'S1') { 'CORP\svcA' } else { 'CORP\svcB' }); DomainName = 'CORP'; HostName = $inst } }
                'AS Grantee' { return @($global:DagGrantees[$inst] | ForEach-Object { [PSCustomObject]@{ Grantee = $_ } }) }
                'MODIFY AVAILABILITY GROUP ON' { $global:DagSql.Add("MODIFY|$inst|$($SqlParameter.ag)|$($SqlParameter.url)"); return $null }
                'EXEC \(@s\)' { $global:DagSql.Add("$inst|$($SqlParameter.a)|$($SqlParameter.e)|$($SqlParameter.ag)"); return $null }
                'CREATE AVAILABILITY GROUP' { $global:DagSql.Add("CREATE|$inst|$Query"); return $null }
                'SERVERPROPERTY' { return [PSCustomObject]@{ ProductVersion = '16.0.4135.4'; Edition = 'Enterprise Edition (64-bit)'; IsHadrEnabled = 1; Collation = 'x'; IsSysadmin = 1 } }
                'dm_hadr_availability_group_states' { return [PSCustomObject]@{ name = $SqlParameter.n; is_distributed = 0; primary_replica = $inst; role_desc = 'PRIMARY'; synchronization_health_desc = 'HEALTHY' } }
                'database_mirroring_endpoints' { return [PSCustomObject]@{ name = 'HADR_Endpoint'; state_desc = 'STARTED'; port = $(if ($inst -eq 'S1') { 5023 } else { 5022 }); role_desc = 'ALL'; encryption_algorithm_desc = 'AES' } }
                'AS MemberAg' { return @([PSCustomObject]@{ MemberAg = 'AG1'; EndpointUrl = 'TCP://s1.x.local:5023' }, [PSCustomObject]@{ MemberAg = 'AG2'; EndpointUrl = 'TCP://t1.x.local:5023' }) }
                'SELECT COUNT\(\*\) AS C FROM sys.availability_groups' { return [PSCustomObject]@{ C = $(if ($global:DagSql | Where-Object { $_ -like 'CREATE|*' }) { 1 } else { 0 }) } }
                'role_desc' { return [PSCustomObject]@{ name = 'x'; role_desc = 'PRIMARY'; synchronization_health_desc = 'HEALTHY'; ReplicaCount = 1; DatabaseCount = 1 } }
                default { return $null }
            }
        }
        $script:rep = @{ SourceInstance = 'S1'; SourceAgName = 'AG1'; TargetInstance = 'T1'; TargetAgName = 'AG2' }
        $script:newp = @{ PrimaryInstance = 'S1'; PrimaryAgName = 'AG1'; SecondaryInstance = 'T1'; SecondaryAgName = 'AG2' }
    }
    AfterEach { Remove-Variable DagSql, DagGrantees -Scope Global -ErrorAction SilentlyContinue }

    It 'Repair: gibt jedem Replikat CONNECT fuer das Konto der Gegenseite' {
        $r = Repair-sqmDagEndpointAccess @script:rep -Confirm:$false
        $r.Status | Should -Be 'OK'
        $global:DagSql | Should -Contain 'S1|CORP\svcB|HADR_Endpoint|'
        $global:DagSql | Should -Contain 'T1|CORP\svcA|HADR_Endpoint|'
        ($global:DagSql | Where-Object { $_ -like '*|CORP\svcA|*' -and $_ -like 'S1*' }).Count | Should -Be 0
        $r.SourcePort | Should -Be 5023
        $r.TargetPort | Should -Be 5022
    }
    It 'Repair: laesst vorhandene Rechte unberuehrt' {
        $global:DagGrantees = @{ S1 = @('CORP\svcA', 'CORP\svcB'); T1 = @('CORP\svcB', 'CORP\svcA') }
        $r = Repair-sqmDagEndpointAccess @script:rep -SkipCreateAnyDatabase -Confirm:$false
        @($global:DagSql | Where-Object { $_ -like '*HADR_Endpoint*' }).Count | Should -Be 0
        @($r.Steps | Where-Object { $_.Status -eq 'Present' }).Count | Should -Be 2
    }
    It 'Repair -WhatIf aendert nichts' {
        $r = Repair-sqmDagEndpointAccess @script:rep -DistributedAgName 'DAG1' -WhatIf
        $r.Status | Should -Be 'WHATIF'
        $global:DagSql.Count | Should -Be 0
    }
    It 'Repair: korrigiert den Port der LISTENER_URL auf beiden Seiten' {
        $r = Repair-sqmDagEndpointAccess @script:rep -DistributedAgName 'DAG1' -Confirm:$false
        $mod = @($global:DagSql | Where-Object { $_ -like 'MODIFY|*' })
        $mod.Count | Should -Be 2
        $mod | Should -Contain 'MODIFY|S1|AG2|TCP://t1.x.local:5022'
        $mod | Should -Contain 'MODIFY|T1|AG2|TCP://t1.x.local:5022'
        ($r.Steps | Where-Object { $_.Action -eq 'ListenerUrl' -and $_.Node -eq 'AG1' }).Status | Should -Be 'Present'
    }
    It 'Repair: setzt CREATE ANY DATABASE auf dem Ziel' {
        $null = Repair-sqmDagEndpointAccess @script:rep -Confirm:$false
        $global:DagSql | Should -Contain 'T1|||AG2'
    }
    It 'PreCheck: bewertet Ports je Seite und meldet fehlendes CONNECT mit Konto und Replikat' {
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:rep -SourceEndpointPort 5023 -TargetEndpointPort 5022
        ($r.Checks | Where-Object { $_.Id -like '*.endpointport' -and $_.Status -ne 'Pass' }).Count | Should -Be 0
        $c = @($r.Checks | Where-Object { $_.Id -like 'x.connect.*' -and $_.Status -eq 'Warn' })
        $c.Count | Should -Be 2
        ($c.MessageEn -join ' ') | Should -Match 'CORP\\svcB. on .S1'
        ($c.MessageEn -join ' ') | Should -Match 'CORP\\svcA. on .T1'
    }
    It 'PreCheck: nennt den tatsaechlichen Port, wenn er vom geplanten abweicht' {
        $r = Test-sqmDistributedAgMigrationPrerequisite @script:rep -EndpointPort 5023
        $w = $r.Checks | Where-Object { $_.Id -eq 'tgt.endpointport' }
        $w.Status | Should -Be 'Warn'
        $w.MessageEn | Should -Match 'listens on port 5022'
        $w.RemedyEn | Should -Match '5022'
    }
    It 'New: nimmt ohne Portangabe den tatsaechlichen Port je Seite und vergibt CONNECT automatisch' {
        $global:DagGrantees = @{ S1 = @('CORP\svcA', 'CORP\svcB'); T1 = @('CORP\svcA', 'CORP\svcB') }
        $r = New-sqmDistributedAvailabilityGroup @script:newp -PrimaryFqdn 's1.x.local' -SecondaryFqdn 't1.x.local' -OutputPath $script:StateDir -EnableException -Confirm:$false
        $r.Status | Should -Be 'SUCCESS'
        $create = ($global:DagSql | Where-Object { $_ -like 'CREATE|*' }) -join ' '
        $create | Should -Match 'TCP://s1.x.local:5023'
        $create | Should -Match 'TCP://t1.x.local:5022'
        $create | Should -Not -Match 't1.x.local:5023'
    }
    It 'New: legt fehlende CONNECT-Rechte vor dem Anlegen an' {
        $r = New-sqmDistributedAvailabilityGroup @script:newp -PrimaryFqdn 's1.x.local' -SecondaryFqdn 't1.x.local' -OutputPath $script:StateDir -EnableException -Confirm:$false
        $r.Status | Should -Be 'SUCCESS'
        $global:DagSql | Should -Contain 'S1|CORP\svcB|HADR_Endpoint|'
        $global:DagSql | Should -Contain 'T1|CORP\svcA|HADR_Endpoint|'
        ($r.Steps | Where-Object { $_.Step -eq 'Grant Endpoint Access' }).Status | Should -Be 'OK'
    }
    It 'New: bricht ab, wenn der angeforderte Port nicht zum Endpoint passt' {
        { New-sqmDistributedAvailabilityGroup @script:newp -PrimaryFqdn 's1.x.local' -SecondaryFqdn 't1.x.local' -EndpointPort 5022 -OutputPath $script:StateDir -EnableException -Confirm:$false } | Should -Throw '*listens on port 5023*'
        @($global:DagSql | Where-Object { $_ -like 'CREATE|*' }).Count | Should -Be 0
    }
    It 'New: SkipEndpointAccess vergibt keine Rechte' {
        $null = New-sqmDistributedAvailabilityGroup @script:newp -PrimaryFqdn 's1.x.local' -SecondaryFqdn 't1.x.local' -SkipEndpointAccess -OutputPath $script:StateDir -EnableException -Confirm:$false
        @($global:DagSql | Where-Object { $_ -like '*|HADR_Endpoint|*' }).Count | Should -Be 0
    }
}
