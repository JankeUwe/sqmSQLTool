<#
.SYNOPSIS
    Reads a SQL Server Audit: the recorded events in readable form, a volume summary or the
    state of the audits.

.DESCRIPTION
    Reads the .sqlaudit files of a server audit with sys.fn_get_audit_file and returns one
    object per event, newest first, with the action name instead of the action code, the time
    in UTC and in local time, and both login names:

      ConnectedAs  the login that opened the connection
      ActingAs     the login the statement ran as (differs after EXECUTE AS)

    All filters run on the server, before -Top is applied. Reading needs no knowledge of the
    file location, it is taken from the audit definition. Only file audits can be read;
    audits writing to the Windows event log have to be read there.

    -Summary groups the events by action, login and application. Use it to find the noise
    worth excluding with Set-sqmServerAudit -ExcludeLoginNoise.

    -Status returns the audits of the instance with their state. Anything but STARTED means
    that nothing is being recorded.

.PARAMETER SqlInstance
    SQL Server instance(s). Pipeline-capable. Default: current computer name.

.PARAMETER SqlCredential
    Optional PSCredential for the connection.

.PARAMETER AuditName
    Server audit to read. Default: sqm_Audit. With -Status: all audits unless given.

.PARAMETER Path
    File pattern to read instead of the audit's own directory, e.g. for copied files:
    'E:\AuditCopy\*.sqlaudit'. The path is resolved by the SQL Server you connect to.

.PARAMETER Since
    Only events at or after this time (local time of this computer). Default: 24 hours ago.

.PARAMETER Until
    Only events up to this time.

.PARAMETER Login
    Only events of this login (ConnectedAs or ActingAs).

.PARAMETER Database
    Only events of this database.

.PARAMETER ObjectName
    Only events of this object (name without schema).

.PARAMETER Action
    Only these actions, as names ('LOGIN FAILED', 'SELECT', 'ADD MEMBER').

.PARAMETER FailedOnly
    Only events with succeeded = 0: failed logins and denied access.

.PARAMETER ExcludeSuccessfulLogins
    Leave out successful logins.

.PARAMETER Top
    Maximum number of events. Default: 1000.

.PARAMETER Summary
    Return counts per action, result, login and application.

.PARAMETER Status
    Return the state of the server audits.

.PARAMETER OutputPath
    If given, the result is also written there as CSV and HTML.

.PARAMETER ContinueOnError
    Continue with the next instance on error.

.PARAMETER EnableException
    Throw exceptions immediately.

.EXAMPLE
    Get-sqmServerAuditLog -SqlInstance "SQL01" -ExcludeSuccessfulLogins

    What happened in the last 24 hours, apart from normal logins.

.EXAMPLE
    Get-sqmServerAuditLog -SqlInstance "SQL01" -ObjectName Salary -Since (Get-Date).AddDays(-7)

.EXAMPLE
    Get-sqmServerAuditLog -SqlInstance "SQL01" -FailedOnly | Format-Table LocalTime, Action, ActingAs, Statement

.EXAMPLE
    Get-sqmServerAuditLog -SqlInstance "SQL01" -Summary -Since (Get-Date).AddDays(-3)

.EXAMPLE
    Get-sqmServerAuditLog -SqlInstance "SQL01" -Status

.NOTES
    Requires: dbatools. Permissions: CONTROL SERVER (SQL Server 2022+: VIEW SERVER SECURITY
    AUDIT). Read-only, changes nothing on the server. Set up: Set-sqmServerAudit.
#>
function Get-sqmServerAuditLog
{
	[CmdletBinding(DefaultParameterSetName = 'Events')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false, ValueFromPipeline = $true, Position = 0)]
		[string[]]$SqlInstance = @($env:COMPUTERNAME),
		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,
		[Parameter(Mandatory = $false)]
		[ValidateNotNullOrEmpty()]
		[string]$AuditName = 'sqm_Audit',
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[Parameter(Mandatory = $false, ParameterSetName = 'Summary')]
		[string]$Path,
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[Parameter(Mandatory = $false, ParameterSetName = 'Summary')]
		[datetime]$Since = (Get-Date).AddHours(-24),
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[Parameter(Mandatory = $false, ParameterSetName = 'Summary')]
		[datetime]$Until,
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[string]$Login,
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[string]$Database,
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[string]$ObjectName,
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[string[]]$Action,
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[switch]$FailedOnly,
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[switch]$ExcludeSuccessfulLogins,
		[Parameter(Mandatory = $false, ParameterSetName = 'Events')]
		[ValidateRange(1, 1000000)]
		[int]$Top = 1000,
		[Parameter(Mandatory = $true, ParameterSetName = 'Summary')]
		[switch]$Summary,
		[Parameter(Mandatory = $true, ParameterSetName = 'Status')]
		[switch]$Status,
		[Parameter(Mandatory = $false)]
		[string]$OutputPath,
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

		$allRows = [System.Collections.Generic.List[PSCustomObject]]::new()
		$quoteText = { param ($t) "N'" + ([string]$t).Replace("'", "''") + "'" }
		$toSqlTime = { param ([datetime]$d) "'" + $d.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fff', [cultureinfo]::InvariantCulture) + "'" }
	}

	process
	{
		foreach ($instance in $SqlInstance)
		{
			try
			{
				$conn = @{ SqlInstance = $instance }
				if ($SqlCredential) { $conn['SqlCredential'] = $SqlCredential }
				$rows = @()

				if ($Status)
				{
					$where = if ($PSBoundParameters.ContainsKey('AuditName')) { "WHERE a.name = $(& $quoteText $AuditName)" } else { '' }
					$raw = @(Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -Query @"
SELECT a.name, a.audit_guid, a.type_desc, a.on_failure_desc, a.is_state_enabled, a.predicate,
       f.log_file_path, f.max_file_size, f.max_rollover_files, st.status_desc, st.audit_file_path,
       s.name AS spec_name, s.is_state_enabled AS spec_enabled,
       (SELECT COUNT(*) FROM sys.server_audit_specification_details AS d WHERE d.server_specification_id = s.server_specification_id) AS group_count
FROM sys.server_audits AS a
LEFT JOIN sys.server_file_audits AS f ON f.audit_id = a.audit_id
LEFT JOIN sys.dm_server_audit_status AS st ON st.audit_id = a.audit_id
LEFT JOIN sys.server_audit_specifications AS s ON s.audit_guid = a.audit_guid
$where
ORDER BY a.name;
"@)
					$rows = @(foreach ($r in $raw)
						{
							$v = @{ }
							foreach ($p in $r.PSObject.Properties) { $v[$p.Name] = if ($p.Value -is [DBNull]) { $null } else { $p.Value } }
							$state = if ($v['status_desc']) { [string]$v['status_desc'] } else { 'STOPPED' }
							[PSCustomObject]@{
								SqlInstance       = $instance
								AuditName         = [string]$v['name']
								Status            = $state
								Recording         = ($state -eq 'STARTED' -and [bool]$v['spec_enabled'])
								Target            = [string]$v['type_desc']
								AuditPath         = [string]$v['log_file_path']
								CurrentFile       = [string]$v['audit_file_path']
								OnFailure         = [string]$v['on_failure_desc']
								MaxSizeMB         = $v['max_file_size']
								MaxRolloverFiles  = $v['max_rollover_files']
								Filter            = [string]$v['predicate']
								ServerSpec        = [string]$v['spec_name']
								ServerGroupCount  = $v['group_count']
								AuditGuid         = [guid]$v['audit_guid']
							}
						})
					if ($rows.Count -eq 0)
					{
						Invoke-sqmLogging -Message "[$instance] Kein Server Audit gefunden." -FunctionName $functionName -Level "WARNING"
					}
					foreach ($r in $rows | Where-Object { -not $_.Recording })
					{
						Invoke-sqmLogging -Message "[$instance] Audit '$($r.AuditName)' zeichnet nicht auf (Status $($r.Status))." -FunctionName $functionName -Level "WARNING"
					}
				}
				else
				{
					$pattern = $Path
					if (-not $pattern)
					{
						$a = Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -Query "SELECT a.audit_guid, f.log_file_path FROM sys.server_audits AS a LEFT JOIN sys.server_file_audits AS f ON f.audit_id = a.audit_id WHERE a.name = $(& $quoteText $AuditName);"
						if (-not $a) { throw "Audit '$AuditName' existiert nicht. Vorhandene: Get-sqmServerAuditLog -Status. Einrichten: Set-sqmServerAudit." }
						if ($a.log_file_path -is [DBNull]) { throw "Audit '$AuditName' schreibt nicht in Dateien." }
						# GUID im Muster: 'sqm_Audit*' wuerde auch die Dateien eines Audits 'sqm_Audit_X' lesen
						$pattern = "$($a.log_file_path)$($AuditName)_$(([string]$a.audit_guid).ToUpper())*.sqlaudit"
					}

					$filters = [System.Collections.Generic.List[string]]::new()
					$filters.Add("f.event_time >= $(& $toSqlTime $Since)")
					if ($PSBoundParameters.ContainsKey('Until')) { $filters.Add("f.event_time <= $(& $toSqlTime $Until)") }
					if ($Login) { $l = & $quoteText $Login; $filters.Add("(f.server_principal_name = $l OR f.session_server_principal_name = $l)") }
					if ($Database) { $filters.Add("f.database_name = $(& $quoteText $Database)") }
					if ($ObjectName) { $filters.Add("f.object_name = $(& $quoteText $ObjectName)") }
					if ($Action) { $filters.Add("act.name IN ($(($Action | ForEach-Object { & $quoteText $_ }) -join ', '))") }
					if ($FailedOnly) { $filters.Add('f.succeeded = 0') }
					if ($ExcludeSuccessfulLogins) { $filters.Add("f.action_id <> 'LGIS'") }

					# OUTER APPLY statt JOIN: kein Ereignis geht verloren oder wird doppelt, wenn die Klassenzuordnung fehlt
					$from = @"
FROM sys.fn_get_audit_file($(& $quoteText $pattern), DEFAULT, DEFAULT) AS f
LEFT JOIN sys.dm_audit_class_type_map AS m ON m.class_type = f.class_type
OUTER APPLY (SELECT TOP (1) a.name FROM sys.dm_audit_actions AS a
             WHERE a.action_id = f.action_id
             ORDER BY CASE WHEN a.class_desc = m.securable_class_desc THEN 0 ELSE 1 END, a.name) AS act
WHERE $($filters -join ' AND ')
"@

					if ($Summary)
					{
						$raw = @(Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -QueryTimeout 600 -Query @"
SELECT COALESCE(act.name COLLATE DATABASE_DEFAULT, f.action_id COLLATE DATABASE_DEFAULT) AS action_name, f.succeeded, f.server_principal_name, f.application_name,
       COUNT_BIG(*) AS events
$from
GROUP BY COALESCE(act.name COLLATE DATABASE_DEFAULT, f.action_id COLLATE DATABASE_DEFAULT), f.succeeded, f.server_principal_name, f.application_name
ORDER BY events DESC;
"@)
						$rows = @(foreach ($r in $raw)
							{
								[PSCustomObject]@{
									SqlInstance = $instance
									Action      = ([string]$r.action_name).Trim()
									Succeeded   = [bool]$r.succeeded
									Login       = [string]$r.server_principal_name
									Application = [string]$r.application_name
									Events      = [long]$r.events
								}
							})
					}
					else
					{
						$raw = @(Invoke-DbaQuery @conn -Database master -As PSObject -EnableException -QueryTimeout 600 -Query @"
SELECT TOP ($Top) f.*, act.name AS action_name
$from
ORDER BY f.event_time DESC, f.sequence_number;
"@)
						$rows = @(foreach ($r in $raw)
							{
								$utc = [datetime]::SpecifyKind([datetime]$r.event_time, [System.DateTimeKind]::Utc)
								[PSCustomObject]@{
									SqlInstance  = $instance
									LocalTime    = $utc.ToLocalTime()
									EventTimeUtc = $utc
									Action       = if ($r.action_name -is [DBNull]) { ([string]$r.action_id).Trim() } else { [string]$r.action_name }
									Succeeded    = [bool]$r.succeeded
									ConnectedAs  = [string]$r.session_server_principal_name
									ActingAs     = [string]$r.server_principal_name
									Database     = [string]$r.database_name
									Schema       = [string]$r.schema_name
									Object       = [string]$r.object_name
									Statement    = [string]$r.statement
									# Spalten, die aeltere SQL-Versionen nicht liefern, bleiben leer
									ClientIp     = [string]$r.client_ip
									Application  = [string]$r.application_name
								}
							})
						if ($raw.Count -eq $Top)
						{
							Invoke-sqmLogging -Message "[$instance] Ergebnis auf -Top $Top begrenzt, aeltere Ereignisse fehlen." -FunctionName $functionName -Level "WARNING"
						}
					}
				}

				foreach ($r in $rows) { $allRows.Add($r) }
				Invoke-sqmLogging -Message "[$instance] $($rows.Count) Zeile(n) gelesen." -FunctionName $functionName -Level "VERBOSE"
				$rows
			}
			catch
			{
				$errMsg = "Fehler auf '$instance': $($_.Exception.Message)"
				Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
				if ($EnableException -or -not $ContinueOnError) { throw }
				Write-Error $errMsg
			}
		}
	}

	end
	{
		if (-not $OutputPath -or $allRows.Count -eq 0) { return }

		if (-not (Test-Path $OutputPath)) { New-Item -ItemType Directory -Path $OutputPath -Force -ErrorAction Stop | Out-Null }
		$kind = $PSCmdlet.ParameterSetName
		$base = Join-Path $OutputPath "ServerAudit_${kind}_$(Get-Date -Format 'yyyy-MM-dd_HHmmss')"
		$allRows | Export-Csv -Path "$base.csv" -Encoding UTF8 -NoTypeInformation -Delimiter ';'

		$columns = @($allRows[0].PSObject.Properties.Name)
		$enc = { param ($s) [System.Net.WebUtility]::HtmlEncode([string]$s) }
		$head = ($columns | ForEach-Object { "<th>$_</th>" }) -join ''
		$body = foreach ($row in $allRows) { '<tr>' + (($columns | ForEach-Object { "<td>$(& $enc $row.$_)</td>" }) -join '') + '</tr>' }
		ConvertTo-sqmHtmlReport -Title "SQL Server Audit ($kind)" -Subtitle "Erstellt: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -BodyHtml "<table><tr>$head</tr>$($body -join '')</table>" |
			Out-File -FilePath "$base.html" -Encoding UTF8
		Invoke-sqmLogging -Message "Bericht: $base.csv / .html" -FunctionName $functionName -Level "INFO"
	}
}
