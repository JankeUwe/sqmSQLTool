<#
.SYNOPSIS
    Creates the role with read-only rights for a scan/inventory account of ServiceNow, Qualys or SCOM
    and optionally adds the service account to it.

.DESCRIPTION
    One function for three products. -Product selects what is granted, the rights come from
    Get-sqmDiscoveryDefinition, which is also what Test-sqmDiscoveryAccess verifies, so setup and
    check cannot drift apart.

    ServiceNow (role SNOWDISCO)
        Server role with VIEW ANY DEFINITION, VIEW ANY DATABASE and VIEW SERVER [PERFORMANCE] STATE
        (the queries of the "MSSql DB On Windows" pattern; without VIEW ANY DEFINITION sys.master_files
        and the AG catalog views return ZERO rows instead of an error).

    Qualys (role Qualis_Scan)
        Restricted/read-only scan account of the Qualys document "MS SQL Server 2005-2019": server role
        with ALTER TRACE, VIEW SERVER STATE, VIEW ANY DEFINITION; in master a database role with SELECT
        on the nine catalog views of step 3b (including sys.trace_events and sys.traces) and EXECUTE on
        sys.xp_loginconfig; in msdb EXECUTE on sp_enum_login_for_proxy and sp_enum_proxy_for_subsystem
        and SELECT on sysproxies and sysproxylogin.

    SCOM (role SCOM_HealthService)
        Low-privilege monitoring of the SQL Server management pack (Microsoft Learn, agent script):
        server role with VIEW ANY DATABASE, VIEW ANY DEFINITION, VIEW SERVER STATE; in master EXECUTE on
        xp_readerrorlog and xp_instance_regread and SELECT on sys.indexes, sys.tables and
        sys.dm_db_index_physical_stats; in msdb the job, schedule and log shipping tables, three
        procedures and membership of SQLAgentReaderRole; a user and a database role in every online,
        writable database (on an availability group only where the replica is primary).

    The role name is offered per product (SNOWDISCO, Qualis_Scan, SCOM_HealthService) and can be replaced by any
    name with -RoleName. The same name is used for the server role and for the database roles. If
    -RoleName is one of the three offered names and -Product is not given, the product follows from the
    name; for a free name without -Product the ServiceNow rights apply.

    Policy-Based Management: an enabled policy with evaluation mode "On change: prevent" makes the
    built-in server trigger syspolicy_server_trigger roll back CREATE LOGIN, ALTER SERVER ROLE and
    GRANT. The function checks this first (policy names are reported in BlockingPolicies). If such a
    policy is active it disables only that trigger for the duration of the change and enables it again
    in a finally block, even if the change fails. The policies themselves are not touched. Use
    -SkipPolicyHandling to leave PBM alone.

    Nothing else is granted: no sysadmin, no db_owner, no db_datareader, no write access.
    The WMI/DCOM side (the part a SQL role cannot cover) is set by Set-sqmDiscoveryWmiAccess.

    Role owners are neutral: the server role is owned by sa (resolved by SID 0x01, so a renamed sa works),
    the database roles by dbo. The account running the function is never made owner, and no login is
    created for it. A role left behind by an earlier run with another owner is corrected on the next run
    (RoleOwnerCorrected, PreviousRoleOwner, DatabaseRoleOwnersCorrected); a login that was created for
    that owner is reported in Warnings but not removed.

    Idempotent: running it again changes nothing that is already in place.

.PARAMETER SqlInstance
    One or more instances. Pipeline-capable. Default: current computer.

.PARAMETER LoginName
    The service account, e.g. "CORP\svc_servicenow". A missing Windows login is created, a missing
    SQL login is not (the function will not invent a password). A name without domain
    ("svc_servicenow" or "svc_servicenow@corp.local") is resolved as a Windows account on the
    computer running the function and created as DOMAIN\Name; if it does not resolve, the function
    stops and asks for DOMAIN\Name. Leading and trailing blanks are removed. Without this
    parameter only the roles and rights are created.

.PARAMETER Product
    ServiceNow, Qualys or SCOM. Default: derived from -RoleName, else ServiceNow.

.PARAMETER RoleName
    Name of the role. Offered: SNOWDISCO, Qualis_Scan, SCOM_HealthService; any other name is accepted.
    The offered names are configurable (Set-sqmConfig -DiscoveryRoleNameServiceNow / -DiscoveryRoleNameQualys /
    -DiscoveryRoleNameSCOM, stored in config.json). In the GUI the field is pre-filled with the name of the
    selected product and can be changed.
    Default: the name of the product. One role per service account is recommended.

.PARAMETER SqlCredential
    PSCredential for the DBA's own connection.

.PARAMETER SkipPolicyHandling
    Do not check or switch the Policy-Based Management trigger.

.PARAMETER SkipVerification
    After the changes the function runs Test-sqmDiscoveryAccess for the account (role, product and required level
    Full of this run, with -CheckWmi when the WMI step ran) and reports the outcome in VerifyStatus, VerifyLevel,
    VerifyFindings and Verification. A failed check turns the Status into Warnung, it does not undo anything.
    -SkipVerification turns the check off. Without -LoginName there is nothing to check.

.PARAMETER Wmi
    Auto (default), Apply or Skip. The WMI/DCOM side that a SQL role cannot cover (Root\CIMv2, the SQL Server
    ComputerManagement namespaces, Distributed COM Users) is set by Set-sqmDiscoveryWmiAccess -Mode Apply on the
    host of the instance. Auto means: for ServiceNow yes, for Qualys and SCOM no. Apply forces it for any product,
    Skip turns it off. Needs -LoginName and local administrator rights on the host. A failure there is reported in
    WmiStatus and Warnings and does not undo the SQL rights. On an availability group the step runs on every node
    (see -SingleNode).

.PARAMETER SingleNode
    AlwaysOn: by default a node or an availability group listener is expanded to ALL replicas of its group (via
    sys.availability_replicas; for a listener only the replicas of its group). Role, login, rights, the WMI/DCOM
    step and the verification then run on every replica, so the discovery keeps working after a failover. One
    result row per replica. -SingleNode restricts the run to exactly the instance given. Without HADR nothing
    changes. An unreachable replica is reported as an error row (use -ContinueOnError to go on with the others).

.PARAMETER WmiCredential
    PSCredential for the WMI/DCOM step on a remote host.

.PARAMETER ContinueOnError
    Continue with the next instance on error instead of throwing.

.PARAMETER EnableException
    Throw exceptions immediately.

.EXAMPLE
    Install-sqmDiscoveryRole -SqlInstance SQL01 -Product Qualys -LoginName "CORP\QUALYS_SCAN" -WhatIf

    Shows what would be created and granted for the Qualys scan account.

.EXAMPLE
    Install-sqmDiscoveryRole -SqlInstance SQL01 -RoleName SCOM_HealthService -LoginName "CORP\svc_scom_sql"

    The role name selects the SCOM rights.

.EXAMPLE
    Install-sqmDiscoveryRole -SqlInstance SQL01 -Product Qualys -RoleName Scan_Compliance -LoginName "CORP\QUALYS_SCAN"

    Qualys rights under a free role name.

.NOTES
    Requires: dbatools, Invoke-sqmLogging. Needs sysadmin.
    Needs SQL Server 2012 or newer (user-defined server roles).
    Output: one object per instance (Status OK / Warnung / Error / WhatIf).
#>
function Install-sqmDiscoveryRole
{
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, Position = 0)]
		[string[]]$SqlInstance = @($env:COMPUTERNAME),
		[Parameter(Mandatory = $false, Position = 1)]
		[string]$LoginName,
		[Parameter(Mandatory = $false)]
		[ValidateSet('ServiceNow', 'Qualys', 'SCOM')]
		[string]$Product,
		[Parameter(Mandatory = $false)]
		[ArgumentCompleter({ param ($cmd, $param, $word) $null = $cmd, $param; $c = Get-sqmConfig; 'ServiceNow', 'Qualys', 'SCOM' | ForEach-Object { $c["DiscoveryRoleName$_"] } | Where-Object { $_ -and $_ -like "$word*" } })]
		[ValidatePattern('^[^\[\]\x00-\x1f]+$')]
		[string]$RoleName,
		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,
		[Parameter(Mandatory = $false)]
		[switch]$SkipPolicyHandling,
		[Parameter(Mandatory = $false)]
		[switch]$SkipVerification,
		[Parameter(Mandatory = $false)]
		[ValidateSet('Auto', 'Apply', 'Skip')]
		[string]$Wmi = 'Auto',
		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$WmiCredential,
		[Parameter(Mandatory = $false)]
		[switch]$SingleNode,
		[Parameter(Mandatory = $false)]
		[switch]$ContinueOnError,
		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	begin
	{
		$functionName = $MyInvocation.MyCommand.Name

		if (-not $script:dbatoolsAvailable)
		{
			$errMsg = "dbatools-Modul nicht gefunden. Bitte installieren: Install-Module dbatools"
			Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
			throw $errMsg
		}

		# Leerzeichen am Rand (Copy and Paste) wuerden sonst als Teil des Namens behandelt
		if ($LoginName) { $LoginName = $LoginName.Trim() }
		if ($RoleName) { $RoleName = $RoleName.Trim() }

		# Produkt: ausdruecklich, sonst aus dem Rollennamen (einer der drei angebotenen), sonst ServiceNow
		if (-not $Product)
		{
			$byName = Get-sqmDiscoveryProductList | Where-Object { $_.RoleName -eq $RoleName } | Select-Object -First 1
			$Product = if ($byName) { $byName.Product } else { 'ServiceNow' }
		}
		if ([string]::IsNullOrWhiteSpace($RoleName)) { $RoleName = (Get-sqmDiscoveryDefinition -Product $Product).RoleName }

		function _Q ([string]$Value) { return '[' + ($Value -replace '\]', ']]') + ']' }
		function _S ([string]$Value) { return $Value -replace "'", "''" }

		$allResults = [System.Collections.Generic.List[PSCustomObject]]::new()
	}

	process
	{
		# AlwaysOn: ein Knoten oder der Listener steht fuer die ganze Gruppe. Login, Rolle, Rechte und WMI muessen
		# auf JEDEM Replikat vorhanden sein, sonst scheitert die Discovery nach einem Failover.
		$targetInstances = @(Resolve-sqmDiscoveryReplicaInstance -SqlInstance $SqlInstance -SqlCredential $SqlCredential -SingleNode:$SingleNode)
		if (($targetInstances -join ',') -ne (@($SqlInstance) -join ','))
		{
			Invoke-sqmLogging -Message "AlwaysOn erkannt, Einrichtung auf allen Replikaten: $($targetInstances -join ', ')" -FunctionName $functionName -Level "INFO"
		}

		foreach ($instance in $targetInstances)
		{
			if ([string]::IsNullOrWhiteSpace($instance)) { continue }
			$instance = $instance.Trim()

			$row = [PSCustomObject]@{
				SqlInstance         = $instance
				Product             = $Product
				RoleName            = $RoleName
				RoleCreated         = $false
				RoleOwnerCorrected  = $false
				PreviousRoleOwner   = ''
				DatabaseRoleOwnersCorrected = @()
				Granted             = @()
				DatabasesConfigured = @()
				LoginName           = $LoginName
				LoginCreated        = $false
				MemberAdded         = $false
				BlockingPolicies    = @()
				PolicyTriggerDisabled = $false
				WmiStatus           = 'NotRun'
				WmiMessage          = ''
				VerifyStatus        = 'NotRun'
				VerifyLevel         = ''
				VerifyFindings      = @()
				Verification        = $null
				Warnings            = @()
				Status              = 'Error'
				Message             = ''
			}

			$triggerDisabled = $false
			try
			{
				$ver = Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -As PSObject -EnableException `
					-Query "SELECT CAST(SERVERPROPERTY('ProductMajorVersion') AS int) AS MajorVersion"
				$major = [int]$ver.MajorVersion
				if ($major -lt 11) { throw "SQL Server $major wird nicht unterstuetzt (benutzerdefinierte Serverrollen ab SQL Server 2012)." }

				$def = Get-sqmDiscoveryDefinition -MajorVersion $major -Product $Product

				if (-not $PSCmdlet.ShouldProcess($instance, "Rolle '$RoleName' ($Product) mit $($def.ServerPermissions -join ', ') anlegen" + $(if ($LoginName) { " und '$LoginName' aufnehmen" } else { '' })))
				{
					$row.Status = 'WhatIf'
					$allResults.Add($row)
					continue
				}

				# Policy-Based Management vorab pruefen: eine aktive "On change: prevent"-Policy laesst den
				# Server-Trigger syspolicy_server_trigger CREATE LOGIN / ALTER SERVER ROLE / GRANT zurueckrollen.
				if (-not $SkipPolicyHandling)
				{
					$pbm = Get-sqmDiscoveryPolicyBlocker -SqlInstance $instance -SqlCredential $SqlCredential
					if ($pbm -and $pbm.Policies.Count -gt 0) { $row.BlockingPolicies = @($pbm.Policies) }
					if ($pbm -and $pbm.Blocking)
					{
						Invoke-sqmLogging -Message "[$instance] Aktive PBM-Policies 'On change: prevent': $($pbm.Policies -join ', '). Server-Trigger syspolicy_server_trigger wird fuer die Einrichtung deaktiviert." -FunctionName $functionName -Level "WARNING"
						Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -EnableException `
							-Query "DISABLE TRIGGER [syspolicy_server_trigger] ON ALL SERVER;"
						$triggerDisabled = $true
						$row.PolicyTriggerDisabled = $true
					}
				}

				# Konto ohne Domaene (svc_x oder svc_x@corp.local): dieselbe Suche wie Test-sqmDiscoveryAccess,
				# damit Einrichten und Pruefen den Namen gleich behandeln (zuerst der Server, dann dieser Rechner).
				if ($LoginName -and $LoginName -notmatch '\\')
				{
					$found = Find-sqmDiscoveryLogin -SqlInstance $instance -SqlCredential $SqlCredential -Name $LoginName
					if ($found.Source -eq 'Ambiguous')
					{
						throw "Der Name '$LoginName' ist nicht eindeutig (gefunden: $($found.Candidates -join ', ')). Konto als DOMAIN\Name angeben."
					}
					if ($found.Source -ne 'None') { $LoginName = $found.Name; $row.LoginName = $found.Name }
				}

				$warnings = [System.Collections.Generic.List[string]]::new()

				# Zustand lesen: was gibt es schon?
				$state = Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -As PSObject -EnableException -Query @"
SELECT
  RoleExists  = CASE WHEN EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'$(_S $RoleName)' AND type = 'R') THEN 1 ELSE 0 END,
  LoginExists = CASE WHEN EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'$(_S $LoginName)' AND type IN ('U','G','S')) THEN 1 ELSE 0 END,
  IsMember    = CASE WHEN EXISTS (SELECT 1 FROM sys.server_role_members m
                                  JOIN sys.server_principals r ON r.principal_id = m.role_principal_id
                                  JOIN sys.server_principals p ON p.principal_id = m.member_principal_id
                                  WHERE r.name = N'$(_S $RoleName)' AND p.name = N'$(_S $LoginName)') THEN 1 ELSE 0 END,
  SaName      = SUSER_SNAME(0x01),
  OwnerId     = (SELECT owning_principal_id FROM sys.server_principals WHERE name = N'$(_S $RoleName)' AND type = 'R'),
  OwnerName   = (SELECT SUSER_NAME(owning_principal_id) FROM sys.server_principals WHERE name = N'$(_S $RoleName)' AND type = 'R')
"@

				# Der Owner ist immer sa (ueber die SID 0x01 ermittelt, sa kann umbenannt sein). Ohne AUTHORIZATION
				# wuerde der Ausfuehrende Owner; fuer ein Windows-Konto, das nur ueber eine Gruppe zugreift,
				# legt SQL Server dabei stillschweigend ein eigenes Login an.
				$saName = [string]$state.SaName
				if ([string]::IsNullOrWhiteSpace($saName)) { throw "Could not determine the name of the sa account (SID 0x01)." }

				if ($state.RoleExists -ne 1)
				{
					Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -EnableException `
						-Query "CREATE SERVER ROLE $(_Q $RoleName) AUTHORIZATION $(_Q $saName);"
					$row.RoleCreated = $true
				}
				elseif ($state.OwnerId -and [int]$state.OwnerId -ne 1)
				{
					# Rolle aus einem frueheren Lauf mit falschem Owner: umsetzen, das Login nur melden
					Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -EnableException `
						-Query "ALTER AUTHORIZATION ON SERVER ROLE::$(_Q $RoleName) TO $(_Q $saName);"
					$row.RoleOwnerCorrected = $true
					$row.PreviousRoleOwner = [string]$state.OwnerName
					$ownerMsg = "Server role '$RoleName' was owned by '$($state.OwnerName)'; the owner is now '$saName'. The login '$($state.OwnerName)' was not removed. If an earlier run created it only because of this role, check its memberships, permissions, databases and jobs and drop it manually."
					$warnings.Add($ownerMsg)
					Invoke-sqmLogging -Message "[$instance] $ownerMsg" -FunctionName $functionName -Level "WARNING"
				}

				# GRANT ist idempotent und stellt auch ein spaeter entzogenes Recht wieder her.
				foreach ($perm in $def.ServerPermissions)
				{
					Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -EnableException `
						-Query "GRANT $perm TO $(_Q $RoleName);"
				}
				$row.Granted = @($def.ServerPermissions)

				if ($LoginName)
				{
					if ($state.LoginExists -ne 1)
					{
						if ($LoginName -match '\\')
						{
							Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -EnableException `
								-Query "CREATE LOGIN $(_Q $LoginName) FROM WINDOWS;"
							$row.LoginCreated = $true
							$state.LoginExists = 1
						}
						else
						{
							throw "Login '$LoginName' existiert nicht auf dem Server und liess sich auf diesem Rechner nicht als Windows-Konto aufloesen. Konto als DOMAIN\Name angeben. Ein SQL-Login wird nicht automatisch angelegt."
						}
					}
					if ($state.IsMember -ne 1 -or $row.LoginCreated)
					{
						Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -EnableException `
							-Query "IF NOT EXISTS (SELECT 1 FROM sys.server_role_members m JOIN sys.server_principals r ON r.principal_id = m.role_principal_id JOIN sys.server_principals p ON p.principal_id = m.member_principal_id WHERE r.name = N'$(_S $RoleName)' AND p.name = N'$(_S $LoginName)') ALTER SERVER ROLE $(_Q $RoleName) ADD MEMBER $(_Q $LoginName);"
						$row.MemberAdded = $true
					}
				}

				# Datenbankebene: Rolle, GRANTs, Benutzer und Mitgliedschaft je Datenbank
				$dbGrantMap = @{}
				foreach ($g in $def.DatabaseGrants) { $dbGrantMap[$g.Database] = @($g.Grants) }
				$targetDbs = [System.Collections.Generic.List[string]]::new()
				foreach ($g in $def.DatabaseGrants) { $targetDbs.Add($g.Database) }
				if ($def.DatabaseScope -eq 'Eligible')
				{
					$eligible = @(Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -As PSObject -EnableException -Query @"
SELECT DISTINCT db.name
FROM sys.databases db
LEFT JOIN sys.dm_hadr_availability_replica_states hadrstate ON db.replica_id = hadrstate.replica_id
WHERE db.database_id <> 2 AND db.user_access = 0 AND db.state = 0 AND db.is_read_only = 0
  AND (hadrstate.role = 1 OR hadrstate.role IS NULL)
"@)
					foreach ($e in $eligible) { if (-not $targetDbs.Contains([string]$e.name)) { $targetDbs.Add([string]$e.name) } }
				}

				$dbOwnerFixed = [System.Collections.Generic.List[string]]::new()
				foreach ($db in $targetDbs)
				{
					# Anlegen mit Owner dbo, eine vorhandene Rolle mit anderem Owner wird umgesetzt (1 = dbo)
					$dbOwner = Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database $db -As PSObject -EnableException -Query @"
DECLARE @owner int = (SELECT owning_principal_id FROM sys.database_principals WHERE name = N'$(_S $RoleName)' AND type = 'R');
IF @owner IS NULL
    CREATE ROLE $(_Q $RoleName) AUTHORIZATION [dbo];
ELSE IF @owner <> 1
BEGIN
    DECLARE @previous sysname = USER_NAME(@owner);
    ALTER AUTHORIZATION ON ROLE::$(_Q $RoleName) TO [dbo];
    SELECT PreviousOwner = @previous;
END
"@
					if ($dbOwner -and $dbOwner.PreviousOwner)
					{
						$dbOwnerFixed.Add($db)
						$ownerMsg = "[$db] Database role '$RoleName' was owned by '$($dbOwner.PreviousOwner)'; the owner is now 'dbo'."
						$warnings.Add($ownerMsg)
						Invoke-sqmLogging -Message "[$instance] $ownerMsg" -FunctionName $functionName -Level "WARNING"
					}

					if ($dbGrantMap.ContainsKey($db))
					{
						foreach ($grant in $dbGrantMap[$db])
						{
							try
							{
								Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database $db -EnableException `
									-Query "GRANT $grant TO $(_Q $RoleName);"
							}
							catch
							{
								# ein fehlendes Objekt (aeltere Version) darf die uebrigen Rechte nicht verhindern
								$warnings.Add("[$db] GRANT $grant : $($_.Exception.Message)")
								Invoke-sqmLogging -Message "[$instance] GRANT $grant in $db fehlgeschlagen: $($_.Exception.Message)" -FunctionName $functionName -Level "WARNING"
							}
						}
					}

					if ($db -eq 'msdb')
					{
						foreach ($fixedRole in $def.MsdbRoleMembership)
						{
							Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database msdb -EnableException `
								-Query "ALTER ROLE $(_Q $fixedRole) ADD MEMBER $(_Q $RoleName);"
						}
					}

					if ($LoginName)
					{
						# Hat der Login schon einen Benutzer (evtl. unter anderem Namen), wird dieser verwendet
						$existingUser = @(Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database $db -As PSObject -EnableException `
								-Query "SELECT name FROM sys.database_principals WHERE sid = SUSER_SID(N'$(_S $LoginName)') AND type IN ('U','G','S');")
						$userName = $LoginName
						if ($existingUser.Count -gt 0) { $userName = [string]$existingUser[0].name }
						else
						{
							Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database $db -EnableException `
								-Query "CREATE USER $(_Q $userName) FOR LOGIN $(_Q $LoginName);"
						}
						Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database $db -EnableException `
							-Query "ALTER ROLE $(_Q $RoleName) ADD MEMBER $(_Q $userName);"
					}
				}
				# WMI/DCOM-Seite: bei ServiceNow gleich mit (Standard), sonst nur mit -Wmi Apply. Ein Fehler hier
				# nimmt die schon gesetzten SQL-Rechte nicht zurueck, er erscheint als Warnung.
				$wmiRun = ($Wmi -eq 'Apply') -or ($Wmi -eq 'Auto' -and $Product -eq 'ServiceNow')
				if ($wmiRun)
				{
					if (-not $LoginName)
					{
						$row.WmiStatus = 'Skipped'
						$row.WmiMessage = 'Ohne -LoginName gibt es kein Konto fuer die WMI-Rechte.'
					}
					else
					{
						try
						{
							$wmiHost = Get-sqmDiscoveryHostName -SqlInstance $instance
							$wmiParams = @{ Account = $LoginName; ComputerName = $wmiHost; Mode = 'Apply'; Confirm = $false; EnableException = $true }
							if ($WmiCredential) { $wmiParams.Credential = $WmiCredential }
							$wmiResult = @(Set-sqmDiscoveryWmiAccess @wmiParams) | Select-Object -First 1
							$row.WmiStatus = [string]$wmiResult.Status
							$row.WmiMessage = [string]$wmiResult.Message
							if ($wmiResult.Status -ne 'OK') { $warnings.Add("WMI/DCOM auf '$wmiHost': $($wmiResult.Message)") }
						}
						catch
						{
							$row.WmiStatus = 'Error'
							$row.WmiMessage = $_.Exception.Message
							$warnings.Add("WMI/DCOM konnte nicht gesetzt werden: $($_.Exception.Message) (von Hand: Set-sqmDiscoveryWmiAccess -Account '$LoginName' -ComputerName <Host> -Mode Apply)")
							Invoke-sqmLogging -Message "[$instance] WMI/DCOM fehlgeschlagen: $($_.Exception.Message)" -FunctionName $functionName -Level "WARNING"
						}
					}
				}

				# Automatische Pruefung nach dem Setzen: dieselbe Funktion, die man von Hand aufrufen wuerde, mit der
				# Rolle und dem Produkt dieses Laufs und (wenn WMI gesetzt wurde) mit -CheckWmi. Ein Befund aendert nichts
				# an den gesetzten Rechten, er macht den Status zur Warnung.
				if (-not $SkipVerification -and $LoginName)
				{
					try
					{
						$verifyParams = @{
							SqlInstance = $instance; LoginName = $LoginName; ServerRole = $RoleName; Product = $Product
							RequiredLevel = 'Full'; NoOpen = $true; Confirm = $false; EnableException = $true; SingleNode = $true
						}
						if ($SqlCredential) { $verifyParams.SqlCredential = $SqlCredential }
						if ($wmiRun)
						{
							$verifyParams.CheckWmi = $true
							if ($WmiCredential) { $verifyParams.WmiCredential = $WmiCredential }
						}
						$verify = @(Test-sqmDiscoveryAccess @verifyParams) | Select-Object -First 1
						$row.Verification = $verify
						$row.VerifyStatus = [string]$verify.Status
						$row.VerifyLevel = [string]$verify.DiscoveryLevel
						$row.VerifyFindings = @($verify.Findings)
						if ($verify.Status -in @('Fehler', 'Error') -or -not $verify.MeetsRequirement)
						{
							$warnings.Add("Pruefung: Stufe '$($verify.DiscoveryLevel)', Status $($verify.Status): $(@($verify.Findings) -join ' | ')")
						}
					}
					catch
					{
						$row.VerifyStatus = 'Error'
						$warnings.Add("Die automatische Pruefung konnte nicht laufen: $($_.Exception.Message)")
						Invoke-sqmLogging -Message "[$instance] Pruefung fehlgeschlagen: $($_.Exception.Message)" -FunctionName $functionName -Level "WARNING"
					}
				}

				$row.DatabasesConfigured = @($targetDbs)
				$row.DatabaseRoleOwnersCorrected = @($dbOwnerFixed)
				$row.Warnings = @($warnings)

				$row.Status = if ($warnings.Count -gt 0) { 'Warnung' } else { 'OK' }
				$row.Message = "Rolle '$RoleName' ($Product) bereit (SQL Server $major)." + $(if ($warnings.Count -gt 0) { " $($warnings.Count) warning(s), see Warnings." } else { '' })
				Invoke-sqmLogging -Message "[$instance] $($row.Message) Neu: Rolle=$($row.RoleCreated), Login=$($row.LoginCreated), Mitglied=$($row.MemberAdded), Datenbanken=$($targetDbs.Count)." -FunctionName $functionName -Level "INFO"
			}
			catch
			{
				$errMsg = "[$instance] Einrichtung fehlgeschlagen: $($_.Exception.Message)"
				Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
				$row.Status  = 'Error'
				$row.Message = $_.Exception.Message

				if ($EnableException) { throw }
				if (-not $ContinueOnError) { $allResults.Add($row); throw $_ }
			}
			finally
			{
				# Der PBM-Trigger wird in jedem Fall wieder eingeschaltet, auch nach einem Fehler.
				if ($triggerDisabled)
				{
					try
					{
						Invoke-DbaQuery -SqlInstance $instance -SqlCredential $SqlCredential -Database master -EnableException `
							-Query "ENABLE TRIGGER [syspolicy_server_trigger] ON ALL SERVER;"
						Invoke-sqmLogging -Message "[$instance] syspolicy_server_trigger wieder aktiviert." -FunctionName $functionName -Level "INFO"
					}
					catch
					{
						$restoreMsg = "[$instance] syspolicy_server_trigger konnte NICHT wieder aktiviert werden: $($_.Exception.Message). Von Hand: ENABLE TRIGGER [syspolicy_server_trigger] ON ALL SERVER;"
						Invoke-sqmLogging -Message $restoreMsg -FunctionName $functionName -Level "ERROR"
						Write-Warning $restoreMsg
					}
				}
			}

			$allResults.Add($row)
		}
	}

	end
	{
		Invoke-sqmLogging -Message "$functionName abgeschlossen. $($allResults.Count) Instanz(en)." -FunctionName $functionName -Level "INFO"
		return $allResults
	}
}
