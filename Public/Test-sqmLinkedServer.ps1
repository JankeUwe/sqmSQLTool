<#
.SYNOPSIS
    Tests every linked server of a SQL Server instance with sp_testlinkedserver and reports the result per server.

.DESCRIPTION
    Reads the linked servers from sys.servers and their login mappings from sys.linked_logins, then runs
    sys.sp_testlinkedserver for each of them. One result object per linked server is returned, with the
    error text of the provider when the test fails. A failed linked server never stops the run.

    What the result means:
      - The test runs in the security context of the login that runs this function. Another login can
        have a different mapping and a different result (self mapping and Windows authentication also
        depend on Kerberos delegation, the "double hop").
      - sp_testlinkedserver only checks that a connection can be opened. It says nothing about query
        performance, permissions on remote objects or distributed transactions (MSDTC).
      - Every test opens a connection through the provider. On a Windows host with the October 2026
        regression and without the December 2026 cumulative update, connections of OLE DB providers can
        stay open after use. Do not run the test in a tight loop on such a host.

.PARAMETER SqlInstance
    SQL Server instance(s). Pipeline-capable. Default: current computer name.

.PARAMETER SqlCredential
    PSCredential for the SQL connection.

.PARAMETER LinkedServer
    Name(s) of the linked server, wildcards allowed. Default: all.

.PARAMETER ExcludeLinkedServer
    Name(s) of linked servers that are not tested, wildcards allowed.

.PARAMETER TimeoutSeconds
    Maximum runtime of one test. Default: 30.

.PARAMETER OutputPath
    Folder for the HTML and CSV report. Default: <module output path>\LinkedServerTest.

.PARAMETER NoOpen
    Do not open the HTML report after it is written.

.PARAMETER EnableException
    Throw if the instance cannot be read. A failed linked server test is a result, not an exception.

.OUTPUTS
    [PSCustomObject] per linked server: SqlInstance, LinkedServer, Status (OK | Failed | Error), Provider,
    DataSource, Catalog, DataAccess, RpcOut, LoginMapping, TestedAs, DurationMs, Message.

.EXAMPLE
    Test-sqmLinkedServer -SqlInstance SQL01

    Tests all linked servers of SQL01 and writes the report.

.EXAMPLE
    Test-sqmLinkedServer -SqlInstance SQL01 -NoOpen | Where-Object Status -ne 'OK' | Format-List

    Only the linked servers that do not work, with the provider error.

.EXAMPLE
    'SQL01','SQL02' | Test-sqmLinkedServer -LinkedServer 'ORA*' -TimeoutSeconds 15

    Only the linked servers starting with ORA on two instances.

.NOTES
    Prerequisites : dbatools, Windows PowerShell 5.1 or PowerShell 7.
    Permissions   : sp_testlinkedserver is executable by public. Seeing the login mappings of other
                    principals needs ALTER ANY LINKED SERVER.
    Related       : Get-sqmLinkedServerUsage, Test-sqmEncryptionStatus.
#>
function Test-sqmLinkedServer
{
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false, ValueFromPipeline = $true, Position = 0)]
		[string[]]$SqlInstance = @($env:COMPUTERNAME),

		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,

		[Parameter(Mandatory = $false)]
		[string[]]$LinkedServer = @('*'),

		[Parameter(Mandatory = $false)]
		[string[]]$ExcludeLinkedServer,

		[Parameter(Mandatory = $false)]
		[ValidateRange(1, 600)]
		[int]$TimeoutSeconds = 30,

		[Parameter(Mandatory = $false)]
		[string]$OutputPath = (Join-Path (Get-sqmDefaultOutputPath) 'LinkedServerTest'),

		[Parameter(Mandatory = $false)]
		[switch]$NoOpen,

		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	begin
	{
		$functionName = $MyInvocation.MyCommand.Name
		$allResults = New-Object 'System.Collections.Generic.List[object]'

		$queryList = @'
/* lst:list */
SELECT s.name AS LinkedServer, s.provider AS Provider, s.data_source AS DataSource, s.catalog AS CatalogName,
       s.is_data_access_enabled AS DataAccess, s.is_rpc_out_enabled AS RpcOut,
       l.uses_self_credential AS UsesSelf, l.remote_name AS RemoteName,
       CAST(CASE WHEN l.server_id IS NULL THEN 0 ELSE 1 END AS bit) AS HasDefaultMapping,
       SUSER_SNAME() AS TestedAs
FROM sys.servers s
LEFT JOIN sys.linked_logins l ON l.server_id = s.server_id AND l.local_principal_id = 0
WHERE s.is_linked = 1
ORDER BY s.name
'@

		$queryTest = @'
/* lst:test */
EXEC sys.sp_testlinkedserver @servername = @Name;
'@

		function _LstText
		{
			param ($Value)
			if ($null -eq $Value -or $Value -is [System.DBNull]) { return '' }
			return [string]$Value
		}
	}

	process
	{
		foreach ($instance in $SqlInstance)
		{
			$connParams = @{ SqlInstance = $instance }
			if ($SqlCredential) { $connParams['SqlCredential'] = $SqlCredential }

			try
			{
				$servers = @(Invoke-DbaQuery @connParams -Query $queryList -As PSObject -EnableException)
			}
			catch
			{
				$message = "Linked servers of '$instance' could not be read: $($_.Exception.Message)"
				Invoke-sqmLogging -Message $message -FunctionName $functionName -Level 'ERROR'
				if ($EnableException) { throw }
				$errorResult = [PSCustomObject]@{
					SqlInstance = $instance; LinkedServer = ''; Status = 'Error'; Provider = ''; DataSource = ''
					Catalog = ''; DataAccess = $null; RpcOut = $null; LoginMapping = ''; TestedAs = ''
					DurationMs = 0; Message = $message
				}
				$allResults.Add($errorResult)
				$errorResult
				continue
			}

			$selected = @($servers | Where-Object {
					$name = _LstText $_.LinkedServer
					(@($LinkedServer | Where-Object { $name -like $_ }).Count -gt 0) -and
					(@($ExcludeLinkedServer | Where-Object { $_ -and $name -like $_ }).Count -eq 0)
				})

			if ($selected.Count -eq 0)
			{
				Invoke-sqmLogging -Message "[$instance] No matching linked server." -FunctionName $functionName -Level 'INFO'
				continue
			}

			foreach ($server in $selected)
			{
				$name = _LstText $server.LinkedServer
				$status = 'OK'
				$message = ''
				$watch = [System.Diagnostics.Stopwatch]::StartNew()
				try
				{
					$null = Invoke-DbaQuery @connParams -Query $queryTest -SqlParameter @{ Name = $name } -QueryTimeout $TimeoutSeconds -EnableException
				}
				catch
				{
					$status = 'Failed'
					$exception = $_.Exception
					while ($exception.InnerException) { $exception = $exception.InnerException }
					$message = $exception.Message
				}
				$watch.Stop()

				$mapping = if (-not [bool]$server.HasDefaultMapping) { 'No default mapping' }
				elseif ([bool]$server.UsesSelf) { 'Own credentials of the caller' }
				elseif (_LstText $server.RemoteName) { "Remote login $(_LstText $server.RemoteName)" }
				else { 'Without security context' }

				$result = [PSCustomObject]@{
					SqlInstance  = $instance
					LinkedServer = $name
					Status       = $status
					Provider     = _LstText $server.Provider
					DataSource   = _LstText $server.DataSource
					Catalog      = _LstText $server.CatalogName
					DataAccess   = [bool]$server.DataAccess
					RpcOut       = [bool]$server.RpcOut
					LoginMapping = $mapping
					TestedAs     = _LstText $server.TestedAs
					DurationMs   = [int]$watch.ElapsedMilliseconds
					Message      = $message
				}
				$level = if ($status -eq 'OK') { 'INFO' } else { 'WARNING' }
				Invoke-sqmLogging -Message "[$instance] $name : $status $message" -FunctionName $functionName -Level $level
				$allResults.Add($result)
				$result
			}
		}
	}

	end
	{
		if ($allResults.Count -eq 0) { return }
		try
		{
			if (-not (Test-Path $OutputPath)) { $null = New-Item -ItemType Directory -Path $OutputPath -Force -ErrorAction Stop }
			$base = Join-Path $OutputPath ('LinkedServerTest_{0}' -f (Get-Date -Format 'yyyy-MM-dd_HHmmss'))
			$allResults.ToArray() | Export-Csv -Path "$base.csv" -Encoding UTF8 -NoTypeInformation -Force

			$body = New-Object 'System.Text.StringBuilder'
			$failed = @($allResults | Where-Object { $_.Status -ne 'OK' }).Count
			[void]$body.Append("<p>$($allResults.Count) tested, $failed not working.</p>")
			[void]$body.Append('<table><tr><th>Status</th><th>Instance</th><th>Linked server</th><th>Provider</th><th>Data source</th><th>Login mapping</th><th>Tested as</th><th>ms</th><th>Message</th></tr>')
			foreach ($r in ($allResults | Sort-Object @{ Expression = { $_.Status -eq 'OK' } }, SqlInstance, LinkedServer))
			{
				$cssClass = if ($r.Status -eq 'OK') { 'ok' } else { 'crit' }
				$cells = @($r.SqlInstance, $r.LinkedServer, $r.Provider, $r.DataSource, $r.LoginMapping, $r.TestedAs, $r.DurationMs, $r.Message) |
				ForEach-Object { '<td>' + [System.Net.WebUtility]::HtmlEncode([string]$_) + '</td>' }
				[void]$body.Append("<tr><td class='$cssClass'>$($r.Status)</td>$($cells -join '')</tr>")
			}
			[void]$body.Append('</table>')
			$html = ConvertTo-sqmHtmlReport -Title 'Linked server test' -Subtitle "Created: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -BodyHtml $body.ToString()
			$html | Out-File -FilePath "$base.html" -Encoding UTF8 -Force
			Invoke-sqmOpenReport -HtmlFile "$base.html" -NoOpen:$NoOpen
			Invoke-sqmLogging -Message "Report written: $base.html" -FunctionName $functionName -Level 'INFO'
		}
		catch
		{
			Invoke-sqmLogging -Message "Report could not be written: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING'
			Write-Warning "Report could not be written: $($_.Exception.Message)"
		}
	}
}
