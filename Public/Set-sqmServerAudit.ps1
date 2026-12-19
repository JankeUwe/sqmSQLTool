<#
.SYNOPSIS
    Creates or changes a SQL Server Audit: file target, server audit specification and,
    optionally, object auditing for sensitive tables.

.DESCRIPTION
    One call sets up what otherwise takes CREATE SERVER AUDIT, CREATE SERVER AUDIT
    SPECIFICATION and CREATE DATABASE AUDIT SPECIFICATION:

      - a Server Audit writing .sqlaudit files (default directory: the instance's error log
        directory, which the service account can always write to)
      - a Server Audit Specification with the action groups of the selected -Category values.
        AUDIT_CHANGE_GROUP is always included, so changes to the audit are recorded.
      - with -Database and -ObjectName: a Database Audit Specification recording
        -DataAction on these objects by everybody (BY public)

    Calling it again on an existing audit changes only what you pass. Parameters you leave out
    keep their current value. -Category, if passed, replaces the set of server action groups.
    -ObjectName adds objects, it never removes any.

    A server audit has to be OFF while it is changed. Events in that short window are not
    recorded. If nothing needs to change, the audit is not touched.

    -ExcludeLoginNoise removes only the SUCCESSFUL LOGINS of the named accounts. Their failed
    logins, table access and permission changes are still recorded.

    Availability Groups: run it on every replica with the same -AuditGuid (the result of the
    first call contains it). Database objects are added on the primary only; the database
    audit specification travels with the database.

.PARAMETER SqlInstance
    SQL Server instance(s). Pipeline-capable. Default: current computer name.

.PARAMETER SqlCredential
    Optional PSCredential for the connection.

.PARAMETER AuditName
    Name of the server audit. Default: sqm_Audit.

.PARAMETER Category
    Server events to record: FailedLogins, SuccessfulLogins, Principals, RoleMembers,
    Permissions, DatabaseChanges, SchemaChanges, ServerState, BackupRestore.
    Default for a new audit: all of them.

.PARAMETER AuditPath
    Directory for the audit files, as seen by the SQL Server service. It must exist.

.PARAMETER MaxSizeMB
    Maximum size of one audit file. Default: 100.

.PARAMETER MaxRolloverFiles
    Number of files kept before the oldest is deleted. Default: 50. Retention is a size, not
    a time.

.PARAMETER OnFailure
    Continue (default), FailOperation or Shutdown. Shutdown stops the instance if the audit
    cannot be written.

.PARAMETER QueueDelayMs
    Delay before events are written. Default: 1000. 0 writes synchronously.

.PARAMETER ExcludeLoginNoise
    Login names (application or monitoring accounts) whose successful logins are not recorded.
    Pass an empty array to remove the filter. Replaces the filter of the audit.

.PARAMETER Database
    Database that contains -ObjectName.

.PARAMETER ObjectName
    Tables or views to audit, e.g. 'dbo.Salary'.

.PARAMETER DataAction
    Actions recorded on -ObjectName. Default: SELECT, INSERT, UPDATE, DELETE.

.PARAMETER AuditGuid
    AUDIT_GUID for a new audit. Needed on further AG replicas.

.PARAMETER Disable
    Switch the server audit off. Nothing is dropped. The stop itself is recorded.

.PARAMETER Remove
    Drop the audit and the server and database specifications that belong to it. The audit
    files stay on disk.

.PARAMETER ContinueOnError
    Continue with the next instance on error.

.PARAMETER EnableException
    Throw exceptions immediately.

.OUTPUTS
    PSCustomObject: SqlInstance, AuditName, AuditGuid, Action, AuditPath, ServerGroups,
    ObjectsAdded, Status, Message

.EXAMPLE
    Set-sqmServerAudit -SqlInstance "SQL01"

    Audit with all categories, files in the error log directory.

.EXAMPLE
    Set-sqmServerAudit -SqlInstance "SQL01" -AuditPath "D:\SQLAudit" -Database HR -ObjectName dbo.Salary

    Additionally record every access to dbo.Salary.

.EXAMPLE
    Set-sqmServerAudit -SqlInstance "SQL01" -ExcludeLoginNoise "app_svc", "DOMAIN\monitoring"

    Stop recording the successful logins of two noisy accounts.

.EXAMPLE
    $a = Set-sqmServerAudit -SqlInstance "NODE1"
    Set-sqmServerAudit -SqlInstance "NODE2" -AuditGuid $a.AuditGuid

.NOTES
    Requires: dbatools. Permissions: ALTER ANY SERVER AUDIT; ALTER ANY DATABASE AUDIT for
    -ObjectName. Reading: Get-sqmServerAuditLog.
#>
function Set-sqmServerAudit
{
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium', DefaultParameterSetName = 'Configure')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false, ValueFromPipeline = $true, Position = 0)]
		[string[]]$SqlInstance = @($env:COMPUTERNAME),
		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,
		[Parameter(Mandatory = $false)]
		[ValidateNotNullOrEmpty()]
		[string]$AuditName = 'sqm_Audit',
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[ValidateSet('FailedLogins', 'SuccessfulLogins', 'Principals', 'RoleMembers', 'Permissions', 'DatabaseChanges', 'SchemaChanges', 'ServerState', 'BackupRestore')]
		[string[]]$Category,
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[string]$AuditPath,
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[ValidateRange(2, 1048576)]
		[int]$MaxSizeMB = 100,
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[ValidateRange(1, 2147483647)]
		[int]$MaxRolloverFiles = 50,
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[ValidateSet('Continue', 'FailOperation', 'Shutdown')]
		[string]$OnFailure = 'Continue',
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[ValidateRange(0, 2147483647)]
		[int]$QueueDelayMs = 1000,
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[AllowEmptyCollection()]
		[string[]]$ExcludeLoginNoise,
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[string]$Database,
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[string[]]$ObjectName,
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[ValidateSet('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'EXECUTE')]
		[string[]]$DataAction = @('SELECT', 'INSERT', 'UPDATE', 'DELETE'),
		[Parameter(Mandatory = $false, ParameterSetName = 'Configure')]
		[guid]$AuditGuid,
		[Parameter(Mandatory = $true, ParameterSetName = 'Disable')]
		[switch]$Disable,
		[Parameter(Mandatory = $true, ParameterSetName = 'Remove')]
		[switch]$Remove,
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
			$msg = "dbatools-Modul nicht gefunden. Bitte installieren: Install-Module dbatools"
			Invoke-sqmLogging -Message $msg -FunctionName $functionName -Level "ERROR"
			throw $msg
		}

		$hasDatabase = -not [string]::IsNullOrWhiteSpace($Database)
		$hasObjects = @($ObjectName | Where-Object { $_ }).Count -gt 0
		if ($hasDatabase -ne $hasObjects)
		{
			throw "-Database und -ObjectName gehoeren zusammen: beide angeben oder keines."
		}

		$groupMap = @{
			FailedLogins     = @('FAILED_LOGIN_GROUP')
			SuccessfulLogins = @('SUCCESSFUL_LOGIN_GROUP')
			Principals       = @('SERVER_PRINCIPAL_CHANGE_GROUP', 'DATABASE_PRINCIPAL_CHANGE_GROUP')
			RoleMembers      = @('SERVER_ROLE_MEMBER_CHANGE_GROUP', 'DATABASE_ROLE_MEMBER_CHANGE_GROUP')
			Permissions      = @('SERVER_PERMISSION_CHANGE_GROUP', 'SERVER_OBJECT_PERMISSION_CHANGE_GROUP', 'DATABASE_PERMISSION_CHANGE_GROUP', 'SCHEMA_OBJECT_PERMISSION_CHANGE_GROUP')
			DatabaseChanges  = @('DATABASE_CHANGE_GROUP')
			SchemaChanges    = @('SCHEMA_OBJECT_CHANGE_GROUP')
			ServerState      = @('SERVER_STATE_CHANGE_GROUP')
			BackupRestore    = @('BACKUP_RESTORE_GROUP')
		}
		$onFailureSql = @{ Continue = 'CONTINUE'; FailOperation = 'FAIL_OPERATION'; Shutdown = 'SHUTDOWN' }

		# 'LGIS' als Zahl: ein Audit-Praedikat lehnt die Zeichenkette mit Fehler 25713 ab
		$loginSucceededId = 1397311308

		$selected = if ($Category) { $Category } else { @($groupMap.Keys) }
		$wantedGroups = @(@($selected | ForEach-Object { $groupMap[$_] }) + 'AUDIT_CHANGE_GROUP' | Sort-Object -Unique)

		$quoteName = { param ($n) '[' + ([string]$n).Replace(']', ']]') + ']' }
		$quoteText = { param ($t) "N'" + ([string]$t).Replace("'", "''") + "'" }
	}

	process
	{
		foreach ($instance in $SqlInstance)
		{
			try
			{
				$conn = @{ SqlInstance = $instance }
				if ($SqlCredential) { $conn['SqlCredential'] = $SqlCredential }
				$auditQ = & $quoteName $AuditName
				$auditLit = & $quoteText $AuditName
				$changes = [System.Collections.Generic.List[string]]::new()
				$objectsAdded = [System.Collections.Generic.List[string]]::new()

				$audit = Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -Query @"
SELECT a.audit_guid, a.is_state_enabled, a.on_failure_desc, a.queue_delay, a.type_desc,
       CASE WHEN a.predicate IS NULL THEN 0 ELSE 1 END AS has_filter,
       f.log_file_path, f.max_file_size, f.max_rollover_files, s.name AS spec_name, s.is_state_enabled AS spec_enabled
FROM sys.server_audits AS a
LEFT JOIN sys.server_file_audits AS f ON f.audit_id = a.audit_id
LEFT JOIN sys.server_audit_specifications AS s ON s.audit_guid = a.audit_guid
WHERE a.name = $auditLit;
"@

				# ---------------------------------------------------------------- Disable / Remove
				if ($Disable -or $Remove)
				{
					if (-not $audit)
					{
						$msg = "Audit '$AuditName' existiert nicht."
						Invoke-sqmLogging -Message "[$instance] $msg" -FunctionName $functionName -Level "WARNING"
						[PSCustomObject]@{ SqlInstance = $instance; AuditName = $AuditName; AuditGuid = $null; Action = 'None'; AuditPath = $null; ServerGroups = @(); ObjectsAdded = @(); Status = 'NotFound'; Message = $msg }
						continue
					}

					$verb = if ($Remove) { 'Audit samt Spezifikationen loeschen' } else { 'Audit ausschalten' }
					$action = 'WhatIfSkipped'
					if ($PSCmdlet.ShouldProcess($instance, "$verb '$AuditName'"))
					{
						if ($Remove)
						{
							$dbs = @(Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -Query "SELECT name FROM sys.databases WHERE state = 0 AND DATABASEPROPERTYEX(name, 'Updateability') = 'READ_WRITE';")
							foreach ($db in $dbs)
							{
								try
								{
									$dbSpec = Invoke-DbaQuery @conn -Database $db.name -As PSObject -EnableException -Query "SELECT name FROM sys.database_audit_specifications WHERE audit_guid = '$($audit.audit_guid)';"
									if ($dbSpec)
									{
										$specQ = & $quoteName $dbSpec.name
										Invoke-DbaQuery @conn -Database $db.name -EnableException -Query "ALTER DATABASE AUDIT SPECIFICATION $specQ WITH (STATE = OFF); DROP DATABASE AUDIT SPECIFICATION $specQ;"
									}
								}
								catch
								{
									Invoke-sqmLogging -Message "[$instance] Datenbankspezifikation in '$($db.name)' nicht entfernt: $($_.Exception.Message)" -FunctionName $functionName -Level "WARNING"
								}
							}
							if ($audit.spec_name -isnot [DBNull] -and $audit.spec_name)
							{
								$specQ = & $quoteName $audit.spec_name
								Invoke-DbaQuery @conn -Database master -EnableException -Query "ALTER SERVER AUDIT SPECIFICATION $specQ WITH (STATE = OFF); DROP SERVER AUDIT SPECIFICATION $specQ;"
							}
							Invoke-DbaQuery @conn -Database master -EnableException -Query "ALTER SERVER AUDIT $auditQ WITH (STATE = OFF); DROP SERVER AUDIT $auditQ;"
							$action = 'Removed'
						}
						else
						{
							Invoke-DbaQuery @conn -Database master -EnableException -Query "ALTER SERVER AUDIT $auditQ WITH (STATE = OFF);"
							$action = 'Disabled'
						}
						Invoke-sqmLogging -Message "[$instance] Audit '$AuditName': $action" -FunctionName $functionName -Level "WARNING"
					}
					[PSCustomObject]@{ SqlInstance = $instance; AuditName = $AuditName; AuditGuid = [guid]$audit.audit_guid; Action = $action; AuditPath = [string]$audit.log_file_path; ServerGroups = @(); ObjectsAdded = @(); Status = $action; Message = "${verb}: $AuditName" }
					continue
				}

				# ---------------------------------------------------------------- Objekte pruefen, bevor etwas geaendert wird
				$objects = @()
				$dbSpecName = $null
				$dbSpecEnabled = $false
				$existingActions = @()
				if ($hasObjects)
				{
					$dbState = Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -Query "SELECT CAST(DATABASEPROPERTYEX(name, 'Updateability') AS nvarchar(20)) AS upd FROM sys.databases WHERE name = $(& $quoteText $Database);"
					if (-not $dbState) { throw "Datenbank '$Database' existiert nicht." }
					if ($dbState.upd -ne 'READ_WRITE')
					{
						Invoke-sqmLogging -Message "[$instance] '$Database' ist nicht beschreibbar (AG-Secondary?) - Objekte werden auf dem Primary eingerichtet." -FunctionName $functionName -Level "WARNING"
					}
					else
					{
						$objects = @(foreach ($name in $ObjectName)
							{
								$o = Invoke-DbaQuery @conn -Database $Database -As PSObject -EnableException -Query "SELECT o.object_id, QUOTENAME(SCHEMA_NAME(o.schema_id)) + N'.' + QUOTENAME(o.name) AS full_name FROM sys.objects AS o WHERE o.object_id = OBJECT_ID($(& $quoteText $name));"
								if (-not $o) { throw "Objekt '$name' existiert nicht in '$Database'." }
								$o
							})
					}
				}

				# ---------------------------------------------------------------- Server Audit
				$filterSql = $null
				$removeFilter = $false
				if ($PSBoundParameters.ContainsKey('ExcludeLoginNoise'))
				{
					$names = @($ExcludeLoginNoise | Where-Object { $_ })
					if ($names.Count -gt 0)
					{
						$or = ($names | ForEach-Object { "server_principal_name = $(& $quoteText $_)" }) -join ' OR '
						$filterSql = "WHERE NOT (($or) AND action_id = $loginSucceededId)"
					}
					else { $removeFilter = $true }
				}

				$isNew = -not $audit
				$action = 'Unchanged'

				if ($isNew)
				{
					$path = $AuditPath
					if (-not $path)
					{
						$row = Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -Query "SELECT CAST(SERVERPROPERTY('ErrorLogFileName') AS nvarchar(260)) AS f;"
						$cut = $row.f.LastIndexOfAny([char[]]'\/')
						$path = $row.f.Substring(0, $cut + 1)
					}
					$guidClause = if ($PSBoundParameters.ContainsKey('AuditGuid')) { ", AUDIT_GUID = '$AuditGuid'" } else { '' }
					$sql = "CREATE SERVER AUDIT $auditQ TO FILE (FILEPATH = $(& $quoteText $path), MAXSIZE = $MaxSizeMB MB, MAX_ROLLOVER_FILES = $MaxRolloverFiles, RESERVE_DISK_SPACE = OFF) WITH (QUEUE_DELAY = $QueueDelayMs, ON_FAILURE = $($onFailureSql[$OnFailure])$guidClause) $filterSql;"
					if ($PSCmdlet.ShouldProcess($instance, "Lege Server Audit '$AuditName' an (Dateien in $path, $($wantedGroups.Count) Action Groups)"))
					{
						Invoke-DbaQuery @conn -Database master -EnableException -Query $sql
						$specQ = & $quoteName "${AuditName}_Server_Spec"
						$adds = ($wantedGroups | ForEach-Object { "ADD ($_)" }) -join ', '
						Invoke-DbaQuery @conn -Database master -EnableException -Query "CREATE SERVER AUDIT SPECIFICATION $specQ FOR SERVER AUDIT $auditQ $adds WITH (STATE = ON);"
						Invoke-DbaQuery @conn -Database master -EnableException -Query "ALTER SERVER AUDIT $auditQ WITH (STATE = ON);"
						$action = 'Created'
					}
					else { $action = 'WhatIfSkipped' }
				}
				else
				{
					if ($PSBoundParameters.ContainsKey('AuditGuid') -and [guid]$audit.audit_guid -ne $AuditGuid)
					{
						throw "Audit '$AuditName' existiert mit anderer AUDIT_GUID ($($audit.audit_guid)). Zum Angleichen mit -Remove loeschen und neu anlegen."
					}
					if ($audit.type_desc -ne 'FILE') { throw "Audit '$AuditName' schreibt nach $($audit.type_desc), diese Funktion aendert nur Datei-Audits." }

					$toFile = @()
					if ($PSBoundParameters.ContainsKey('AuditPath') -and $AuditPath.TrimEnd('\', '/') -ne ([string]$audit.log_file_path).TrimEnd('\', '/')) { $toFile += "FILEPATH = $(& $quoteText $AuditPath)" }
					if ($PSBoundParameters.ContainsKey('MaxSizeMB') -and $MaxSizeMB -ne [long]$audit.max_file_size) { $toFile += "MAXSIZE = $MaxSizeMB MB" }
					if ($PSBoundParameters.ContainsKey('MaxRolloverFiles') -and $MaxRolloverFiles -ne [long]$audit.max_rollover_files) { $toFile += "MAX_ROLLOVER_FILES = $MaxRolloverFiles" }
					$with = @()
					if ($PSBoundParameters.ContainsKey('OnFailure') -and $onFailureSql[$OnFailure] -ne ([string]$audit.on_failure_desc -replace ' ', '_' -replace '_SERVER_INSTANCE', '')) { $with += "ON_FAILURE = $($onFailureSql[$OnFailure])" }
					if ($PSBoundParameters.ContainsKey('QueueDelayMs') -and $QueueDelayMs -ne [int]$audit.queue_delay) { $with += "QUEUE_DELAY = $QueueDelayMs" }

					$auditSql = @()
					if ($toFile.Count -gt 0 -or $with.Count -gt 0)
					{
						$clause = "ALTER SERVER AUDIT $auditQ"
						if ($toFile.Count -gt 0) { $clause += " TO FILE ($($toFile -join ', '))" }
						if ($with.Count -gt 0) { $clause += " WITH ($($with -join ', '))" }
						$auditSql += "$clause;"
						$changes.Add('Audit-Einstellungen')
					}
					if ($filterSql) { $auditSql += "ALTER SERVER AUDIT $auditQ $filterSql;"; $changes.Add('Filter') }
					if ($removeFilter -and [int]$audit.has_filter -eq 1) { $auditSql += "ALTER SERVER AUDIT $auditQ REMOVE WHERE;"; $changes.Add('Filter entfernt') }

					$specName = if ($audit.spec_name -is [DBNull]) { $null } else { [string]$audit.spec_name }
					$specSql = $null
					if (-not $specName)
					{
						$specName = "${AuditName}_Server_Spec"
						$adds = ($wantedGroups | ForEach-Object { "ADD ($_)" }) -join ', '
						$specSql = "CREATE SERVER AUDIT SPECIFICATION $(& $quoteName $specName) FOR SERVER AUDIT $auditQ $adds;"
						$changes.Add('Serverspezifikation')
					}
					elseif ($Category)
					{
						$current = @(Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -Query "SELECT d.audit_action_name FROM sys.server_audit_specification_details AS d JOIN sys.server_audit_specifications AS s ON s.server_specification_id = d.server_specification_id WHERE s.name = $(& $quoteText $specName);" | ForEach-Object { $_.audit_action_name })
						$parts = @($wantedGroups | Where-Object { $current -notcontains $_ } | ForEach-Object { "ADD ($_)" })
						$parts += @($current | Where-Object { $wantedGroups -notcontains $_ } | ForEach-Object { "DROP ($_)" })
						if ($parts.Count -gt 0)
						{
							$specSql = "ALTER SERVER AUDIT SPECIFICATION $(& $quoteName $specName) $($parts -join ', ');"
							$changes.Add('Action Groups')
						}
					}
					$specOff = ($audit.spec_name -isnot [DBNull]) -and -not [bool]$audit.spec_enabled
					$auditOff = -not [bool]$audit.is_state_enabled
					if ($specOff -or $auditOff) { $changes.Add('eingeschaltet') }

					if ($changes.Count -gt 0)
					{
						if ($PSCmdlet.ShouldProcess($instance, "Aendere Audit '$AuditName' ($($changes -join ', ')) - Audit ist dabei kurz aus"))
						{
							$specQ = & $quoteName $specName
							try
							{
								if ($auditSql.Count -gt 0) { Invoke-DbaQuery @conn -Database master -EnableException -Query "ALTER SERVER AUDIT $auditQ WITH (STATE = OFF);" }
								foreach ($sql in $auditSql) { Invoke-DbaQuery @conn -Database master -EnableException -Query $sql }
								if ($specSql)
								{
									if ($audit.spec_name -isnot [DBNull]) { Invoke-DbaQuery @conn -Database master -EnableException -Query "ALTER SERVER AUDIT SPECIFICATION $specQ WITH (STATE = OFF);" }
									Invoke-DbaQuery @conn -Database master -EnableException -Query $specSql
								}
							}
							finally
							{
								# Auch wenn eine Aenderung scheitert, darf das Audit nicht ausgeschaltet bleiben
								Invoke-DbaQuery @conn -Database master -EnableException -Query "IF EXISTS (SELECT 1 FROM sys.server_audit_specifications WHERE name = $(& $quoteText $specName) AND is_state_enabled = 0) ALTER SERVER AUDIT SPECIFICATION $specQ WITH (STATE = ON);"
								Invoke-DbaQuery @conn -Database master -EnableException -Query "IF EXISTS (SELECT 1 FROM sys.server_audits WHERE name = $auditLit AND is_state_enabled = 0) ALTER SERVER AUDIT $auditQ WITH (STATE = ON);"
							}
							$action = 'Changed'
						}
						else { $action = 'WhatIfSkipped' }
					}
				}

				$current = Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -Query "SELECT a.audit_guid, f.log_file_path, s.status_desc FROM sys.server_audits AS a LEFT JOIN sys.server_file_audits AS f ON f.audit_id = a.audit_id LEFT JOIN sys.dm_server_audit_status AS s ON s.audit_id = a.audit_id WHERE a.name = $auditLit;"

				# ---------------------------------------------------------------- Database Audit Specification
				if ($objects.Count -gt 0 -and $current)
				{
					$dbSpec = Invoke-DbaQuery @conn -Database $Database -As PSObject -EnableException -Query "SELECT name, is_state_enabled FROM sys.database_audit_specifications WHERE audit_guid = '$($current.audit_guid)';"
					if ($dbSpec)
					{
						$dbSpecName = [string]$dbSpec.name
						$dbSpecEnabled = [bool]$dbSpec.is_state_enabled
						$existingActions = @(Invoke-DbaQuery @conn -Database $Database -As PSObject -EnableException -Query "SELECT d.audit_action_name, d.major_id FROM sys.database_audit_specification_details AS d JOIN sys.database_audit_specifications AS s ON s.database_specification_id = d.database_specification_id WHERE s.name = $(& $quoteText $dbSpecName) AND d.class = 1;" | ForEach-Object { "$($_.major_id)|$($_.audit_action_name)" })
					}
					$adds = [System.Collections.Generic.List[string]]::new()
					foreach ($o in $objects)
					{
						$missing = @($DataAction | Where-Object { $existingActions -notcontains "$($o.object_id)|$($_.ToUpper())" })
						if ($missing.Count -gt 0)
						{
							$adds.Add("ADD ($($missing -join ', ') ON OBJECT::$($o.full_name) BY public)")
							$objectsAdded.Add([string]$o.full_name)
						}
					}
					if ($adds.Count -gt 0 -or ($dbSpecName -and -not $dbSpecEnabled))
					{
						if ($PSCmdlet.ShouldProcess("$instance/$Database", "Objektueberwachung: $($ObjectName -join ', ')"))
						{
							if (-not $dbSpecName)
							{
								$specQ = & $quoteName "${AuditName}_${Database}_Spec"
								Invoke-DbaQuery @conn -Database $Database -EnableException -Query "CREATE DATABASE AUDIT SPECIFICATION $specQ FOR SERVER AUDIT $auditQ $($adds -join ', ') WITH (STATE = ON);"
							}
							else
							{
								$specQ = & $quoteName $dbSpecName
								Invoke-DbaQuery @conn -Database $Database -EnableException -Query "ALTER DATABASE AUDIT SPECIFICATION $specQ WITH (STATE = OFF);"
								try
								{
									if ($adds.Count -gt 0) { Invoke-DbaQuery @conn -Database $Database -EnableException -Query "ALTER DATABASE AUDIT SPECIFICATION $specQ $($adds -join ', ');" }
								}
								finally
								{
									Invoke-DbaQuery @conn -Database $Database -EnableException -Query "ALTER DATABASE AUDIT SPECIFICATION $specQ WITH (STATE = ON);"
								}
							}
							if ($action -eq 'Unchanged') { $action = 'Changed' }
						}
						else
						{
							$objectsAdded.Clear()
							$action = 'WhatIfSkipped'
						}
					}
				}

				$groups = @(Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -Query "SELECT d.audit_action_name FROM sys.server_audit_specification_details AS d JOIN sys.server_audit_specifications AS s ON s.server_specification_id = d.server_specification_id JOIN sys.server_audits AS a ON a.audit_guid = s.audit_guid WHERE a.name = $auditLit ORDER BY d.audit_action_name;" | ForEach-Object { $_.audit_action_name })
				$status = if ($current -and $current.status_desc -isnot [DBNull]) { [string]$current.status_desc } elseif ($current) { 'STOPPED' } else { 'NotFound' }
				$message = "Audit '$AuditName': $action"
				if ($changes.Count -gt 0 -and $action -eq 'Changed') { $message += " ($($changes -join ', '))" }
				Invoke-sqmLogging -Message "[$instance] $message, Status $status" -FunctionName $functionName -Level "INFO"

				[PSCustomObject]@{
					SqlInstance  = $instance
					AuditName    = $AuditName
					AuditGuid    = if ($current) { [guid]$current.audit_guid } else { $null }
					Action       = $action
					AuditPath    = if ($current) { [string]$current.log_file_path } else { $null }
					ServerGroups = $groups
					ObjectsAdded = $objectsAdded.ToArray()
					Status       = $status
					Message      = $message
				}
			}
			catch
			{
				$errMsg = "Fehler auf '$instance': $($_.Exception.Message)"
				Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
				if ($EnableException -or -not $ContinueOnError) { throw }
				[PSCustomObject]@{ SqlInstance = $instance; AuditName = $AuditName; AuditGuid = $null; Action = 'Error'; AuditPath = $null; ServerGroups = @(); ObjectsAdded = @(); Status = 'Error'; Message = $errMsg }
			}
		}
	}
}
