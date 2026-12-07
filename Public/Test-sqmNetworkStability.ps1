<#
.SYNOPSIS
    Prueft die Netzwerkstabilitaet zwischen zwei Maschinen (Paketverlust, Latenz, Jitter, Aussetzer, MTU).

.DESCRIPTION
    Sendet ueber einen Zeitraum eine Serie von Messungen vom Quellrechner zum Zielrechner und bewertet
    das Ergebnis. Pro Messrunde wird gemessen:
        - ICMP-Echo (Ping)             : Verlust, Latenz
        - TCP-Verbindungsaufbau        : Verlust, Latenz je Port (Standard 1433)

    TCP wird zusaetzlich zu ICMP gemessen, weil ICMP in vielen Netzen gefiltert wird oder niedriger
    priorisiert ist. Ist ICMP komplett blockiert, TCP aber stabil, wird das nur als Hinweis gemeldet.

    Ausgewertet werden je Messreihe: Verlust in Prozent, Min/Avg/Median/P95/Max, Standardabweichung,
    Jitter (mittlere Abweichung aufeinanderfolgender Messwerte) und die laengste Folge ausgefallener
    Messungen (kurze Netzunterbrechungen, z.B. durch Failover im Netzwerk oder Wartungsfenster).

    Mit -CheckMtu wird zusaetzlich die Path-MTU per Ping mit gesetztem Dont-Fragment-Bit ermittelt.
    Eine zu kleine MTU auf dem Pfad (VPN, Overlay, Jumbo-Frames nur teilweise) fuehrt zu Timeouts bei
    grossen Paketen, obwohl kleine Pings funktionieren (typisch bei AlwaysOn-Seeding und Backup-Kopien).

    Mit -SourceComputer wird die Messung auf einem anderen Rechner ausgefuehrt (PowerShell-Remoting),
    z.B. um die Strecke zwischen zwei SQL Server Knoten zu pruefen, ohne sich anzumelden. Ohne
    -SourceComputer misst der lokale Rechner.

    Das Ergebnis traegt einen Status (OK, Warning, Critical, Error) und eine Liste der Befunde.

.PARAMETER Target
    Zielrechner (Name oder IP). Mehrere moeglich, Pipeline-faehig.

.PARAMETER SourceComputer
    Rechner, von dem aus gemessen wird. Standard: lokaler Rechner. Benoetigt PowerShell-Remoting.

.PARAMETER Credential
    Anmeldedaten fuer die Verbindung zu -SourceComputer.

.PARAMETER Port
    TCP-Ports, deren Verbindungsaufbau mitgemessen wird. Standard: 1433. Mit 0 (oder @()) nur ICMP.

.PARAMETER Count
    Anzahl der Messrunden. Standard: 30.

.PARAMETER IntervalMilliseconds
    Abstand zwischen zwei Messrunden in Millisekunden. Standard: 1000. Dauer = Count x Intervall.

.PARAMETER TimeoutMilliseconds
    Timeout je Einzelmessung. Standard: 2000.

.PARAMETER CheckMtu
    Ermittelt zusaetzlich die Path-MTU (Ping mit Dont-Fragment).

.PARAMETER MaxLossPercent
    Ab diesem Verlust (Prozent) gilt die Strecke als auffaellig (Warning). Ab 5 Prozent: Critical.
    Standard: 1.

.PARAMETER MaxAvgLatencyMs
    Mittlere Latenz, ab der Warning gemeldet wird. Standard: 50.

.PARAMETER MaxJitterMs
    Jitter, ab dem Warning gemeldet wird. Standard: 10.

.PARAMETER MinMtu
    Mit -CheckMtu: kleinste akzeptierte Path-MTU, darunter Warning. Standard: 1400.

.PARAMETER EnableException
    Fehler als Exception werfen statt als Result mit Status 'Error' zurueckzugeben.

.OUTPUTS
    [PSCustomObject] je Ziel:
        Source, Target, ResolvedAddress, DnsMs, Samples, DurationSeconds,
        Icmp   (Sent, Received, LossPercent, MinMs, AvgMs, MedianMs, P95Ms, MaxMs, StdDevMs, JitterMs, MaxConsecutiveLoss),
        Tcp    (Liste je Port mit denselben Feldern plus Port),
        PathMtu, Status (OK | Warning | Critical | Error), Findings, Message

.EXAMPLE
    Test-sqmNetworkStability -Target SQL02

    30 Sekunden Messung vom lokalen Rechner zu SQL02 (ICMP und TCP 1433).

.EXAMPLE
    Test-sqmNetworkStability -SourceComputer SQL01 -Target SQL02 -Count 120 -CheckMtu

    Zwei Minuten Messung von SQL01 nach SQL02 inklusive Path-MTU.

.EXAMPLE
    'SQL02','SQL03' | Test-sqmNetworkStability -Port 1433,5022 -Count 60 | Format-List

    Prueft SQL Server Port und Mirroring/AG-Endpoint-Port gegen zwei Ziele.

.NOTES
    Prerequisites : Windows PowerShell 5.1 oder PowerShell 7. Bei -SourceComputer: PowerShell-Remoting.
    Hinweis       : Die Messung belastet das Netz kaum (ein Ping und ein TCP-Connect je Runde),
                    ist aber keine Durchsatzmessung. Fuer Bandbreite siehe Copy-Funktionen mit Robocopy.
#>
function Test-sqmNetworkStability
{
	[CmdletBinding(SupportsShouldProcess = $false)]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $true, ValueFromPipeline = $true, Position = 0)]
		[ValidateNotNullOrEmpty()]
		[string[]]$Target,

		[Parameter(Mandatory = $false)]
		[string]$SourceComputer,

		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$Credential,

		[Parameter(Mandatory = $false)]
		[ValidateRange(0, 65535)]
		[int[]]$Port = @(1433),

		[Parameter(Mandatory = $false)]
		[ValidateRange(2, 100000)]
		[int]$Count = 30,

		[Parameter(Mandatory = $false)]
		[ValidateRange(50, 60000)]
		[int]$IntervalMilliseconds = 1000,

		[Parameter(Mandatory = $false)]
		[ValidateRange(100, 30000)]
		[int]$TimeoutMilliseconds = 2000,

		[Parameter(Mandatory = $false)]
		[switch]$CheckMtu,

		[Parameter(Mandatory = $false)]
		[ValidateRange(0, 100)]
		[double]$MaxLossPercent = 1,

		[Parameter(Mandatory = $false)]
		[ValidateRange(1, 100000)]
		[double]$MaxAvgLatencyMs = 50,

		[Parameter(Mandatory = $false)]
		[ValidateRange(0.1, 100000)]
		[double]$MaxJitterMs = 10,

		[Parameter(Mandatory = $false)]
		[ValidateRange(576, 9000)]
		[int]$MinMtu = 1400,

		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	begin
	{
		$functionName = $MyInvocation.MyCommand.Name
		$ports = @($Port | Where-Object { $_ -gt 0 } | Select-Object -Unique)
		$sourceName = if ($SourceComputer) { $SourceComputer } else { $env:COMPUTERNAME }

		Invoke-sqmLogging -Message "Start $functionName | Source=$sourceName | Count=$Count | Interval=${IntervalMilliseconds}ms | Ports=$($ports -join ',')" `
						  -FunctionName $functionName -Level 'INFO'

		# Messkern: laeuft lokal oder remote und muss deshalb vollstaendig eigenstaendig sein.
		# Verlorene Messungen werden als -1 geliefert (serialisiert sicher ueber Remoting).
		$measureScript = {
			param ([string]$Dest, [int[]]$TcpPorts, [int]$Rounds, [int]$IntervalMs, [int]$TimeoutMs, [bool]$Mtu)

			$result = @{
				Address = $null; DnsMs = -1; Icmp = New-Object 'System.Collections.Generic.List[double]'
				Tcp = @{}; PathMtu = $null; Error = $null
			}
			foreach ($p in $TcpPorts) { $result.Tcp[[string]$p] = New-Object 'System.Collections.Generic.List[double]' }

			try
			{
				$sw = [System.Diagnostics.Stopwatch]::StartNew()
				$addresses = [System.Net.Dns]::GetHostAddresses($Dest)
				$result.DnsMs = [math]::Round($sw.Elapsed.TotalMilliseconds, 2)
				$ip = $addresses | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1
				if (-not $ip) { $ip = $addresses | Select-Object -First 1 }
				if (-not $ip) { throw "No address for '$Dest'." }
				$result.Address = $ip.ToString()
			}
			catch
			{
				$result.Error = "Name resolution failed for '$Dest': $($_.Exception.Message)"
				return $result
			}

			$pinger = New-Object System.Net.NetworkInformation.Ping
			$payload = New-Object byte[] 32
			try
			{
				for ($i = 0; $i -lt $Rounds; $i++)
				{
					$roundWatch = [System.Diagnostics.Stopwatch]::StartNew()

					$rtt = -1.0
					try
					{
						$sw = [System.Diagnostics.Stopwatch]::StartNew()
						$reply = $pinger.Send($ip, $TimeoutMs, $payload)
						if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success)
						{
							# Stopwatch statt RoundtripTime: letzteres hat nur ganze Millisekunden
							$rtt = [math]::Round($sw.Elapsed.TotalMilliseconds, 2)
						}
					}
					catch { $rtt = -1.0 }
					$result.Icmp.Add($rtt)

					foreach ($p in $TcpPorts)
					{
						$ms = -1.0
						$client = New-Object System.Net.Sockets.TcpClient
						try
						{
							$sw = [System.Diagnostics.Stopwatch]::StartNew()
							$async = $client.BeginConnect($ip, $p, $null, $null)
							if ($async.AsyncWaitHandle.WaitOne($TimeoutMs, $false) -and $client.Connected)
							{
								$client.EndConnect($async)
								$ms = [math]::Round($sw.Elapsed.TotalMilliseconds, 2)
							}
						}
						catch { $ms = -1.0 }
						finally { $client.Close() }
						$result.Tcp[[string]$p].Add($ms)
					}

					$wait = $IntervalMs - [int]$roundWatch.Elapsed.TotalMilliseconds
					if ($wait -gt 0 -and $i -lt ($Rounds - 1)) { Start-Sleep -Milliseconds $wait }
				}

				if ($Mtu)
				{
					# Groesste Nutzlast, die mit Dont-Fragment noch durchkommt (MTU = Nutzlast + 28)
					$opts = New-Object System.Net.NetworkInformation.PingOptions(128, $true)
					$passes = {
						param ($size)
						try
						{
							$r = $pinger.Send($ip, $TimeoutMs, (New-Object byte[] $size), $opts)
							return ($r.Status -eq [System.Net.NetworkInformation.IPStatus]::Success)
						}
						catch { return $false }
					}
					$low = 548; $high = 8972    # MTU 576 .. 9000
					if (& $passes $high) { $result.PathMtu = $high + 28 }
					elseif (-not (& $passes $low)) { $result.PathMtu = 0 }   # nicht ermittelbar (ICMP gefiltert)
					else
					{
						while ($high - $low -gt 1)
						{
							$mid = [int](($low + $high) / 2)
							if (& $passes $mid) { $low = $mid } else { $high = $mid }
						}
						$result.PathMtu = $low + 28
					}
				}
			}
			finally { $pinger.Dispose() }
			return $result
		}

		# Kennzahlen einer Messreihe (-1 = verloren)
		function _GetSeriesStat
		{
			param ([double[]]$Values)
			$sent = @($Values).Count
			$ok = @($Values | Where-Object { $_ -ge 0 })
			$lossPct = if ($sent -gt 0) { [math]::Round(100.0 * ($sent - $ok.Count) / $sent, 2) } else { 100.0 }

			# laengste Folge verlorener Messungen
			$maxRun = 0; $run = 0
			foreach ($v in $Values) { if ($v -lt 0) { $run++; if ($run -gt $maxRun) { $maxRun = $run } } else { $run = 0 } }

			$stat = [ordered]@{
				Sent = $sent; Received = $ok.Count; LossPercent = $lossPct
				MinMs = $null; AvgMs = $null; MedianMs = $null; P95Ms = $null; MaxMs = $null
				StdDevMs = $null; JitterMs = $null; MaxConsecutiveLoss = $maxRun
			}
			if ($ok.Count -gt 0)
			{
				$sorted = @($ok | Sort-Object)
				$avg = ($sorted | Measure-Object -Average).Average
				$var = 0.0; foreach ($v in $sorted) { $var += [math]::Pow($v - $avg, 2) }
				$mid = [int][math]::Floor(($sorted.Count - 1) / 2)
				$median = if ($sorted.Count % 2) { $sorted[$mid] } else { ($sorted[$mid] + $sorted[$mid + 1]) / 2 }
				$p95Index = [int][math]::Ceiling(0.95 * $sorted.Count) - 1

				# Jitter: Abweichung zwischen aufeinanderfolgenden erfolgreichen Messungen (Reihenfolge der Zeit)
				$jit = 0.0; $jitN = 0
				for ($i = 1; $i -lt $ok.Count; $i++) { $jit += [math]::Abs($ok[$i] - $ok[$i - 1]); $jitN++ }

				$stat.MinMs = [math]::Round($sorted[0], 2)
				$stat.AvgMs = [math]::Round($avg, 2)
				$stat.MedianMs = [math]::Round($median, 2)
				$stat.P95Ms = [math]::Round($sorted[$p95Index], 2)
				$stat.MaxMs = [math]::Round($sorted[-1], 2)
				$stat.StdDevMs = [math]::Round([math]::Sqrt($var / $sorted.Count), 2)
				$stat.JitterMs = if ($jitN -gt 0) { [math]::Round($jit / $jitN, 2) } else { 0.0 }
			}
			[PSCustomObject]$stat
		}

		# Bewertung einer Messreihe -> Befunde
		function _EvaluateSeries
		{
			param ($Stat, [string]$Label, [double]$MaxLoss, [double]$MaxAvg, [double]$MaxJit, [bool]$Blocking)
			$items = New-Object 'System.Collections.Generic.List[object]'
			if ($Stat.Received -eq 0)
			{
				$items.Add([PSCustomObject]@{ Severity = $(if ($Blocking) { 'Critical' } else { 'Info' }); Text = "$Label : no response at all." })
				return $items
			}
			if ($Stat.LossPercent -ge 5) { $items.Add([PSCustomObject]@{ Severity = 'Critical'; Text = "$Label : packet loss $($Stat.LossPercent) %." }) }
			elseif ($Stat.LossPercent -ge $MaxLoss -and $Stat.LossPercent -gt 0) { $items.Add([PSCustomObject]@{ Severity = 'Warning'; Text = "$Label : packet loss $($Stat.LossPercent) % (limit $MaxLoss %)." }) }
			if ($Stat.MaxConsecutiveLoss -ge 3) { $items.Add([PSCustomObject]@{ Severity = 'Warning'; Text = "$Label : $($Stat.MaxConsecutiveLoss) consecutive failed measurements (short outage)." }) }
			if ($Stat.AvgMs -gt $MaxAvg) { $items.Add([PSCustomObject]@{ Severity = 'Warning'; Text = "$Label : average latency $($Stat.AvgMs) ms (limit $MaxAvg ms)." }) }
			if ($Stat.JitterMs -gt $MaxJit) { $items.Add([PSCustomObject]@{ Severity = 'Warning'; Text = "$Label : jitter $($Stat.JitterMs) ms (limit $MaxJit ms)." }) }
			return $items
		}
	}

	process
	{
		foreach ($dest in $Target)
		{
			try
			{
				Invoke-sqmLogging -Message "[$sourceName -> $dest] Measuring ..." -FunctionName $functionName -Level 'INFO'
				$started = Get-Date

				if ($SourceComputer)
				{
					$icArgs = @{
						ComputerName = $SourceComputer
						ScriptBlock  = $measureScript
						ArgumentList = @($dest, [int[]]$ports, $Count, $IntervalMilliseconds, $TimeoutMilliseconds, [bool]$CheckMtu)
						ErrorAction  = 'Stop'
					}
					if ($Credential) { $icArgs.Credential = $Credential }
					$raw = Invoke-Command @icArgs
				}
				else
				{
					$raw = & $measureScript $dest ([int[]]$ports) $Count $IntervalMilliseconds $TimeoutMilliseconds ([bool]$CheckMtu)
				}
				$duration = [math]::Round(((Get-Date) - $started).TotalSeconds, 1)

				if ($raw.Error) { throw $raw.Error }

				$icmpStat = _GetSeriesStat -Values ([double[]]@($raw.Icmp))
				$tcpStats = @(foreach ($p in $ports)
					{
						$s = _GetSeriesStat -Values ([double[]]@($raw.Tcp[[string]$p]))
						$s | Select-Object @{ n = 'Port'; e = { $p } }, *
					})

				$findings = New-Object 'System.Collections.Generic.List[object]'
				$tcpOk = ($tcpStats.Count -gt 0) -and (@($tcpStats | Where-Object { $_.Received -gt 0 }).Count -eq $tcpStats.Count)

				# ICMP blockiert ist nur dann kein Fehler, wenn TCP stabil antwortet
				$icmpBlocking = -not $tcpOk
				foreach ($f in (_EvaluateSeries -Stat $icmpStat -Label 'ICMP' -MaxLoss $MaxLossPercent -MaxAvg $MaxAvgLatencyMs -MaxJit $MaxJitterMs -Blocking $icmpBlocking)) { $findings.Add($f) }
				foreach ($t in $tcpStats)
				{
					foreach ($f in (_EvaluateSeries -Stat $t -Label "TCP $($t.Port)" -MaxLoss $MaxLossPercent -MaxAvg $MaxAvgLatencyMs -MaxJit $MaxJitterMs -Blocking $true)) { $findings.Add($f) }
				}
				if ($icmpStat.Received -eq 0 -and $tcpOk)
				{
					$findings.Add([PSCustomObject]@{ Severity = 'Info'; Text = 'ICMP is filtered; the result rests on the TCP measurements.' })
				}

				if ($CheckMtu)
				{
					if ($raw.PathMtu -eq 0) { $findings.Add([PSCustomObject]@{ Severity = 'Info'; Text = 'Path MTU could not be determined (ICMP filtered or fragmentation-needed blocked).' }) }
					elseif ($raw.PathMtu -lt $MinMtu) { $findings.Add([PSCustomObject]@{ Severity = 'Warning'; Text = "Path MTU is $($raw.PathMtu) (minimum $MinMtu): large packets may fragment or be dropped (VPN/overlay?)." }) }
				}

				$status = if (@($findings | Where-Object Severity -eq 'Critical').Count) { 'Critical' }
				elseif (@($findings | Where-Object Severity -eq 'Warning').Count) { 'Warning' }
				else { 'OK' }

				$message = if ($status -eq 'OK') { "Network path $sourceName -> $dest is stable ($Count measurements over $duration s)." }
				else { "Network path $sourceName -> $dest : $status. " + ((@($findings | Where-Object Severity -ne 'Info') | ForEach-Object { $_.Text }) -join ' ') }

				Invoke-sqmLogging -Message "[$sourceName -> $dest] $message" -FunctionName $functionName `
								  -Level $(if ($status -eq 'OK') { 'INFO' } else { 'WARNING' })

				[PSCustomObject]@{
					Source          = $sourceName
					Target          = $dest
					ResolvedAddress = $raw.Address
					DnsMs           = $raw.DnsMs
					Samples         = $Count
					DurationSeconds = $duration
					Icmp            = $icmpStat
					Tcp             = $tcpStats
					PathMtu         = $(if ($CheckMtu) { $raw.PathMtu } else { $null })
					Status          = $status
					Findings        = @($findings | ForEach-Object { "[$($_.Severity)] $($_.Text)" })
					Message         = $message
				}
			}
			catch
			{
				$errMsg = "Network stability test $sourceName -> $dest failed: $($_.Exception.Message)"
				Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level 'ERROR'
				if ($EnableException) { throw }

				[PSCustomObject]@{
					Source = $sourceName; Target = $dest; ResolvedAddress = $null; DnsMs = $null
					Samples = 0; DurationSeconds = 0; Icmp = $null; Tcp = @(); PathMtu = $null
					Status = 'Error'; Findings = @("[Critical] $errMsg"); Message = $errMsg
				}
			}
		}
	}
}
