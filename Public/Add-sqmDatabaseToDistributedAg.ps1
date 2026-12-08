<#
.SYNOPSIS
    Adds a database to a Distributed AlwaysOn Availability Group.

.DESCRIPTION
    Performs the following steps:
    1. Creates full backup of source database
    2. Backs up transaction log
    3. Restores database to secondary cluster
    4. Joins database to secondary AG
    5. Adds database to Distributed AG
    6. Monitors synchronization

    Requires:
    - Source database on primary AG
    - Secondary AG already configured
    - Distributed AG relationship established

.PARAMETER SqlInstance
    Primary SQL Server instance. Default: current computer name.

.PARAMETER AvailabilityGroupName
    Name of the Distributed AG.

.PARAMETER DatabaseName
    Name of the database to add.

.PARAMETER SecondaryInstance
    Secondary SQL Server instance where database will be restored.

.PARAMETER BackupPath
    Path for full and log backups. Default: C:\Backups

.PARAMETER SourceAvailabilityGroupName
    Name of the source (primary side) AG. Together with TargetAvailabilityGroupName this selects
    the correct Distributed AG procedure: the database is added to the source AG on the primary
    and, for Manual seeding, restored WITH NORECOVERY on the target primary and joined to the
    TARGET AG (a database can never be joined to the Distributed AG name itself). With Automatic
    seeding only the source AG gets the database; the target forwarder seeds it by itself.

.PARAMETER TargetAvailabilityGroupName
    Name of the target AG on SecondaryInstance. When omitted the legacy behaviour is used.

.PARAMETER SeedingMode
    'Manual' (default) or 'Automatic'. Only used together with TargetAvailabilityGroupName.

.PARAMETER SqlCredential
    Optional PSCredential for the connection.

.PARAMETER EnableException
    Throw exceptions immediately.

.EXAMPLE
    Add-sqmDatabaseToDistributedAg -SqlInstance "SQL01" -AvailabilityGroupName "MyDAG" -DatabaseName "MyDb" -SecondaryInstance "DR-SQL01"

.NOTES
    Author:       MSSQLTools
    Requires:     dbatools, sufficient backup storage
#>
function Add-sqmDatabaseToDistributedAg
{
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false, ValueFromPipeline = $true)]
		[string]$SqlInstance = $env:COMPUTERNAME,
		[Parameter(Mandatory = $true)]
		[string]$AvailabilityGroupName,
		[Parameter(Mandatory = $true)]
		[string]$DatabaseName,
		[Parameter(Mandatory = $true)]
		[string]$SecondaryInstance,
		[Parameter(Mandatory = $false)]
		[string]$BackupPath = "C:\Backups",
		[Parameter(Mandatory = $false)]
		[string]$SourceAvailabilityGroupName,
		[Parameter(Mandatory = $false)]
		[string]$TargetAvailabilityGroupName,
		[Parameter(Mandatory = $false)]
		[ValidateSet('Automatic', 'Manual')]
		[string]$SeedingMode = 'Manual',
		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,
		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	begin
	{
		$functionName = $MyInvocation.MyCommand.Name
		Invoke-sqmLogging -Message "Starting $functionName for DB=$DatabaseName to AG=$AvailabilityGroupName" -FunctionName $functionName -Level "INFO"

		if (-not (Test-Path $BackupPath))
		{
			New-Item -ItemType Directory -Path $BackupPath -Force | Out-Null
		}
	}

	process
	{
		$connParams = @{ SqlInstance = $SqlInstance }
		if ($SqlCredential) { $connParams['SqlCredential'] = $SqlCredential }

		$stepResults = [System.Collections.Generic.List[PSCustomObject]]::new()
		$timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

		if (-not $PSCmdlet.ShouldProcess("$SqlInstance -> $SecondaryInstance", "Add database [$DatabaseName] to Distributed AG [$AvailabilityGroupName]"))
		{
			return [PSCustomObject]@{ Status = 'WHATIF'; DatabaseName = $DatabaseName; AvailabilityGroup = $AvailabilityGroupName; Steps = $stepResults }
		}

		# ---- Korrekter Distributed-AG-Ablauf (Quell-AG + Ziel-AG bekannt) ----
		if ($SourceAvailabilityGroupName -and $TargetAvailabilityGroupName)
		{
			$secConn = @{ SqlInstance = $SecondaryInstance }
			if ($SqlCredential) { $secConn['SqlCredential'] = $SqlCredential }
			try
			{
				# 1) Datenbank in Quell-AG aufnehmen (falls noch nicht Mitglied)
				$member = Invoke-DbaQuery -EnableException @connParams -Query @"
SELECT COUNT(*) AS C FROM sys.availability_databases_cluster adc
JOIN sys.availability_groups ag ON ag.group_id = adc.group_id
WHERE ag.name = @ag AND adc.database_name = @db
"@ -SqlParameters @{ ag = $SourceAvailabilityGroupName; db = $DatabaseName }
				if ([int]$member.C -eq 0)
				{
					Invoke-DbaQuery -EnableException @connParams -Query "ALTER AVAILABILITY GROUP [$SourceAvailabilityGroupName] ADD DATABASE [$DatabaseName]"
					$stepResults.Add([PSCustomObject]@{ Step = 'Add to Source AG'; Status = 'OK'; Details = "[$DatabaseName] -> [$SourceAvailabilityGroupName]" })
				}
				else
				{
					$stepResults.Add([PSCustomObject]@{ Step = 'Add to Source AG'; Status = 'SKIPPED'; Details = 'Database is already a member of the source AG' })
				}
				Write-Information -MessageData ([PSCustomObject]@{ Step = 'Add to Source AG'; Status = 'OK' }) -Tags 'sqmStep'

				if ($SeedingMode -eq 'Manual')
				{
					# 2) Full + Log Backup auf Quelle, Restore NORECOVERY auf Ziel-Primary
					$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
					$bak = Join-Path $BackupPath "$DatabaseName-$stamp.bak"
					$trn = Join-Path $BackupPath "$DatabaseName-$stamp.trn"
					Invoke-DbaQuery -EnableException @connParams -Query "BACKUP DATABASE [$DatabaseName] TO DISK = @p WITH COMPRESSION, INIT, CHECKSUM" -SqlParameters @{ p = $bak }
					Invoke-DbaQuery -EnableException @connParams -Query "BACKUP LOG [$DatabaseName] TO DISK = @p WITH COMPRESSION, INIT, CHECKSUM" -SqlParameters @{ p = $trn }
					$stepResults.Add([PSCustomObject]@{ Step = 'Backup'; Status = 'OK'; Details = "$bak / $trn" })
					Write-Information -MessageData ([PSCustomObject]@{ Step = 'Backup'; Status = 'OK' }) -Tags 'sqmStep'

					# Dateipfade: Fehlt das Quellverzeichnis auf dem Ziel (andere Laufwerksbuchstaben), wird mit
					# MOVE in die Standardpfade des Ziels restauriert. Ohne MOVE scheitert RESTORE sonst.
					$moveClause = ''
					$moveInfo = @()
					$tgtDef = Invoke-DbaQuery -EnableException @secConn -Query "SELECT CONVERT(nvarchar(512), SERVERPROPERTY('InstanceDefaultDataPath')) AS D, CONVERT(nvarchar(512), SERVERPROPERTY('InstanceDefaultLogPath')) AS L" | Select-Object -First 1
					$fileList = @(Invoke-DbaQuery -EnableException @secConn -QueryTimeout 0 -Query 'RESTORE FILELISTONLY FROM DISK = @p' -SqlParameters @{ p = $bak })
					foreach ($f in $fileList)
					{
						$srcPath = [string]$f.PhysicalName
						$srcDir = [System.IO.Path]::GetDirectoryName($srcPath)
						$dirRow = Invoke-DbaQuery -EnableException @secConn -Query 'DECLARE @t TABLE (FileExists int, IsDir int, ParentExists int); INSERT @t EXEC master.dbo.xp_fileexist @d; SELECT IsDir FROM @t' -SqlParameters @{ d = $srcDir } | Select-Object -First 1
						if ($dirRow -and $dirRow.IsDir -eq 1) { continue }
						$defDir = if ([string]$f.Type -eq 'L') { [string]$tgtDef.L } else { [string]$tgtDef.D }
						if (-not $defDir) { throw "Directory '$srcDir' does not exist on [$SecondaryInstance] and the instance has no default path to restore '$($f.LogicalName)' into." }
						$newPath = $defDir.TrimEnd('\') + '\' +[System.IO.Path]::GetFileName($srcPath)
						$moveClause += ", MOVE N'" + ([string]$f.LogicalName).Replace("'", "''") + "' TO N'" + $newPath.Replace("'", "''") + "'"
						$moveInfo += "$($f.LogicalName) -> $newPath"
					}
					if ($moveInfo.Count -gt 0) { $stepResults.Add([PSCustomObject]@{ Step = 'Relocate files'; Status = 'OK'; Details = ($moveInfo -join '; ') }) }
					Invoke-DbaQuery -EnableException @secConn -QueryTimeout 0 -Query "RESTORE DATABASE [$DatabaseName] FROM DISK = @p WITH NORECOVERY, REPLACE$moveClause" -SqlParameters @{ p = $bak }
					Invoke-DbaQuery -EnableException @secConn -QueryTimeout 0 -Query "RESTORE LOG [$DatabaseName] FROM DISK = @p WITH NORECOVERY" -SqlParameters @{ p = $trn }
					$stepResults.Add([PSCustomObject]@{ Step = 'Restore NORECOVERY'; Status = 'OK'; Details = "on [$SecondaryInstance]" })
					Write-Information -MessageData ([PSCustomObject]@{ Step = 'Restore NORECOVERY'; Status = 'OK' }) -Tags 'sqmStep'

					# 3) Join an die ZIEL-AG (nicht an die Distributed AG)
					Invoke-DbaQuery -EnableException @secConn -Query "ALTER DATABASE [$DatabaseName] SET HADR AVAILABILITY GROUP = [$TargetAvailabilityGroupName]"
					$stepResults.Add([PSCustomObject]@{ Step = 'Join Target AG'; Status = 'OK'; Details = "[$DatabaseName] -> [$TargetAvailabilityGroupName]" })
					Write-Information -MessageData ([PSCustomObject]@{ Step = 'Join Target AG'; Status = 'OK' }) -Tags 'sqmStep'
				}
				else
				{
					$stepResults.Add([PSCustomObject]@{ Step = 'Automatic Seeding'; Status = 'OK'; Details = 'Target AG seeds the database automatically (requires CREATE ANY DATABASE)' })
				}

				return [PSCustomObject]@{
					Status            = 'SUCCESS'
					DatabaseName      = $DatabaseName
					AvailabilityGroup = $AvailabilityGroupName
					SecondaryInstance = $SecondaryInstance
					Timestamp         = $timestamp
					Steps             = $stepResults
				}
			}
			catch
			{
				$errMsg = "Error adding [$DatabaseName] to the Distributed AG: $($_.Exception.Message)"
				Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"
				if ($EnableException) { throw }
				return [PSCustomObject]@{ Status = 'FAILED'; DatabaseName = $DatabaseName; AvailabilityGroup = $AvailabilityGroupName; Error = $errMsg; Steps = $stepResults }
			}
		}

		try
		{
			# Step 1: Verify database exists on primary
			$dbExistsQuery = "SELECT COUNT(*) AS C FROM sys.databases WHERE name = @DbName"
			$dbRow = Invoke-DbaQuery -EnableException @connParams -Query $dbExistsQuery -SqlParameters @{ DbName = $DatabaseName } -ErrorAction Stop

			if ([int]$dbRow.C -eq 0)
			{
				throw "Database '$DatabaseName' does not exist on [$SqlInstance]"
			}

			$stepResults.Add([PSCustomObject]@{ Step = 'Verify DB'; Status = 'OK'; Details = "Database exists" })

			# Step 2: Create full backup
			Invoke-sqmLogging -Message "[$DatabaseName] Erstelle Full Backup..." -FunctionName $functionName -Level "INFO"

			$backupFile = Join-Path -Path $BackupPath -ChildPath "$DatabaseName-$(Get-Date -Format 'yyyyMMdd-HHmm').bak"

			$backupSql = @"
BACKUP DATABASE [$DatabaseName] TO DISK = @Path
WITH COMPRESSION, INIT, NAME = 'Full Backup $DatabaseName',
     DESCRIPTION = 'Distributed AG Add DB Backup'
"@
			Invoke-DbaQuery -EnableException @connParams -Query $backupSql -SqlParameters @{ Path = $backupFile } -ErrorAction Stop

			$stepResults.Add([PSCustomObject]@{ Step = 'Full Backup'; Status = 'OK'; Details = "Backup file: $backupFile" })

			# Step 3: Create log backup
			Invoke-sqmLogging -Message "[$DatabaseName] Erstelle Log Backup..." -FunctionName $functionName -Level "INFO"

			$logBackupFile = Join-Path -Path $BackupPath -ChildPath "$DatabaseName-$(Get-Date -Format 'yyyyMMdd-HHmm').trn"

			$logBackupSql = @"
BACKUP LOG [$DatabaseName] TO DISK = @Path
WITH COMPRESSION, INIT, NAME = 'Log Backup $DatabaseName'
"@
			Invoke-DbaQuery -EnableException @connParams -Query $logBackupSql -SqlParameters @{ Path = $logBackupFile } -ErrorAction Stop

			$stepResults.Add([PSCustomObject]@{ Step = 'Log Backup'; Status = 'OK'; Details = "Log file: $logBackupFile" })

			# Step 4: Restore database on secondary instance
			Invoke-sqmLogging -Message "[$SecondaryInstance] Restore database $DatabaseName ..." -FunctionName $functionName -Level "INFO"

			$secondaryConnParams = @{ SqlInstance = $SecondaryInstance }
			if ($SqlCredential) { $secondaryConnParams['SqlCredential'] = $SqlCredential }

			try
			{
				# Set to NORECOVERY for log restore
				$restoreSql = @"
RESTORE DATABASE [$DatabaseName] FROM DISK = @BackupPath
    WITH NORECOVERY, REPLACE
"@
				Invoke-DbaQuery @secondaryConnParams -Query $restoreSql -SqlParameters @{ BackupPath = $backupFile } -ErrorAction Stop -EnableException

				# Restore log
				$restoreLogSql = @"
RESTORE LOG [$DatabaseName] FROM DISK = @BackupPath
    WITH NORECOVERY
"@
				Invoke-DbaQuery @secondaryConnParams -Query $restoreLogSql -SqlParameters @{ BackupPath = $logBackupFile } -ErrorAction Stop -EnableException

				$stepResults.Add([PSCustomObject]@{ Step = 'Restore DB'; Status = 'OK'; Details = "Database restored to secondary" })
			}
			catch
			{
				$stepResults.Add([PSCustomObject]@{ Step = 'Restore DB'; Status = 'FAIL'; Details = $_.Exception.Message })
				throw
			}

			# Step 5: Join database to AG
			Invoke-sqmLogging -Message "[$AvailabilityGroupName] Join database to AG..." -FunctionName $functionName -Level "INFO"

			$joinSql = @"
ALTER DATABASE [$DatabaseName] SET HADR AVAILABILITY GROUP = [$AvailabilityGroupName]
"@
			Invoke-DbaQuery -EnableException @secondaryConnParams -Query $joinSql -ErrorAction Stop

			$stepResults.Add([PSCustomObject]@{ Step = 'Join to AG'; Status = 'OK'; Details = "Database joined to AG" })

			# Step 6: Monitor synchronization
			Start-Sleep -Seconds 5

			$syncCheckQuery = @"
SELECT
    ag.name,
    DB_NAME(adbrs.database_id) AS DatabaseName,
    adbrs.synchronization_state_desc,
    adbrs.synchronization_health_desc
FROM sys.availability_groups ag
JOIN sys.dm_hadr_database_replica_states adbrs
    ON adbrs.group_id = ag.group_id
WHERE ag.name = @AgName AND DB_NAME(adbrs.database_id) = @DbName
"@
			$syncStatus = Invoke-DbaQuery -EnableException @secondaryConnParams -Query $syncCheckQuery -SqlParameters @{ AgName = $AvailabilityGroupName; DbName = $DatabaseName } -ErrorAction Stop

			if ($syncStatus)
			{
				$syncState = $syncStatus.synchronization_state_desc
				$syncHealth = $syncStatus.synchronization_health_desc
				$stepResults.Add([PSCustomObject]@{ Step = 'Sync Check'; Status = 'OK'; Details = "State=$syncState, Health=$syncHealth" })
			}

			Invoke-sqmLogging -Message "[$DatabaseName] added to the Distributed AG successfully" -FunctionName $functionName -Level "INFO"

			return [PSCustomObject]@{
				Status = 'SUCCESS'
				DatabaseName = $DatabaseName
				AvailabilityGroup = $AvailabilityGroupName
				SecondaryInstance = $SecondaryInstance
				Timestamp = $timestamp
				BackupFile = $backupFile
				LogBackupFile = $logBackupFile
				Steps = $stepResults
			}
		}
		catch
		{
			$errMsg = "Error adding the database to the Distributed AG: $($_.Exception.Message)"
			Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"

			if ($EnableException) { throw }

			return [PSCustomObject]@{
				Status = 'FAILED'
				DatabaseName = $DatabaseName
				AvailabilityGroup = $AvailabilityGroupName
				Error = $errMsg
				Steps = $stepResults
			}
		}
	}
}
