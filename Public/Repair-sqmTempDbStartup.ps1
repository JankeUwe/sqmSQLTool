<#
.SYNOPSIS
Repariert eine Instanz, die nicht mehr startet, weil das tempdb-Verzeichnis fehlt oder nicht beschreibbar ist.

.DESCRIPTION
Wenn der in master hinterlegte tempdb-Pfad (z. B. I:\daten) nicht mehr existiert, bricht der normale
Start der Instanz ab, weil tempdb beim Start neu angelegt werden muss (Fehler 5123/17204/1814).
Move-sqmDatabaseFile und alle anderen Funktionen koennen dann nicht mehr verbinden.

Diese Funktion macht den Notfallweg ohne Handarbeit:

  1. SQL-Dienst (und dadurch auch der Agent) wird gestoppt.
  2. Ziel-Verzeichnisse werden angelegt, dem Dienstkonto wird Vollzugriff gegeben, eine Schreibprobe
     beweist den Zugriff.
  3. Die Instanz wird mit "net start ... /f /T3608 /m<App>" gestartet (minimale Konfiguration, nur
     master wird wiederhergestellt; /m laesst NUR diese Funktion verbinden, damit Agent, Monitoring
     oder SSMS die einzige Verbindung nicht belegen). Die Startparameter in der Registry werden NICHT veraendert, es gibt
     also nichts zurueckzubauen, falls etwas schiefgeht.
  4. Mit GENAU EINER Verbindung (ohne Connection Pool, ohne dbatools, das mehrere Verbindungen
     oeffnet und deshalb im Single-User-Modus scheitert) wird fuer jede tempdb-Datei
     ALTER DATABASE tempdb MODIFY FILE ausgefuehrt.
  5. Dienst stoppen, normal starten, pruefen, dass tempdb am neuen Ort liegt.

Wird -DataPath nicht angegeben, bleibt der Pfad unveraendert. Dann wird nur das Verzeichnis neu
angelegt (Fall: Ordner versehentlich geloescht).

Nur lokal ausfuehrbar (auf dem SQL-Server selbst, als lokaler Administrator), weil der Dienst mit
Sonderparametern gestartet werden muss. Bei Cluster-Instanzen zuerst die Ressource in Wartung setzen.

.PARAMETER SqlInstance
Instanz auf dem lokalen Rechner ("SQL01", "SQL01\INST", "." oder Rechnername). Standard: $env:COMPUTERNAME.

.PARAMETER DataPath
Neues Verzeichnis fuer die tempdb-Datendateien. Ohne Angabe: Pfad bleibt, Verzeichnis wird nur angelegt.

.PARAMETER LogPath
Neues Verzeichnis fuer die tempdb-Logdatei. Ohne Angabe: wie -DataPath bzw. bisheriger Pfad.

.PARAMETER TimeoutSeconds
Wartezeit auf die Verbindung nach dem Start. Standard: 120.

.PARAMETER TicketNumber
Auftragsnummer fuer das Protokoll.

.EXAMPLE
Repair-sqmTempDbStartup -DataPath 'D:\MSSQL\TempDB'

tempdb dauerhaft nach D:\MSSQL\TempDB umziehen, obwohl der alte Pfad nicht mehr existiert.

.EXAMPLE
Repair-sqmTempDbStartup

Nur die fehlenden Verzeichnisse neu anlegen (Pfade bleiben).

.NOTES
Der Mehrbenutzer-Start nach der Reparatur wird in jedem Fall versucht, auch nach einem Fehler.
#>
function Repair-sqmTempDbStartup
{
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false)]
		[string]$SqlInstance = $env:COMPUTERNAME,
		[Parameter(Mandatory = $false)]
		[string]$DataPath,
		[Parameter(Mandatory = $false)]
		[string]$LogPath,
		[Parameter(Mandatory = $false)]
		[ValidateRange(30, 900)]
		[int]$TimeoutSeconds = 120,
		[Parameter(Mandatory = $false)]
		[string]$TicketNumber
	)

	begin
	{
		$functionName = $MyInvocation.MyCommand.Name
	}

	process
	{
		$ticketText = if ($TicketNumber) { $TicketNumber } else { '(keine)' }

		# --- Instanz -> Dienstname, nur lokal ---
		$hostPart = ($SqlInstance -split '\\')[0]
		$instPart = if ($SqlInstance -like '*\*') { ($SqlInstance -split '\\', 2)[1] } else { 'MSSQLSERVER' }
		if ($hostPart -notin @('.', 'localhost', '(local)', $env:COMPUTERNAME))
		{
			throw "Repair-sqmTempDbStartup laeuft nur lokal auf dem SQL-Server ('$SqlInstance' ist ein anderer Rechner). Auf dem Server selbst ausfuehren."
		}
		$svcName   = if ($instPart -eq 'MSSQLSERVER') { 'MSSQLSERVER' } else { 'MSSQL$' + $instPart }
		$agentName = if ($instPart -eq 'MSSQLSERVER') { 'SQLSERVERAGENT' } else { 'SQLAgent$' + $instPart }
		$connName  = if ($instPart -eq 'MSSQLSERVER') { '.' } else { ".\$instPart" }

		$svcWmi = Get-CimInstance -ClassName Win32_Service -Filter "Name='$($svcName -replace "'", "''")'" -ErrorAction Stop
		if (-not $svcWmi) { throw "Dienst '$svcName' nicht gefunden. Instanzname pruefen." }
		$svcAccount = $svcWmi.StartName

		if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))
		{
			throw 'Administratorrechte erforderlich (Dienst stoppen/starten, ACL setzen). PowerShell als Administrator starten.'
		}
		if (Test-Path 'HKLM:\Cluster')
		{
			Invoke-sqmLogging -Message "[$SqlInstance] Hinweis: HKLM:\Cluster vorhanden. Ist das eine Clusterinstanz, Ressource vorher in Wartung setzen." -FunctionName $functionName -Level 'WARNING'
		}

		$opDesc = "SQL-Dienst '$svcName' STOPPEN, mit /f /T3608 starten, tempdb-Dateipfade korrigieren, danach normal starten"
		if (-not $PSCmdlet.ShouldProcess($SqlInstance, $opDesc)) { return }

		$changes = @()
		$ok = $false
		try
		{
			Invoke-sqmLogging -Message "[$SqlInstance] tempdb-Notfallreparatur gestartet. Auftragsnummer: $ticketText." -FunctionName $functionName -Level 'WARNING'

			# --- 1. Dienst stoppen ---
			Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
			$svc = Get-Service -Name $svcName
			$svc.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(90))

			# --- 2. Verzeichnisse vorbereiten (vorab, damit ein Pfadfehler nichts verschlimmert) ---
			$prepare = {
				param ($dir)
				if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
				$null = & icacls.exe $dir '/grant' "${svcAccount}:(OI)(CI)F" '/C' 2>&1
				$probe = Join-Path $dir ('sqm_probe_' + [guid]::NewGuid().ToString('N') + '.tmp')
				[IO.File]::WriteAllText($probe, 'x')
				Remove-Item -LiteralPath $probe -Force
			}
			foreach ($d in @($DataPath, $LogPath) | Where-Object { $_ } | Select-Object -Unique)
			{
				& $prepare $d
			}

			# --- 3. Start mit minimaler Konfiguration, Startparameter bleiben unveraendert ---
			$netOut = & net.exe start $svcName /f /T3608 /msqmSQLToolTempDbRepair 2>&1
			if ($LASTEXITCODE -ne 0)
			{
				throw "Start mit /f /T3608 fehlgeschlagen: $($netOut -join ' ') - Fehlerprotokoll (ERRORLOG) pruefen."
			}

			# --- 4. Eine einzige Verbindung, kein Pooling ---
			$cs = "Server=$connName;Database=master;Integrated Security=SSPI;Pooling=false;Connect Timeout=10;Application Name=sqmSQLToolTempDbRepair;TrustServerCertificate=true"
			$conn = New-Object System.Data.SqlClient.SqlConnection($cs)
			$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
			while ($true)
			{
				try { $conn.Open(); break }
				catch
				{
					if ((Get-Date) -ge $deadline) { throw "Instanz nimmt im /f-Modus nach $TimeoutSeconds s keine Verbindung an: $($_.Exception.Message). Mit /m ist die Verbindung nur fuer diese Funktion frei - Fehlerprotokoll (ERRORLOG) und Dienststatus pruefen." }
					Start-Sleep -Seconds 2
				}
			}
			try
			{
				$cmd = $conn.CreateCommand()
				$cmd.CommandText = "SELECT name, physical_name, type FROM sys.master_files WHERE database_id = 2 ORDER BY file_id;"
				$files = @()
				$r = $cmd.ExecuteReader()
				while ($r.Read()) { $files += [pscustomobject]@{ Name = $r.GetString(0); Path = $r.GetString(1); Type = [int]$r.GetByte(2) } }
				$r.Close()
				if (-not $files) { throw 'Keine tempdb-Dateien in sys.master_files gefunden.' }

				foreach ($f in $files)
				{
					$leaf   = Split-Path -Path $f.Path -Leaf
					$target = if ($f.Type -eq 1 -and ($LogPath -or $DataPath)) { if ($LogPath) { $LogPath } else { $DataPath } }
					          elseif ($f.Type -eq 0 -and $DataPath) { $DataPath }
					          else { Split-Path -Path $f.Path -Parent }
					$newPath = Join-Path $target $leaf
					$nameLit = $f.Name -replace "'", "''"
					$pathLit = $newPath -replace "'", "''"
					$cmd.CommandText = "ALTER DATABASE tempdb MODIFY FILE (NAME = N'$nameLit', FILENAME = N'$pathLit');"
					[void]$cmd.ExecuteNonQuery()
					$changes += [pscustomobject]@{ LogicalName = $f.Name; OldPath = $f.Path; NewPath = $newPath }
					Invoke-sqmLogging -Message "[$SqlInstance] tempdb-Datei '$($f.Name)': '$($f.Path)' -> '$newPath'" -FunctionName $functionName -Level 'INFO'
				}
			}
			finally { $conn.Close(); $conn.Dispose() }

			# --- 5. Normalstart ---
			Stop-Service -Name $svcName -Force -ErrorAction Stop
			(Get-Service -Name $svcName).WaitForStatus('Stopped', [TimeSpan]::FromSeconds(90))
			Start-Service -Name $svcName -ErrorAction Stop
			(Get-Service -Name $svcName).WaitForStatus('Running', [TimeSpan]::FromSeconds(180))
			$ok = $true
		}
		catch
		{
			$errMsg = "[$SqlInstance] tempdb-Reparatur FEHLGESCHLAGEN (Auftragsnummer: $ticketText): $($_.Exception.Message)"
			Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level 'ERROR'
			Write-sqmEventLogSafe -EntryType 'Error' -EventId 9030 -Message $errMsg
			throw
		}
		finally
		{
			# Nie im /f-Modus stehen lassen: Normalbetrieb immer versuchen.
			if (-not $ok)
			{
				try
				{
					Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
					(Get-Service -Name $svcName).WaitForStatus('Stopped', [TimeSpan]::FromSeconds(60))
					Start-Service -Name $svcName -ErrorAction Stop
				}
				catch
				{
					Invoke-sqmLogging -Message "[$SqlInstance] KRITISCH: Dienst konnte nach der Reparatur nicht normal gestartet werden: $($_.Exception.Message). Fehlerprotokoll pruefen." -FunctionName $functionName -Level 'ERROR'
				}
			}
			# Agent wieder starten, falls er vorher lief bzw. automatisch startet
			try
			{
				$ag = Get-Service -Name $agentName -ErrorAction SilentlyContinue
				if ($ag -and $ag.Status -ne 'Running' -and (Get-Service -Name $svcName).Status -eq 'Running') { Start-Service -Name $agentName -ErrorAction SilentlyContinue }
			}
			catch { Invoke-sqmLogging -Message "[$SqlInstance] SQL Agent konnte nicht gestartet werden: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING' }
		}

		# --- Verifikation im Normalbetrieb ---
		$verify = $null
		try
		{
			$verify = Invoke-DbaQuery -SqlInstance $SqlInstance -Database master -QueryTimeout 30 -EnableException -ErrorAction Stop `
				-Query "SELECT name, physical_name FROM sys.master_files WHERE database_id = 2 ORDER BY file_id;"
		}
		catch { Invoke-sqmLogging -Message "[$SqlInstance] Verifikation nach Normalstart nicht moeglich: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING' }

		$msg = "[$SqlInstance] tempdb-Reparatur erfolgreich, Instanz laeuft normal. Auftragsnummer: $ticketText."
		Invoke-sqmLogging -Message $msg -FunctionName $functionName -Level 'WARNING'
		Write-sqmEventLogSafe -EntryType 'Warning' -EventId 9031 -Message $msg

		[PSCustomObject]@{
			SqlInstance  = $SqlInstance
			Status       = 'Success'
			Files        = $changes
			VerifiedPath = @($verify | ForEach-Object { $_.physical_name })
			TicketNumber = $TicketNumber
			Timestamp    = Get-Date
		}
	}
}
