<#
.SYNOPSIS
Creates or extends a SQL Server Agent job that runs one or more sqmSQLTool functions as CmdExec
steps, with parameters passed via a generic, reusable wrapper (no PowerShell-source string-
building of parameter values).

.DESCRIPTION
Deploys a single reusable wrapper (generic-invoke.ps1) under the module's jobs folder. The wrapper
imports sqmSQLTool, resolves the target function via Get-Command (acting as an allowlist), loads
its parameters from a per-step .clixml file (Export-Clixml/Import-Clixml - typed values, nothing
string-escaped into generated PowerShell source) and invokes the function via splatting.

Each entry in -Command becomes one CmdExec job step running:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File generic-invoke.ps1 -FunctionName <fn> -ParamsPath <clixml>

Multiple -Command entries chain into one job: steps run in order (OnSuccessAction
'GoToNextStep'), the last step quits with success, and ANY step failing quits the job with
failure immediately (fail-fast - no partial chain continues past a broken step).

Two independent choices, both supported:
  - New job (default) vs. appending step(s) to an existing job (-AppendStep). When appending, the
    previously-last step of the existing job is switched from 'QuitWithSuccess' to 'GoToNextStep'
    (via Set-DbaAgentJobStep -StepName - Set-DbaAgentJobStep has no -StepId parameter) so the
    chain actually reaches the newly appended step(s), instead of silently stopping before them.
  - On-demand (default, no schedule) vs. scheduled (-ScheduleType Daily/Weekly/Monthly), via
    New-DbaAgentSchedule (dbatools), matching New-sqmRestoreTestJob's pattern.

Each target function is validated with Get-Command -Module sqmSQLTool BEFORE anything is written
or created, so a typo in -FunctionName fails immediately instead of at the next scheduled run.

.PARAMETER SqlInstance
SQL Server instance where the job is created/extended and where the wrapper/params files are
written (default: current computer name). Run this ON the target instance - see .NOTES.

.PARAMETER SqlCredential
Optional SQL credential for the connection used to CREATE the job (Get-DbaAgentJob/New-DbaAgentJob/
New-DbaAgentJobStep/New-DbaAgentSchedule/Start-DbaAgentJob). Only needed when Windows-integrated
auth from where you're RUNNING this isn't available (e.g. no domain trust to $SqlInstance) - has no
effect on how the job step itself authenticates once created; see .NOTES for that.

.PARAMETER JobName
Name of the Agent job. Mandatory.

.PARAMETER Command
One or more hashtables describing a step, in execution order. Each entry:
    FunctionName  - mandatory, must be an exported sqmSQLTool function.
    Parameters    - optional hashtable forwarded to the function via splatting. Default: @{}.
    StepName      - optional. Default: the function name, de-duplicated with a counter (_2, _3, ...)
                    if the name already occurs in -Command or, with -AppendStep, in the existing
                    job. An explicitly given StepName that already exists is an error.
    PrimaryOnly   - optional $true: the step only works on the AG primary. On a secondary it
                    ends with success without calling the function, so the same job can be
                    installed on every replica and follows a failover. Checks the replica of
                    Parameters.AvailabilityGroupName, or any AG if that is not set.

.PARAMETER AppendStep
Add the -Command step(s) to an EXISTING job instead of creating a new one. Requires the job to
already exist. New steps are numbered after the current last step.

.PARAMETER Force
When NOT using -AppendStep: replace an existing job of the same name. Ignored with a warning if
combined with -AppendStep.

.PARAMETER ScheduleType
'None' (default, on-demand only), 'Daily', 'Weekly' or 'Monthly'.

.PARAMETER ScheduleTime
Time of day for the schedule, "HH:mm". Default: '02:00'.

.PARAMETER ScheduleDays
Weekday(s) for -ScheduleType Weekly, e.g. 'Monday','Thursday'. Mandatory for Weekly.

.PARAMETER ScheduleDayOfMonth
Day of month (1-28) for -ScheduleType Monthly. Default: 1.

.PARAMETER StartJob
Start the job immediately after creating/extending it.

.PARAMETER SkipAlwaysOnPropagation
By default, when $SqlInstance is a member of an Availability Group, the same job (steps, schedule)
is created on ALL other replicas as well, so it exists on every node and follows a failover. Use
this switch to create the job on $SqlInstance only. On the other replicas an existing job of the
same name is replaced (as with -Force); with -AppendStep the step(s) are appended there, and if the
job does not exist on a replica yet, it is created there with the new step(s) only (warning).
Parameters.SqlInstance entries that equal -SqlInstance are replaced by the replica's own name per
node. Combine with PrimaryOnly = $true for steps that must only work on the current primary.

.PARAMETER EnableException
Throw exceptions immediately instead of logging and returning a result object.

.EXAMPLE
# Single step, on-demand.
New-sqmAgentCommandJob -SqlInstance 'SQL01' -JobName 'sqmCmd_LoginCompare_AG1' -Command @{
    FunctionName = 'Compare-sqmAlwaysOnLogins'
    Parameters   = @{ SqlInstance = 'SQL01'; AvailabilityGroupName = 'AG1'; OnlyDifferences = $true; FailOnDrift = $true; NoReport = $true }
}

.EXAMPLE
# Two steps chained in one job, scheduled daily at 03:00.
New-sqmAgentCommandJob -SqlInstance 'SQL01' -JobName 'sqmCmd_AGMaintenance' -ScheduleType Daily -ScheduleTime '03:00' -Command @(
    @{ FunctionName = 'Compare-sqmAlwaysOnLogins';   Parameters = @{ SqlInstance = 'SQL01'; AvailabilityGroupName = 'AG1'; FailOnDrift = $true } },
    @{ FunctionName = 'Repair-sqmAlwaysOnDatabases'; Parameters = @{ SqlInstance = 'SQL01'; NoReport = $true } }
)

.EXAMPLE
# Append a third step to that same job later.
New-sqmAgentCommandJob -SqlInstance 'SQL01' -JobName 'sqmCmd_AGMaintenance' -AppendStep -Command @{
    FunctionName = 'Get-sqmAlwaysOnHealthReport'
    Parameters   = @{ SqlInstance = 'SQL01' }
}

.EXAMPLE
# No domain trust to the target (e.g. a workgroup lab) - use -SqlCredential for the connection that
# creates the job. Has no effect on how the job step authenticates once it runs (see .NOTES).
$cred = Get-Credential
New-sqmAgentCommandJob -SqlInstance 'SQL01' -SqlCredential $cred -JobName 'sqmCmd_DiskCheck' -Command @{
    FunctionName = 'Get-sqmDiskSpaceReport'
    Parameters   = @{ SqlInstance = 'SQL01'; NoHistory = $true; NoOpen = $true }
}

.NOTES
Requires dbatools, Invoke-sqmLogging (same module).
The wrapper and per-step .clixml parameter files are written to
C:\Program Files\WindowsPowerShell\Modules\sqmSQLTool\jobs\ on the server of $SqlInstance (local, or via the admin share for a
remote server - the module must be installed there). The .clixml name contains the instance name, so several
instances on one server do not overwrite each other.
Auth model matches New-sqmRestoreDatabaseJob/New-sqmAlwaysOnRepairJob: no SQL credential is
embedded - the job step runs as the SQL Agent service account (or an assigned job step proxy),
which therefore needs whatever rights the target function(s) require.
Do NOT put PSCredential/SecureString values into -Parameters: Export-Clixml encrypts SecureString
via DPAPI for the CURRENT Windows account only, and the job step may run as a different account
(service account / proxy) that cannot decrypt it. Use a dedicated Agent proxy (New-sqmAgentProxy)
with Windows-Auth instead.
#>
function New-sqmAgentCommandJob
{
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false)]
		[string]$SqlInstance = $env:COMPUTERNAME,

		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,

		[Parameter(Mandatory = $true)]
		[string]$JobName,

		[Parameter(Mandatory = $true)]
		[hashtable[]]$Command,

		[Parameter(Mandatory = $false)]
		[switch]$AppendStep,

		[Parameter(Mandatory = $false)]
		[switch]$Force,

		[Parameter(Mandatory = $false)]
		[ValidateSet('None', 'Daily', 'Weekly', 'Monthly')]
		[string]$ScheduleType = 'None',

		[Parameter(Mandatory = $false)]
		[string]$ScheduleTime = '02:00',

		[Parameter(Mandatory = $false)]
		[string[]]$ScheduleDays,

		[Parameter(Mandatory = $false)]
		[ValidateRange(1, 28)]
		[int]$ScheduleDayOfMonth = 1,

		[Parameter(Mandatory = $false)]
		[switch]$StartJob,

		[Parameter(Mandatory = $false)]
		[switch]$SkipAlwaysOnPropagation,

		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	begin
	{
		$functionName = $MyInvocation.MyCommand.Name

		if (-not (Get-Module -ListAvailable -Name dbatools))
		{
			$msg = "dbatools-Modul nicht gefunden. Bitte installieren: Install-Module dbatools"
			Invoke-sqmLogging -Message $msg -FunctionName $functionName -Level 'ERROR'
			if ($EnableException) { throw $msg }
			Write-Error $msg
			return
		}

		if ($AppendStep -and $Force)
		{
			$msg = "-Force wird bei -AppendStep ignoriert (es wird an den vorhandenen Job angehaengt, nichts ersetzt)."
			Write-Warning $msg
			Invoke-sqmLogging -Message $msg -FunctionName $functionName -Level 'WARNING'
		}

		if ($ScheduleType -eq 'Weekly' -and -not $ScheduleDays)
		{
			$msg = "-ScheduleType Weekly erfordert -ScheduleDays."
			Invoke-sqmLogging -Message $msg -FunctionName $functionName -Level 'ERROR'
			if ($EnableException) { throw $msg }
			Write-Error $msg
			return
		}

		Invoke-sqmLogging -Message "Starte $functionName auf $SqlInstance fuer Job '$JobName'." -FunctionName $functionName -Level 'INFO'
	}

	process
	{
		try
		{
			$connParams = @{ SqlInstance = $SqlInstance }
			if ($SqlCredential) { $connParams['SqlCredential'] = $SqlCredential }

			# ------------------------------------------------------------------
			# 1. -Command validieren UND gegen das Modul aufloesen (Allowlist). Laeuft komplett
			#    VOR jeder Aenderung an Job/Dateisystem - ein Tippfehler im Funktionsnamen bricht
			#    hier sofort ab, nicht erst beim naechtlichen Joblauf.
			# ------------------------------------------------------------------
			$resolved = [System.Collections.Generic.List[PSCustomObject]]::new()
			$usedStepNames = @{}

			# Bei -AppendStep: vorhandene Stepnamen des Jobs vorbelegen, sonst scheitert das Anhaengen
			# desselben Befehls mit "StepName existiert bereits".
			$existingStepNames = @{}
			if ($AppendStep)
			{
				$preSteps = Get-DbaAgentJobStep @connParams -Job $JobName -ErrorAction SilentlyContinue
				foreach ($ps in @($preSteps)) { if ($ps -and $ps.Name) { $existingStepNames[[string]$ps.Name] = $true } }
			}

			foreach ($entry in $Command)
			{
				if (-not $entry.ContainsKey('FunctionName') -or [string]::IsNullOrWhiteSpace([string]$entry['FunctionName']))
				{
					throw "Jeder -Command-Eintrag braucht 'FunctionName'."
				}

				$fn = [string]$entry['FunctionName']
				$cmdInfo = Get-Command -Name $fn -Module sqmSQLTool -ErrorAction SilentlyContinue
				if (-not $cmdInfo)
				{
					throw "Funktion '$fn' ist keine exportierte sqmSQLTool-Funktion (Tippfehler?)."
				}

				$stepParams = if ($entry.ContainsKey('Parameters') -and $entry['Parameters']) { $entry['Parameters'] } else { @{} }

				$explicitName = ($entry.ContainsKey('StepName') -and $entry['StepName'])
				$baseName = if ($explicitName) { [string]$entry['StepName'] } else { $fn }
				$stepName = $baseName

				if ($explicitName)
				{
					# Ausdruecklich vergebener Name: Kollision ist ein Fehler, nicht still umbenennen.
					if ($usedStepNames.ContainsKey($stepName) -or $existingStepNames.ContainsKey($stepName))
					{
						throw "StepName '$stepName' existiert bereits im Job '$JobName' bzw. doppelt in -Command. Anderen StepName waehlen."
					}
				}
				else
				{
					# Abgeleiteter Name: Zaehler anhaengen, bis er weder in -Command noch im Job vorkommt.
					$n = 1
					while ($usedStepNames.ContainsKey($stepName) -or $existingStepNames.ContainsKey($stepName))
					{
						$n++
						$stepName = "$baseName`_$n"
					}
				}
				$usedStepNames[$stepName] = 1

				$resolved.Add([PSCustomObject]@{
					FunctionName = $fn
					Parameters   = $stepParams
					StepName     = $stepName
					PrimaryOnly  = ($entry.ContainsKey('PrimaryOnly') -and [bool]$entry['PrimaryOnly'])
				})
			}

			# ------------------------------------------------------------------
			# 2. jobs-Verzeichnis sicherstellen + generischen Wrapper deployen (identisch fuer
			#    JEDE Zielfunktion, deshalb bei jedem Aufruf ueberschrieben statt bedingt neu
			#    geschrieben - so bleibt nie ein alter Stand liegen).
			# ------------------------------------------------------------------
			$modulePath = 'C:\Program Files\WindowsPowerShell\Modules\sqmSQLTool'
			$jobsDir = Join-Path $modulePath 'jobs'

			# Zielserver und Instanzname ermitteln. Die Dateien muessen auf dem Server liegen, auf dem
			# der Agent den Job ausfuehrt: lokal direkt, sonst ueber die Admin-Freigabe (C$). Ohne das
			# lag bei einer Remote-Anlage die .clixml auf dem falschen Rechner (Step: Datei nicht gefunden).
			$targetHost = $env:COMPUTERNAME
			$instanceTag = 'MSSQLSERVER'
			try
			{
				$ti = Invoke-DbaQuery @connParams -Database master -EnableException -Query "SELECT CAST(SERVERPROPERTY('ComputerNamePhysicalNetBIOS') AS nvarchar(128)) AS HostName, CAST(ISNULL(SERVERPROPERTY('InstanceName'), N'MSSQLSERVER') AS nvarchar(128)) AS InstanceName"
				if ($ti.HostName) { $targetHost = [string]$ti.HostName }
				if ($ti.InstanceName) { $instanceTag = [string]$ti.InstanceName }
			}
			catch
			{
				Invoke-sqmLogging -Message "Zielserver/Instanz nicht ermittelbar, nehme lokal an: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING'
			}

			$writeJobsDir = $jobsDir
			if ($targetHost -ne $env:COMPUTERNAME)
			{
				$writeJobsDir = "\\$targetHost\" + ($jobsDir -replace '^([A-Za-z]):', '$1$')
				if (-not (Test-Path -LiteralPath (Split-Path $writeJobsDir -Parent)))
				{
					throw "Das Modul sqmSQLTool ist auf '$targetHost' nicht erreichbar ($(Split-Path $writeJobsDir -Parent)). Modul dort installieren und Admin-Freigabe/Rechte pruefen."
				}
			}
			if (-not (Test-Path -LiteralPath $writeJobsDir))
			{
				New-Item -ItemType Directory -Path $writeJobsDir -Force -ErrorAction Stop | Out-Null
			}

			$genericInvokePath = Join-Path $jobsDir 'generic-invoke.ps1'
			$genericInvokeWritePath = Join-Path $writeJobsDir 'generic-invoke.ps1'
			$genericInvoke = @'
param(
    [Parameter(Mandatory)][string]$FunctionName,
    [Parameter(Mandatory)][string]$ParamsPath,
    [switch]$PrimaryOnly
)
$ErrorActionPreference = 'Stop'
# Unbeaufsichtigt: keine Update-Pruefung beim Modulimport (haengt ohne Netz/Share ohne Log und Fehler).
$env:SQMSQLTOOL_SKIP_AUTO_UPDATE = '1'
# Spur im Step-Ausgabetext/Jobverlauf: zeigt, ob der Wrapper ueberhaupt startet und wo er steht.
Write-Output ("[{0:HH:mm:ss}] {1}: Start" -f (Get-Date), $FunctionName)
Import-Module sqmSQLTool
Write-Output ("[{0:HH:mm:ss}] Modul geladen" -f (Get-Date))

$cmd = Get-Command -Name $FunctionName -Module sqmSQLTool -ErrorAction Stop
$params = Import-Clixml -Path $ParamsPath

# -PrimaryOnly: derselbe Job liegt auf allen AG-Knoten, arbeitet aber nur auf dem Primary.
# Auf einem Secondary endet der Step mit Erfolg, damit der Job nach einem Failover nicht rot wird.
if ($PrimaryOnly) {
    $inst = if ($params.ContainsKey('SqlInstance') -and $params['SqlInstance']) { [string]$params['SqlInstance'] } else { $env:COMPUTERNAME }
    $q = "SELECT COUNT(*) AS n FROM sys.dm_hadr_availability_replica_states ars JOIN sys.availability_groups ag ON ag.group_id = ars.group_id WHERE ars.is_local = 1 AND ars.role = 1"
    if ($params.ContainsKey('AvailabilityGroupName') -and $params['AvailabilityGroupName']) {
        $q += " AND ag.name = N'" + ([string]$params['AvailabilityGroupName'] -replace "'", "''") + "'"
    }
    $n = (Invoke-DbaQuery -SqlInstance $inst -Query $q -EnableException).n
    if ($n -eq 0) {
        Write-Output "PrimaryOnly: '$inst' ist hier nicht Primary - $FunctionName uebersprungen."
        exit 0
    }
}

foreach ($opt in 'EnableException', 'Confirm') {
    if ($cmd.Parameters.ContainsKey($opt) -and -not $params.ContainsKey($opt)) {
        $params[$opt] = if ($opt -eq 'Confirm') { $false } else { $true }
    }
}

Write-Output ("[{0:HH:mm:ss}] Rufe {1} auf" -f (Get-Date), $FunctionName)
& $FunctionName @params | Out-String -Width 200 | Write-Output
Write-Output ("[{0:HH:mm:ss}] Fertig" -f (Get-Date))
exit 0
'@

			if ($PSCmdlet.ShouldProcess($genericInvokeWritePath, "Generischen Wrapper schreiben"))
			{
				# UTF-8 MIT BOM (Windows PowerShell 5.1 liest das Skript sonst evtl. falsch)
				[System.IO.File]::WriteAllText($genericInvokeWritePath, $genericInvoke, (New-Object System.Text.UTF8Encoding($true)))
			}

			# ------------------------------------------------------------------
			# 3. Vorhandenen Job pruefen: anlegen, ersetzen oder erweitern.
			# ------------------------------------------------------------------
			$existingJob = Get-DbaAgentJob @connParams -Job $JobName -ErrorAction SilentlyContinue
			$startStepId = 1

			if ($AppendStep)
			{
				if (-not $existingJob)
				{
					throw "-AppendStep gesetzt, aber Job '$JobName' existiert nicht auf '$SqlInstance'."
				}

				$existingSteps = Get-DbaAgentJobStep @connParams -Job $JobName -ErrorAction Stop
				$lastStep = $existingSteps | Sort-Object -Property ID -Descending | Select-Object -First 1
				$startStepId = $lastStep.ID + 1

				if ($lastStep.OnSuccessAction -eq 'QuitWithSuccess')
				{
					if ($PSCmdlet.ShouldProcess("$SqlInstance / $JobName / $($lastStep.Name)", "OnSuccessAction auf 'GoToNextStep' umstellen, damit die Kette die neuen Steps erreicht"))
					{
						# Set-DbaAgentJobStep hat KEIN -StepId - Steps werden ueber -StepName adressiert.
						Set-DbaAgentJobStep @connParams -Job $JobName -StepName $lastStep.Name -OnSuccessAction GoToNextStep -ErrorAction Stop -EnableException | Out-Null
						Invoke-sqmLogging -Message "Bisher letzter Step '$($lastStep.Name)' auf GoToNextStep umgestellt (Anhaengen neuer Steps)." -FunctionName $functionName -Level 'INFO'
					}
				}
			}
			else
			{
				if ($existingJob -and -not $Force)
				{
					throw "Job '$JobName' existiert bereits auf '$SqlInstance'. Verwende -Force zum Ersetzen oder -AppendStep zum Erweitern."
				}
				if ($existingJob -and $Force)
				{
					if ($PSCmdlet.ShouldProcess($JobName, "Vorhandenen Job ersetzen (-Force)"))
					{
						Remove-DbaAgentJob @connParams -Job $JobName -Confirm:$false -ErrorAction Stop -EnableException
						Invoke-sqmLogging -Message "Vorhandener Job '$JobName' entfernt (-Force)." -FunctionName $functionName -Level 'WARNING'
					}
				}

				if ($PSCmdlet.ShouldProcess("$SqlInstance / $JobName", "SQL-Agent-Job anlegen"))
				{
					$fnList = ($resolved | ForEach-Object { $_.FunctionName }) -join ', '
					New-DbaAgentJob @connParams -Job $JobName `
						-Description "sqmSQLTool-Befehlskette ($fnList) via New-sqmAgentCommandJob" `
						-ErrorAction Stop -EnableException | Out-Null
				}
			}

			# ------------------------------------------------------------------
			# 4. Pro -Command-Eintrag: Parameter serialisieren (Export-Clixml - typisiert, kein
			#    Escaping in generiertem Code noetig) und CmdExec-Step anlegen. Steps werden per
			#    'GoToNextStep' verkettet, der letzte quittiert mit Erfolg; jeder Step beendet den
			#    Job bei Fehler sofort (Fail-Fast - keine Fortsetzung nach einem gebrochenen Step).
			# ------------------------------------------------------------------
			$psExePath = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
			$stepId = $startStepId
			$createdSteps = [System.Collections.Generic.List[PSCustomObject]]::new()

			for ($i = 0; $i -lt $resolved.Count; $i++)
			{
				$entry = $resolved[$i]
				$isLast = ($i -eq $resolved.Count - 1)

				# Instanzname im Dateinamen: mehrere Instanzen auf einem Server (je eine AG) mit gleichem
				# Jobnamen ueberschrieben sich sonst gegenseitig die Parameterdatei.
				$safeName = ($JobName + '_' + $instanceTag + '_' + $entry.StepName) -replace '[\\/:*?"<>|]', '_'
				$paramsPath = Join-Path $jobsDir "$safeName.clixml"
				$paramsWritePath = Join-Path $writeJobsDir "$safeName.clixml"

				if ($PSCmdlet.ShouldProcess($paramsWritePath, "Parameter fuer Step '$($entry.StepName)' serialisieren"))
				{
					$entry.Parameters | Export-Clixml -Path $paramsWritePath -Force
				}

				# WICHTIG: NICHT '$command' nennen - kollidiert case-insensitiv mit dem typisierten
				# Pflichtparameter '$Command' ([hashtable[]]). PowerShell erzwingt bei jeder
				# Zuweisung an eine parametertypisierte Variable weiterhin deren Typ; ein String
				# wuerde hier mit "Cannot convert ... to Hashtable[]" abbrechen.
				$stepCommand = "$psExePath -NoProfile -ExecutionPolicy Bypass -File `"$genericInvokePath`" -FunctionName `"$($entry.FunctionName)`" -ParamsPath `"$paramsPath`""
				if ($entry.PrimaryOnly) { $stepCommand += ' -PrimaryOnly' }
				$onSuccess = if ($isLast) { 'QuitWithSuccess' } else { 'GoToNextStep' }

				if ($PSCmdlet.ShouldProcess("$SqlInstance / $JobName", "Step '$($entry.StepName)' (StepId $stepId) anlegen"))
				{
					New-DbaAgentJobStep @connParams -Job $JobName -StepId $stepId `
						-StepName $entry.StepName -Subsystem 'CmdExec' -Command $stepCommand `
						-OnSuccessAction $onSuccess -OnFailAction 'QuitWithFailure' -ErrorAction Stop -EnableException | Out-Null
				}

				$createdSteps.Add([PSCustomObject]@{
					StepId       = $stepId
					StepName     = $entry.StepName
					FunctionName = $entry.FunctionName
					ParamsPath   = $paramsPath
				})

				$stepId++
			}

			# ------------------------------------------------------------------
			# 5. Schedule optional anlegen (New-DbaAgentSchedule statt roher T-SQL - gleiches
			#    Muster wie New-sqmRestoreTestJob).
			# ------------------------------------------------------------------
			$scheduleName = $null
			if ($ScheduleType -ne 'None')
			{
				$timeNormal = $ScheduleTime -replace ':', ''
				$startTime = if ($timeNormal.Length -eq 4) { "${timeNormal}00" } else { $timeNormal }
				$scheduleName = "sch_$JobName"

				$schedParams = $connParams.Clone()
				$schedParams['Job']       = $JobName
				$schedParams['Schedule']  = $scheduleName
				$schedParams['Force']     = $true
				$schedParams['StartTime'] = $startTime

				switch ($ScheduleType)
				{
					'Daily' {
						$schedParams['FrequencyType'] = 'Daily'
						$schedParams['FrequencyInterval'] = 1
						$schedInfo = "taeglich um $ScheduleTime"
					}
					'Weekly' {
						$schedParams['FrequencyType'] = 'Weekly'
						$schedParams['FrequencyInterval'] = $ScheduleDays
						$schedParams['FrequencyRecurrenceFactor'] = 1
						$schedInfo = "woechentlich $($ScheduleDays -join '/') um $ScheduleTime"
					}
					'Monthly' {
						$schedParams['FrequencyType'] = 'Monthly'
						$schedParams['FrequencyInterval'] = $ScheduleDayOfMonth
						$schedParams['FrequencyRecurrenceFactor'] = 1
						$schedInfo = "monatlich am $ScheduleDayOfMonth. um $ScheduleTime"
					}
				}

				if ($PSCmdlet.ShouldProcess("$SqlInstance / $JobName", "Zeitplan '$scheduleName' ($schedInfo) anlegen"))
				{
					New-DbaAgentSchedule @schedParams -ErrorAction Stop -EnableException | Out-Null
					Invoke-sqmLogging -Message "Zeitplan '$scheduleName': $schedInfo." -FunctionName $functionName -Level 'INFO'
				}
			}

			# ------------------------------------------------------------------
			# 6. Optional: Job sofort starten.
			# ------------------------------------------------------------------
			$started = $false
			if ($StartJob)
			{
				if ($PSCmdlet.ShouldProcess($JobName, "Job sofort starten"))
				{
					Start-DbaAgentJob @connParams -Job $JobName -ErrorAction Stop -EnableException | Out-Null
					$started = $true
					Invoke-sqmLogging -Message "Job '$JobName' wurde gestartet." -FunctionName $functionName -Level 'INFO'
				}
			}

			$modeText = if ($AppendStep) { 'AppendStep' } else { 'NewJob' }
			Invoke-sqmLogging -Message "$functionName fuer Job '$JobName' abgeschlossen ($($createdSteps.Count) Step(s), Mode: $modeText)." -FunctionName $functionName -Level 'INFO'

			# ------------------------------------------------------------------
			# 7. AlwaysOn: Job auf allen anderen Replicas anlegen, damit er auf jedem Knoten existiert
			#    und einem Failover folgt (gleiches Muster wie New-sqmOlaUsrDbBackupJob).
			# ------------------------------------------------------------------
			$replicaResults = [System.Collections.Generic.List[PSCustomObject]]::new()
			if (-not $SkipAlwaysOnPropagation)
			{
				$secondaries = @()
				try
				{
					$secondaries = @(Invoke-DbaQuery @connParams -Database master -EnableException -Query "SELECT r.replica_server_name FROM sys.availability_replicas r WHERE r.replica_server_name <> @@SERVERNAME" |
						Where-Object { $_.replica_server_name })
				}
				catch
				{
					Invoke-sqmLogging -Message "AlwaysOn-Replicas nicht ermittelbar, nur $SqlInstance bearbeitet: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING'
				}

				foreach ($sec in $secondaries)
				{
					$secName = [string]$sec.replica_server_name
					try
					{
						# -Command je Replica klonen; SqlInstance-Werte, die auf diesen Knoten zeigen, auf den
						# jeweiligen Replica-Namen umbiegen (sonst fragt der Job auf Knoten B Knoten A).
						$secCommand = foreach ($c in $Command)
						{
							$cc = $c.Clone()
							if ($cc.ContainsKey('Parameters') -and $cc['Parameters'])
							{
								$cp = $cc['Parameters'].Clone()
								if ($cp.ContainsKey('SqlInstance') -and [string]$cp['SqlInstance'] -eq $SqlInstance) { $cp['SqlInstance'] = $secName }
								$cc['Parameters'] = $cp
							}
							$cc
						}

						$secConn = @{ SqlInstance = $secName }
						if ($SqlCredential) { $secConn['SqlCredential'] = $SqlCredential }
						$secHasJob = [bool](Get-DbaAgentJob @secConn -Job $JobName -ErrorAction SilentlyContinue)

						$secParams = @{
							SqlInstance             = $secName
							JobName                 = $JobName
							Command                 = @($secCommand)
							SkipAlwaysOnPropagation = $true
							ScheduleType            = $ScheduleType
							ScheduleTime            = $ScheduleTime
							ScheduleDayOfMonth      = $ScheduleDayOfMonth
							EnableException         = $true
						}
						if ($ScheduleDays)    { $secParams['ScheduleDays'] = $ScheduleDays }
						if ($SqlCredential)   { $secParams['SqlCredential'] = $SqlCredential }
						if ($StartJob)        { $secParams['StartJob'] = $true }
						if ($AppendStep -and $secHasJob) { $secParams['AppendStep'] = $true }
						elseif ($AppendStep)
						{
							Write-Warning "Job '$JobName' existiert auf Replica '$secName' nicht - wird dort nur mit dem neuen Step angelegt."
							Invoke-sqmLogging -Message "AlwaysOn: Job '$JobName' fehlt auf '$secName', wird nur mit den neuen Steps angelegt." -FunctionName $functionName -Level 'WARNING'
						}
						else { $secParams['Force'] = $true }

						Invoke-sqmLogging -Message "AlwaysOn: Propagiere Job '$JobName' auf Replica '$secName'." -FunctionName $functionName -Level 'INFO'
						$sr = New-sqmAgentCommandJob @secParams
						$replicaResults.Add([PSCustomObject]@{ SqlInstance = $secName; Status = 'Success'; Steps = $sr.Steps; Message = $null })
					}
					catch
					{
						$m = "AlwaysOn: Propagierung auf '$secName' fehlgeschlagen: $($_.Exception.Message)"
						Invoke-sqmLogging -Message $m -FunctionName $functionName -Level 'ERROR'
						Write-Warning $m
						$replicaResults.Add([PSCustomObject]@{ SqlInstance = $secName; Status = 'Failed'; Steps = @(); Message = $_.Exception.Message })
					}
				}
			}

			$overall = if ($replicaResults | Where-Object { $_.Status -eq 'Failed' }) { 'PartialSuccess' } else { 'Success' }

			return [PSCustomObject]@{
				SqlInstance  = $SqlInstance
				JobName      = $JobName
				Mode         = $modeText
				Steps        = $createdSteps
				ScheduleName = $scheduleName
				Started      = $started
				Replicas     = $replicaResults
				Status       = $overall
				Timestamp    = Get-Date
			}
		}
		catch
		{
			$errMsg = "Fehler in ${functionName}: $($_.Exception.Message)"
			Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level 'ERROR'
			if ($EnableException) { throw }
			Write-Error $errMsg
			return [PSCustomObject]@{
				SqlInstance = $SqlInstance
				JobName     = $JobName
				Status      = 'Failed'
				Message     = $errMsg
				Timestamp   = Get-Date
			}
		}
	}
}
