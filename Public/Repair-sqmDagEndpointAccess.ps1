function Repair-sqmDagEndpointAccess
{
<#
.SYNOPSIS
    Repariert die Endpoint-Anbindung zwischen zwei AGs fuer eine Distributed AG (CONNECT-Rechte, Ports, Autoseed-Recht).

.DESCRIPTION
    Liest je Seite alle Replikate der AG (Endpoint-Name, Port, Dienstkonto) und behebt, was eine Distributed AG
    am Verbinden hindert:

    1. CONNECT-Rechte: Jedes Replikat einer Seite bekommt Login und GRANT CONNECT auf seinem Endpoint fuer die
       Anmeldekonten aller Replikate der Gegenseite. Laeuft ein Dienst als virtuelles Konto oder LocalSystem,
       wird das Computerkonto DOMAIN\HOST$ verwendet. Vorhandene Rechte bleiben unberuehrt.
    2. CREATE ANY DATABASE: Auf jedem Replikat der Ziel-AG (fuer Autoseed), ausser mit -SkipCreateAnyDatabase.
    3. LISTENER_URL-Ports: Mit -DistributedAgName wird der Port in der Distributed AG mit dem tatsaechlichen
       Endpoint-Port der jeweiligen Seite verglichen und per ALTER AVAILABILITY GROUP ... MODIFY AVAILABILITY
       GROUP ON auf beiden Seiten korrigiert. Haben die Replikate einer Seite unterschiedliche Ports, wird
       diese Seite nicht angefasst und gemeldet.

    Jeder Schritt wird einzeln gemeldet; ein Fehler bei einem Konto oder Replikat bricht die uebrigen nicht ab.
    -WhatIf zeigt, was geaendert wuerde.

.PARAMETER SourceInstance
    Instanz der Quelle (globaler Primary der Distributed AG).

.PARAMETER SourceAgName
    Name der Quell-AG.

.PARAMETER TargetInstance
    Instanz der Ziel-AG (Forwarder).

.PARAMETER TargetAgName
    Name der Ziel-AG.

.PARAMETER DistributedAgName
    Name einer bestehenden Distributed AG, deren LISTENER_URL-Ports geprueft und korrigiert werden sollen.

.PARAMETER AdditionalAccount
    Weitere Konten, die CONNECT auf allen Endpoints bekommen sollen.

.PARAMETER SkipCreateAnyDatabase
    GRANT CREATE ANY DATABASE auf der Ziel-AG nicht setzen (nur bei manuellem Seeding sinnvoll).

.PARAMETER SqlCredential
    Optionales Credential fuer alle Instanzen.

.PARAMETER EnableException
    Fehler als Exception ausgeben.

.EXAMPLE
    Repair-sqmDagEndpointAccess -SourceInstance SQLA1 -SourceAgName AG01 -TargetInstance SQLB1 -TargetAgName AG02 -DistributedAgName DAG_AG01_AG02 -WhatIf

.OUTPUTS
    PSCustomObject mit Status (OK, PARTIAL, WHATIF, FAILED), Steps und den ermittelten Ports.

.NOTES
    Verbindungen laufen mit dem aufrufenden Konto (sysadmin auf allen Replikaten noetig).
    Nicht live gegen zwei Domaenen-Cluster geprueft; die Logik ist per Pester gegen Mocks abgedeckt.
#>
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $true)][string]$SourceInstance,
		[Parameter(Mandatory = $true)][string]$SourceAgName,
		[Parameter(Mandatory = $true)][string]$TargetInstance,
		[Parameter(Mandatory = $true)][string]$TargetAgName,
		[string]$DistributedAgName,
		[string[]]$AdditionalAccount,
		[switch]$SkipCreateAnyDatabase,
		[System.Management.Automation.PSCredential]$SqlCredential,
		[switch]$EnableException
	)

	$steps = New-Object System.Collections.Generic.List[object]
	$cp = @{ EnableException = $true }
	if ($SqlCredential) { $cp['SqlCredential'] = $SqlCredential }

	try
	{
		$topoS = @(Get-sqmDagEndpointTopology -SqlInstance $SourceInstance -AgName $SourceAgName -SqlCredential $SqlCredential)
		$topoT = @(Get-sqmDagEndpointTopology -SqlInstance $TargetInstance -AgName $TargetAgName -SqlCredential $SqlCredential)
		foreach ($n in @(@($topoS) + @($topoT) | Where-Object { $_.Error }))
		{
			$steps.Add([PSCustomObject]@{ Node = $n.Node; Account = ''; Action = 'ReadEndpoint'; Status = 'FAILED'; Detail = $n.Error })
		}
		$portS = Get-sqmDagSidePort -Nodes $topoS
		$portT = Get-sqmDagSidePort -Nodes $topoT

		# 1. CONNECT-Rechte
		foreach ($st in @(Set-sqmDagEndpointAccess -NodesA $topoS -NodesB $topoT -AdditionalAccount $AdditionalAccount -SqlCredential $SqlCredential)) { $steps.Add($st) }

		# 2. CREATE ANY DATABASE auf der Ziel-AG
		if (-not $SkipCreateAnyDatabase)
		{
			foreach ($st in @(Set-sqmDagCreateAnyDatabase -Nodes $topoT -AgName $TargetAgName -SqlCredential $SqlCredential)) { $steps.Add($st) }
		}

		# 3. LISTENER_URL-Ports der Distributed AG
		if ($DistributedAgName)
		{
			$members = @(Invoke-DbaQuery @cp -SqlInstance $SourceInstance -Query 'SELECT ar.replica_server_name AS MemberAg, ar.endpoint_url AS EndpointUrl FROM sys.availability_replicas ar JOIN sys.availability_groups ag ON ag.group_id = ar.group_id WHERE ag.is_distributed = 1 AND ag.name = @d' -SqlParameters @{ d = $DistributedAgName })
			if ($members.Count -eq 0)
			{
				$steps.Add([PSCustomObject]@{ Node = $SourceInstance; Account = ''; Action = 'ListenerUrl'; Status = 'FAILED'; Detail = "Distributed AG [$DistributedAgName] not found on [$SourceInstance]." })
			}
			$modifySql = "DECLARE @s nvarchar(max) = N'ALTER AVAILABILITY GROUP ' + QUOTENAME(@dag) + N' MODIFY AVAILABILITY GROUP ON ' + QUOTENAME(@ag, '''') + N' WITH (LISTENER_URL = ' + QUOTENAME(@url, '''') + N')'; EXEC (@s);"
			foreach ($m in $members)
			{
				$sidePort = if ($m.MemberAg -ieq $SourceAgName) { $portS } elseif ($m.MemberAg -ieq $TargetAgName) { $portT } else { $null }
				if (-not $sidePort) { continue }
				if ($sidePort.Conflict)
				{
					$steps.Add([PSCustomObject]@{ Node = $m.MemberAg; Account = ''; Action = 'ListenerUrl'; Status = 'FAILED'; Detail = "Replicas of [$($m.MemberAg)] use different endpoint ports ($($sidePort.Ports -join ', ')); not changed." })
					continue
				}
				if (-not $sidePort.Port) { continue }
				$um = [regex]::Match([string]$m.EndpointUrl, '^TCP://(?<h>[A-Za-z0-9._-]+):(?<p>\d+)$', 'IgnoreCase')
				if (-not $um.Success)
				{
					$steps.Add([PSCustomObject]@{ Node = $m.MemberAg; Account = ''; Action = 'ListenerUrl'; Status = 'FAILED'; Detail = "Unexpected LISTENER_URL format: $($m.EndpointUrl)" })
					continue
				}
				if ([int]$um.Groups['p'].Value -eq $sidePort.Port)
				{
					$steps.Add([PSCustomObject]@{ Node = $m.MemberAg; Account = ''; Action = 'ListenerUrl'; Status = 'Present'; Detail = "LISTENER_URL already uses port $($sidePort.Port)." })
					continue
				}
				$newUrl = "TCP://$($um.Groups['h'].Value):$($sidePort.Port)"
				foreach ($inst in @($SourceInstance, $TargetInstance))
				{
					if (-not $PSCmdlet.ShouldProcess($inst, "Set LISTENER_URL of [$($m.MemberAg)] in [$DistributedAgName] to $newUrl"))
					{
						$steps.Add([PSCustomObject]@{ Node = $inst; Account = ''; Action = 'ListenerUrl'; Status = 'WhatIf'; Detail = "$($m.MemberAg): $($m.EndpointUrl) -> $newUrl" })
						continue
					}
					try
					{
						[void](Invoke-DbaQuery @cp -SqlInstance $inst -Query $modifySql -SqlParameters @{ dag = $DistributedAgName; ag = [string]$m.MemberAg; url = $newUrl })
						$steps.Add([PSCustomObject]@{ Node = $inst; Account = ''; Action = 'ListenerUrl'; Status = 'OK'; Detail = "$($m.MemberAg): $($m.EndpointUrl) -> $newUrl" })
					}
					catch
					{
						$steps.Add([PSCustomObject]@{ Node = $inst; Account = ''; Action = 'ListenerUrl'; Status = 'FAILED'; Detail = $_.Exception.Message })
					}
				}
			}
		}
	}
	catch
	{
		if ($EnableException) { throw }
		return [PSCustomObject]@{ Status = 'FAILED'; Error = $_.Exception.Message; Steps = $steps.ToArray(); SourcePort = 0; TargetPort = 0 }
	}

	$failed = @($steps | Where-Object { $_.Status -eq 'FAILED' })
	$status = if (@($steps | Where-Object { $_.Status -eq 'WhatIf' }).Count -gt 0 -and $WhatIfPreference) { 'WHATIF' } elseif ($failed.Count -gt 0) { 'PARTIAL' } else { 'OK' }
	return [PSCustomObject]@{
		Status     = $status
		Steps      = $steps.ToArray()
		SourcePort = $portS.Port
		TargetPort = $portT.Port
		Failed     = $failed.Count
	}
}
