<#
.SYNOPSIS
Grants the SQL Server service accounts NTFS permissions on the instance's data, log, TempDB
and backup directories (with an ACL backup beforehand).

Also available under the alias Set-sqmSqlDirectoryPermissions.

.DESCRIPTION
Reproduces the manual "set NTFS permissions after install" step in an auditable way:

  1. Determines the SQL Server service accounts (Engine + Agent) for the instance via
     Get-DbaService (or uses -Account when supplied).
  2. Determines the relevant directories automatically: the instance default Data/Log/Backup
     paths (Get-DbaDefaultPath) plus every directory that currently holds a database file
     (sys.master_files, which covers Data, Log and TempDB) - or uses -Directory when supplied.
  3. Writes a backup of the current ACLs (SDDL per directory) to a timestamped JSON file under
     -BackupPath, unless -SkipBackup is set. This allows manual rollback.
  4. Grants each service account the requested rights (FullControl by default, inherited to
     sub-folders and files) on each directory.
  5. Optional hardening (only when requested, otherwise nothing is removed):
       -IncludeStandardAccounts  also grants Administrators, SYSTEM and the NT SERVICE accounts
                                 of the instance (MSSQLSERVER / SQLSERVERAGENT, or MSSQL$NAME /
                                 SQLAgent$NAME for a named instance).
       -RemoveInsecureAccounts   removes Everyone, BUILTIN\Users and CREATOR OWNER from the
                                 directories.
       -RemoveAccount            removes any further accounts or SIDs.
     Accounts are matched by SID, independent of the OS language. If a matching entry is only
     inherited from the parent folder, inheritance on that directory is switched off (the
     inherited entries are kept as explicit ones first) and the entry is removed afterwards.
     -IncludeSysadminGroups    also grants the Windows groups that are members of the sysadmin role.
     Removal runs after the grants.
  6. Below each directory (unless -SkipSubtree): folders and files with broken inheritance get the
     granted accounts explicitly, and explicit entries of the accounts to be removed are removed. A directory is left untouched if the result would leave no
     Allow entry with Modify/FullControl for Administrators, SYSTEM or a granted account
     (lock-out protection). Drive roots are never switched to non-inheriting.

Filesystem changes are applied locally, so this is intended to run on the SQL Server itself
(as the SQL Setup tool does). Every change honours -WhatIf / -Confirm.

If SqlInstance is not specified, the current computer name ($env:COMPUTERNAME) is used.

.PARAMETER SqlInstance
The target SQL Server instance (e.g. "localhost", "SQL01\INSTANCE"). Default: current computer name.

.PARAMETER SqlCredential
Alternative credentials (PSCredential) for the SQL connection. Default: Windows authentication.

.PARAMETER Account
One or more accounts to grant permissions to. Default: auto-discovered SQL Engine/Agent service accounts.

.PARAMETER Directory
One or more directories to set permissions on. Default: auto-discovered Data/Log/TempDB/Backup directories.

.PARAMETER Permission
NTFS rights to grant: 'FullControl' (default) or 'Modify'.

.PARAMETER BackupPath
Directory for the ACL backup file. Default: the configured OutputPath (Get-sqmConfig).

.PARAMETER SkipBackup
Skip writing the ACL backup file. Not recommended.

.PARAMETER IncludeStandardAccounts
Additionally grant BUILTIN\Administrators, NT AUTHORITY\SYSTEM and the NT SERVICE accounts of the
instance (NT SERVICE\MSSQLSERVER and NT SERVICE\SQLSERVERAGENT for the default instance,
NT SERVICE\MSSQL$NAME and NT SERVICE\SQLAgent$NAME for a named one). Accounts that do not resolve on
this machine are skipped with a warning.

.PARAMETER IncludeSysadminGroups
Default: $true (use -IncludeSysadminGroups:$false to switch it off). Additionally grants the Windows groups that are members of the instance's sysadmin role, i.e. the
sysadmin groups given at installation (SQLSYSADMINACCOUNTS) and any added later. Read from
sys.server_principals / sys.server_role_members; disabled logins, NT SERVICE\*, NT AUTHORITY\* and
BUILTIN\* are left out (the standard accounts are covered by -IncludeStandardAccounts). Windows users
and SQL logins are not included. Groups that do not resolve on this machine are skipped with a warning.
The connection login needs VIEW ANY DEFINITION or sysadmin to see the role members. If the lookup fails
(no connection, no permission) a warning is logged and the run continues without these groups.

.PARAMETER SkipSubtree
Do not look below the directories. By default everything below each directory is examined as well:
folders and files with broken inheritance (protected DACL) receive the granted accounts explicitly,
and explicit entries of the accounts to be removed are removed there too. Reparse points
(junctions, symbolic links, mount points), "System Volume Information" and "$RECYCLE.BIN" are not
entered. The same lock-out protection applies per item.

.PARAMETER SkipFiles
Look at sub-folders only and skip the individual files below the directories. Saves time on
directories with very many files (for example backup folders); files with their own entries for the
accounts to be removed then stay as they are.

.PARAMETER RemoveInsecureAccounts
Remove Everyone (S-1-1-0), BUILTIN\Users (S-1-5-32-545) and CREATOR OWNER (S-1-3-0) from the
directories. Inherited entries are converted to explicit ones first, then removed (see DESCRIPTION).
Only entries on the directory itself are changed; files and folders below that carry their own
explicit entries are not touched.

.PARAMETER RemoveAccount
Further accounts or SIDs whose entries are removed from the directories, with the same rules as
-RemoveInsecureAccounts. An account that is also being granted is never removed.

.PARAMETER FailOnIncompleteCoverage
When auto-discovering directories (-Directory not supplied), abort with Status 'IncompleteCoverage'
if the connection account cannot see files for one or more databases via sys.master_files (typically
a missing CONNECT/db_datareader permission on that database). Without this switch, the gap is only
logged as a WARNING and listed in the returned object's InaccessibleDatabases property, and the run
proceeds with whatever directories it did find.

.PARAMETER EnableException
Propagate exceptions immediately instead of logging them as warnings and returning a status object.

.EXAMPLE
Invoke-sqmNtfsSetup -SqlInstance "SQL01"
Auto-discovers the service accounts and SQL directories and grants FullControl.

.EXAMPLE
Invoke-sqmNtfsSetup -SqlInstance "SQL01\INST01" -Permission Modify -WhatIf
Shows which accounts would get Modify on which directories, without changing anything.

.EXAMPLE
Invoke-sqmNtfsSetup -Directory 'E:\MSSQL\DATA','F:\MSSQL\LOG' -Account 'NT SERVICE\MSSQLSERVER'
Sets permissions only on the given directories for the given account.

.EXAMPLE
Invoke-sqmNtfsSetup -SqlInstance "SQL01" -IncludeStandardAccounts -RemoveInsecureAccounts -WhatIf
Shows what would be changed on all SQL directories: Administrators, SYSTEM, the NT SERVICE accounts
and the service accounts get FullControl, Everyone, Users and CREATOR OWNER are removed.

.EXAMPLE
Invoke-sqmNtfsSetup -SqlInstance "SQL01" -IncludeStandardAccounts -RemoveInsecureAccounts -RemoveAccount 'DOMAIN\Old-Group'
Same as above, additionally removes one more group.

.NOTES
Requires the dbatools module and the Invoke-sqmLogging function. Run on the SQL Server host.
Default for SqlInstance: $env:COMPUTERNAME (applies to all future versions).
#>

function Invoke-sqmNtfsSetup
{
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false, Position = 0)]
		[string]$SqlInstance,
		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,
		[Parameter(Mandatory = $false)]
		[string[]]$Account,
		[Parameter(Mandatory = $false)]
		[string[]]$Directory,
		[Parameter(Mandatory = $false)]
		[ValidateSet('FullControl', 'Modify')]
		[string]$Permission = 'FullControl',
		[Parameter(Mandatory = $false)]
		[string]$BackupPath,
		[Parameter(Mandatory = $false)]
		[switch]$SkipBackup,
		[Parameter(Mandatory = $false)]
		[switch]$IncludeStandardAccounts,
		[Parameter(Mandatory = $false)]
		[bool]$IncludeSysadminGroups = $true,
		[Parameter(Mandatory = $false)]
		[switch]$SkipSubtree,
		[Parameter(Mandatory = $false)]
		[switch]$SkipFiles,
		[Parameter(Mandatory = $false)]
		[switch]$RemoveInsecureAccounts,
		[Parameter(Mandatory = $false)]
		[string[]]$RemoveAccount,
		[Parameter(Mandatory = $false)]
		[switch]$FailOnIncompleteCoverage,
		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	begin
	{
		$functionName = $MyInvocation.MyCommand.Name

		if (-not $PSBoundParameters.ContainsKey('SqlInstance') -or [string]::IsNullOrWhiteSpace($SqlInstance))
		{
			$SqlInstance = $env:COMPUTERNAME
			Write-Verbose "Keine SqlInstance angegeben. Verwende Standard: $SqlInstance"
		}

		if (-not (Get-Module -ListAvailable -Name dbatools))
		{
			$errMsg = "dbatools-Modul nicht gefunden. Bitte installieren Sie es mit: Install-Module dbatools"
			Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
			throw $errMsg
		}

		if ([string]::IsNullOrWhiteSpace($BackupPath))
		{
			$BackupPath = Get-sqmConfig -Key 'OutputPath'
			if ([string]::IsNullOrWhiteSpace($BackupPath)) { $BackupPath = Get-sqmConfig -Key 'LogPath' }
		}

		$connParams = @{ SqlInstance = $SqlInstance }
		if ($SqlCredential) { $connParams['SqlCredential'] = $SqlCredential }

		# --- Hilfsfunktionen -------------------------------------------------------------
		# Name oder SID-String zu SecurityIdentifier. Englische Namen der Standardkonten werden auch auf
		# deutschem/anderssprachigem Windows erkannt (dort heisst "BUILTIN\Administrators" "VORDEFINIERT\Administratoren").
		function _ToSid
		{
			param ([string]$Name)
			if ([string]::IsNullOrWhiteSpace($Name)) { return $null }
			if ($Name -match '^S-1-\d+(-\d+)+$') { return [System.Security.Principal.SecurityIdentifier]$Name }
			try { return ([System.Security.Principal.NTAccount]$Name).Translate([System.Security.Principal.SecurityIdentifier]) }
			catch { Write-Verbose "'$Name' nicht direkt aufloesbar: $($_.Exception.Message)" }
			$wellKnown = @{
				'everyone'                = 'S-1-1-0'
				'creator owner'           = 'S-1-3-0'
				'nt authority\system'     = 'S-1-5-18'
				'nt authority\authenticated users' = 'S-1-5-11'
				'builtin\administrators'  = 'S-1-5-32-544'
				'builtin\users'           = 'S-1-5-32-545'
			}
			$known = $wellKnown[$Name.Trim().ToLower()]
			if ($known) { return [System.Security.Principal.SecurityIdentifier]$known }
			return $null
		}

		# Nur den DACL-Teil lesen/schreiben: Get-Acl/Set-Acl fassen Owner/Gruppe mit an und brauchen dafuer
		# unter Umstaenden SeSecurityPrivilege (nicht erhoehte Sitzung). 5.1: Instanzmethode, .NET Core: Extension.
		function _GetDirAcl
		{
			param ([string]$Path, [bool]$IsFile = $false)
			$ext = 'System.IO.FileSystemAclExtensions' -as [type]
			$sections = [System.Security.AccessControl.AccessControlSections]::Access
			if ($IsFile)
			{
				$fi = [System.IO.FileInfo]::new($Path)
				if ($ext) { return $ext::GetAccessControl($fi, $sections) }
				return $fi.GetAccessControl($sections)
			}
			$di = [System.IO.DirectoryInfo]::new($Path)
			if ($ext) { return $ext::GetAccessControl($di, $sections) }
			return $di.GetAccessControl($sections)
		}
		function _SetDirAcl
		{
			param ([string]$Path, $Acl, [bool]$IsFile = $false)
			$ext = 'System.IO.FileSystemAclExtensions' -as [type]
			if ($IsFile)
			{
				$fi = [System.IO.FileInfo]::new($Path)
				if ($ext) { $ext::SetAccessControl($fi, $Acl) } else { $fi.SetAccessControl($Acl) }
				return
			}
			$di = [System.IO.DirectoryInfo]::new($Path)
			if ($ext) { $ext::SetAccessControl($di, $Acl) } else { $di.SetAccessControl($Acl) }
		}

		# Ordner und Dateien unterhalb von $Root durchsehen und nur aufsammeln, was etwas braucht:
		#  - Grant:  unterbrochene Vererbung (protected DACL) ohne ausreichenden Allow-Eintrag fuer ein vergebenes Konto
		#  - Remove: explizite Eintraege der zu entfernenden Konten (geerbte verschwinden mit der Aenderung am Elternordner)
		# Eigener Stapel statt Get-ChildItem -Recurse: Reparse Points werden nicht betreten, Systemordner uebersprungen,
		# ein unlesbarer Ordner bricht die Suche nicht ab.
		function _ScanSubtree
		{
			param ([string]$Root, [string[]]$GrantSids, [string[]]$RemoveSids, [int64]$NeedRights, [bool]$WithFiles, $Visited)
			$sidKind = [System.Security.Principal.SecurityIdentifier]
			$work = New-Object System.Collections.Generic.List[object]
			$unreadable = New-Object System.Collections.Generic.List[string]
			$scanned = 0
			$reparse = 0
			$skipNames = @('System Volume Information', '$RECYCLE.BIN')
			$stack = New-Object 'System.Collections.Generic.Stack[System.IO.DirectoryInfo]'
			$stack.Push([System.IO.DirectoryInfo]::new($Root))
			while ($stack.Count -gt 0)
			{
				$cur = $stack.Pop()
				[void]$Visited.Add($cur.FullName.TrimEnd('\'))
				$entries = New-Object System.Collections.Generic.List[object]
				try { foreach ($d in $cur.GetDirectories()) { $entries.Add([PSCustomObject]@{ Info = $d; IsFile = $false }) } }
				catch { $unreadable.Add($cur.FullName); continue }
				if ($WithFiles)
				{
					try { foreach ($f in $cur.GetFiles()) { $entries.Add([PSCustomObject]@{ Info = $f; IsFile = $true }) } }
					catch { $unreadable.Add($cur.FullName) }
				}
				foreach ($e in $entries)
				{
					$info = $e.Info
					if ($skipNames -contains $info.Name) { continue }
					if ($info.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { $reparse++; continue }
					$scanned++
					if (-not $e.IsFile) { $stack.Push($info) }
					try { $acl = _GetDirAcl -Path $info.FullName -IsFile $e.IsFile }
					catch { $unreadable.Add($info.FullName); continue }
					$rules = @($acl.GetAccessRules($true, $true, $sidKind))
					$hits = @($rules | Where-Object { -not $_.IsInherited -and ($RemoveSids -contains $_.IdentityReference.Value) } |
						ForEach-Object { $_.IdentityReference.Value } | Select-Object -Unique)
					$missing = @()
					if ($acl.AreAccessRulesProtected)
					{
						foreach ($gs in $GrantSids)
						{
							$covered = $false
							foreach ($r in $rules)
							{
								if ($r.AccessControlType -ne 'Allow' -or $r.IdentityReference.Value -ne $gs) { continue }
								if ($r.PropagationFlags -band [System.Security.AccessControl.PropagationFlags]::InheritOnly) { continue }
								$raw = [int64]$r.FileSystemRights -band 0xFFFFFFFFL
								if (($raw -band 0x10000000L) -or (($raw -band $NeedRights) -eq $NeedRights)) { $covered = $true; break }
							}
							if (-not $covered) { $missing += $gs }
						}
					}
					if ($hits.Count -gt 0 -or $missing.Count -gt 0)
					{
						$work.Add([PSCustomObject]@{ Path = $info.FullName; IsFile = $e.IsFile; Remove = $hits; Grant = $missing })
					}
				}
			}
			[PSCustomObject]@{ Work = $work; Unreadable = $unreadable; Reparse = $reparse; Scanned = $scanned }
		}

		Invoke-sqmLogging -Message "Starte $functionName auf Instanz: $SqlInstance (Permission: $Permission)" -FunctionName $functionName -Level "INFO"
	}

	process
	{
		$result = [PSCustomObject]@{
			SqlInstance = $SqlInstance
			Accounts    = @()
			Directories = @()
			Permission  = $Permission
			BackupFile  = $null
			Granted     = @()
			Removed     = @()
			SubtreeScanned = 0
			SubtreeGranted = 0
			SubtreeRemoved = 0
			RemovedAccounts = @()
			InaccessibleDatabases = @()
			Status      = 'Unknown'
			Message     = $null
		}

		try
		{
			# --- 1. Dienstkonten ermitteln ---------------------------------------------
			if ($Account)
			{
				$accounts = @($Account)
			}
			else
			{
				$computer = ($SqlInstance -split '\\')[0]
				if ($computer -in @('.', 'localhost', '(local)')) { $computer = $env:COMPUTERNAME }
				$instName = if ($SqlInstance -match '\\') { ($SqlInstance -split '\\')[1] } else { 'MSSQLSERVER' }

				$services = Get-DbaService -ComputerName $computer -Type Engine, Agent -ErrorAction Stop
				$accounts = @($services | Where-Object { $_.InstanceName -eq $instName } |
					Select-Object -ExpandProperty StartName -Unique)
				if (-not $accounts)
				{
					$accounts = @($services | Select-Object -ExpandProperty StartName -Unique)
				}
			}
			$accounts = @($accounts | Where-Object { $_ })

			if ($IncludeStandardAccounts)
			{
				$instShort = if ($SqlInstance -match '\\') { ($SqlInstance -split '\\')[1] } else { 'MSSQLSERVER' }
				$engineSvc = if ($instShort -ieq 'MSSQLSERVER') { 'MSSQLSERVER' } else { 'MSSQL$' + $instShort.ToUpper() }
				$agentSvc = if ($instShort -ieq 'MSSQLSERVER') { 'SQLSERVERAGENT' } else { 'SQLAgent$' + $instShort.ToUpper() }
				$standard = @()
				foreach ($stdSid in @('S-1-5-32-544', 'S-1-5-18'))
				{
					try { $standard += ([System.Security.Principal.SecurityIdentifier]$stdSid).Translate([System.Security.Principal.NTAccount]).Value }
					catch { Invoke-sqmLogging -Message "Standardkonto $stdSid nicht aufloesbar: $($_.Exception.Message)" -FunctionName $functionName -Level "WARNING" }
				}
				foreach ($svcName in @($engineSvc, $agentSvc))
				{
					$svcAccount = "NT SERVICE\$svcName"
					try
					{
						if (-not (_ToSid $svcAccount)) { throw 'nicht aufloesbar' }
						$standard += $svcAccount
					}
					catch { Invoke-sqmLogging -Message "Dienstkonto '$svcAccount' existiert auf diesem Rechner nicht und wird uebersprungen." -FunctionName $functionName -Level "WARNING" }
				}
				$accounts = @($accounts) + $standard
			}

			if ($IncludeSysadminGroups)
			{
				$sysadminQuery = @"
SELECT sp.name
FROM sys.server_role_members AS rm
JOIN sys.server_principals AS r ON r.principal_id = rm.role_principal_id AND r.name = N'sysadmin'
JOIN sys.server_principals AS sp ON sp.principal_id = rm.member_principal_id
WHERE sp.type = 'G' AND sp.is_disabled = 0
  AND sp.name NOT LIKE N'NT SERVICE\%' AND sp.name NOT LIKE N'NT AUTHORITY\%' AND sp.name NOT LIKE N'BUILTIN\%'
"@
				$sysadminGroups = @()
				try { $sysadminGroups = @(Invoke-DbaQuery @connParams -Database master -Query $sysadminQuery -EnableException | ForEach-Object { $_.name }) }
				catch { Invoke-sqmLogging -Message "sysadmin-Gruppen konnten nicht gelesen werden: $($_.Exception.Message). Weiter ohne diese Gruppen." -FunctionName $functionName -Level "WARNING" }
				if (-not $sysadminGroups)
				{
					Invoke-sqmLogging -Message "Keine Windows-Gruppe in der sysadmin-Rolle gefunden (oder fehlende Berechtigung, die Rollenmitglieder zu sehen)." -FunctionName $functionName -Level "WARNING"
				}
				foreach ($grp in $sysadminGroups)
				{
					if (_ToSid $grp)
					{
						$accounts = @($accounts) + $grp
						Invoke-sqmLogging -Message "sysadmin-Gruppe '$grp' wird berechtigt." -FunctionName $functionName -Level "INFO"
					}
					else
					{
						Invoke-sqmLogging -Message "sysadmin-Gruppe '$grp' laesst sich auf diesem Rechner nicht aufloesen und wird uebersprungen." -FunctionName $functionName -Level "WARNING"
					}
				}
			}

			# Doppelte Konten (gleiche SID, z. B. Dienstkonto = NT SERVICE\MSSQLSERVER) nur einmal vergeben
			$seenSids = @{}
			$uniqueAccounts = @()
			foreach ($acctName in $accounts)
			{
				$key = "$acctName".ToLower()
				$keySid = _ToSid $acctName
					if ($keySid) { $key = $keySid.Value }
				if (-not $seenSids.ContainsKey($key)) { $seenSids[$key] = $true; $uniqueAccounts += $acctName }
			}
			$accounts = @($uniqueAccounts)

			if (-not $accounts)
			{
				$errMsg = "Keine SQL-Dienstkonten gefunden fuer '$SqlInstance'. Bitte -Account angeben."
				Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
				$result.Status = 'NoAccounts'; $result.Message = $errMsg
				if ($EnableException) { throw $errMsg }
				return $result
			}
			$result.Accounts = $accounts
			Invoke-sqmLogging -Message "Dienstkonten: $($accounts -join ', ')" -FunctionName $functionName -Level "INFO"

			# --- 2. Verzeichnisse ermitteln --------------------------------------------
			if ($Directory)
			{
				$dirs = @($Directory)
			}
			else
			{
				$dirs = @()
				try
				{
					$dp = Get-DbaDefaultPath @connParams -ErrorAction Stop -EnableException
					$dirs += @($dp.Data, $dp.Log, $dp.Backup)
				}
				catch { Write-Verbose "Get-DbaDefaultPath fehlgeschlagen: $($_.Exception.Message)" }

				$files = Invoke-DbaQuery @connParams -Database master `
					-Query "SELECT DISTINCT database_id, physical_name FROM sys.master_files" -ErrorAction Stop
				$dirs += @($files | ForEach-Object { Split-Path $_.physical_name -Parent })

				# Vollstaendigkeits-Check: sys.master_files zeigt einem nicht-sysadmin Login nur
				# Datenbanken, auf die es Zugriff hat. Fehlt eine DB hier (obwohl Get-DbaDatabase
				# sie kennt), wurde ihr Verzeichnis stillschweigend NICHT erkannt - genau das Muster,
				# das den ZVEB-Vorfall (fehlende Berechtigung -> Get-DbaDbFile leer) ausgeloest hat.
				$visibleDbIds = @($files | Select-Object -ExpandProperty database_id -Unique)
				$allDbs = Get-DbaDatabase @connParams -ErrorAction SilentlyContinue
				$missingDbs = @($allDbs | Where-Object { $_.ID -notin $visibleDbIds })
				if ($missingDbs)
				{
					$missingNames = ($missingDbs | Select-Object -ExpandProperty Name) -join ', '
					$warnMsg = "sys.master_files lieferte keine Dateien fuer: $missingNames (fehlende Berechtigung des verwendeten Logins auf diese Datenbank(en)?). Deren Verzeichnisse wurden NICHT automatisch erkannt."
					Invoke-sqmLogging -Message $warnMsg -FunctionName $functionName -Level "WARNING"
					$result.InaccessibleDatabases = @($missingDbs | Select-Object -ExpandProperty Name)

					if ($FailOnIncompleteCoverage)
					{
						$result.Status = 'IncompleteCoverage'; $result.Message = $warnMsg
						if ($EnableException) { throw $warnMsg }
						return $result
					}
				}
			}
			# normalisieren, deduplizieren, nur existierende Verzeichnisse
			$dirs = @($dirs | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') } |
				Select-Object -Unique | Where-Object { Test-Path -LiteralPath $_ -PathType Container })
			if (-not $dirs)
			{
				$errMsg = "Keine gueltigen Verzeichnisse gefunden fuer '$SqlInstance'. Bitte -Directory angeben."
				Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
				$result.Status = 'NoDirectories'; $result.Message = $errMsg
				if ($EnableException) { throw $errMsg }
				return $result
			}
			$result.Directories = $dirs
			Invoke-sqmLogging -Message "Verzeichnisse: $($dirs -join ', ')" -FunctionName $functionName -Level "INFO"

			# --- 3. ACL-Backup ----------------------------------------------------------
			if (-not $SkipBackup)
			{
				try
				{
					if (-not (Test-Path -LiteralPath $BackupPath -PathType Container))
					{
						New-Item -ItemType Directory -Path $BackupPath -Force -ErrorAction Stop | Out-Null
					}
					$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
					$safeInst = ($SqlInstance -replace '[\\\/:]', '_')
					$backupFile = Join-Path $BackupPath "NtfsAclBackup_${safeInst}_$stamp.json"
					$snapshot = foreach ($d in $dirs) { [PSCustomObject]@{ Path = $d; Sddl = (Get-Acl -LiteralPath $d).Sddl } }
					$snapshot | ConvertTo-Json -Depth 3 | Out-File -FilePath $backupFile -Encoding UTF8 -ErrorAction Stop
					$result.BackupFile = $backupFile
					Invoke-sqmLogging -Message "ACL-Backup geschrieben: $backupFile" -FunctionName $functionName -Level "INFO"
				}
				catch
				{
					$errMsg = "ACL-Backup fehlgeschlagen: $($_.Exception.Message). Abbruch (keine Berechtigungen geaendert)."
					Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
					$result.Status = 'BackupFailed'; $result.Message = $errMsg
					if ($EnableException) { throw $errMsg }
					return $result
				}
			}

			# --- 4. Berechtigungen vergeben --------------------------------------------
			$rights = [System.Security.AccessControl.FileSystemRights]$Permission
			$inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
			$prop = [System.Security.AccessControl.PropagationFlags]::None
			$granted = @()
			$removed = @()
			$failed = @()

			foreach ($dir in $dirs)
			{
				foreach ($acct in $accounts)
				{
					$action = "Grant $Permission to '$acct'"
					if ($PSCmdlet.ShouldProcess($dir, $action))
					{
						try
						{
							$acctSid = _ToSid $acct
							if (-not $acctSid) { throw "Konto '$acct' laesst sich nicht aufloesen" }
							$rule = [System.Security.AccessControl.FileSystemAccessRule]::new($acctSid, $rights, $inherit, $prop, 'Allow')
							$acl = _GetDirAcl -Path $dir
							$acl.AddAccessRule($rule)
							_SetDirAcl -Path $dir -Acl $acl
							$granted += "$acct -> $dir"
							Invoke-sqmLogging -Message "$Permission fuer '$acct' auf '$dir' vergeben." -FunctionName $functionName -Level "INFO"
						}
						catch
						{
							$failed += "$acct -> $dir : $($_.Exception.Message)"
							Invoke-sqmLogging -Message "Fehler bei '$acct' auf '$dir': $($_.Exception.Message)" -FunctionName $functionName -Level "ERROR"
						}
					}
					else
					{
						Invoke-sqmLogging -Message "WhatIf: $Permission fuer '$acct' auf '$dir' wuerde vergeben." -FunctionName $functionName -Level "VERBOSE"
					}
				}
			}

			# --- 5. Unerwuenschte Konten entfernen (nur auf Anforderung) ----------------
			# Abgleich ueber SID (sprachunabhaengig). Laeuft nach dem Vergeben, damit der
			# Aussperrschutz die gerade vergebenen Rechte sieht.
			$sidType = [System.Security.Principal.SecurityIdentifier]
			$removeSids = [ordered]@{}
			if ($RemoveInsecureAccounts)
			{
				foreach ($insecureSid in @('S-1-1-0', 'S-1-5-32-545', 'S-1-3-0')) { $removeSids[$insecureSid] = $null }
			}
			foreach ($ra in @($RemoveAccount | Where-Object { $_ }))
			{
				try
				{
					$raSid = _ToSid $ra
					if (-not $raSid) { throw 'nicht aufloesbar' }
					$removeSids[$raSid.Value] = $null
				}
				catch
				{
					Invoke-sqmLogging -Message "Zu entfernendes Konto '$ra' nicht aufloesbar: $($_.Exception.Message). Als SID angeben (S-1-5-...)." -FunctionName $functionName -Level "WARNING"
				}
			}

			# Anzeigenamen und Schutz: ein Konto, das gerade vergeben wird, wird nie entfernt
			$grantSids = @()
			foreach ($acctName in $accounts)
			{
				$gSid = _ToSid $acctName
				if ($gSid) { $grantSids += $gSid.Value }
			}
			foreach ($conflict in @($removeSids.Keys | Where-Object { $grantSids -contains $_ }))
			{
				Invoke-sqmLogging -Message "Konto $conflict soll vergeben und entfernt werden: wird nicht entfernt." -FunctionName $functionName -Level "WARNING"
				$removeSids.Remove($conflict)
			}
			$removeNames = @{}
			foreach ($rsid in $removeSids.Keys)
			{
				$removeNames[$rsid] = $rsid
				try { $removeNames[$rsid] = ([System.Security.Principal.SecurityIdentifier]$rsid).Translate([System.Security.Principal.NTAccount]).Value } catch { Write-Verbose "Name von $rsid nicht aufloesbar" }
			}
			$guardSids = @($grantSids) + @('S-1-5-32-544', 'S-1-5-18')
			$modifyMask = [int64][System.Security.AccessControl.FileSystemRights]::Modify

			foreach ($dir in $(if ($removeSids.Count -gt 0) { $dirs } else { @() }))
			{
				try
				{
					$acl = _GetDirAcl -Path $dir
					$hits = @($acl.GetAccessRules($true, $true, $sidType) | Where-Object { $removeSids.Contains($_.IdentityReference.Value) })
					if (-not $hits) { continue }
					$hitNames = @($hits | ForEach-Object { $removeNames[$_.IdentityReference.Value] } | Select-Object -Unique)
					$hasInherited = @($hits | Where-Object { $_.IsInherited }).Count -gt 0
					if ($hasInherited -and $dir -match '^[A-Za-z]:$')
					{
						$failed += "Entfernen auf '$dir' nicht moeglich (Laufwerkswurzel mit geerbtem Eintrag fuer $($hitNames -join ', '))"
						continue
					}

					# Aussperrschutz: bleibt nach dem Entfernen ein Allow-Eintrag mit Modify/FullControl fuer
					# Administrators, SYSTEM oder ein vergebenes Konto uebrig? (Pruefung vor der ersten Aenderung)
					$keepsAccess = $false
					foreach ($rule in @($acl.GetAccessRules($true, $true, $sidType) | Where-Object { -not $removeSids.Contains($_.IdentityReference.Value) }))
					{
						if ($rule.AccessControlType -ne 'Allow') { continue }
						if ($guardSids -notcontains $rule.IdentityReference.Value) { continue }
						if ($rule.PropagationFlags -band [System.Security.AccessControl.PropagationFlags]::InheritOnly) { continue }
						$raw = [int64]$rule.FileSystemRights -band 0xFFFFFFFFL
						if (($raw -band 0x10000000L) -or (($raw -band $modifyMask) -eq $modifyMask)) { $keepsAccess = $true; break }
					}
					# Im WhatIf-Lauf sind die Rechte noch nicht vergeben; der Schutz wird dann angenommen erfuellt
					if (-not $keepsAccess -and -not $WhatIfPreference)
					{
						$failed += "Entfernen auf '$dir' uebersprungen: danach haette weder Administrators, SYSTEM noch ein vergebenes Konto Modify/FullControl (Aussperrschutz)"
						Invoke-sqmLogging -Message "Entfernen auf '$dir' uebersprungen (Aussperrschutz)." -FunctionName $functionName -Level "ERROR"
						continue
					}

					$how = if ($hasInherited) { ', Vererbung wird abgeschaltet' } else { '' }
					if ($PSCmdlet.ShouldProcess($dir, "Remove $($hitNames -join ', ')$how"))
					{
						if ($hasInherited)
						{
							# Erst Vererbung abschalten und die geerbten Eintraege als explizite behalten, speichern,
							# neu lesen - erst dann sind sie entfernbar (PurgeAccessRules loescht nur explizite).
							$acl.SetAccessRuleProtection($true, $true)
							_SetDirAcl -Path $dir -Acl $acl
							$acl = _GetDirAcl -Path $dir
						}
						foreach ($rsid in $removeSids.Keys) { $acl.PurgeAccessRules([System.Security.Principal.SecurityIdentifier]$rsid) }
						_SetDirAcl -Path $dir -Acl $acl
						$stillThere = @((_GetDirAcl -Path $dir).GetAccessRules($true, $true, $sidType) |
							Where-Object { $removeSids.Contains($_.IdentityReference.Value) })
						if ($stillThere)
						{
							$failed += "Entfernen auf '$dir' wirkungslos, noch vorhanden: " + (($stillThere | ForEach-Object { $removeNames[$_.IdentityReference.Value] } | Select-Object -Unique) -join ', ')
						}
						else
						{
							$removed += "$($hitNames -join ', ') <- $dir"
							Invoke-sqmLogging -Message "Entfernt von '$dir': $($hitNames -join ', ')$how." -FunctionName $functionName -Level "INFO"
						}
					}
					else
					{
						Invoke-sqmLogging -Message "WhatIf: $($hitNames -join ', ') wuerde(n) von '$dir' entfernt$how." -FunctionName $functionName -Level "VERBOSE"
					}
				}
				catch
				{
					$failed += "Entfernen auf '$dir' : $($_.Exception.Message)"
					Invoke-sqmLogging -Message "Fehler beim Entfernen auf '$dir': $($_.Exception.Message)" -FunctionName $functionName -Level "ERROR"
				}
			}
			$result.RemovedAccounts = @($removeNames.Values)
			$result.Removed = $removed

			# --- 6. Unterhalb der Verzeichnisse: Vererbungsbrueche nachziehen, explizite Eintraege bereinigen ---
			$subScanned = 0
			$subGranted = 0
			$subRemoved = 0
			if (-not $SkipSubtree)
			{
				$visited = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
				$needRights = [int64]$rights
				foreach ($root in @($dirs | Sort-Object { $_.Length }))
				{
					if ($visited.Contains($root.TrimEnd('\'))) { continue }
					Invoke-sqmLogging -Message "Durchsuche '$root' nach Ordnern/Dateien mit unterbrochener Vererbung oder Eintraegen zum Entfernen." -FunctionName $functionName -Level "INFO"
					$scan = _ScanSubtree -Root $root -GrantSids @($grantSids) -RemoveSids @($removeSids.Keys) -NeedRights $needRights -WithFiles (-not $SkipFiles) -Visited $visited
					$subScanned += $scan.Scanned
					if ($scan.Reparse) { Invoke-sqmLogging -Message "  $($scan.Reparse) Reparse Point(s) (Junction/Symlink/Mountpoint) nicht betreten." -FunctionName $functionName -Level "INFO" }
					if ($scan.Unreadable.Count -gt 0)
					{
						$failed += "Unterhalb '$root': $($scan.Unreadable.Count) Element(e) nicht lesbar, z. B. '$($scan.Unreadable[0])'"
						foreach ($u in $scan.Unreadable) { Invoke-sqmLogging -Message "  nicht lesbar: $u" -FunctionName $functionName -Level "WARNING" }
					}
					if ($scan.Work.Count -eq 0) { continue }
					$nGrant = @($scan.Work | Where-Object { $_.Grant.Count -gt 0 }).Count
					$nRemove = @($scan.Work | Where-Object { $_.Remove.Count -gt 0 }).Count
					if (-not $PSCmdlet.ShouldProcess($root, "Unterhalb: $nGrant Element(e) mit unterbrochener Vererbung berechtigen, bei $nRemove Element(en) Eintraege entfernen"))
					{
						continue
					}
					foreach ($item in $scan.Work)
					{
						try
						{
							$acl = _GetDirAcl -Path $item.Path -IsFile $item.IsFile
							$itemInherit = if ($item.IsFile) { [System.Security.AccessControl.InheritanceFlags]::None } else { $inherit }
							foreach ($gs in $item.Grant)
							{
								$acl.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new([System.Security.Principal.SecurityIdentifier]$gs, $rights, $itemInherit, $prop, 'Allow'))
							}
							if ($item.Remove.Count -gt 0)
							{
								# Aussperrschutz: nur noetig, wenn nicht gleichzeitig ein Konto vergeben wird
								$itemKeeps = $item.Grant.Count -gt 0
								if (-not $itemKeeps)
								{
									foreach ($rule in @($acl.GetAccessRules($true, $true, $sidType) | Where-Object { $item.Remove -notcontains $_.IdentityReference.Value }))
									{
										if ($rule.AccessControlType -ne 'Allow') { continue }
										if ($guardSids -notcontains $rule.IdentityReference.Value) { continue }
										if ($rule.PropagationFlags -band [System.Security.AccessControl.PropagationFlags]::InheritOnly) { continue }
										$raw = [int64]$rule.FileSystemRights -band 0xFFFFFFFFL
										if (($raw -band 0x10000000L) -or (($raw -band $modifyMask) -eq $modifyMask)) { $itemKeeps = $true; break }
									}
								}
								if (-not $itemKeeps)
								{
									$failed += "Entfernen auf '$($item.Path)' uebersprungen (Aussperrschutz)"
									Invoke-sqmLogging -Message "Entfernen auf '$($item.Path)' uebersprungen (Aussperrschutz)." -FunctionName $functionName -Level "ERROR"
									continue
								}
								foreach ($rsid in $item.Remove) { $acl.PurgeAccessRules([System.Security.Principal.SecurityIdentifier]$rsid) }
							}
							_SetDirAcl -Path $item.Path -Acl $acl -IsFile $item.IsFile

							$after = @((_GetDirAcl -Path $item.Path -IsFile $item.IsFile).GetAccessRules($true, $true, $sidType))
							$leftover = @($after | Where-Object { $item.Remove -contains $_.IdentityReference.Value })
							$notGranted = @($item.Grant | Where-Object { $gsid = $_; -not @($after | Where-Object { $_.IdentityReference.Value -eq $gsid -and $_.AccessControlType -eq 'Allow' }) })
							if ($leftover.Count -gt 0 -or $notGranted.Count -gt 0)
							{
								$failed += "Unterhalb: Aenderung auf '$($item.Path)' nicht nachweisbar (Eintraege noch vorhanden oder Recht fehlt)"
								continue
							}
							if ($item.Grant.Count -gt 0) { $subGranted++ }
							if ($item.Remove.Count -gt 0) { $subRemoved++ }
							Invoke-sqmLogging -Message "Unterhalb angepasst: '$($item.Path)' (vergeben: $($item.Grant.Count), entfernt: $($item.Remove.Count))." -FunctionName $functionName -Level "INFO"
						}
						catch
						{
							$failed += "Unterhalb '$($item.Path)': $($_.Exception.Message)"
							Invoke-sqmLogging -Message "Fehler unterhalb auf '$($item.Path)': $($_.Exception.Message)" -FunctionName $functionName -Level "ERROR"
						}
					}
				}
			}
			$result.SubtreeScanned = $subScanned
			$result.SubtreeGranted = $subGranted
			$result.SubtreeRemoved = $subRemoved

			$result.Granted = $granted

			if ($failed.Count -gt 0)
			{
				$result.Status = if ($granted.Count -gt 0 -or $removed.Count -gt 0 -or $subGranted -gt 0 -or $subRemoved -gt 0) { 'PartialFailure' } else { 'Failed' }
				$result.Message = "Fehler bei $($failed.Count) Zuweisung(en): " + ($failed -join ' | ')
				if ($EnableException) { throw $result.Message }
			}
			elseif ($granted.Count -gt 0 -or $removed.Count -gt 0 -or $subGranted -gt 0 -or $subRemoved -gt 0)
			{
				$result.Status = 'Granted'
				$result.Message = "$($granted.Count) Berechtigung(en) erfolgreich vergeben."
				if ($removed.Count -gt 0) { $result.Message += " $($removed.Count) Eintrag/Eintraege entfernt." }
				if ($subGranted -gt 0 -or $subRemoved -gt 0) { $result.Message += " Unterhalb: $subGranted Element(e) berechtigt, bei $subRemoved Element(en) Eintraege entfernt ($subScanned durchsucht)." }
			}
			else
			{
				$result.Status = 'WhatIfSkipped'
				$result.Message = "WhatIf: $($accounts.Count) Konto(en) wuerden $Permission auf $($dirs.Count) Verzeichnis(se) erhalten."
			}
		}
		catch
		{
			$errMsg = "Fehler in $functionName`: $($_.Exception.Message)"
			Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
			$result.Status = 'Failed'
			$result.Message = $errMsg
			if ($EnableException) { throw }
		}

		return $result
	}

	end
	{
		Invoke-sqmLogging -Message "$functionName abgeschlossen." -FunctionName $functionName -Level "INFO"
	}
}

# Discoverability-Alias: der Funktionsname "Invoke-sqmNtfsSetup" verrät nicht, dass die
# Funktion SQL-Engine-/Agent-Dienstkonten-Berechtigungen auf den SQL-Verzeichnissen setzt.
# Muss zusaetzlich in AliasesToExport (sqmSQLTool.psd1) stehen, sonst wird sie nicht exportiert.
Set-Alias -Name Set-sqmSqlDirectoryPermissions -Value Invoke-sqmNtfsSetup
