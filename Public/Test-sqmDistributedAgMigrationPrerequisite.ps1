function Test-sqmDistributedAgMigrationPrerequisite
{
<#
.SYNOPSIS
    Prüft alle Voraussetzungen für die Migration eines AlwaysOn-AG per Distributed AG auf einen neuen Cluster.

.DESCRIPTION
    Liest nur, aendert nichts. Prüft getrennt für Quelle und Ziel:
    Erreichbarkeit und sysadmin, SQL-Version und Edition (Distributed AG ab 2016 SP1, Enterprise/Developer),
    Ziel-Version nicht älter als Quelle, HADR aktiv, AG vorhanden und auf dem angegebenen Knoten PRIMARY,
    AG gesund, bereits Teil einer Distributed AG, Namenskonflikte, Datenbankzustand (synchron, nicht suspendiert),
    Datenbanknamen auf dem Ziel, Dateipfade und freier Platz auf dem Ziel (Autoseed), Endpoint (vorhanden, gestartet,
    Port, Rolle), CONNECT-Recht des Dienstkontos der Gegenseite, DNS und TCP-Erreichbarkeit der FQDNs sowie der
    Backup-Pfad bei manuellem Seeding.

    Jede Prüfung liefert Severity (Blocker oder Warning) und Status (Pass, Fail, Warn, Skip) mit Meldung und
    Lösungsvorschlag in Deutsch und Englisch. CanProceed ist nur dann $true, wenn kein Blocker fehlschlaegt.

.PARAMETER SourceInstance
    SQL-Instanz (Knoten oder Listener) der Quelle. Sie muss den PRIMARY der Quell-AG hosten.

.PARAMETER SourceAgName
    Name der Quell-AG.

.PARAMETER TargetInstance
    SQL-Instanz des Ziel-Clusters. Sie muss den PRIMARY der Ziel-AG hosten.

.PARAMETER TargetAgName
    Name der Ziel-AG (muss bereits existieren).

.PARAMETER SqlCredential
    Optionales Credential für beide Seiten.

.PARAMETER DistributedAgName
    Geplanter Name der Distributed AG. Standard: <Quell-AG>_<Ziel-AG>.

.PARAMETER SourceFqdn
    FQDN der Quelle für die LISTENER_URL (optional, aktiviert DNS- und Port-Test).

.PARAMETER TargetFqdn
    FQDN des Ziels für die LISTENER_URL (optional, aktiviert DNS- und Port-Test).

.PARAMETER EndpointPort
    Erwarteter Endpoint-Port beider Seiten. Standard 5022.

.PARAMETER SourceEndpointPort
    Erwarteter Endpoint-Port der Quelle. Standard: EndpointPort.

.PARAMETER TargetEndpointPort
    Erwarteter Endpoint-Port des Ziels. Standard: EndpointPort. Die Seiten duerfen unterschiedliche Ports haben.

.PARAMETER SeedingMode
    Automatic oder Manual. Bei Manual wird der Backup-Pfad geprüft.

.PARAMETER BackupPath
    Backup-Pfad für manuelles Seeding (UNC empfohlen).

.EXAMPLE
    Test-sqmDistributedAgMigrationPrerequisite -SourceInstance SQL01 -SourceAgName ProdAG -TargetInstance NEW01 -TargetAgName NewAG

.OUTPUTS
    PSCustomObject mit Checks, Blockers, Warnings, Passed, CanProceed, SourceDatabases.

.NOTES
    DNS- und Port-Test laufen von dem Rechner aus, auf dem dieser Befehl läuft. Maßgeblich ist die Verbindung
    von Server zu Server, daher sind diese beiden Prüfungen nur Warnungen.
#>
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $true)][string]$SourceInstance,
		[Parameter(Mandatory = $true)][string]$SourceAgName,
		[Parameter(Mandatory = $true)][string]$TargetInstance,
		[Parameter(Mandatory = $true)][string]$TargetAgName,
		[System.Management.Automation.PSCredential]$SqlCredential,
		[string]$DistributedAgName,
		[string]$SourceFqdn,
		[string]$TargetFqdn,
		[ValidateRange(1024, 65535)][int]$EndpointPort = 5022,
		[ValidateRange(1024, 65535)][int]$SourceEndpointPort,
		[ValidateRange(1024, 65535)][int]$TargetEndpointPort,
		[ValidateSet('Automatic', 'Manual')][string]$SeedingMode = 'Automatic',
		[string]$BackupPath
	)

	$cred = $SqlCredential
	$checks = [System.Collections.Generic.List[PSCustomObject]]::new()
	$dagName = if ($DistributedAgName) { $DistributedAgName } else { "$($SourceAgName)_$($TargetAgName)" }
	$plannedPort = @{
		src = $(if ($SourceEndpointPort) { $SourceEndpointPort } else { $EndpointPort })
		tgt = $(if ($TargetEndpointPort) { $TargetEndpointPort } else { $EndpointPort })
	}

	# Englische Bezeichnungen fuer Pruefungsname und Gruppe (die Meldungen selbst liegen zweisprachig vor).
	$trEn = {
		param ([string]$Text)
		$map = @(
			@('^Verbindung$', 'Connection'), @('^sysadmin-Rechte$', 'sysadmin permission'), @('^SQL-Version$', 'SQL version'),
			@('^Edition$', 'Edition'), @('^Always On aktiviert$', 'Always On enabled'), @('^AG \[(.*)\] vorhanden$', 'AG [$1] exists'),
			@('^Normale AG$', 'Regular AG'), @('^Knoten ist PRIMARY$', 'Node is PRIMARY'), @('^AG gesund$', 'AG healthy'),
			@('^Nicht bereits in anderer Distributed AG$', 'Not already in another Distributed AG'), @('^Name \[(.*)\] frei$', 'Name [$1] free'),
			@('^Distributed AG frei$', 'Distributed AG free'), @('^Endpoint vorhanden und gestartet$', 'Endpoint exists and started'),
			@('^Endpoint-Port (\d+)$', 'Endpoint port $1'), @('^Endpoint-Rolle$', 'Endpoint role'),
			@('^Datenbanken in der AG$', 'Databases in the AG'), @('^Datenbanken synchron$', 'Databases synchronizing'),
			@('^Datenbankabfrage$', 'Database query'), @('^Versionen kompatibel$', 'Versions compatible'), @('^Serverkollation$', 'Server collation'),
			@('^CONNECT für (.*) auf (.*)$', 'CONNECT for $1 on $2'), @('^Datenbanknamen auf dem Ziel frei$', 'Database names on the target free'),
			@('^Dateipfade auf dem Ziel vorhanden$', 'File paths exist on the target'), @('^Freier Platz auf dem Ziel$', 'Free space on the target'),
			@('^Zielprüfungen$', 'Target checks'), @('^Port (\d+) auf \[(.*)\]$', 'Port $1 on [$2]'),
			@('^Backup-Pfad angegeben$', 'Backup path specified'), @('^Backup-Pfad ist UNC$', 'Backup path is UNC'), @('^Backup-Pfad erreichbar$', 'Backup path reachable'),
			@('^TDE-Zertifikate auf dem Ziel$', 'TDE certificates on the target'), @('^Seeding-Modus der Ziel-Replikate$', 'Seeding mode of the target replicas'),
			@('^CREATE ANY DATABASE auf Ziel-Replikaten$', 'CREATE ANY DATABASE on target replicas'), @('^Log-Platz auf der Quelle$', 'Log space on the source'),
			@('^Frühere Seeding-Fehler auf dem Ziel$', 'Earlier seeding failures on the target'), @('^FILESTREAM und In-Memory$', 'FILESTREAM and In-Memory'),
			@('^Quelle \((.*)\)$', 'Source ($1)'), @('^Ziel \((.*)\)$', 'Target ($1)'), @('^Ziel$', 'Target'), @('^Lokal$', 'Local'),
			@('^Netzwerk$', 'Network'), @('^Endpoint-Berechtigung$', 'Endpoint permission'), @('^Quelle gegen Ziel$', 'Source versus target'),
				@('^Alle Replikate erreichbar$', 'All replicas reachable')
		)
		foreach ($m in $map) { if ($Text -match $m[0]) { return ($Text -replace $m[0], $m[1]) } }
		return $Text
	}

	$add = {
		# Zwei Aufrufformen: 4 Texte (Meldung de/en, Lösung de/en) oder 6 Texte
		# (Meldung bei Erfolg de/en, Meldung bei Fehler de/en, Lösung de/en).
		param ($Id, $Category, $Name, $Severity, [bool]$Pass, $T1, $T2, $T3, $T4, $T5, $T6)
		$status = if ($Pass) { 'Pass' } elseif ($Severity -eq 'Blocker') { 'Fail' } else { 'Warn' }
		if ($null -ne $T6 -or $null -ne $T5)
		{
			$msgDe = if ($Pass) { $T1 } else { $T3 }
			$msgEn = if ($Pass) { $T2 } else { $T4 }
			$fixDe = $T5; $fixEn = $T6
		}
		else
		{
			$msgDe = $T1; $msgEn = $T2; $fixDe = $T3; $fixEn = $T4
		}
		$c = [PSCustomObject]@{
			Id = $Id; Category = $Category; CategoryEn = (& $trEn $Category); Name = $Name; NameEn = (& $trEn $Name); Severity = $Severity; Status = $status
			MessageDe = $msgDe; MessageEn = $msgEn
			RemedyDe = $(if ($Pass) { '' } else { $fixDe }); RemedyEn = $(if ($Pass) { '' } else { $fixEn })
		}
		$checks.Add($c)
		Write-Information -MessageData ([PSCustomObject]@{ Step = (& $trEn $Name); Status = $status }) -Tags 'sqmStep'
	}

	$q = {
		param ($Instance, $Query, $Params)
		$p = @{ SqlInstance = $Instance; Query = $Query; EnableException = $true }
		if ($cred) { $p['SqlCredential'] = $cred }
		if ($Params) { $p['SqlParameters'] = $Params }
		Invoke-DbaQuery @p
	}

	# ---- lokal: dbatools ----
	$hasDbatools = [bool](Get-Module -Name dbatools -ListAvailable -ErrorAction SilentlyContinue)
	& $add 'local.dbatools' 'Lokal' 'dbatools' 'Blocker' $hasDbatools 'dbatools ist installiert.' 'dbatools is installed.' `
		'dbatools fehlt.' 'dbatools is missing.' 'Install-Module dbatools oder das Offline-Paket installieren.' 'Install-Module dbatools or install the offline package.'

	$sides = @(
		@{ Key = 'src'; Label = 'Quelle'; LabelEn = 'Source'; Instance = $SourceInstance; Ag = $SourceAgName; Other = $TargetInstance }
		@{ Key = 'tgt'; Label = 'Ziel'; LabelEn = 'Target'; Instance = $TargetInstance; Ag = $TargetAgName; Other = $SourceInstance }
	)
	$info = @{}
	$srcDatabases = @()
	$srcFiles = @()

	foreach ($s in $sides)
	{
		$k = $s.Key; $lbl = "$($s.Label)"
		$inst = $s.Instance
		$cat = "$lbl ($inst)"

		# ---- Verbindung und Basisdaten ----
		$row = $null
		try
		{
			$row = & $q $inst @"
SELECT CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(32)) AS ProductVersion,
       CAST(SERVERPROPERTY('Edition') AS nvarchar(128)) AS Edition,
       CAST(SERVERPROPERTY('IsHadrEnabled') AS int) AS IsHadrEnabled,
       CAST(SERVERPROPERTY('Collation') AS nvarchar(128)) AS Collation,
       IS_SRVROLEMEMBER('sysadmin') AS IsSysadmin
"@ $null | Select-Object -First 1
		}
		catch
		{
			$err = Resolve-sqmDagError -Message $_.Exception.Message
			& $add "$k.connect" $cat 'Verbindung' 'Blocker' $false "Verbindung zu [$inst] fehlgeschlagen: $($err.CauseDe)" "Connection to [$inst] failed: $($err.CauseEn)" $err.FixDe $err.FixEn
			$info[$k] = $null
			continue
		}
		if (-not $row)
		{
			& $add "$k.connect" $cat 'Verbindung' 'Blocker' $false "Keine Antwort von [$inst]." "No answer from [$inst]." 'Servernamen prüfen.' 'Check the server name.'
			$info[$k] = $null
			continue
		}
		$info[$k] = $row
		& $add "$k.connect" $cat 'Verbindung' 'Blocker' $true "Verbunden mit [$inst]." "Connected to [$inst]." '' ''

		$isSys = ($row.IsSysadmin -eq 1)
		& $add "$k.sysadmin" $cat 'sysadmin-Rechte' 'Blocker' $isSys 'Das Konto ist sysadmin.' 'The account is sysadmin.' `
			'Das Konto ist kein sysadmin.' 'The account is not sysadmin.' 'Mit einem sysadmin-Konto anmelden.' 'Sign in with a sysadmin account.'

		$ver = $null
		try { $ver = [version]$row.ProductVersion } catch { $ver = $null }
		$verOk = ($ver -and $ver -ge [version]'13.0.4001')
		& $add "$k.version" $cat 'SQL-Version' 'Blocker' ([bool]$verOk) "SQL Server $($row.ProductVersion)." "SQL Server $($row.ProductVersion)." `
			'Distributed AG benötigt SQL Server 2016 SP1 oder neuer.' 'Distributed AG needs SQL Server 2016 SP1 or later.' 'Instanz aktualisieren.' 'Update the instance.'

		$edOk = ($row.Edition -match 'Enterprise|Developer|Evaluation')
		& $add "$k.edition" $cat 'Edition' 'Blocker' ([bool]$edOk) "Edition: $($row.Edition)." "Edition: $($row.Edition)." `
			'Distributed AG wird von dieser Edition nicht unterstützt.' 'Distributed AG is not supported on this edition.' 'Enterprise oder Developer verwenden.' 'Use Enterprise or Developer.'

		& $add "$k.hadr" $cat 'Always On aktiviert' 'Blocker' ($row.IsHadrEnabled -eq 1) 'Always On ist aktiviert.' 'Always On is enabled.' `
			'Always On ist nicht aktiviert.' 'Always On is not enabled.' 'HADR im SQL Server Configuration Manager aktivieren und Dienst neu starten.' 'Enable HADR in SQL Server Configuration Manager and restart the service.'

		# ---- AG vorhanden / PRIMARY / gesund ----
		$ag = $null
		try
		{
			$ag = & $q $inst @"
SELECT ag.name, ag.is_distributed, ags.primary_replica, ars.role_desc, ars.synchronization_health_desc
FROM sys.availability_groups ag
LEFT JOIN sys.dm_hadr_availability_group_states ags ON ags.group_id = ag.group_id
LEFT JOIN sys.dm_hadr_availability_replica_states ars ON ars.group_id = ag.group_id AND ars.is_local = 1
WHERE ag.name = @n
"@ @{ n = $s.Ag } | Select-Object -First 1
		}
		catch
		{
			$err = Resolve-sqmDagError -Message $_.Exception.Message
			& $add "$k.ag" $cat "AG [$($s.Ag)]" 'Blocker' $false "AG-Abfrage fehlgeschlagen: $($err.CauseDe)" "AG query failed: $($err.CauseEn)" $err.FixDe $err.FixEn
			continue
		}
		& $add "$k.ag" $cat "AG [$($s.Ag)] vorhanden" 'Blocker' ([bool]$ag) "AG [$($s.Ag)] gefunden." "AG [$($s.Ag)] found." `
			"AG [$($s.Ag)] existiert auf [$inst] nicht." "AG [$($s.Ag)] does not exist on [$inst]." 'AG-Namen und Instanz prüfen.' 'Check AG name and instance.'
		if (-not $ag) { continue }

		& $add "$k.notdag" $cat 'Normale AG' 'Blocker' ($ag.is_distributed -ne $true -and $ag.is_distributed -ne 1) 'Es ist eine normale AG.' 'This is a regular AG.' `
			'Die angegebene AG ist selbst eine Distributed AG.' 'The specified AG is itself a Distributed AG.' 'Die zugrunde liegende normale AG angeben.' 'Specify the underlying regular AG.'

		& $add "$k.primary" $cat 'Knoten ist PRIMARY' 'Blocker' ($ag.role_desc -eq 'PRIMARY') "[$inst] ist PRIMARY der AG." "[$inst] is the PRIMARY of the AG." `
			"[$inst] ist nicht PRIMARY (aktuell: $($ag.role_desc); Primary: $($ag.primary_replica))." "[$inst] is not PRIMARY (currently: $($ag.role_desc); primary: $($ag.primary_replica))." `
			'Mit dem Primary-Knoten oder dem Listener der AG verbinden.' 'Connect to the primary node or the AG listener.'

		# Eine leere Ziel-AG (noch keine Datenbank) meldet SQL Server nicht als HEALTHY. Das ist vor dem
		# Anlegen der Distributed AG der Sollzustand: die Datenbanken kommen erst per Seeding ueber die DAG.
		# Dort zaehlt nur, dass die Ziel-AG leer ist; die Gesundheit prueft der Check auf der Quelle.
		$agDbCount = -1
		if ($k -ne 'src')
		{
			try { $agDbCount = @(& $q $inst 'SELECT adc.database_name FROM sys.availability_databases_cluster adc JOIN sys.availability_groups ag ON ag.group_id = adc.group_id WHERE ag.name = @n' @{ n = $s.Ag }).Count }
			catch { Write-Verbose $_.Exception.Message }
		}
		if ($agDbCount -eq 0)
		{
			& $add "$k.health" $cat 'AG gesund' 'Blocker' $true 'Ziel-AG ist leer (keine Datenbank), Health-Status ist dabei nicht aussagekraeftig. Sollzustand vor der Distributed AG.' 'Target AG is empty (no database), so its health status is not meaningful. Expected state before the Distributed AG.' '' ''
		}
		else
		{
			& $add "$k.health" $cat 'AG gesund' 'Blocker' ($ag.synchronization_health_desc -eq 'HEALTHY') 'AG ist HEALTHY.' 'AG is HEALTHY.' `
				"AG ist nicht gesund: $($ag.synchronization_health_desc)." "AG is not healthy: $($ag.synchronization_health_desc)." 'Erst die AG reparieren (Get-sqmAlwaysOnHealthReport).' 'Repair the AG first (Get-sqmAlwaysOnHealthReport).'
		}

		# ---- Distributed-AG-Konflikte ----
		try
		{
			$inDag = @(& $q $inst @"
SELECT DISTINCT ag.name FROM sys.availability_groups ag
JOIN sys.availability_replicas ar ON ar.group_id = ag.group_id
WHERE ag.is_distributed = 1 AND ar.replica_server_name IN (@a, @b)
"@ @{ a = $SourceAgName; b = $TargetAgName })
			$sameName = @(& $q $inst 'SELECT name FROM sys.availability_groups WHERE name = @n' @{ n = $dagName })
			$sameCollides = ($sameName.Count -gt 0)
			if ($inDag.Count -gt 0 -and -not ($inDag.Count -eq 1 -and $inDag[0].name -eq $dagName))
			{
				$names = ($inDag | ForEach-Object { $_.name }) -join ', '
				& $add "$k.indag" $cat 'Nicht bereits in anderer Distributed AG' 'Blocker' $false "Mitglied von: $names" "Member of: $names" `
					"Eine der AGs ist schon Teil der Distributed AG $names." "One of the AGs is already part of Distributed AG $names." 'Bestehende Distributed AG prüfen oder fortsetzen.' 'Check or resume the existing Distributed AG.'
			}
			elseif ($sameCollides -and $inDag.Count -eq 0)
			{
				& $add "$k.dagname" $cat "Name [$dagName] frei" 'Blocker' $false '' '' `
					"Der Name [$dagName] ist auf [$inst] schon durch eine andere AG belegt." "The name [$dagName] is already used by another AG on [$inst]." 'Anderen Namen für die Distributed AG wählen.' 'Choose another name for the Distributed AG.'
			}
			elseif ($sameCollides)
			{
				& $add "$k.dagname" $cat "Distributed AG [$dagName]" 'Warning' $false '' '' `
					"Die Distributed AG [$dagName] existiert bereits. Der Assistent setzt dann mit den fehlenden Schritten fort." "Distributed AG [$dagName] already exists. The wizard will resume with the missing steps." 'Nur fortfahren, wenn dies eine abgebrochene Migration ist.' 'Only continue if this is an interrupted migration.'
			}
			else
			{
				& $add "$k.indag" $cat 'Distributed AG frei' 'Blocker' $true 'Keine Distributed AG-Konflikte.' 'No Distributed AG conflicts.' '' ''
			}
		}
		catch { Write-Verbose $_.Exception.Message }

		# ---- Endpoint ----
		try
		{
			$ep = & $q $inst @"
SELECT e.name, e.state_desc, te.port, dme.role_desc, dme.encryption_algorithm_desc
FROM sys.database_mirroring_endpoints dme
JOIN sys.endpoints e ON e.endpoint_id = dme.endpoint_id
JOIN sys.tcp_endpoints te ON te.endpoint_id = dme.endpoint_id
"@ $null | Select-Object -First 1
			& $add "$k.endpoint" $cat 'Endpoint vorhanden und gestartet' 'Blocker' ([bool]($ep -and $ep.state_desc -eq 'STARTED')) "Endpoint [$($ep.name)] läuft auf Port $($ep.port)." "Endpoint [$($ep.name)] is running on port $($ep.port)." `
				'Kein gestarteter Database-Mirroring-Endpoint gefunden.' 'No started database mirroring endpoint found.' 'Endpoint anlegen und starten (AlwaysOnSetup Schritt 3).' 'Create and start the endpoint (AlwaysOnSetup step 3).'
			if ($ep)
			{
				$planned = [int]$plannedPort[$k]
				& $add "$k.endpointport" $cat "Endpoint-Port $planned" 'Warning' ([int]$ep.port -eq $planned) "Port stimmt ($planned)." "Port matches ($planned)." `
					"Endpoint [$($ep.name)] auf [$inst] lauscht auf Port $($ep.port), geplant ist $planned. Die LISTENER_URL dieser Seite muss Port $($ep.port) verwenden." "Endpoint [$($ep.name)] on [$inst] listens on port $($ep.port), planned is $planned. The LISTENER_URL of this side must use port $($ep.port)." `
					"Den Port dieser Seite im Assistenten auf $($ep.port) setzen (die Seiten duerfen unterschiedliche Ports haben). Beim Anlegen wird der tatsaechliche Port automatisch verwendet, wenn keiner vorgegeben ist." "Set the port of this side to $($ep.port) in the wizard (the sides may use different ports). When creating, the actual port is used automatically if none is specified."
				& $add "$k.endpointrole" $cat 'Endpoint-Rolle' 'Warning' ($ep.role_desc -in 'ALL', 'PARTNER') "Rolle: $($ep.role_desc)." "Role: $($ep.role_desc)." `
					"Rolle $($ep.role_desc) ist für AG-Betrieb ungeeignet." "Role $($ep.role_desc) is unsuitable for AG operation." 'Rolle ALL verwenden.' 'Use role ALL.'
			}
		}
		catch { Write-Verbose $_.Exception.Message }

		# ---- Datenbanken (nur Quelle) ----
		if ($k -eq 'src')
		{
			try
			{
				$srcDatabases = @(& $q $inst @"
SELECT DB_NAME(drs.database_id) AS DatabaseName, drs.synchronization_state_desc, drs.synchronization_health_desc, drs.is_suspended
FROM sys.dm_hadr_database_replica_states drs
JOIN sys.availability_groups ag ON ag.group_id = drs.group_id
WHERE ag.name = @n AND drs.is_local = 1
"@ @{ n = $s.Ag })
				& $add 'src.dbcount' $cat 'Datenbanken in der AG' 'Blocker' ($srcDatabases.Count -gt 0) "$($srcDatabases.Count) Datenbank(en) in der AG." "$($srcDatabases.Count) database(s) in the AG." `
					'Die Quell-AG enthält keine Datenbanken.' 'The source AG contains no databases.' 'Datenbanken zur AG hinzufügen.' 'Add databases to the AG.'
				$bad = @($srcDatabases | Where-Object { $_.is_suspended -eq $true -or $_.is_suspended -eq 1 -or $_.synchronization_state_desc -notin 'SYNCHRONIZED', 'SYNCHRONIZING' })
				$badNames = ($bad | ForEach-Object { $_.DatabaseName }) -join ', '
				& $add 'src.dbsync' $cat 'Datenbanken synchron' 'Blocker' ($bad.Count -eq 0) 'Alle Datenbanken laufen synchron.' 'All databases are synchronizing.' `
					"Nicht synchron oder suspendiert: $badNames" "Not synchronizing or suspended: $badNames" 'Datenbewegung fortsetzen und Synchronisation abwarten.' 'Resume data movement and wait for synchronization.'

				$srcFiles = @(& $q $inst @"
SELECT DB_NAME(mf.database_id) AS DatabaseName, mf.physical_name, mf.type_desc AS FileType, CAST(mf.size AS bigint) * 8 / 1024 AS SizeMB
FROM sys.master_files mf
JOIN sys.availability_databases_cluster adc ON adc.database_name = DB_NAME(mf.database_id)
JOIN sys.availability_groups ag ON ag.group_id = adc.group_id
WHERE ag.name = @n
"@ @{ n = $s.Ag })
			}
			catch
			{
				$err = Resolve-sqmDagError -Message $_.Exception.Message
				& $add 'src.db' $cat 'Datenbankabfrage' 'Blocker' $false "Abfrage fehlgeschlagen: $($err.CauseDe)" "Query failed: $($err.CauseEn)" $err.FixDe $err.FixEn
			}
		}
	}

	# ---- Gegenseite: Version, Kollation, Dienstkonto ----
	if ($info['src'] -and $info['tgt'])
	{
		$sv = $null; $tv = $null
		try { $sv = [version]$info['src'].ProductVersion; $tv = [version]$info['tgt'].ProductVersion } catch { Write-Verbose $_.Exception.Message }
		if ($sv -and $tv)
		{
			& $add 'x.version' 'Quelle gegen Ziel' 'Versionen kompatibel' 'Blocker' ($tv.Major -ge $sv.Major) "Ziel $($tv.Major).x ist nicht älter als Quelle $($sv.Major).x." "Target $($tv.Major).x is not older than source $($sv.Major).x." `
				"Ziel ($($info['tgt'].ProductVersion)) ist älter als Quelle ($($info['src'].ProductVersion)). Datenbanken lassen sich nicht auf eine ältere Version übertragen." "Target ($($info['tgt'].ProductVersion)) is older than source ($($info['src'].ProductVersion)). Databases cannot be moved to an older version." 'Ziel mit gleicher oder neuerer Version aufbauen.' 'Build the target with the same or a newer version.'
		}
		$colSame = ($info['src'].Collation -eq $info['tgt'].Collation)
		& $add 'x.collation' 'Quelle gegen Ziel' 'Serverkollation' 'Warning' $colSame 'Kollationen sind gleich.' 'Collations match.' `
			"Kollation unterscheidet sich ($($info['src'].Collation) / $($info['tgt'].Collation))." "Collation differs ($($info['src'].Collation) / $($info['tgt'].Collation))." 'Datenbanken behalten ihre Kollation, tempdb-Verhalten und Joins mit Systemobjekten prüfen.' 'Databases keep their collation; check tempdb behavior and joins with system objects.'

		# Dienstkonten der Gegenseite benoetigen CONNECT auf dem Endpoint jedes Replikats (alle Replikate beider Seiten)
		$topoSrc = @(); $topoTgt = @()
		try
		{
			$topoSrc = @(Get-sqmDagEndpointTopology -SqlInstance $SourceInstance -AgName $SourceAgName -SqlCredential $cred)
			$topoTgt = @(Get-sqmDagEndpointTopology -SqlInstance $TargetInstance -AgName $TargetAgName -SqlCredential $cred)
		}
		catch { Write-Verbose $_.Exception.Message }

		$unreach = @(@($topoSrc) + @($topoTgt) | Where-Object { $_.Error } | ForEach-Object { "$($_.Node): $($_.Error)" })
		if (($topoSrc.Count + $topoTgt.Count) -gt 0)
		{
			& $add 'x.nodes' 'Endpoint-Berechtigung' 'Alle Replikate erreichbar' 'Warning' ($unreach.Count -eq 0) 'Alle Replikate beider AGs sind erreichbar.' 'All replicas of both AGs are reachable.' `
				"Nicht lesbar: $($unreach -join '; ')" "Not readable: $($unreach -join '; ')" 'Erreichbarkeit und sysadmin-Recht auf diesen Replikaten pruefen. Ihre Endpoint-Rechte konnten nicht geprueft werden.' 'Check reachability and sysadmin permission on these replicas. Their endpoint permissions could not be checked.'
		}

		foreach ($dir in @(@('src', $topoSrc, $topoTgt, $TargetInstance), @('tgt', $topoTgt, $topoSrc, $SourceInstance)))
		{
			# $dir[1] = Seite, deren Konten sich anmelden; $dir[2] = Seite, deren Endpoints das Recht tragen muessen
			$accts = @($dir[1] | Where-Object { $_.Grantee } | ForEach-Object { $_.Grantee } | Sort-Object -Unique)
			$targets = @($dir[2] | Where-Object { -not $_.Error -and $_.EndpointName })
			if ($accts.Count -eq 0 -or $targets.Count -eq 0) { continue }
			$missing = @()
			foreach ($t in $targets)
			{
				foreach ($a in $accts)
				{
					if ($a -ieq $t.Grantee) { continue }
					if (@($t.Grantees) -notcontains $a) { $missing += "[$a] on [$($t.Node)]" }
				}
			}
			$acctText = $accts -join ', '
			& $add "x.connect.$($dir[0])" 'Endpoint-Berechtigung' "CONNECT für $acctText auf [$($dir[3])]" 'Warning' ($missing.Count -eq 0) "Alle Konten ($acctText) duerfen sich mit den Endpoints von [$($dir[3])] verbinden." "All accounts ($acctText) may connect to the endpoints of [$($dir[3])]." `
				"CONNECT fehlt: $($missing -join '; ')" "CONNECT missing: $($missing -join '; ')" `
				'Wird beim Anlegen automatisch gesetzt (Login und GRANT CONNECT). Fuer eine bestehende Distributed AG: Repair-sqmDagEndpointAccess bzw. Repair im sqmDagManager. Hinweis: Rechte ueber Gruppen werden nicht erkannt.' 'Granted automatically when creating (login and GRANT CONNECT). For an existing Distributed AG: Repair-sqmDagEndpointAccess or Repair in sqmDagManager. Note: permissions granted through groups are not detected.'
		}

		# ---- Zieldatenbanken, Pfade, Platz ----
		try
		{
			$tgtDbs = @(& $q $TargetInstance 'SELECT name FROM sys.databases' $null | ForEach-Object { $_.name })
			$tgtAgDbs = @(& $q $TargetInstance @"
SELECT adc.database_name AS name FROM sys.availability_databases_cluster adc
JOIN sys.availability_groups ag ON ag.group_id = adc.group_id WHERE ag.name = @n
"@ @{ n = $TargetAgName } | ForEach-Object { $_.name })
			$clash = @($srcDatabases | Where-Object { $tgtDbs -contains $_.DatabaseName -and $tgtAgDbs -notcontains $_.DatabaseName } | ForEach-Object { $_.DatabaseName })
			& $add 'tgt.dbclash' 'Ziel' 'Datenbanknamen auf dem Ziel frei' 'Blocker' ($clash.Count -eq 0) 'Keine Namenskonflikte auf dem Ziel.' 'No name conflicts on the target.' `
				"Diese Datenbanken existieren auf dem Ziel schon: $($clash -join ', ')" "These databases already exist on the target: $($clash -join ', ')" 'Datenbanken auf dem Ziel entfernen oder umbenennen (Seeding braucht ein leeres Ziel).' 'Drop or rename the databases on the target (seeding needs an empty target).'

			if ($srcFiles.Count -gt 0)
			{
				$dirs = @($srcFiles | ForEach-Object { [System.IO.Path]::GetDirectoryName($_.physical_name) } | Sort-Object -Unique)
				$missing = @()
				foreach ($d in $dirs)
				{
					$r = & $q $TargetInstance 'DECLARE @t TABLE (FileExists int, IsDir int, ParentExists int); INSERT @t EXEC master.dbo.xp_fileexist @d; SELECT IsDir FROM @t' @{ d = $d } | Select-Object -First 1
					if (-not $r -or $r.IsDir -ne 1) { $missing += $d }
				}
				$tgtMajor = 0
				try { $tgtMajor = ([version]$info['tgt'].ProductVersion).Major } catch { Write-Verbose $_.Exception.Message }
				# Standardpfade des Ziels: Ab SQL Server 2017 legt Autoseed Dateien, deren Quellverzeichnis auf dem
				# Ziel fehlt (andere Laufwerksbuchstaben), dort ab; der Assistent restauriert bei Manual Seeding
				# per MOVE dorthin. Andere Buchstaben sind dann kein Problem, sofern diese Pfade existieren.
				$defData = ''; $defLog = ''
				try
				{
					$dp = & $q $TargetInstance "SELECT CONVERT(nvarchar(512), SERVERPROPERTY('InstanceDefaultDataPath')) AS D, CONVERT(nvarchar(512), SERVERPROPERTY('InstanceDefaultLogPath')) AS L" $null | Select-Object -First 1
					if ($dp) { $defData = [string]$dp.D; $defLog = [string]$dp.L }
				}
				catch { Write-Verbose $_.Exception.Message }
				$defaultsOk = $false
				if ($defData -and $defLog)
				{
					$defaultsOk = $true
					foreach ($dd in (@($defData, $defLog) | Sort-Object -Unique))
					{
						$dr = & $q $TargetInstance 'DECLARE @t TABLE (FileExists int, IsDir int, ParentExists int); INSERT @t EXEC master.dbo.xp_fileexist @d; SELECT IsDir FROM @t' @{ d = $dd.TrimEnd('\') } | Select-Object -First 1
						if (-not $dr -or $dr.IsDir -ne 1) { $defaultsOk = $false }
					}
				}
				$relocate = ($missing.Count -gt 0 -and $tgtMajor -ge 14 -and $defaultsOk)
				$pathSeverity = if ($tgtMajor -eq 13) { 'Blocker' } else { 'Warning' }
				$pathOkDe = if ($relocate) { "Quellpfade fehlen auf dem Ziel ($($missing -join '; ')). Die Dateien landen in den Standardpfaden des Ziels (Daten: $defData, Log: $defLog)." } else { 'Alle Quellpfade existieren auf dem Ziel.' }
				$pathOkEn = if ($relocate) { "Source paths are missing on the target ($($missing -join '; ')). Files go to the target's default paths (data: $defData, log: $defLog)." } else { 'All source paths exist on the target.' }
				& $add 'tgt.paths' 'Ziel' 'Dateipfade auf dem Ziel vorhanden' $pathSeverity ($missing.Count -eq 0 -or $relocate) $pathOkDe $pathOkEn `
					"Auf dem Ziel fehlen: $($missing -join '; ')" "Missing on the target: $($missing -join '; ')" 'Pfade auf dem Ziel anlegen, sonst kann das Autoseed scheitern (unter SQL Server 2016 müssen die Pfade identisch sein).' 'Create the paths on the target, otherwise autoseed can fail (on SQL Server 2016 the paths must be identical).'

				$vols = @(& $q $TargetInstance @"
SELECT DISTINCT vs.volume_mount_point, vs.available_bytes / 1048576 AS AvailableMB
FROM sys.master_files mf CROSS APPLY sys.dm_os_volume_stats(mf.database_id, mf.file_id) vs
"@ $null)
				# Laufwerke ohne vorhandene Datenbankdatei (z. B. neue Daten-/Log-Platte) ergaenzen
				try
				{
					foreach ($fd in @(& $q $TargetInstance 'DECLARE @t TABLE (drive char(1), mb int); INSERT @t EXEC master.sys.xp_fixeddrives; SELECT drive, mb FROM @t' $null))
					{
						$mp = "$($fd.drive):\"
						if (-not ($vols | Where-Object { $_.volume_mount_point -eq $mp })) { $vols += [PSCustomObject]@{ volume_mount_point = $mp; AvailableMB = $fd.mb } }
					}
				}
				catch { Write-Verbose $_.Exception.Message }
				# Platzbedarf je Ziel-Volume anhand des tatsaechlichen Zielpfads (nicht des Quellbuchstabens)
				$needByVol = @{}
				foreach ($f in $srcFiles)
				{
					$dir = [System.IO.Path]::GetDirectoryName($f.physical_name)
					$tPath = $f.physical_name
					if ($missing -contains $dir)
					{
						$defDir = if ($f.FileType -eq 'LOG') { $defLog } else { $defData }
						if ($relocate -and $defDir) { $tPath = $defDir.TrimEnd('\') + '\' + [System.IO.Path]::GetFileName($f.physical_name) }
					}
					$best = $vols | Where-Object { $tPath -like "$($_.volume_mount_point)*" } | Sort-Object { $_.volume_mount_point.Length } -Descending | Select-Object -First 1
					if ($best) { $needByVol[$best.volume_mount_point] = [double]$needByVol[$best.volume_mount_point] + [double]$f.SizeMB }
				}
				$short = @()
				foreach ($v in $vols)
				{
					$need = $needByVol[$v.volume_mount_point]
					if ($need -and ($need * 1.1) -gt [double]$v.AvailableMB) { $short += "$($v.volume_mount_point) (benötigt ca. $([math]::Round($need)) MB, frei $($v.AvailableMB) MB)" }
				}
				& $add 'tgt.space' 'Ziel' 'Freier Platz auf dem Ziel' 'Warning' ($short.Count -eq 0) 'Genug freier Platz auf den Zielvolumes.' 'Enough free space on the target volumes.' `
					"Zu wenig Platz: $($short -join '; ')" "Not enough space: $($short -join '; ')" 'Platz schaffen oder Volume vergrößern.' 'Free up space or grow the volume.'
			}
		}
		catch
		{
			$err = Resolve-sqmDagError -Message $_.Exception.Message
			& $add 'tgt.dbcheck' 'Ziel' 'Zielprüfungen' 'Warning' $false "Prüfung unvollständig: $($err.CauseDe)" "Check incomplete: $($err.CauseEn)" $err.FixDe $err.FixEn
		}
	}

	# ---- Zusatzpruefungen fuer das Seeding ----
	if ($info['src'] -and $info['tgt'] -and $srcDatabases.Count -gt 0)
	{
		$catSrc = "Quelle ($SourceInstance)"
		$srcNames = @($srcDatabases | ForEach-Object { $_.DatabaseName })

		# TDE: Das Zertifikat muss auf dem Ziel mit gleichem Thumbprint vorhanden sein
		try
		{
			$tde = @(& $q $SourceInstance @"
SELECT DB_NAME(k.database_id) AS DatabaseName, CONVERT(varchar(100), k.encryptor_thumbprint, 2) AS Thumbprint
FROM sys.dm_database_encryption_keys k
JOIN sys.availability_databases_cluster adc ON adc.database_name = DB_NAME(k.database_id)
JOIN sys.availability_groups ag ON ag.group_id = adc.group_id
WHERE ag.name = @n AND k.encryptor_type = 'CERTIFICATE'
"@ @{ n = $SourceAgName })
			$tgtCerts = @(& $q $TargetInstance 'SELECT CONVERT(varchar(100), thumbprint, 2) AS Thumbprint FROM sys.certificates' $null | ForEach-Object { $_.Thumbprint })
			$noCert = @($tde | Where-Object { $tgtCerts -notcontains $_.Thumbprint } | ForEach-Object { $_.DatabaseName })
			if ($tde.Count -eq 0)
			{
				& $add 'src.tde' $catSrc 'TDE-Zertifikate auf dem Ziel' 'Blocker' $true 'Keine TDE-verschlüsselten Datenbanken.' 'No TDE encrypted databases.' '' ''
			}
			else
			{
				& $add 'src.tde' $catSrc 'TDE-Zertifikate auf dem Ziel' 'Blocker' ($noCert.Count -eq 0) "Alle $($tde.Count) TDE-Zertifikate sind auf dem Ziel vorhanden." "All $($tde.Count) TDE certificates exist on the target." `
					"TDE-Zertifikat fehlt auf dem Ziel für: $($noCert -join ', ')" "TDE certificate missing on the target for: $($noCert -join ', ')" 'Zertifikat und privaten Schlüssel auf das Ziel übertragen (Backup und Restore des Zertifikats), dann erneut prüfen.' 'Transfer the certificate and its private key to the target (certificate backup and restore), then check again.'
			}
		}
		catch
		{
			$err = Resolve-sqmDagError -Message $_.Exception.Message
			& $add 'src.tde' $catSrc 'TDE-Zertifikate auf dem Ziel' 'Warning' $false "TDE-Prüfung unvollständig: $($err.CauseDe)" "TDE check incomplete: $($err.CauseEn)" $err.FixDe $err.FixEn
		}

		# FILESTREAM und In-Memory
		$fs = @($srcFiles | Where-Object { $_.FileType -eq 'FILESTREAM' } | ForEach-Object { $_.DatabaseName } | Sort-Object -Unique)
		& $add 'src.filestream' $catSrc 'FILESTREAM und In-Memory' 'Warning' ($fs.Count -eq 0) 'Keine FILESTREAM- oder In-Memory-Dateien.' 'No FILESTREAM or In-Memory files.' `
			"Dateien vom Typ FILESTREAM oder In-Memory in: $($fs -join ', ')" "FILESTREAM or In-Memory files in: $($fs -join ', ')" 'Das Seeding dieser Datenbanken vorab auf einem Testsystem prüfen.' 'Test the seeding of these databases on a test system first.'

		if ($SeedingMode -eq 'Automatic')
		{
			# Seeding-Modus der Ziel-Replikate (die Ziel-AG seedet ihre Secondaries selbst)
			try
			{
				$tgtRep = @(& $q $TargetInstance @"
SELECT ar.replica_server_name, ar.seeding_mode_desc
FROM sys.availability_replicas ar
JOIN sys.availability_groups ag ON ag.group_id = ar.group_id
WHERE ag.name = @n
"@ @{ n = $TargetAgName })
				$notAuto = @($tgtRep | Where-Object { $_.seeding_mode_desc -ne 'AUTOMATIC' } | ForEach-Object { $_.replica_server_name })
				& $add 'tgt.seedmode' 'Ziel' 'Seeding-Modus der Ziel-Replikate' 'Blocker' ($notAuto.Count -eq 0) "Alle $($tgtRep.Count) Ziel-Replikat(e) stehen auf AUTOMATIC." "All $($tgtRep.Count) target replica(s) are set to AUTOMATIC." `
					"Nicht auf AUTOMATIC: $($notAuto -join ', ')" "Not set to AUTOMATIC: $($notAuto -join ', ')" 'Auf der Ziel-AG je Replikat SEEDING_MODE = AUTOMATIC setzen (ALTER AVAILABILITY GROUP ... MODIFY REPLICA) oder manuelles Seeding wählen.' 'Set SEEDING_MODE = AUTOMATIC per replica on the target AG (ALTER AVAILABILITY GROUP ... MODIFY REPLICA) or choose manual seeding.'
				if ($tgtRep.Count -gt 1)
				{
					& $add 'tgt.createany' 'Ziel' 'CREATE ANY DATABASE auf Ziel-Replikaten' 'Warning' $false '' '' `
						"Die Ziel-AG hat $($tgtRep.Count) Replikate. Das Recht CREATE ANY DATABASE wird nur auf dem Ziel-Primary gesetzt und lässt sich nicht abfragen." "The target AG has $($tgtRep.Count) replicas. CREATE ANY DATABASE is only granted on the target primary and cannot be queried." `
						'Wird beim Anlegen auf jedem Ziel-Replikat automatisch gesetzt. Manuell: ALTER AVAILABILITY GROUP [Ziel-AG] GRANT CREATE ANY DATABASE (auf jedem Replikat).' 'Granted automatically on every target replica when creating. Manually: ALTER AVAILABILITY GROUP [target AG] GRANT CREATE ANY DATABASE (on every replica).'
				}
			}
			catch
			{
				$err = Resolve-sqmDagError -Message $_.Exception.Message
				& $add 'tgt.seedmode' 'Ziel' 'Seeding-Modus der Ziel-Replikate' 'Warning' $false "Prüfung unvollständig: $($err.CauseDe)" "Check incomplete: $($err.CauseEn)" $err.FixDe $err.FixEn
			}

			# Fruehere Seeding-Fehler auf dem Ziel
			try
			{
				$failed = @(& $q $TargetInstance @"
SELECT adc.database_name AS DatabaseName
FROM sys.dm_hadr_automatic_seeding s
LEFT JOIN sys.availability_databases_cluster adc ON adc.group_database_id = s.ag_db_id
WHERE s.current_state = 'FAILED'
"@ $null | Where-Object { $srcNames -contains $_.DatabaseName } | ForEach-Object { $_.DatabaseName } | Sort-Object -Unique)
				& $add 'tgt.seedfail' 'Ziel' 'Frühere Seeding-Fehler auf dem Ziel' 'Warning' ($failed.Count -eq 0) 'Keine fehlgeschlagenen Seeding-Läufe gefunden.' 'No failed seeding runs found.' `
					"Fehlgeschlagenes Seeding für: $($failed -join ', ')" "Failed seeding for: $($failed -join ', ')" 'Ursache klären (sys.dm_hadr_automatic_seeding, Fehlerprotokoll des Ziels) und Reste auf dem Ziel entfernen.' 'Find the cause (sys.dm_hadr_automatic_seeding, error log of the target) and remove leftovers on the target.'
			}
			catch { Write-Verbose $_.Exception.Message }

			# Log-Platz auf der Quelle (Heuristik: das Log kann waehrend des Seedings nicht abgeschnitten werden)
			try
			{
				$logVols = @(& $q $SourceInstance @"
SELECT DISTINCT vs.volume_mount_point, vs.available_bytes / 1048576 AS AvailableMB
FROM sys.master_files mf CROSS APPLY sys.dm_os_volume_stats(mf.database_id, mf.file_id) vs
WHERE mf.type_desc = 'LOG'
"@ $null)
				$tight = @()
				foreach ($v in $logVols)
				{
					$logSize = ($srcFiles | Where-Object { $_.FileType -eq 'LOG' -and $_.physical_name -like "$($v.volume_mount_point)*" } | Measure-Object -Property SizeMB -Sum).Sum
					if ($logSize -and [double]$v.AvailableMB -lt $logSize) { $tight += "$($v.volume_mount_point) (Logs $([math]::Round($logSize)) MB, frei $($v.AvailableMB) MB)" }
				}
				& $add 'src.logspace' $catSrc 'Log-Platz auf der Quelle' 'Warning' ($tight.Count -eq 0) 'Auf den Log-Volumes ist mindestens so viel frei wie die Logs belegen.' 'The log volumes have at least as much free space as the logs use.' `
					"Wenig freier Platz für Log-Wachstum: $($tight -join '; ')" "Little free space for log growth: $($tight -join '; ')" 'Während des Seedings kann das Log nicht abgeschnitten werden. Platz schaffen oder das Seeding in einer ruhigen Zeit starten.' 'The log cannot be truncated during seeding. Free up space or start the seeding during a quiet period.'
			}
			catch { Write-Verbose $_.Exception.Message }
		}
	}

	# ---- Netz: DNS und Port (vom ausführenden Rechner) ----
	foreach ($f in @(@('src', $SourceFqdn), @('tgt', $TargetFqdn)))
	{
		if (-not $f[1]) { continue }
		$fq = $f[1]
		$netPort = [int]$plannedPort[$f[0]]
		$resolved = $false
		try { $resolved = [bool]([System.Net.Dns]::GetHostAddresses($fq) | Select-Object -First 1) } catch { $resolved = $false }
		& $add "net.dns.$($f[0])" 'Netzwerk' "DNS [$fq]" 'Warning' $resolved "[$fq] wird aufgelöst." "[$fq] resolves." `
			"[$fq] ist von diesem Rechner nicht auflösbar." "[$fq] cannot be resolved from this machine." 'FQDN prüfen. Entscheidend ist die Auflösung durch den jeweils anderen SQL Server.' 'Check the FQDN. What matters is resolution from the other SQL Server.'
		if ($resolved)
		{
			$open = $false
			$tcp = New-Object System.Net.Sockets.TcpClient
			try
			{
				$iar = $tcp.BeginConnect($fq, $netPort, $null, $null)
				$open = ($iar.AsyncWaitHandle.WaitOne(3000, $false) -and $tcp.Connected)
			}
			catch { $open = $false }
			finally { $tcp.Close() }
			& $add "net.port.$($f[0])" 'Netzwerk' "Port $netPort auf [$fq]" 'Warning' $open "Port $netPort ist erreichbar." "Port $netPort is reachable." `
				"Port $netPort auf [$fq] antwortet von diesem Rechner nicht. Stimmt der Port mit dem Endpoint dieser Seite ueberein, blockiert eine Firewall oder der Endpoint lauscht auf einem anderen Port." "Port $netPort on [$fq] does not answer from this machine. If the port matches the endpoint of this side, a firewall blocks it or the endpoint listens on another port." 'Endpoint-Port dieser Seite pruefen (siehe Endpoint-Port-Check) und die Firewall zwischen den Clustern (Server zu Server). Dieser Test laeuft vom Rechner des Tools, nicht von Server zu Server.' 'Check the endpoint port of this side (see the endpoint port check) and the firewall between the clusters (server to server). This test runs from the tool machine, not server to server.'
		}
	}

	# ---- Backup-Pfad bei manuellem Seeding ----
	if ($SeedingMode -eq 'Manual')
	{
		$hasPath = [bool]$BackupPath
		& $add 'seed.path' 'Seeding' 'Backup-Pfad angegeben' 'Blocker' $hasPath "Backup-Pfad: $BackupPath" "Backup path: $BackupPath" `
			'Bei manuellem Seeding wird ein Backup-Pfad benötigt.' 'Manual seeding needs a backup path.' 'Pfad angeben (UNC empfohlen).' 'Enter a path (UNC recommended).'
		if ($hasPath)
		{
			$isUnc = ($BackupPath -like '\\*')
			& $add 'seed.unc' 'Seeding' 'Backup-Pfad ist UNC' 'Warning' $isUnc 'Der Pfad ist ein UNC-Pfad.' 'The path is a UNC path.' `
				'Ein Laufwerkspfad existiert auf Quelle und Ziel meist nicht identisch.' 'A drive path rarely exists identically on source and target.' 'UNC-Freigabe verwenden, auf die beide SQL-Dienstkonten zugreifen.' 'Use a UNC share that both SQL service accounts can access.'
			if ($isUnc)
			{
				$reach = $false
				try { $reach = [bool](Test-Path -LiteralPath $BackupPath -ErrorAction Stop) } catch { $reach = $false }
				& $add 'seed.reach' 'Seeding' 'Backup-Pfad erreichbar' 'Warning' $reach 'Der Pfad ist erreichbar.' 'The path is reachable.' `
					'Der Pfad ist von diesem Rechner nicht erreichbar.' 'The path is not reachable from this machine.' 'Freigabe und Berechtigungen prüfen (die SQL-Dienstkonten müssen schreiben und lesen).' 'Check share and permissions (the SQL service accounts must write and read).'
			}
		}
	}

	$blockers = @($checks | Where-Object { $_.Status -eq 'Fail' })
	$warnings = @($checks | Where-Object { $_.Status -eq 'Warn' })
	return [PSCustomObject]@{
		SourceInstance   = $SourceInstance
		SourceAgName     = $SourceAgName
		TargetInstance   = $TargetInstance
		TargetAgName     = $TargetAgName
		DistributedAgName = $dagName
		Checks           = $checks.ToArray()
		Blockers         = $blockers
		Warnings         = $warnings
		Passed           = @($checks | Where-Object { $_.Status -eq 'Pass' }).Count
		CanProceed       = ($blockers.Count -eq 0 -and $checks.Count -gt 0)
		SourceDatabases  = @($srcDatabases | ForEach-Object { $_.DatabaseName })
		Timestamp        = Get-Date
	}
}
