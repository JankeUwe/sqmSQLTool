<#
.SYNOPSIS
Restores single tables from a database backup as copies (for example dbo.Orders_restore_20261201)
into a database, without touching the original tables.

.DESCRIPTION
SQL Server cannot restore a single table from a backup. This function automates the usual
workaround in one call:

    1. Find the backup chain (Full, Diff, Logs) for the requested point in time, from the msdb
       backup history (for an AG database on all replicas) or from -BackupPath.
    2. Restore it as a temporary copy database (<Database>_sqmTR_<timestamp>) on the same instance,
       with STOPAT for point-in-time restores.
    3. Copy each requested table into the target database under a new name
       (<table><suffix>, default suffix '_restore_yyyyMMdd') with SELECT INTO, optionally with its
       primary key, unique constraints and rowstore indexes (-IncludeIndexes).
    4. Drop the temporary copy (unless -KeepCopy).

Because SQL Server itself reads the backup, everything it can restore works here: compressed,
striped and multi-set backup files, backup encryption and TDE (the instance has the certificate),
URL backups and all SQL Server versions dbatools supports.

Partial restore: When the source database uses the FULL or BULK_LOGGED recovery model, has more
than one data filegroup and every requested table (incl. LOB data and partition schemes) lives in a
subset of them, only PRIMARY and those filegroups are restored (RESTORE ... WITH PARTIAL). That
saves time and disk space. The filegroups are taken from the live database; a table that no longer
exists there (dropped) always leads to a full restore. Under SIMPLE recovery SQL Server requires
all read/write filegroups in a partial restore, so the function restores everything. If the partial
restore fails for any reason, it falls back to a full restore. Use -NoPartialRestore to always
restore everything.

Safety:
- An existing table in the target database is never overwritten, unless it was created by this
  function (extended property 'sqmTableRestore') AND -Force is given.
- Before the copy database is dropped, its file paths are compared with the files of all other
  databases on the instance. If any path is shared, the copy is NOT dropped and a warning is written.
- Before the restore, the free space on the target drives is checked against the file sizes from
  the backup (skip with -SkipSpaceCheck).

What is copied: all columns with data types, nullability, identity property and data. Computed
columns become regular columns with their values. Not copied: foreign keys, check and default
constraints, triggers, permissions, columnstore/XML/spatial/full-text indexes. The new table is a
data copy for comparison and for repairing rows (INSERT/UPDATE back into the original), not a
drop-in replacement.

For an AG database the temporary copy is restored on the primary replica (where the target
database is writable); the copy is not added to the AG.

.PARAMETER SqlInstance
SQL Server instance with the source database. For an AG database any replica can be given; the
work is done on the primary.

.PARAMETER SqlCredential
Alternative credentials (SQL authentication).

.PARAMETER Database
Name of the database in the backup (the source database).

.PARAMETER Table
One or more tables, as 'schema.table' or 'table' (schema dbo). Brackets are allowed:
'[Sales].[Order Lines]'.

.PARAMETER RestoreTime
Point in time to restore to. Without it the newest possible state is restored. With log backups
the copy is restored exactly to this time (STOPAT); without logs the newest Full/Diff that finished
before RestoreTime is used and the actual point is reported in RestorePoint.

.PARAMETER BackupPath
Backup files or folders to use instead of the msdb history (for example copied files or backups
of another server). The paths must be readable by the SQL Server service account. Files of other
databases in the folder are ignored.

.PARAMETER TargetDatabase
Database that receives the restored tables. Default: the source database (-Database).

.PARAMETER TargetSchema
Schema for the restored tables. Default: the schema of the source table. The schema must exist.

.PARAMETER Suffix
Appended to the table name. A part in braces is a date format for the current time.
Default: '_restore_{yyyyMMdd}', e.g. Orders_restore_20261201.

.PARAMETER IncludeIndexes
Also creates the primary key, unique constraints and rowstore indexes of the source table (with the
suffix appended to constraint names, which must be unique per schema).

.PARAMETER NoPartialRestore
Always restores the whole database, even if a partial restore would be possible.

.PARAMETER DataPath
Folder for the data files of the temporary copy. Default: the instance's default data path.

.PARAMETER LogPath
Folder for the log file(s) of the temporary copy. Default: the instance's default log path.

.PARAMETER SkipSpaceCheck
Skips the free-space check before the restore.

.PARAMETER KeepCopy
Does not drop the temporary copy database afterwards (its name is in CopyDatabase of the result).

.PARAMETER Force
Replaces a target table that already exists and was created by this function earlier.

.PARAMETER EnableException
Throws on errors instead of returning a result with Status 'Failed'.

.EXAMPLE
Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table dbo.Orders

Restores the newest state of dbo.Orders as dbo.Orders_restore_<today> into Shop.

.EXAMPLE
Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table dbo.Orders, dbo.OrderLines `
    -RestoreTime '2026-11-30 07:45' -IncludeIndexes

Point-in-time restore of two tables (one restore of the copy for both), with primary key and indexes.

.EXAMPLE
Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -TargetDatabase Scratch `
    -BackupPath '\\backup01\sql\Shop' -WhatIf

Shows the backup chain, restore mode (full or partial) and target names from backup files in a
folder, without restoring anything.

.OUTPUTS
PSCustomObject per table: SqlInstance, SourceDatabase, SourceTable, TargetDatabase, TargetTable,
Rows, IndexesCreated, RestoreMode (Full/Partial), RestorePoint, BackupSets, CopyDatabase,
CopyDropped, Duration, Status (Success/Failed/WhatIf), Message.

.NOTES
Requires sysadmin or dbcreator plus db_owner on the target database. The copy needs as much disk
space as the restored files (all files, or with a partial restore only PRIMARY, the table
filegroups and the log).
#>
function Restore-sqmTableFromBackup
{
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $true)]
		[string]$SqlInstance,
		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,
		[Parameter(Mandatory = $true)]
		[string]$Database,
		[Parameter(Mandatory = $true)]
		[string[]]$Table,
		[Parameter(Mandatory = $false)]
		[Nullable[datetime]]$RestoreTime,
		[Parameter(Mandatory = $false)]
		[string[]]$BackupPath,
		[Parameter(Mandatory = $false)]
		[string]$TargetDatabase,
		[Parameter(Mandatory = $false)]
		[string]$TargetSchema,
		[Parameter(Mandatory = $false)]
		[string]$Suffix = '_restore_{yyyyMMdd}',
		[Parameter(Mandatory = $false)]
		[switch]$IncludeIndexes,
		[Parameter(Mandatory = $false)]
		[switch]$NoPartialRestore,
		[Parameter(Mandatory = $false)]
		[string]$DataPath,
		[Parameter(Mandatory = $false)]
		[string]$LogPath,
		[Parameter(Mandatory = $false)]
		[switch]$SkipSpaceCheck,
		[Parameter(Mandatory = $false)]
		[switch]$KeepCopy,
		[Parameter(Mandatory = $false)]
		[switch]$Force,
		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	$functionName = $MyInvocation.MyCommand.Name
	$startTime = Get-Date
	$hasRestoreTime = ($null -ne $RestoreTime)
	if ([string]::IsNullOrWhiteSpace($TargetDatabase)) { $TargetDatabase = $Database }

	# T-SQL-Bausteine: Bezeichner und Literale immer escapen ("]" bzw. "'").
	$quoteName = { param ($n) '[' + ([string]$n).Replace(']', ']]') + ']' }
	$quoteLiteral = { param ($s) "N'" + ([string]$s).Replace("'", "''") + "'" }
	$shortName = { param ($n) ($n -split '[.\\,]')[0] }

	# Suffix: {format} durch das heutige Datum ersetzen.
	$resolvedSuffix = [regex]::Replace($Suffix, '\{([^}]+)\}', { param ($m) (Get-Date).ToString($m.Groups[1].Value) })

	# Tabellen parsen: 'schema.table', 'table', '[a.b].[c]'
	$tableSpecs = foreach ($t in $Table)
	{
		$m = [regex]::Match($t.Trim(), '^(?:(\[(?:[^\]]|\]\])+\]|[^.\[\]]+)\.)?(\[(?:[^\]]|\]\])+\]|[^.\[\]]+)$')
		if (-not $m.Success)
		{
			throw "Tabellenname '$t' ist ungueltig. Erwartet: 'schema.tabelle' oder 'tabelle'."
		}
		$unwrap = { param ($p) if ($p.StartsWith('[')) { $p.Substring(1, $p.Length - 2).Replace(']]', ']') } else { $p } }
		$schemaPart = if ($m.Groups[1].Success) { & $unwrap $m.Groups[1].Value } else { 'dbo' }
		$tablePart = & $unwrap $m.Groups[2].Value
		[PSCustomObject]@{
			Schema       = $schemaPart
			Name         = $tablePart
			Display      = "$schemaPart.$tablePart"
			TargetSchema = $(if ([string]::IsNullOrWhiteSpace($TargetSchema)) { $schemaPart } else { $TargetSchema })
			TargetName   = "$tablePart$resolvedSuffix"
		}
	}

	$results = [System.Collections.Generic.List[object]]::new()
	$newResult = {
		param ($spec, $status, $message)
		[PSCustomObject]@{
			SqlInstance    = $workInstance
			SourceDatabase = $Database
			SourceTable    = $spec.Display
			TargetDatabase = $TargetDatabase
			TargetTable    = "$($spec.TargetSchema).$($spec.TargetName)"
			Rows           = $null
			IndexesCreated = 0
			RestoreMode    = $restoreMode
			RestorePoint   = $restorePoint
			BackupSets     = $backupSetCount
			CopyDatabase   = $copyDb
			CopyDropped    = $false
			Duration       = $null
			Status         = $status
			Message        = $message
		}
	}

	$workInstance = $SqlInstance
	$restoreMode = $null
	$restorePoint = $null
	$backupSetCount = 0
	$copyDb = $null
	$copyCreated = $false

	try
	{
		# ---- 1. Kandidaten-Dateien und Arbeits-Instanz ----
		if ($BackupPath)
		{
			$candidateFiles = $BackupPath
			Invoke-sqmLogging -Message "Backup-Dateien aus -BackupPath: $($BackupPath -join ', ')" -FunctionName $functionName -Level 'INFO'
		}
		else
		{
			$chainParams = @{ SqlInstance = $SqlInstance; SqlCredential = $SqlCredential; Database = $Database }
			if ($hasRestoreTime) { $chainParams['RestoreTime'] = $RestoreTime }
			$chainInfo = Get-sqmRestoreChainFromReplica @chainParams
			$candidateFiles = $chainInfo.Files
			$workInstance = $chainInfo.WorkInstance
		}

		# Zieldatenbank in einer AG: schreibbar ist sie nur auf der Primary.
		$targetMembership = Get-sqmDatabaseAgMembership -SqlInstance $workInstance -SqlCredential $SqlCredential -Database $TargetDatabase
		if ($targetMembership.IsAgDatabase -and -not [string]::IsNullOrWhiteSpace($targetMembership.PrimaryReplica) -and
			(& $shortName $targetMembership.PrimaryReplica) -ine (& $shortName $workInstance))
		{
			Invoke-sqmLogging -Message "Zieldatenbank '$TargetDatabase' ist in AG '$($targetMembership.AvailabilityGroupName)': Arbeit auf der Primary '$($targetMembership.PrimaryReplica)'." -FunctionName $functionName -Level 'INFO'
			$workInstance = $targetMembership.PrimaryReplica
		}

		$server = Connect-DbaInstance -SqlInstance $workInstance -SqlCredential $SqlCredential -ErrorAction Stop
		if (-not $server.Databases[$TargetDatabase])
		{
			throw "Zieldatenbank '$TargetDatabase' gibt es auf '$workInstance' nicht."
		}

		# ---- 2. Backup-Header lesen und Kette fuer den Zeitpunkt waehlen ----
		$backupInfo = @(Get-DbaBackupInformation -SqlInstance $server -Path $candidateFiles -EnableException)
		if ($backupInfo.Count -eq 0)
		{
			throw "In den Backup-Dateien wurde kein lesbares Backup gefunden: $($candidateFiles -join ', ')"
		}
		$selectParams = @{ BackupHistory = $backupInfo; DatabaseName = $Database; EnableException = $true }
		if ($hasRestoreTime) { $selectParams['RestoreTime'] = $RestoreTime }
		$selected = @(Select-DbaBackupInformation @selectParams)
		if ($selected.Count -eq 0)
		{
			$foundNames = ($backupInfo | Select-Object -ExpandProperty Database -Unique) -join ', '
			throw "Keine passende Backup-Kette fuer Datenbank '$Database' gefunden (Datenbanken in den Dateien: $foundNames)."
		}

		$typeRank = { param ($type) switch -Regex ([string]$type) { 'Diff' { 2 } 'Log' { 3 } default { 1 } } }
		$sets = @($selected | Sort-Object @{ Expression = { & $typeRank $_.Type } }, @{ Expression = { [decimal]$_.FirstLsn } })
		$fullSet = $sets[0]
		if ((& $typeRank $fullSet.Type) -ne 1)
		{
			throw "Die gewaehlte Backup-Kette beginnt nicht mit einem Full-Backup."
		}
		$backupSetCount = $sets.Count
		$lastSet = $sets[-1]
		$restorePoint = [datetime]$(if ($hasRestoreTime -and (& $typeRank $lastSet.Type) -eq 3 -and $lastSet.End -ge $RestoreTime) { $RestoreTime } else { $lastSet.End })
		$restorePointText = $restorePoint.ToString('yyyy-MM-dd HH:mm:ss')
		if ($hasRestoreTime -and $restorePoint -lt $RestoreTime)
		{
			$pointMsg = "Wiederhergestellt wird der Stand $restorePointText (Ende des letzten passenden Backups), nicht $($RestoreTime.ToString('yyyy-MM-dd HH:mm:ss')): ohne Log-Backups bis zu diesem Zeitpunkt geht es nicht genauer."
			Invoke-sqmLogging -Message $pointMsg -FunctionName $functionName -Level 'WARNING'
			Write-Warning $pointMsg
		}
		foreach ($s in $sets)
		{
			Invoke-sqmLogging -Message "Backup-Set: $($s.Type), Ende $($s.End), Position $($s.Position), $(@($s.FullName) -join ', ')" -FunctionName $functionName -Level 'INFO'
		}

		$fromClause = {
			param ($set)
			$devices = foreach ($f in @($set.FullName))
			{
				if ($f -match '^https?://') { "URL = $(& $quoteLiteral $f)" } else { "DISK = $(& $quoteLiteral $f)" }
			}
			$devices -join ', '
		}

		# ---- 3. Dateiliste und Entscheidung Full/Partial ----
		$position = if ($fullSet.Position) { [int]$fullSet.Position } else { 1 }
		$fileList = @(Invoke-DbaQuery -SqlInstance $server -Database master -EnableException `
				-Query "RESTORE FILELISTONLY FROM $(& $fromClause $fullSet) WITH FILE = $position")
		$dataFilegroups = @($fileList | Where-Object { $_.Type -eq 'D' } | Select-Object -ExpandProperty FileGroupName -Unique)

		$partialGroups = $null
		$partialReason = $null
		if ($NoPartialRestore) { $partialReason = '-NoPartialRestore' }
		elseif ([string]$fullSet.RecoveryModel -eq 'SIMPLE') { $partialReason = 'Recovery-Modell SIMPLE (Partial Restore braucht dort alle Filegroups)' }
		elseif ($dataFilegroups.Count -le 1) { $partialReason = 'nur eine Filegroup' }
		elseif (@($fileList | Where-Object { $_.Type -notin @('D', 'L') }).Count -gt 0) { $partialReason = 'FILESTREAM/In-Memory-Dateien im Backup' }
		elseif (-not $server.Databases[$Database]) { $partialReason = "Datenbank '$Database' gibt es auf der Instanz nicht (Filegroups der Tabellen unbekannt)" }
		else
		{
			$needed = @{ 'PRIMARY' = $true }
			foreach ($spec in $tableSpecs)
			{
				$fgQuery = @"
SELECT DISTINCT fg.name AS FileGroupName
FROM sys.indexes i
JOIN sys.partitions p ON p.object_id = i.object_id AND p.index_id = i.index_id
JOIN sys.allocation_units au ON au.container_id = CASE WHEN au.type = 2 THEN p.partition_id ELSE p.hobt_id END
JOIN sys.filegroups fg ON fg.data_space_id = au.data_space_id
WHERE i.object_id = OBJECT_ID($(& $quoteLiteral ((& $quoteName $spec.Schema) + '.' + (& $quoteName $spec.Name))), 'U')
"@
				$fgRows = @(Invoke-DbaQuery -SqlInstance $server -Database $Database -Query $fgQuery -EnableException)
				if ($fgRows.Count -eq 0)
				{
					$partialReason = "Tabelle $($spec.Display) gibt es in der aktuellen Datenbank nicht"
					break
				}
				foreach ($r in $fgRows) { $needed[[string]$r.FileGroupName] = $true }
			}
			if (-not $partialReason)
			{
				$missing = @($needed.Keys | Where-Object { $_ -notin $dataFilegroups })
				if ($missing.Count -gt 0) { $partialReason = "Filegroup(s) $($missing -join ', ') nicht im Backup" }
				elseif ($needed.Keys.Count -ge $dataFilegroups.Count) { $partialReason = 'die Tabellen liegen in allen Filegroups' }
				else { $partialGroups = @($dataFilegroups | Where-Object { $needed.ContainsKey($_) }) }
			}
		}
		if ($partialGroups)
		{
			Invoke-sqmLogging -Message "Partial Restore moeglich: Filegroups $($partialGroups -join ', ') von $($dataFilegroups -join ', ')." -FunctionName $functionName -Level 'INFO'
		}
		else
		{
			Invoke-sqmLogging -Message "Voller Restore der Kopie ($partialReason)." -FunctionName $functionName -Level 'INFO'
		}

		# ---- 4. Zielpfade und Platzpruefung ----
		$defaultPaths = Get-DbaDefaultPath -SqlInstance $server
		$dataDir = if ($DataPath) { $DataPath } else { [string]$defaultPaths.Data }
		$logDir = if ($LogPath) { $LogPath } else { [string]$defaultPaths.Log }
		$copyDb = "$($Database)_sqmTR_$((Get-Date).ToString('yyyyMMddHHmmss'))"
		if ($server.Databases[$copyDb]) { throw "Die Kopie '$copyDb' gibt es bereits." }

		# Dateiname aus FileId statt LogicalName: der logische Name darf Zeichen enthalten, die im Dateisystem verboten sind.
		$fileMap = foreach ($f in $fileList)
		{
			$ext = [System.IO.Path]::GetExtension([string]$f.PhysicalName)
			if ([string]::IsNullOrWhiteSpace($ext)) { $ext = if ($f.Type -eq 'L') { '.ldf' } else { '.ndf' } }
			$dir = if ($f.Type -eq 'L') { $logDir } else { $dataDir }
			# String-Operation statt Join-Path: Join-Path loest Laufwerke lokal auf (Serverpfad!).
			$target = $dir.TrimEnd('\') + '\' + "$copyDb`_$($f.FileId)$ext"
			[PSCustomObject]@{
				LogicalName = [string]$f.LogicalName
				Type        = [string]$f.Type
				FileGroup   = [string]$f.FileGroupName
				Size        = [int64]$f.Size
				Target      = $target
				Restored    = ($f.Type -eq 'L' -or -not $partialGroups -or ([string]$f.FileGroupName -in $partialGroups))
			}
		}

		$checkSpace = {
			param ($files)
			$needPerDrive = @{}
			foreach ($f in ($files | Where-Object Restored))
			{
				if ($f.Target -match '^([A-Za-z]:\\)') { $root = $Matches[1].ToUpper() } else { $root = $null }
				if (-not $root)
				{
					Invoke-sqmLogging -Message "Freier Platz fuer '$($f.Target)' nicht pruefbar (kein Laufwerksbuchstabe)." -FunctionName $functionName -Level 'WARNING'
					continue
				}
				$needPerDrive[$root] = [int64]$needPerDrive[$root] + $f.Size
			}
			if ($needPerDrive.Count -eq 0) { return }
			$free = @{}
			try
			{
				foreach ($d in @(Invoke-DbaQuery -SqlInstance $server -Database master -EnableException -Query 'SELECT fixed_drive_path, free_space_in_bytes FROM sys.dm_os_enumerate_fixed_drives'))
				{
					$free[([string]$d.fixed_drive_path).ToUpper()] = [int64]$d.free_space_in_bytes
				}
			}
			catch
			{
				# vor SQL 2017: xp_fixeddrives liefert MB
				Invoke-sqmLogging -Message "sys.dm_os_enumerate_fixed_drives nicht verfuegbar, nutze xp_fixeddrives: $($_.Exception.Message)" -FunctionName $functionName -Level 'VERBOSE'
				foreach ($d in @(Invoke-DbaQuery -SqlInstance $server -Database master -EnableException -Query 'EXEC master.dbo.xp_fixeddrives'))
				{
					$free["$($d.drive):\".ToUpper()] = [int64]$d.'MB free' * 1MB
				}
			}
			foreach ($root in $needPerDrive.Keys)
			{
				$needGb = [math]::Round($needPerDrive[$root] / 1GB, 2)
				if (-not $free.ContainsKey($root))
				{
					Invoke-sqmLogging -Message "Freier Platz auf $root nicht ermittelbar (Mount Point?), benoetigt $needGb GB." -FunctionName $functionName -Level 'WARNING'
					continue
				}
				$freeGb = [math]::Round($free[$root] / 1GB, 2)
				Invoke-sqmLogging -Message "Platz auf $root : benoetigt $needGb GB, frei $freeGb GB." -FunctionName $functionName -Level 'INFO'
				if ($needPerDrive[$root] -gt $free[$root])
				{
					throw "Zu wenig Platz auf $root fuer die Kopie: benoetigt $needGb GB, frei $freeGb GB. Andere Pfade mit -DataPath/-LogPath, Platzpruefung abschalten mit -SkipSpaceCheck."
				}
			}
		}
		if (-not $SkipSpaceCheck) { & $checkSpace $fileMap }

		$restoreMode = if ($partialGroups) { 'Partial' } else { 'Full' }

		# ---- WhatIf: nur den Plan zeigen ----
		$planText = "Kopie '$copyDb' ($restoreMode, $backupSetCount Backup-Set(s), Stand $restorePointText) auf '$workInstance' wiederherstellen, Tabellen $(@($tableSpecs | ForEach-Object { $_.Display }) -join ', ') nach '$TargetDatabase' kopieren"
		if (-not $PSCmdlet.ShouldProcess($workInstance, $planText))
		{
			foreach ($spec in $tableSpecs)
			{
				$r = & $newResult $spec 'WhatIf' $planText
				$results.Add($r)
			}
			return $results.ToArray()
		}

		# ---- 5. Restore der Kopie ----
		$invokeRestore = {
			param ($files, $groups)
			$statements = [System.Collections.Generic.List[string]]::new()
			$moves = ($files | ForEach-Object { "MOVE $(& $quoteLiteral $_.LogicalName) TO $(& $quoteLiteral $_.Target)" }) -join ', '
			$fgClause = ''
			$partialOpt = ''
			if ($groups)
			{
				$fgClause = ' ' + (($groups | ForEach-Object { "FILEGROUP = $(& $quoteLiteral $_)" }) -join ', ')
				$partialOpt = 'PARTIAL, '
			}
			foreach ($s in $sets)
			{
				$pos = if ($s.Position) { [int]$s.Position } else { 1 }
				switch (& $typeRank $s.Type)
				{
					1 { $statements.Add("RESTORE DATABASE $(& $quoteName $copyDb)$fgClause FROM $(& $fromClause $s) WITH FILE = $pos, $($partialOpt)NORECOVERY, $moves") }
					2 { $statements.Add("RESTORE DATABASE $(& $quoteName $copyDb) FROM $(& $fromClause $s) WITH FILE = $pos, NORECOVERY") }
					3
					{
						$stop = if ($hasRestoreTime) { ", STOPAT = '$($RestoreTime.ToString('yyyy-MM-ddTHH:mm:ss.fff'))'" } else { '' }
						$statements.Add("RESTORE LOG $(& $quoteName $copyDb) FROM $(& $fromClause $s) WITH FILE = $pos, NORECOVERY$stop")
					}
				}
			}
			$statements.Add("RESTORE DATABASE $(& $quoteName $copyDb) WITH RECOVERY")
			foreach ($sql in $statements)
			{
				Invoke-sqmLogging -Message "Restore: $sql" -FunctionName $functionName -Level 'INFO'
				$null = Invoke-DbaQuery -SqlInstance $server -Database master -Query $sql -QueryTimeout 0 -EnableException
			}
		}

		$removeCopy = {
			# Nie eine Datei loeschen, die eine andere Datenbank benutzt (Schutz gegen falsche Pfade).
			$sharedQuery = @"
SELECT o.name AS OtherDatabase, c.physical_name AS PhysicalName
FROM sys.master_files c
JOIN sys.master_files m ON m.physical_name = c.physical_name AND m.database_id <> c.database_id
JOIN sys.databases o ON o.database_id = m.database_id
WHERE c.database_id = DB_ID($(& $quoteLiteral $copyDb))
"@
			$shared = @(Invoke-DbaQuery -SqlInstance $server -Database master -Query $sharedQuery -EnableException)
			if ($shared.Count -gt 0)
			{
				$msg = "Kopie '$copyDb' wird NICHT geloescht: Dateien werden auch von anderen Datenbanken benutzt ($(($shared | ForEach-Object { "$($_.OtherDatabase): $($_.PhysicalName)" }) -join '; ')). Bitte von Hand pruefen."
				Invoke-sqmLogging -Message $msg -FunctionName $functionName -Level 'ERROR'
				Write-Warning $msg
				return $false
			}
			$dropSql = "IF DB_ID($(& $quoteLiteral $copyDb)) IS NOT NULL BEGIN ALTER DATABASE $(& $quoteName $copyDb) SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE $(& $quoteName $copyDb); END"
			$null = Invoke-DbaQuery -SqlInstance $server -Database master -Query $dropSql -EnableException
			Invoke-sqmLogging -Message "Kopie '$copyDb' geloescht." -FunctionName $functionName -Level 'INFO'
			return $true
		}

		$copyCreated = $true
		if ($partialGroups)
		{
			try
			{
				& $invokeRestore $fileMap $partialGroups
			}
			catch
			{
				Invoke-sqmLogging -Message "Partial Restore fehlgeschlagen, wechsle auf vollen Restore: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING'
				Write-Warning "Partial Restore fehlgeschlagen ($($_.Exception.Message)), voller Restore folgt."
				# Eine halb wiederhergestellte Kopie (RESTORING) laesst sich nicht auf SINGLE_USER setzen, nur droppen.
				$null = Invoke-DbaQuery -SqlInstance $server -Database master -EnableException `
					-Query "IF DB_ID($(& $quoteLiteral $copyDb)) IS NOT NULL AND DATABASEPROPERTYEX($(& $quoteLiteral $copyDb), 'Status') <> 'ONLINE' DROP DATABASE $(& $quoteName $copyDb)"
				if (@(Invoke-DbaQuery -SqlInstance $server -Database master -EnableException -Query "SELECT 1 AS x WHERE DB_ID($(& $quoteLiteral $copyDb)) IS NOT NULL").Count -gt 0)
				{
					if (-not (& $removeCopy)) { throw "Kopie '$copyDb' nach fehlgeschlagenem Partial Restore nicht entfernbar." }
				}
				$partialGroups = $null
				$restoreMode = 'Full'
				foreach ($f in $fileMap) { $f.Restored = $true }
				if (-not $SkipSpaceCheck) { & $checkSpace $fileMap }
				& $invokeRestore $fileMap $null
			}
		}
		else
		{
			& $invokeRestore $fileMap $null
		}
		Invoke-sqmLogging -Message "Kopie '$copyDb' wiederhergestellt ($restoreMode, Stand $restorePointText)." -FunctionName $functionName -Level 'INFO'

		# ---- 6. Tabellen kopieren ----
		$copyRef = & $quoteName $copyDb
		foreach ($spec in $tableSpecs)
		{
			$tableStart = Get-Date
			$result = & $newResult $spec 'Failed' $null
			try
			{
				$srcFull = "$copyRef.$(& $quoteName $spec.Schema).$(& $quoteName $spec.Name)"
				$srcLiteral = & $quoteLiteral ((& $quoteName $spec.Schema) + '.' + (& $quoteName $spec.Name))
				$tgtTwoPart = "$(& $quoteName $spec.TargetSchema).$(& $quoteName $spec.TargetName)"
				$tgtLiteral = & $quoteLiteral $tgtTwoPart

				$exists = @(Invoke-DbaQuery -SqlInstance $server -Database $copyDb -EnableException -Query "SELECT OBJECT_ID($srcLiteral, 'U') AS Id")
				if (-not $exists -or $exists[0].Id -is [DBNull])
				{
					throw "Tabelle $($spec.Display) gibt es im Backup (Stand $restorePointText) nicht."
				}

				$schemaOk = @(Invoke-DbaQuery -SqlInstance $server -Database $TargetDatabase -EnableException -Query "SELECT SCHEMA_ID($(& $quoteLiteral $spec.TargetSchema)) AS Id")
				if ($schemaOk[0].Id -is [DBNull])
				{
					throw "Schema '$($spec.TargetSchema)' gibt es in '$TargetDatabase' nicht."
				}

				$existingQuery = @"
SELECT o.object_id AS Id, CAST(ep.value AS nvarchar(4000)) AS Marker
FROM sys.objects o
LEFT JOIN sys.extended_properties ep ON ep.major_id = o.object_id AND ep.minor_id = 0 AND ep.class = 1 AND ep.name = N'sqmTableRestore'
WHERE o.object_id = OBJECT_ID($tgtLiteral)
"@
				$existing = @(Invoke-DbaQuery -SqlInstance $server -Database $TargetDatabase -EnableException -Query $existingQuery)
				if ($existing.Count -gt 0)
				{
					if ($existing[0].Marker -is [DBNull])
					{
						throw "$tgtTwoPart gibt es in '$TargetDatabase' bereits und wurde nicht von $functionName angelegt. Sie wird nie ueberschrieben, anderen -Suffix oder -TargetSchema waehlen."
					}
					if (-not $Force)
					{
						throw "$tgtTwoPart gibt es in '$TargetDatabase' bereits (frueherer Restore). Mit -Force ersetzen."
					}
					Invoke-sqmLogging -Message "Ersetze vorhandene $tgtTwoPart (Marker: $($existing[0].Marker))." -FunctionName $functionName -Level 'WARNING'
					$null = Invoke-DbaQuery -SqlInstance $server -Database $TargetDatabase -EnableException -Query "DROP TABLE $tgtTwoPart"
				}

				# Spaltenliste statt *: eine Sparse-Column-Set-Spalte wuerde sonst statt der Einzelspalten kopiert.
				$colRows = @(Invoke-DbaQuery -SqlInstance $server -Database $copyDb -EnableException `
						-Query "SELECT name FROM sys.columns WHERE object_id = OBJECT_ID($srcLiteral) AND is_column_set = 0 ORDER BY column_id")
				$colList = ($colRows | ForEach-Object { & $quoteName $_.name }) -join ', '

				$copySql = "SELECT $colList INTO $tgtTwoPart FROM $srcFull; SELECT CAST(@@ROWCOUNT AS bigint) AS RowsCopied;"
				Invoke-sqmLogging -Message "Kopiere $($spec.Display) nach $TargetDatabase.$tgtTwoPart" -FunctionName $functionName -Level 'INFO'
				$copyOut = @(Invoke-DbaQuery -SqlInstance $server -Database $TargetDatabase -Query $copySql -QueryTimeout 0 -EnableException)
				$result.Rows = [int64]$copyOut[-1].RowsCopied

				$marker = "Restore-sqmTableFromBackup: $Database.$($spec.Display), Stand $($restorePoint.ToString('yyyy-MM-dd HH:mm:ss')), erstellt $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
				$propSql = "EXEC sys.sp_addextendedproperty @name = N'sqmTableRestore', @value = $(& $quoteLiteral $marker), @level0type = N'SCHEMA', @level0name = $(& $quoteLiteral $spec.TargetSchema), @level1type = N'TABLE', @level1name = $(& $quoteLiteral $spec.TargetName);"
				$null = Invoke-DbaQuery -SqlInstance $server -Database $TargetDatabase -Query $propSql -EnableException

				$messages = [System.Collections.Generic.List[string]]::new()
				if ($IncludeIndexes)
				{
					$idxQuery = @"
SELECT i.index_id, i.name, i.type, i.type_desc, i.is_unique, i.is_primary_key, i.is_unique_constraint,
       i.has_filter, i.filter_definition,
       STUFF((SELECT ', ' + QUOTENAME(c.name) + CASE WHEN ic.is_descending_key = 1 THEN ' DESC' ELSE ' ASC' END
        FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
        WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal > 0
        ORDER BY ic.key_ordinal FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, '') AS KeyCols,
       STUFF((SELECT ', ' + QUOTENAME(c.name)
        FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
        WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 1
        ORDER BY ic.index_column_id FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, '') AS IncludeCols
FROM sys.indexes i
WHERE i.object_id = OBJECT_ID($srcLiteral) AND i.index_id > 0 AND i.is_hypothetical = 0 AND i.is_disabled = 0
ORDER BY CASE WHEN i.type = 1 THEN 0 ELSE 1 END, i.index_id
"@
					$idxRows = @(Invoke-DbaQuery -SqlInstance $server -Database $copyDb -Query $idxQuery -EnableException)
					foreach ($ix in $idxRows)
					{
						if ([int]$ix.type -notin @(1, 2))
						{
							$messages.Add("Index $($ix.name) ($($ix.type_desc)) nicht angelegt")
							continue
						}
						$kind = if ([int]$ix.type -eq 1) { 'CLUSTERED' } else { 'NONCLUSTERED' }
						if ($ix.is_primary_key -or $ix.is_unique_constraint)
						{
							$cType = if ($ix.is_primary_key) { 'PRIMARY KEY' } else { 'UNIQUE' }
							# Constraint-Namen sind je Schema eindeutig: Suffix anhaengen (max. 128 Zeichen).
							$cName = "$($ix.name)$resolvedSuffix"
							if ($cName.Length -gt 128) { $cName = $cName.Substring(0, 128) }
							$ddl = "ALTER TABLE $tgtTwoPart ADD CONSTRAINT $(& $quoteName $cName) $cType $kind ($($ix.KeyCols))"
						}
						else
						{
							$unique = if ($ix.is_unique) { 'UNIQUE ' } else { '' }
							$ddl = "CREATE $unique$kind INDEX $(& $quoteName $ix.name) ON $tgtTwoPart ($($ix.KeyCols))"
							if (-not ($ix.IncludeCols -is [DBNull]) -and $ix.IncludeCols) { $ddl += " INCLUDE ($($ix.IncludeCols))" }
							if ($ix.has_filter) { $ddl += " WHERE $($ix.filter_definition)" }
						}
						try
						{
							$null = Invoke-DbaQuery -SqlInstance $server -Database $TargetDatabase -Query $ddl -QueryTimeout 0 -EnableException
							$result.IndexesCreated++
						}
						catch
						{
							$messages.Add("Index $($ix.name) fehlgeschlagen: $($_.Exception.Message)")
							Invoke-sqmLogging -Message "Index $($ix.name) auf $tgtTwoPart fehlgeschlagen: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING'
						}
					}
				}

				$result.Status = 'Success'
				$result.Message = if ($messages.Count -gt 0) { $messages -join '; ' } else { 'OK' }
				Invoke-sqmLogging -Message "$($spec.Display) -> $TargetDatabase.$tgtTwoPart : $($result.Rows) Zeilen, $($result.IndexesCreated) Index(e). $($result.Message)" -FunctionName $functionName -Level 'INFO'
			}
			catch
			{
				$result.Message = $_.Exception.Message
				Invoke-sqmLogging -Message "Tabelle $($spec.Display): $($_.Exception.Message)" -FunctionName $functionName -Level 'ERROR'
				if ($EnableException) { throw }
			}
			finally
			{
				$result.Duration = Format-sqmTimeSpan -Seconds ([int]((Get-Date) - $tableStart).TotalSeconds)
				$results.Add($result)
			}
		}
	}
	catch
	{
		$abortMessage = $_.Exception.Message
		Invoke-sqmLogging -Message "Abbruch: $abortMessage" -FunctionName $functionName -Level 'ERROR'
		if ($EnableException) { throw }
		Write-Warning "$functionName : $abortMessage"
		$doneTables = @($results | ForEach-Object { $_.SourceTable })
		foreach ($spec in ($tableSpecs | Where-Object { $_.Display -notin $doneTables }))
		{
			$results.Add((& $newResult $spec 'Failed' $abortMessage))
		}
	}
	finally
	{
		$dropped = $false
		if ($copyCreated -and $server)
		{
			if ($KeepCopy)
			{
				Invoke-sqmLogging -Message "Kopie '$copyDb' bleibt bestehen (-KeepCopy)." -FunctionName $functionName -Level 'INFO'
			}
			else
			{
				try { $dropped = & $removeCopy }
				catch
				{
					Invoke-sqmLogging -Message "Kopie '$copyDb' konnte nicht geloescht werden: $($_.Exception.Message)" -FunctionName $functionName -Level 'ERROR'
					Write-Warning "Kopie '$copyDb' konnte nicht geloescht werden: $($_.Exception.Message)"
				}
			}
		}
		foreach ($r in $results) { $r.CopyDropped = $dropped }
		Invoke-sqmLogging -Message "Fertig nach $(Format-sqmTimeSpan -Seconds ([int]((Get-Date) - $startTime).TotalSeconds))." -FunctionName $functionName -Level 'INFO'
	}

	$results.ToArray()
}
