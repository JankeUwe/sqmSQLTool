#Requires -Modules Pester
<#
.SYNOPSIS
    Unit Tests fuer Invoke-sqmNtfsSetup (Vergeben, Standardkonten, Entfernen unsicherer Konten).
    Arbeitet mit echten ACLs auf Temp-Ordnern, kein SQL Server noetig (-Directory und -Account).
#>

BeforeAll {
    . "$PSScriptRoot\..\..\..\tests\TestHelpers.ps1"
    Import-sqmTestModule

    $script:SidType = [System.Security.Principal.SecurityIdentifier]
    $script:Everyone = 'S-1-1-0'
    $script:Users = 'S-1-5-32-545'
    $script:CreatorOwner = 'S-1-3-0'
    $script:Admins = 'S-1-5-32-544'
    $script:System = 'S-1-5-18'
    $script:Me = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $script:Root = New-TempTestDirectory

    # Nur DACL lesen/schreiben (Get-Acl/Set-Acl brauchen in nicht erhoehter Sitzung SeSecurityPrivilege)
    function script:Get-DirAcl
    {
        param ([string]$Path)
        $di = [System.IO.DirectoryInfo]::new($Path)
        $ext = 'System.IO.FileSystemAclExtensions' -as [type]
        if ($ext) { $ext::GetAccessControl($di, [System.Security.AccessControl.AccessControlSections]::Access) }
        else { $di.GetAccessControl([System.Security.AccessControl.AccessControlSections]::Access) }
    }
    function script:Set-DirAcl
    {
        param ([string]$Path, $Acl)
        $di = [System.IO.DirectoryInfo]::new($Path)
        $ext = 'System.IO.FileSystemAclExtensions' -as [type]
        if ($ext) { $ext::SetAccessControl($di, $Acl) } else { $di.SetAccessControl($Acl) }
    }

    # Ordner ohne Vererbung, nur der aktuelle Benutzer hat Vollzugriff
    function script:New-IsolatedDir
    {
        param ([string]$Name)
        $dir = Join-Path $script:Root $Name
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $acl = Get-DirAcl $dir
        $acl.SetAccessRuleProtection($true, $false)
        foreach ($r in @($acl.GetAccessRules($true, $true, $script:SidType))) { [void]$acl.RemoveAccessRule($r) }
        $me = [System.Security.Principal.SecurityIdentifier]$script:Me
        $acl.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new(
            $me, 'FullControl', 'ContainerInherit, ObjectInherit', 'None', 'Allow'))
        Set-DirAcl $dir $acl
        $dir
    }

    function script:Get-FileAcl
    {
        param ([string]$Path)
        $fi = [System.IO.FileInfo]::new($Path)
        $ext = 'System.IO.FileSystemAclExtensions' -as [type]
        if ($ext) { $ext::GetAccessControl($fi, [System.Security.AccessControl.AccessControlSections]::Access) }
        else { $fi.GetAccessControl([System.Security.AccessControl.AccessControlSections]::Access) }
    }
    function script:Add-FileAce
    {
        param ([string]$Path, [string]$Sid)
        $acl = Get-FileAcl $Path
        $acl.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new(
            [System.Security.Principal.SecurityIdentifier]$Sid, 'ReadAndExecute', 'None', 'None', 'Allow'))
        $fi = [System.IO.FileInfo]::new($Path)
        $ext = 'System.IO.FileSystemAclExtensions' -as [type]
        if ($ext) { $ext::SetAccessControl($fi, $acl) } else { $fi.SetAccessControl($acl) }
    }
    function script:Get-FileSids
    {
        param ([string]$Path)
        @((Get-FileAcl $Path).GetAccessRules($true, $true, $script:SidType) | ForEach-Object { $_.IdentityReference.Value })
    }

    function script:Add-Ace
    {
        param ([string]$Dir, [string]$Sid, [string]$Rights = 'ReadAndExecute', [string]$Inherit = 'ContainerInherit, ObjectInherit', [string]$Prop = 'None')
        $acl = Get-DirAcl $Dir
        $acl.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new(
            [System.Security.Principal.SecurityIdentifier]$Sid, $Rights, $Inherit, $Prop, 'Allow'))
        Set-DirAcl $Dir $acl
    }

    function script:Get-AceSids
    {
        param ([string]$Dir)
        @((Get-DirAcl $Dir).GetAccessRules($true, $true, $script:SidType) | ForEach-Object { $_.IdentityReference.Value })
    }
}

AfterAll {
    if (Test-Path $script:Root) { Remove-Item $script:Root -Recurse -Force -ErrorAction SilentlyContinue }
    if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
    $env:MSSQLTOOLS_SKIP_AUTO_UPDATE = $null
}

Describe 'Invoke-sqmNtfsSetup' {

    BeforeEach {
        Mock -ModuleName sqmSQLTool Invoke-sqmLogging { }
        # IncludeSysadminGroups ist standardmaessig an; ohne Mock wuerde ein echter SQL-Zugriff versucht
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery { }
    }

    Context 'Parameter' {
        It 'kennt die neuen Schalter' {
            $p = (Get-Command Invoke-sqmNtfsSetup).Parameters
            $p.ContainsKey('IncludeStandardAccounts') | Should -BeTrue
            $p.ContainsKey('RemoveInsecureAccounts') | Should -BeTrue
            $p.ContainsKey('RemoveAccount') | Should -BeTrue
            $p.ContainsKey('IncludeSysadminGroups') | Should -BeTrue
            $p.ContainsKey('SkipSubtree') | Should -BeTrue
            $p.ContainsKey('SkipFiles') | Should -BeTrue
        }

        It 'IncludeSysadminGroups ist standardmaessig an' {
            $r = Invoke-sqmNtfsSetup -Directory (New-IsolatedDir 'default-sysadmin') -Account 'S-1-5-32-544' -SkipBackup -Confirm:$false
            Should -Invoke -ModuleName sqmSQLTool Invoke-DbaQuery -Times 1
        }
    }

    Context 'Ohne Entfern-Schalter' {
        It 'entfernt nichts' {
            $dir = New-IsolatedDir 'keep'
            Add-Ace $dir $script:Everyone
            $r = Invoke-sqmNtfsSetup -Directory $dir -Account 'BUILTIN\Administrators' -SkipBackup -Confirm:$false
            $r.Status | Should -Be 'Granted'
            $r.Removed.Count | Should -Be 0
            Get-AceSids $dir | Should -Contain $script:Everyone
        }
    }

    Context 'Entfernen mit -RemoveInsecureAccounts' {
        It 'entfernt explizite Eintraege fuer Everyone, Users und CREATOR OWNER' {
            $dir = New-IsolatedDir 'explicit'
            Add-Ace $dir $script:Everyone
            Add-Ace $dir $script:Users
            Add-Ace $dir $script:CreatorOwner 'FullControl' 'ContainerInherit, ObjectInherit' 'InheritOnly'

            $r = Invoke-sqmNtfsSetup -Directory $dir -Account 'BUILTIN\Administrators' -RemoveInsecureAccounts -SkipBackup -Confirm:$false

            $r.Status | Should -Be 'Granted'
            $r.Removed.Count | Should -Be 1
            $sids = Get-AceSids $dir
            $sids | Should -Not -Contain $script:Everyone
            $sids | Should -Not -Contain $script:Users
            $sids | Should -Not -Contain $script:CreatorOwner
            $sids | Should -Contain $script:Admins
        }

        It 'schaltet die Vererbung ab, wenn der Eintrag nur geerbt ist' {
            $parent = New-IsolatedDir 'parent'
            Add-Ace $parent $script:Users
            $child = Join-Path $parent 'child'
            New-Item -ItemType Directory -Path $child | Out-Null
            Get-AceSids $child | Should -Contain $script:Users

            $r = Invoke-sqmNtfsSetup -Directory $child -Account 'BUILTIN\Administrators' -RemoveInsecureAccounts -SkipBackup -Confirm:$false

            $r.Status | Should -Be 'Granted'
            (Get-DirAcl $child).AreAccessRulesProtected | Should -BeTrue
            $sids = Get-AceSids $child
            $sids | Should -Not -Contain $script:Users
            # das, was vorher geerbt war und nicht entfernt werden soll, bleibt als expliziter Eintrag
            $sids | Should -Contain $script:Me
        }

        It 'entfernt im WhatIf-Lauf nichts' {
            $dir = New-IsolatedDir 'whatif'
            Add-Ace $dir $script:Everyone
            $r = Invoke-sqmNtfsSetup -Directory $dir -Account 'BUILTIN\Administrators' -RemoveInsecureAccounts -SkipBackup -WhatIf
            $r.Status | Should -Be 'WhatIfSkipped'
            Get-AceSids $dir | Should -Contain $script:Everyone
            Get-AceSids $dir | Should -Not -Contain $script:Admins
        }

        It 'entfernt ein Konto nie, das gerade vergeben wird' {
            $dir = New-IsolatedDir 'conflict'
            Add-Ace $dir $script:Users
            $r = Invoke-sqmNtfsSetup -Directory $dir -Account 'S-1-5-32-545' -RemoveInsecureAccounts -SkipBackup -Confirm:$false
            $r.Status | Should -Be 'Granted'
            Get-AceSids $dir | Should -Contain $script:Users
        }

        It 'meldet nichts als entfernt, wenn kein Treffer vorhanden ist' {
            $dir = New-IsolatedDir 'clean'
            $r = Invoke-sqmNtfsSetup -Directory $dir -Account 'BUILTIN\Administrators' -RemoveInsecureAccounts -SkipBackup -Confirm:$false
            $r.Removed.Count | Should -Be 0
            $r.Status | Should -Be 'Granted'
        }
    }

    Context 'Entfernen mit -RemoveAccount' {
        It 'entfernt ein per SID angegebenes Konto' {
            $dir = New-IsolatedDir 'bysid'
            Add-Ace $dir 'S-1-5-11'
            $r = Invoke-sqmNtfsSetup -Directory $dir -Account 'BUILTIN\Administrators' -RemoveAccount 'S-1-5-11' -SkipBackup -Confirm:$false
            $r.Removed.Count | Should -Be 1
            Get-AceSids $dir | Should -Not -Contain 'S-1-5-11'
        }

        It 'laesst Everyone stehen, wenn nur ein anderes Konto genannt ist' {
            $dir = New-IsolatedDir 'only-other'
            Add-Ace $dir $script:Everyone
            Add-Ace $dir 'S-1-5-11'
            [void](Invoke-sqmNtfsSetup -Directory $dir -Account 'BUILTIN\Administrators' -RemoveAccount 'S-1-5-11' -SkipBackup -Confirm:$false)
            Get-AceSids $dir | Should -Contain $script:Everyone
        }
    }

    Context 'Standardkonten' {
        It 'vergibt Administrators und SYSTEM zusaetzlich' {
            $dir = New-IsolatedDir 'standard'
            $r = Invoke-sqmNtfsSetup -SqlInstance 'localhost\NOSUCHINST' -Directory $dir -Account 'S-1-5-32-545' -IncludeStandardAccounts -SkipBackup -Confirm:$false
            $r.Status | Should -Be 'Granted'
            $sids = Get-AceSids $dir
            $sids | Should -Contain $script:Admins
            $sids | Should -Contain $script:System
            $sids | Should -Contain $script:Users
        }

        It 'vergibt dieselbe SID nicht doppelt, wenn Konto und Standardkonto gleich sind' {
            $dir = New-IsolatedDir 'dedupe'
            $r = Invoke-sqmNtfsSetup -SqlInstance 'localhost\NOSUCHINST' -Directory $dir -Account 'BUILTIN\Administrators' -IncludeStandardAccounts -SkipBackup -Confirm:$false
            # Administrators (englischer Name) + SYSTEM; das Standardkonto Administrators entfaellt als Duplikat
            @($r.Accounts).Count | Should -Be 2
        }
    }

    Context 'sysadmin-Gruppen' {
        It 'berechtigt aufloesbare Gruppen aus der sysadmin-Rolle und ueberspringt unbekannte' {
            Mock -ModuleName sqmSQLTool Invoke-DbaQuery {
                @([PSCustomObject]@{ name = 'BUILTIN\Users' }, [PSCustomObject]@{ name = 'NODOMAIN\GibtEsNicht' })
            }
            $dir = New-IsolatedDir 'sysadmin'
            $r = Invoke-sqmNtfsSetup -SqlInstance 'localhost' -Directory $dir -Account 'S-1-5-32-544' -SkipBackup -Confirm:$false
            $r.Status | Should -Be 'Granted'
            @($r.Accounts).Count | Should -Be 2
            Get-AceSids $dir | Should -Contain $script:Users
        }

        It 'laeuft weiter, wenn die sysadmin-Abfrage fehlschlaegt' {
            Mock -ModuleName sqmSQLTool Invoke-DbaQuery { throw 'keine Verbindung' }
            $dir = New-IsolatedDir 'sysadmin-fail'
            $r = Invoke-sqmNtfsSetup -SqlInstance 'localhost' -Directory $dir -Account 'S-1-5-32-544' -SkipBackup -Confirm:$false
            $r.Status | Should -Be 'Granted'
            Get-AceSids $dir | Should -Contain $script:Admins
        }

        It 'fragt mit -IncludeSysadminGroups:$false die sysadmin-Rolle nicht ab' {
            $dir = New-IsolatedDir 'nosysadmin'
            [void](Invoke-sqmNtfsSetup -Directory $dir -Account 'S-1-5-32-544' -IncludeSysadminGroups:$false -SkipBackup -Confirm:$false)
            Should -Invoke -ModuleName sqmSQLTool Invoke-DbaQuery -Times 0
        }
    }

    Context 'Unterhalb der Verzeichnisse' {
        It 'zieht Konten auf Unterordner mit unterbrochener Vererbung nach' {
            $parent = New-IsolatedDir 'sub-grant'
            $sub = New-IsolatedDir 'sub-grant\protected'
            Get-AceSids $sub | Should -Not -Contain $script:Admins

            $r = Invoke-sqmNtfsSetup -Directory $parent -Account 'S-1-5-32-544' -SkipBackup -Confirm:$false

            $r.Status | Should -Be 'Granted'
            $r.SubtreeGranted | Should -Be 1
            Get-AceSids $sub | Should -Contain $script:Admins
        }

        It 'entfernt explizite Eintraege auf Unterordnern und Dateien' {
            $parent = New-IsolatedDir 'sub-remove'
            $sub = New-IsolatedDir 'sub-remove\protected'
            Add-Ace $sub $script:Everyone
            $file = Join-Path $sub 'data.mdf'
            'x' | Set-Content -LiteralPath $file
            Add-FileAce $file $script:Users

            $r = Invoke-sqmNtfsSetup -Directory $parent -Account 'S-1-5-32-544' -RemoveInsecureAccounts -SkipBackup -Confirm:$false

            $r.Status | Should -Be 'Granted'
            $r.SubtreeRemoved | Should -Be 2
            Get-AceSids $sub | Should -Not -Contain $script:Everyone
            Get-FileSids $file | Should -Not -Contain $script:Users
        }

        It 'laesst Unterordner mit -SkipSubtree unveraendert' {
            $parent = New-IsolatedDir 'sub-skip'
            $sub = New-IsolatedDir 'sub-skip\protected'
            Add-Ace $sub $script:Everyone
            $r = Invoke-sqmNtfsSetup -Directory $parent -Account 'S-1-5-32-544' -RemoveInsecureAccounts -SkipSubtree -SkipBackup -Confirm:$false
            $r.SubtreeScanned | Should -Be 0
            Get-AceSids $sub | Should -Contain $script:Everyone
            Get-AceSids $sub | Should -Not -Contain $script:Admins
        }

        It 'laesst Dateien mit -SkipFiles unveraendert, Ordner nicht' {
            $parent = New-IsolatedDir 'sub-nofiles'
            $sub = New-IsolatedDir 'sub-nofiles\protected'
            Add-Ace $sub $script:Everyone
            $file = Join-Path $sub 'data.mdf'
            'x' | Set-Content -LiteralPath $file
            Add-FileAce $file $script:Users
            [void](Invoke-sqmNtfsSetup -Directory $parent -Account 'S-1-5-32-544' -RemoveInsecureAccounts -SkipFiles -SkipBackup -Confirm:$false)
            Get-AceSids $sub | Should -Not -Contain $script:Everyone
            Get-FileSids $file | Should -Contain $script:Users
        }

        It 'aendert im WhatIf-Lauf unterhalb nichts' {
            $parent = New-IsolatedDir 'sub-whatif'
            $sub = New-IsolatedDir 'sub-whatif\protected'
            Add-Ace $sub $script:Everyone
            $r = Invoke-sqmNtfsSetup -Directory $parent -Account 'S-1-5-32-544' -RemoveInsecureAccounts -SkipBackup -WhatIf
            $r.Status | Should -Be 'WhatIfSkipped'
            Get-AceSids $sub | Should -Contain $script:Everyone
        }

        It 'durchsucht Unterordner, die auch als eigenes Verzeichnis angegeben sind, nur einmal' {
            $parent = New-IsolatedDir 'sub-dupe'
            $sub = New-IsolatedDir 'sub-dupe\protected'
            $r = Invoke-sqmNtfsSetup -Directory $parent, $sub -Account 'S-1-5-32-544' -SkipBackup -Confirm:$false
            $r.Status | Should -Be 'Granted'
            Get-AceSids $sub | Should -Contain $script:Admins
        }
    }

    Context 'ACL-Backup' {
        It 'schreibt vor dem Entfernen den Stand als SDDL' {
            $dir = New-IsolatedDir 'backup'
            Add-Ace $dir $script:Everyone
            $bk = Join-Path $script:Root 'bk'
            $r = Invoke-sqmNtfsSetup -Directory $dir -Account 'BUILTIN\Administrators' -RemoveInsecureAccounts -BackupPath $bk -Confirm:$false
            Test-Path -LiteralPath $r.BackupFile | Should -BeTrue
            (Get-Content -LiteralPath $r.BackupFile -Raw) | Should -Match 'Sddl'
        }
    }
}
