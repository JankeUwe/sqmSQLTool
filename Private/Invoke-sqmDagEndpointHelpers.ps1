# Endpoint-Hilfsfunktionen fuer Distributed AGs: Topologie (Port, Endpoint, Dienstkonto je Replikat),
# CONNECT-Rechte und CREATE ANY DATABASE. Gemeinsam genutzt von New-sqmDistributedAvailabilityGroup,
# Test-sqmDistributedAgMigrationPrerequisite und Repair-sqmDagEndpointAccess.

function Resolve-sqmDagEndpointGrantee
{
	<#
	.SYNOPSIS
	    Liefert das Konto, mit dem sich ein SQL Server am Endpoint der Gegenseite anmeldet.
	.DESCRIPTION
	    Laeuft der Dienst als virtuelles Konto (NT SERVICE\...), NT AUTHORITY\... oder LocalSystem, meldet er sich
	    mit dem Computerkonto DOMAIN\HOST$ an. Sonst ist es das Dienstkonto selbst.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param (
		[AllowEmptyString()][string]$Account,
		[AllowEmptyString()][string]$DomainName,
		[AllowEmptyString()][string]$HostName
	)
	if (-not $Account) { return $null }
	if ($Account -match '^(NT SERVICE\\|NT AUTHORITY\\)' -or $Account -eq 'LocalSystem')
	{
		if ($DomainName -and $HostName) { return ('{0}\{1}$' -f $DomainName, $HostName) }
		return $null
	}
	return $Account
}

function Get-sqmDagEndpointTopology
{
	<#
	.SYNOPSIS
	    Liest je Replikat einer AG den Endpoint (Name, Port, Zustand), das Dienstkonto und die CONNECT-Grantees.
	.DESCRIPTION
	    Verbindet sich mit jedem Replikat der AG. Erreichbare Replikate liefern ein vollstaendiges Objekt, ein
	    nicht erreichbares Replikat ein Objekt mit gefuelltem Error (die Funktion wirft nicht).
	#>
	[CmdletBinding()]
	[OutputType([PSCustomObject[]])]
	param (
		[Parameter(Mandatory = $true)][string]$SqlInstance,
		[Parameter(Mandatory = $true)][string]$AgName,
		[System.Management.Automation.PSCredential]$SqlCredential
	)

	$cp = @{ EnableException = $true }
	if ($SqlCredential) { $cp['SqlCredential'] = $SqlCredential }

	$replicas = @()
	$startName = ''
	try
	{
		$rows = @(Invoke-DbaQuery @cp -SqlInstance $SqlInstance -Query "SELECT ar.replica_server_name AS ReplicaName, CAST(SERVERPROPERTY('ServerName') AS nvarchar(256)) AS ServerName FROM sys.availability_replicas ar JOIN sys.availability_groups ag ON ag.group_id = ar.group_id WHERE ag.name = @n" -SqlParameters @{ n = $AgName })
		$replicas = @($rows | ForEach-Object { [string]$_.ReplicaName })
		if ($rows.Count -gt 0) { $startName = [string]$rows[0].ServerName }
	}
	catch { Write-Verbose $_.Exception.Message }
	if ($replicas.Count -eq 0) { $replicas = @($SqlInstance) }

	$nodeQuery = @"
SELECT e.name AS EndpointName, te.port AS Port, e.state_desc AS State, dme.role_desc AS RoleDesc,
       (SELECT TOP (1) service_account FROM sys.dm_server_services WHERE servicename LIKE 'SQL Server (%') AS ServiceAccount,
       DEFAULT_DOMAIN() AS DomainName,
       CAST(SERVERPROPERTY('ComputerNamePhysicalNetBIOS') AS nvarchar(128)) AS HostName
FROM sys.database_mirroring_endpoints dme
JOIN sys.endpoints e ON e.endpoint_id = dme.endpoint_id
JOIN sys.tcp_endpoints te ON te.endpoint_id = dme.endpoint_id
"@
	$grantQuery = @"
SELECT sp.name AS Grantee FROM sys.server_permissions p
JOIN sys.server_principals sp ON sp.principal_id = p.grantee_principal_id
JOIN sys.endpoints e ON e.endpoint_id = p.major_id
WHERE p.class = 105 AND e.type = 4 AND p.permission_name = 'CONNECT' AND p.state IN ('G', 'W')
"@

	$out = New-Object System.Collections.Generic.List[object]
	foreach ($r in $replicas)
	{
		# Das Replikat, mit dem wir gestartet sind, ueber den angegebenen Namen ansprechen (Namensaufloesung)
		$target = if ($startName -and ($r -ieq $startName)) { $SqlInstance } else { $r }
		$node = [PSCustomObject]@{
			Node = $r; ConnectTarget = $target; EndpointName = $null; Port = 0; State = $null; RoleDesc = $null
			ServiceAccount = $null; Grantee = $null; Grantees = @(); Error = $null
		}
		try
		{
			$ep = Invoke-DbaQuery @cp -SqlInstance $target -Query $nodeQuery | Select-Object -First 1
			if (-not $ep) { throw 'No database mirroring endpoint found.' }
			$node.EndpointName = [string]$ep.EndpointName
			$node.Port = [int]$ep.Port
			$node.State = [string]$ep.State
			$node.RoleDesc = [string]$ep.RoleDesc
			$node.ServiceAccount = [string]$ep.ServiceAccount
			$node.Grantee = Resolve-sqmDagEndpointGrantee -Account ([string]$ep.ServiceAccount) -DomainName ([string]$ep.DomainName) -HostName ([string]$ep.HostName)
			$node.Grantees = @(Invoke-DbaQuery @cp -SqlInstance $target -Query $grantQuery | ForEach-Object { [string]$_.Grantee })
		}
		catch { $node.Error = $_.Exception.Message }
		$out.Add($node)
	}
	return $out.ToArray()
}

function Set-sqmDagEndpointAccess
{
	<#
	.SYNOPSIS
	    Legt fehlende Logins und GRANT CONNECT auf den Endpoints beider Seiten an.
	.DESCRIPTION
	    Jedes Replikat einer Seite bekommt CONNECT fuer die Anmeldekonten aller Replikate der Gegenseite
	    (plus optionaler Zusatzkonten). Vorhandene Rechte werden nicht angefasst. Ein Fehler bei einem Konto
	    bricht die uebrigen nicht ab, er steht im Status des jeweiligen Schritts.
	#>
	[CmdletBinding(SupportsShouldProcess = $true)]
	[OutputType([PSCustomObject[]])]
	param (
		[Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$NodesA,
		[Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$NodesB,
		[string[]]$AdditionalAccount,
		[System.Management.Automation.PSCredential]$SqlCredential
	)

	$cp = @{ EnableException = $true }
	if ($SqlCredential) { $cp['SqlCredential'] = $SqlCredential }
	$grantSql = @"
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = @a)
BEGIN
    DECLARE @c nvarchar(max) = N'CREATE LOGIN ' + QUOTENAME(@a) + N' FROM WINDOWS';
    EXEC (@c);
END;
DECLARE @s nvarchar(max) = N'GRANT CONNECT ON ENDPOINT::' + QUOTENAME(@e) + N' TO ' + QUOTENAME(@a);
EXEC (@s);
"@

	$steps = New-Object System.Collections.Generic.List[object]
	foreach ($pair in @(, @($NodesA, $NodesB)) + @(, @($NodesB, $NodesA)))
	{
		$targets = @($pair[0] | Where-Object { -not $_.Error -and $_.EndpointName })
		$accounts = @((@($pair[1] | Where-Object { $_.Grantee } | ForEach-Object { $_.Grantee }) + @($AdditionalAccount)) | Where-Object { $_ } | Sort-Object -Unique)
		foreach ($node in $targets)
		{
			foreach ($acct in $accounts)
			{
				if ($acct -ieq $node.Grantee) { continue }
				$stepName = "CONNECT [$acct] on [$($node.Node)]"
				if (@($node.Grantees) -contains $acct)
				{
					$steps.Add([PSCustomObject]@{ Node = $node.Node; Account = $acct; Action = 'GrantConnect'; Status = 'Present'; Detail = "Already granted on endpoint [$($node.EndpointName)]." })
					continue
				}
				if (-not $PSCmdlet.ShouldProcess($node.Node, "GRANT CONNECT ON ENDPOINT [$($node.EndpointName)] TO [$acct]"))
				{
					$steps.Add([PSCustomObject]@{ Node = $node.Node; Account = $acct; Action = 'GrantConnect'; Status = 'WhatIf'; Detail = $stepName })
					continue
				}
				try
				{
					[void](Invoke-DbaQuery @cp -SqlInstance $node.ConnectTarget -Query $grantSql -SqlParameters @{ a = $acct; e = $node.EndpointName })
					$steps.Add([PSCustomObject]@{ Node = $node.Node; Account = $acct; Action = 'GrantConnect'; Status = 'OK'; Detail = "Granted on endpoint [$($node.EndpointName)]." })
				}
				catch
				{
					$steps.Add([PSCustomObject]@{ Node = $node.Node; Account = $acct; Action = 'GrantConnect'; Status = 'FAILED'; Detail = $_.Exception.Message })
				}
			}
		}
	}
	return $steps.ToArray()
}

function Set-sqmDagCreateAnyDatabase
{
	<#
	.SYNOPSIS
	    Setzt GRANT CREATE ANY DATABASE fuer eine AG auf jedem erreichbaren Replikat (Voraussetzung fuer Autoseed).
	#>
	[CmdletBinding(SupportsShouldProcess = $true)]
	[OutputType([PSCustomObject[]])]
	param (
		[Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$Nodes,
		[Parameter(Mandatory = $true)][string]$AgName,
		[System.Management.Automation.PSCredential]$SqlCredential
	)
	$cp = @{ EnableException = $true }
	if ($SqlCredential) { $cp['SqlCredential'] = $SqlCredential }
	$sql = "DECLARE @s nvarchar(max) = N'ALTER AVAILABILITY GROUP ' + QUOTENAME(@ag) + N' GRANT CREATE ANY DATABASE'; EXEC (@s);"
	$steps = New-Object System.Collections.Generic.List[object]
	foreach ($node in @($Nodes | Where-Object { -not $_.Error }))
	{
		if (-not $PSCmdlet.ShouldProcess($node.Node, "ALTER AVAILABILITY GROUP [$AgName] GRANT CREATE ANY DATABASE"))
		{
			$steps.Add([PSCustomObject]@{ Node = $node.Node; Account = ''; Action = 'CreateAnyDatabase'; Status = 'WhatIf'; Detail = $AgName })
			continue
		}
		try
		{
			[void](Invoke-DbaQuery @cp -SqlInstance $node.ConnectTarget -Query $sql -SqlParameters @{ ag = $AgName })
			$steps.Add([PSCustomObject]@{ Node = $node.Node; Account = ''; Action = 'CreateAnyDatabase'; Status = 'OK'; Detail = "Granted for AG [$AgName]." })
		}
		catch
		{
			$steps.Add([PSCustomObject]@{ Node = $node.Node; Account = ''; Action = 'CreateAnyDatabase'; Status = 'FAILED'; Detail = $_.Exception.Message })
		}
	}
	return $steps.ToArray()
}

function Get-sqmDagSidePort
{
	<#
	.SYNOPSIS
	    Fasst die Endpoint-Ports der Replikate einer Seite zusammen: Port (wenn alle gleich) oder Konflikt.
	#>
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param ([Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$Nodes)
	$ports = @($Nodes | Where-Object { -not $_.Error -and $_.Port -gt 0 } | ForEach-Object { [int]$_.Port } | Sort-Object -Unique)
	[PSCustomObject]@{
		Port     = $(if ($ports.Count -eq 1) { $ports[0] } else { 0 })
		Ports    = $ports
		Conflict = ($ports.Count -gt 1)
	}
}
