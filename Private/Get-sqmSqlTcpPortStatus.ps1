<#
.SYNOPSIS
    Bewertet die TCP-Port-Konfiguration einer SQL Server-Instanz (fest oder dynamisch).
.DESCRIPTION
    Wertet die Zeilen aus sys.dm_server_registry unter SuperSocketNetLib\Tcp aus:
    - Tcp\Enabled          : TCP/IP-Protokoll aktiv
    - Tcp\ListenOnAllIPs   : 1 = es gilt nur IPAll, 0 = es gelten die einzelnen IPn-Eintraege
    - <IPAll|IPn>\TcpPort  : fest konfigurierte Ports (kommagetrennt moeglich)
    - <IPAll|IPn>\TcpDynamicPorts : nicht leer = dynamischer Port aktiv ('0' = noch nicht
      zugewiesen, sonst der aktuell vergebene Port)
    Ein dynamischer Port kann sich nach einem Neustart aendern. Clients und Firewall-Regeln
    finden die Instanz dann nur ueber den SQL Browser (UDP 1434), deshalb Warnung.
    Ohne lesbare Registry-Zeilen (SQL Server unter Linux, fehlendes VIEW SERVER STATE) wird
    nur der Port der aktuellen Verbindung gemeldet.
.PARAMETER RegistryRows
    Zeilen mit registry_key, value_name, value_data (value_data als Text).
.PARAMETER ConnectionPort
    local_tcp_port der aktuellen Verbindung aus sys.dm_exec_connections, $null bei Shared Memory.
.OUTPUTS
    PSCustomObject mit Status, Color (green/orange), IsDynamic, StaticPorts, DynamicPorts, ConnectionPort.
#>
function Get-sqmSqlTcpPortStatus
{
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false)]
		[object[]]$RegistryRows = @(),
		[Parameter(Mandatory = $false)]
		[object]$ConnectionPort
	)

	$connPort = $null
	if ($null -ne $ConnectionPort -and $ConnectionPort -isnot [System.DBNull] -and "$ConnectionPort" -match '^\d+$') { $connPort = [int]"$ConnectionPort" }
	$connText = if ($connPort) { "Verbindung ueber Port $connPort" } else { 'Verbindung nicht ueber TCP' }

	# Nach Schluessel gruppieren: letzter Pfadteil (Tcp, IPAll, IP1, ...) -> value_name -> value_data
	$keys = @{ }
	foreach ($row in @($RegistryRows))
	{
		if (-not $row) { continue }
		$regKey = [string]$row.registry_key
		if ($regKey -notmatch '\\SuperSocketNetLib\\Tcp(\\(?<sub>[^\\]+))?$') { continue }
		$sub = if ($Matches['sub']) { $Matches['sub'] } else { 'Tcp' }
		if (-not $keys.ContainsKey($sub)) { $keys[$sub] = @{ } }
		$val = $row.value_data
		$keys[$sub][[string]$row.value_name] = if ($null -eq $val -or $val -is [System.DBNull]) { '' } else { ([string]$val).Trim() }
	}

	$result = [ordered]@{
		Status         = ''
		Color          = 'orange'
		IsDynamic      = $null
		StaticPorts    = @()
		DynamicPorts   = @()
		ConnectionPort = $connPort
	}

	if ($keys.Count -eq 0)
	{
		$result.Status = "Nicht ermittelbar (Netzwerkkonfiguration nicht lesbar), $connText"
		return [pscustomobject]$result
	}

	$tcp = if ($keys.ContainsKey('Tcp')) { $keys['Tcp'] } else { @{ } }
	if ($tcp.ContainsKey('Enabled') -and $tcp['Enabled'] -eq '0')
	{
		$result.Status = "WARNUNG: TCP/IP-Protokoll deaktiviert, $connText"
		return [pscustomobject]$result
	}

	# ListenOnAllIPs fehlt oder 1: nur IPAll zaehlt. Sonst die aktiven, eingeschalteten IPn.
	$listenAll = -not ($tcp.ContainsKey('ListenOnAllIPs') -and $tcp['ListenOnAllIPs'] -eq '0')
	$entries = @()
	if ($listenAll)
	{
		if ($keys.ContainsKey('IPAll')) { $entries = @($keys['IPAll']) }
	}
	else
	{
		foreach ($sub in ($keys.Keys | Where-Object { $_ -match '^IP\d+$' } | Sort-Object))
		{
			$e = $keys[$sub]
			if ($e.ContainsKey('Enabled') -and $e['Enabled'] -ne '1') { continue }
			if ($e.ContainsKey('Active') -and $e['Active'] -ne '1') { continue }
			$entries += , $e
		}
	}

	$static = New-Object System.Collections.Generic.List[string]
	$dynamic = New-Object System.Collections.Generic.List[string]
	$dynamicPending = $false
	foreach ($e in $entries)
	{
		foreach ($p in (([string]$e['TcpPort']) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }))
		{
			if (-not $static.Contains($p)) { $static.Add($p) }
		}
		$dyn = [string]$e['TcpDynamicPorts']
		if ($dyn)
		{
			foreach ($p in ($dyn -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }))
			{
				if ($p -eq '0') { $dynamicPending = $true }
				elseif (-not $dynamic.Contains($p)) { $dynamic.Add($p) }
			}
		}
	}
	$result.StaticPorts = @($static)
	$result.DynamicPorts = @($dynamic)
	$isDynamic = ($dynamic.Count -gt 0) -or $dynamicPending
	$result.IsDynamic = $isDynamic
	$scope = if ($listenAll) { 'alle IPs' } else { 'einzelne IPs' }

	if ($isDynamic)
	{
		$dynText = if ($dynamic.Count -gt 0) { "dynamischer Port $($dynamic -join ', ')" } else { 'dynamischer Port (noch nicht vergeben)' }
		$staticText = if ($static.Count -gt 0) { ", zusaetzlich fest: $($static -join ', ')" } else { '' }
		$result.Status = "WARNUNG: $dynText$staticText ($scope) - kann sich nach Neustart aendern, Clients/Firewall brauchen dann den SQL Browser. Festen Port setzen."
		$result.Color = 'orange'
	}
	elseif ($static.Count -gt 0)
	{
		$result.Status = "OK: fester Port $($static -join ', ') ($scope)"
		$result.Color = 'green'
	}
	else
	{
		$result.Status = "Nicht ermittelbar (kein Port konfiguriert), $connText"
		$result.Color = 'orange'
	}
	return [pscustomobject]$result
}
