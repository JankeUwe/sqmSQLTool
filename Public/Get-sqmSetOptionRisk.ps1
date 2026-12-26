<#
.SYNOPSIS
    Finds procedures, functions, triggers, views and tables that were created with
    ANSI_NULLS OFF or QUOTED_IDENTIFIER OFF.

.DESCRIPTION
    SQL Server stores both SET options with the object and uses the stored value at run time,
    no matter what the session has set. Code with one of them OFF cannot write to a table that
    has a filtered index, an indexed computed column or an indexed view: the statement fails
    with error 1934.

    Per affected object one row is returned. Severity is Warning if the database contains at
    least one of those features (the error can happen), otherwise Info (the object blocks the
    features from being introduced safely). A database that cannot be read is returned as a row
    with ObjectType 'Database' so it is not mistaken for a clean one.

    Read only. The fix is to script the object and create it again with both options ON.

.PARAMETER SqlInstance
    SQL Server instance (default: current computer name).

.PARAMETER SqlCredential
    PSCredential for the connection.

.PARAMETER Database
    Database names to check, wildcards allowed. Default: all accessible user databases.

.PARAMETER OutputPath
    Directory for the CSV and HTML report. Default: <OutputPath config>\SetOptionRisk.

.PARAMETER NoReport
    Do not write report files.

.PARAMETER NoOpen
    Do not open the HTML report.

.PARAMETER EnableException
    Throw instead of writing an error if the instance cannot be read.

.OUTPUTS
    [PSCustomObject]: SqlInstance, Database, SchemaName, ObjectName, ObjectType, AnsiNullsOn,
    QuotedIdentifierOn, FeatureInDatabase, Severity, Detail.

.EXAMPLE
    Get-sqmSetOptionRisk -SqlInstance SQL01

.EXAMPLE
    Get-sqmSetOptionRisk -SqlInstance SQL01 -Database Shop* -NoReport | Where-Object Severity -eq 'Warning'

.NOTES
    Needs dbatools and VIEW DEFINITION in the checked databases.
    ANSI_NULLS and QUOTED_IDENTIFIER of tables: only ANSI_NULLS is stored per table.
#>
function Get-sqmSetOptionRisk
{
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false, Position = 0)]
		[string]$SqlInstance = $env:COMPUTERNAME,
		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,
		[Parameter(Mandatory = $false)]
		[string[]]$Database = @(),
		[Parameter(Mandatory = $false)]
		[string]$OutputPath = (Join-Path (Get-sqmDefaultOutputPath) 'SetOptionRisk'),
		[Parameter(Mandatory = $false)]
		[switch]$NoReport,
		[Parameter(Mandatory = $false)]
		[switch]$NoOpen,
		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	process
	{
		$functionName = $MyInvocation.MyCommand.Name
		$conn = @{ SqlInstance = $SqlInstance }
		if ($SqlCredential) { $conn['SqlCredential'] = $SqlCredential }

		$query = @"
SET NOCOUNT ON;
DECLARE @feature int =
    CASE WHEN EXISTS (SELECT 1 FROM sys.indexes i JOIN sys.objects o ON o.object_id = i.object_id
                      WHERE i.has_filter = 1 AND o.is_ms_shipped = 0)
           OR EXISTS (SELECT 1 FROM sys.indexes i JOIN sys.views v ON v.object_id = i.object_id
                      WHERE v.is_ms_shipped = 0)
           OR EXISTS (SELECT 1 FROM sys.index_columns ic
                      JOIN sys.computed_columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
                      JOIN sys.objects o ON o.object_id = ic.object_id
                      WHERE o.is_ms_shipped = 0)
         THEN 1 ELSE 0 END;

SELECT s.name AS SchemaName, o.name AS ObjectName, o.type_desc AS ObjectType,
       CAST(m.uses_ansi_nulls AS int) AS AnsiNullsOn,
       CAST(m.uses_quoted_identifier AS int) AS QuotedIdentifierOn,
       @feature AS FeatureInDatabase
FROM sys.sql_modules m
JOIN sys.objects o ON o.object_id = m.object_id
JOIN sys.schemas s ON s.schema_id = o.schema_id
WHERE o.is_ms_shipped = 0 AND (m.uses_ansi_nulls = 0 OR m.uses_quoted_identifier = 0)
UNION ALL
SELECT s.name, t.name, t.type_desc, 0, NULL, @feature
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE t.is_ms_shipped = 0 AND t.uses_ansi_nulls = 0
ORDER BY 1, 2;
"@

		try
		{
			$databases = @(Invoke-DbaQuery @conn -Database master -EnableException -Query "SELECT name FROM sys.databases WHERE database_id > 4 AND state = 0 AND HAS_DBACCESS(name) = 1 ORDER BY name")
		}
		catch
		{
			$errMsg = "Get-sqmSetOptionRisk: cannot read '$SqlInstance': $($_.Exception.Message)"
			Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
			if ($EnableException) { throw }
			Write-Error $errMsg
			return
		}

		$names = @($databases | ForEach-Object { [string]$_.name })
		if ($Database.Count -gt 0)
		{
			$names = @($names | Where-Object { $n = $_; @($Database | Where-Object { $n -like $_ }).Count -gt 0 })
		}

		$results = [System.Collections.Generic.List[PSCustomObject]]::new()
		foreach ($dbName in $names)
		{
			try
			{
				$rows = @(Invoke-DbaQuery @conn -Database $dbName -EnableException -Query $query)
			}
			catch
			{
				Invoke-sqmLogging -Message "[$dbName] not checked: $($_.Exception.Message)" -FunctionName $functionName -Level "WARNING"
				$results.Add([PSCustomObject]@{
						SqlInstance = $SqlInstance; Database = $dbName; SchemaName = ''; ObjectName = ''; ObjectType = 'Database'
						AnsiNullsOn = $null; QuotedIdentifierOn = $null; FeatureInDatabase = $null
						Severity = 'Warning'; Detail = "Not checked: $($_.Exception.Message)"
					})
				continue
			}

			foreach ($r in $rows)
			{
				$ansiOn = [int]$r.AnsiNullsOn -eq 1
				# Tables store no QUOTED_IDENTIFIER setting
				$quotedOn = if ($r.QuotedIdentifierOn -is [System.DBNull] -or $null -eq $r.QuotedIdentifierOn) { $null } else { [int]$r.QuotedIdentifierOn -eq 1 }
				$hasFeature = [int]$r.FeatureInDatabase -eq 1
				$off = @()
				if (-not $ansiOn) { $off += 'ANSI_NULLS OFF' }
				if ($false -eq $quotedOn) { $off += 'QUOTED_IDENTIFIER OFF' }
				$why = if ($hasFeature) { 'database has filtered indexes, indexed views or indexed computed columns: writes can fail with error 1934' }
				else { 'no dependent index or view in this database yet' }

				$results.Add([PSCustomObject]@{
						SqlInstance = $SqlInstance; Database = $dbName; SchemaName = [string]$r.SchemaName; ObjectName = [string]$r.ObjectName; ObjectType = [string]$r.ObjectType
						AnsiNullsOn = $ansiOn; QuotedIdentifierOn = $quotedOn; FeatureInDatabase = $hasFeature
						Severity = if ($hasFeature) { 'Warning' } else { 'Info' }
						Detail = "$($off -join ', '); $why"
					})
			}
		}

		if (-not $NoReport -and $results.Count -gt 0)
		{
			if (-not (Test-Path $OutputPath)) { New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null }
			$safeInst = $SqlInstance -replace '[\\/:*?"<>|,]', '_'
			$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
			$csvFile = Join-Path $OutputPath ("SetOptionRisk_" + $safeInst + "_" + $stamp + ".csv")
			$htmlFile = Join-Path $OutputPath ("SetOptionRisk_" + $safeInst + "_" + $stamp + ".html")
			$results | Export-Csv -Path $csvFile -NoTypeInformation -Encoding UTF8 -Force

			$enc = { param ($s) [System.Net.WebUtility]::HtmlEncode([string]$s) }
			$sb = New-Object System.Text.StringBuilder
			[void]$sb.Append('<p>Objects stored with ANSI_NULLS or QUOTED_IDENTIFIER OFF. Fix: create them again with both options ON. Nothing was changed.</p>')
			[void]$sb.Append('<table><tr><th>Severity</th><th>Database</th><th>Object</th><th>Type</th><th>Detail</th></tr>')
			foreach ($row in ($results | Sort-Object @{ e = { if ($_.Severity -eq 'Warning') { 0 } else { 1 } } }, Database, SchemaName, ObjectName))
			{
				$cls = if ($row.Severity -eq 'Warning') { 'warn' } else { '' }
				[void]$sb.Append("<tr><td class='$cls'>$($row.Severity)</td><td>$(& $enc $row.Database)</td><td>$(& $enc "$($row.SchemaName).$($row.ObjectName)")</td><td>$(& $enc $row.ObjectType)</td><td>$(& $enc $row.Detail)</td></tr>")
			}
			[void]$sb.Append('</table>')
			ConvertTo-sqmHtmlReport -Title "SET Option Risk - $SqlInstance" -Subtitle "Created: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -BodyHtml $sb.ToString() |
				Out-File -FilePath $htmlFile -Encoding UTF8 -Force

			Copy-sqmToCentralPath -Path @($csvFile, $htmlFile)
			Invoke-sqmOpenReport -HtmlFile $htmlFile -NoOpen:$NoOpen
		}

		Invoke-sqmLogging -Message "$($names.Count) database(s) checked, $($results.Count) finding(s)." -FunctionName $functionName -Level "INFO"
		$results
	}
}
