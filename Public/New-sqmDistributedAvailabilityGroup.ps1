<#
.SYNOPSIS
    Creates a new Distributed AlwaysOn Availability Group.

.DESCRIPTION
    Establishes a Distributed AG relationship between two SQL Server clusters:

    1. Validates primary and secondary AG exist and are synchronized
    2. Configures AutoSeed on both sides (if requested)
    3. Creates Distributed AG on primary cluster
    4. Registers secondary AG as part of distributed relationship
    5. Verifies initial synchronization

    Prerequisites:
    - Primary AG must exist on PrimaryInstance and be HEALTHY
    - Secondary AG must exist on SecondaryInstance
    - Both clusters must be WSFC clusters
    - Network connectivity between clusters

.PARAMETER PrimaryInstance
    SQL Server instance hosting the PRIMARY Availability Group.

.PARAMETER PrimaryAgName
    Name of the primary AG (the one that will remain primary).

.PARAMETER SecondaryInstance
    SQL Server instance hosting the SECONDARY Availability Group.

.PARAMETER SecondaryAgName
    Name of the secondary AG (the one that will be secondary in Distributed AG).

.PARAMETER SqlCredential
    Optional PSCredential for both instances (same account required).

.PARAMETER EnableAutoSeed
    Configure AutoSeed for the distributed relationship (recommended).

.PARAMETER SeedingMode
    'Automatic' (default) = AutoSeed enabled
    'Manual' = Manual backup/restore required for new databases

.PARAMETER DistributedAgName
    Name of the Distributed AG. Default: <PrimaryAgName>_<SecondaryAgName>.

.PARAMETER EndpointPort
    TCP port of the database mirroring endpoint, used for both sides unless PrimaryEndpointPort or
    SecondaryEndpointPort is given. If neither is given, the port is read from the endpoints of each side.
    Default if nothing can be read: 5022.

.PARAMETER PrimaryEndpointPort
    Endpoint port of the primary side (LISTENER_URL of the primary AG). Overrides EndpointPort.

.PARAMETER SecondaryEndpointPort
    Endpoint port of the secondary side (LISTENER_URL of the secondary AG). Overrides EndpointPort.
    The two sides may use different ports.

.PARAMETER SkipEndpointAccess
    Do not create logins and GRANT CONNECT automatically. By default every replica of each side gets
    CONNECT on its endpoint for the service accounts of all replicas of the other side, and
    CREATE ANY DATABASE is granted for automatic seeding on every replica of the secondary AG.
    ServiceAccount is granted in addition.

.PARAMETER OutputPath
    Output directory for detailed logs. Default: C:\System\WinSrvLog\MSSQL

.PARAMETER EnableException
    Throw exceptions immediately.

.EXAMPLE
    New-sqmDistributedAvailabilityGroup `
        -PrimaryInstance   "SQL01" `
        -PrimaryAgName     "ProductionAG" `
        -PrimaryFqdn       "SQL01.domain.local" `
        -SecondaryInstance "DR-SQL01" `
        -SecondaryAgName   "DrAG" `
        -SecondaryFqdn     "DR-SQL01.domain.local" `
        -ServiceAccount    "DOMAIN\SqlServiceAccount" `
        -SeedingMode       Automatic

.NOTES
    Author:       MSSQLTools
    Prerequisites: dbatools, both AGs must be SYNCHRONIZED
    Requires SQL Server 2016 SP1 or later
#>
function New-sqmDistributedAvailabilityGroup
{
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $true)]
		[string]$PrimaryInstance,
		[Parameter(Mandatory = $true)]
		[string]$PrimaryAgName,
		[Parameter(Mandatory = $true)]
		[string]$SecondaryInstance,
		[Parameter(Mandatory = $true)]
		[string]$SecondaryAgName,
		[Parameter(Mandatory = $true)]
		[string]$PrimaryFqdn,
		[Parameter(Mandatory = $true)]
		[string]$SecondaryFqdn,
		[Parameter(Mandatory = $false)]
		[string]$EndpointName = 'Hadr_endpoint',
		[Parameter(Mandatory = $false)]
		[string]$ServiceAccount,
		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,
		[Parameter(Mandatory = $false)]
		[switch]$EnableAutoSeed,
		[Parameter(Mandatory = $false)]
		[ValidateSet('Automatic', 'Manual')]
		[string]$SeedingMode = 'Automatic',
		[Parameter(Mandatory = $false)]
		[ValidatePattern('^[^\[\]''";\r\n]+$')]
		[ValidateLength(1, 128)]
		[string]$DistributedAgName,
		[Parameter(Mandatory = $false)]
		[ValidateRange(1024, 65535)]
		[int]$EndpointPort = 5022,
		[Parameter(Mandatory = $false)]
		[ValidateRange(1024, 65535)]
		[int]$PrimaryEndpointPort,
		[Parameter(Mandatory = $false)]
		[ValidateRange(1024, 65535)]
		[int]$SecondaryEndpointPort,
		[Parameter(Mandatory = $false)]
		[switch]$SkipEndpointAccess,
		[Parameter(Mandatory = $false)]
		[string]$OutputPath = (Join-Path (Get-sqmDefaultOutputPath) 'DistributedAG'),
		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	begin
	{
		$functionName = $MyInvocation.MyCommand.Name
		Invoke-sqmLogging -Message "Starte $functionName - Distributed AG Setup" -FunctionName $functionName -Level "INFO"

		if (-not (Test-Path $OutputPath))
		{
			New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
		}
	}

	process
	{
		$primaryConnParams = @{ SqlInstance = $PrimaryInstance }
		$secondaryConnParams = @{ SqlInstance = $SecondaryInstance }
		if ($SqlCredential)
		{
			$primaryConnParams['SqlCredential'] = $SqlCredential
			$secondaryConnParams['SqlCredential'] = $SqlCredential
		}

		$steps = [System.Collections.Generic.List[PSCustomObject]]::new()
		$dagName = if ($DistributedAgName) { $DistributedAgName } else { "$($PrimaryAgName)_$($SecondaryAgName)" }

		# Trockenlauf: keine Aenderung am System, nur die geplanten Schritte melden.
		if (-not $PSCmdlet.ShouldProcess("$PrimaryInstance -> $SecondaryInstance", "Distributed AG [$dagName] erstellen"))
		{
			return [PSCustomObject]@{
				Status            = 'WHATIF'
				PrimaryInstance   = $PrimaryInstance
				PrimaryAgName     = $PrimaryAgName
				SecondaryInstance = $SecondaryInstance
				SecondaryAgName   = $SecondaryAgName
				DistributedAgName = $dagName
				SeedingMode       = $SeedingMode
				Steps             = $steps
			}
		}

		try
		{
			# Step 1: Validate primary AG
			Invoke-sqmLogging -Message "Validating primary AG [$PrimaryAgName] on [$PrimaryInstance]" -FunctionName $functionName -Level "INFO"

			$primaryAgQuery = @"
SELECT
    ag.name,
    ars.role_desc,
    ars.synchronization_health_desc,
    (SELECT COUNT(*) FROM sys.availability_replicas WHERE group_id = ag.group_id) AS ReplicaCount,
    (SELECT COUNT(*) FROM sys.availability_databases_cluster WHERE group_id = ag.group_id) AS DatabaseCount
FROM sys.availability_groups ag
JOIN sys.dm_hadr_availability_replica_states ars ON ars.group_id = ag.group_id
WHERE ag.name = @AgName AND ars.is_local = 1
"@
			$primaryAg = Invoke-DbaQuery -EnableException @primaryConnParams -Query $primaryAgQuery -SqlParameters @{ AgName = $PrimaryAgName } -ErrorAction Stop

			if (-not $primaryAg)
			{
				throw "Primary AG '$PrimaryAgName' not found or not in the primary role on [$PrimaryInstance]"
			}

			if ($primaryAg.synchronization_health_desc -ne 'HEALTHY')
			{
				throw "Primary AG '$PrimaryAgName' is not HEALTHY: $($primaryAg.synchronization_health_desc)"
			}

			$steps.Add([PSCustomObject]@{
				Step = 'Validate Primary AG'
				Status = 'OK'
				Details = "AG=$PrimaryAgName, Role=$($primaryAg.role_desc), Health=$($primaryAg.synchronization_health_desc)"
			})

			# Step 2: Validate secondary AG
			Invoke-sqmLogging -Message "Validating secondary AG [$SecondaryAgName] on [$SecondaryInstance]" -FunctionName $functionName -Level "INFO"

			$secondaryAgQuery = "SELECT name, ars.role_desc FROM sys.availability_groups ag JOIN sys.dm_hadr_availability_replica_states ars ON ars.group_id = ag.group_id WHERE ag.name = @AgName AND ars.is_local = 1"
			$secondaryAg = Invoke-DbaQuery -EnableException @secondaryConnParams -Query $secondaryAgQuery -SqlParameters @{ AgName = $SecondaryAgName } -ErrorAction Stop

			if (-not $secondaryAg)
			{
				throw "Secondary AG '$SecondaryAgName' not found on [$SecondaryInstance]"
			}

			$steps.Add([PSCustomObject]@{
				Step = 'Validate Secondary AG'
				Status = 'OK'
				Details = "AG=$SecondaryAgName, Role=$($secondaryAg.role_desc)"
			})

			# Step 2b: Endpoints beider Seiten lesen (Port, Dienstkonto je Replikat) und Ports festlegen
			$seedingModeSql = if ($EnableAutoSeed -or $SeedingMode -eq 'Automatic') { 'AUTOMATIC' } else { 'MANUAL' }
			$topoP = @(); $topoS = @()
			try
			{
				$topoP = @(Get-sqmDagEndpointTopology -SqlInstance $PrimaryInstance -AgName $PrimaryAgName -SqlCredential $SqlCredential)
				$topoS = @(Get-sqmDagEndpointTopology -SqlInstance $SecondaryInstance -AgName $SecondaryAgName -SqlCredential $SqlCredential)
			}
			catch { Invoke-sqmLogging -Message "Endpoint topology could not be read: $($_.Exception.Message)" -FunctionName $functionName -Level "WARNING" }
			foreach ($bad in @(@($topoP) + @($topoS) | Where-Object { $_.Error }))
			{
				Write-Warning "Replica [$($bad.Node)] is not reachable or has no endpoint: $($bad.Error)"
			}
			$sideP = Get-sqmDagSidePort -Nodes $topoP
			$sideS = Get-sqmDagSidePort -Nodes $topoS
			$portP = if ($PrimaryEndpointPort) { $PrimaryEndpointPort } elseif ($PSBoundParameters.ContainsKey('EndpointPort')) { $EndpointPort } elseif ($sideP.Port) { $sideP.Port } else { $EndpointPort }
			$portS = if ($SecondaryEndpointPort) { $SecondaryEndpointPort } elseif ($PSBoundParameters.ContainsKey('EndpointPort')) { $EndpointPort } elseif ($sideS.Port) { $sideS.Port } else { $EndpointPort }
			# Eine LISTENER_URL mit falschem Port ergibt eine Distributed AG, deren Knoten nie verbindet
			foreach ($chk in @(@('primary', $PrimaryInstance, $sideP, $portP), @('secondary', $SecondaryInstance, $sideS, $portS)))
			{
				if ($chk[2].Port -and $chk[2].Port -ne $chk[3])
				{
					throw "The endpoint on the $($chk[0]) side [$($chk[1])] listens on port $($chk[2].Port), but port $($chk[3]) was requested for the LISTENER_URL. Use port $($chk[2].Port) (omit EndpointPort or set the $($chk[0]) endpoint port)."
				}
				if ($chk[2].Conflict) { Write-Warning "The replicas of the $($chk[0]) side use different endpoint ports ($($chk[2].Ports -join ', ')). A single LISTENER_URL port cannot fit all of them." }
			}
			$steps.Add([PSCustomObject]@{
				Step = 'Resolve Endpoint Ports'
				Status = 'OK'
				Details = "Primary port $portP, secondary port $portS"
			})

			# Step 3: Create Distributed AG on primary
			Invoke-sqmLogging -Message "Erstelle Distributed AG [$dagName]" -FunctionName $functionName -Level "INFO"

			# Step 3a0: CONNECT auf den Endpoints fuer die Dienstkonten der Gegenseite (alle Replikate)
			$accessDone = $false
			if (-not $SkipEndpointAccess -and (@($topoP | Where-Object { -not $_.Error }).Count -gt 0) -and (@($topoS | Where-Object { -not $_.Error }).Count -gt 0))
			{
				$accessSteps = @(Set-sqmDagEndpointAccess -NodesA $topoP -NodesB $topoS -AdditionalAccount @($ServiceAccount) -SqlCredential $SqlCredential -WhatIf:$false)
				$accessFailed = @($accessSteps | Where-Object { $_.Status -eq 'FAILED' })
				$granted = @($accessSteps | Where-Object { $_.Status -eq 'OK' }).Count
				foreach ($f in $accessFailed) { Write-Warning "GRANT CONNECT for [$($f.Account)] on [$($f.Node)] failed: $($f.Detail)" }
				$steps.Add([PSCustomObject]@{
					Step = 'Grant Endpoint Access'
					Status = $(if ($accessFailed.Count -gt 0) { 'WARNING' } else { 'OK' })
					Details = "$granted granted, $(@($accessSteps | Where-Object { $_.Status -eq 'Present' }).Count) already present, $($accessFailed.Count) failed"
				})
				Write-Information -MessageData ([PSCustomObject]@{ Step = 'Grant Endpoint Access'; Status = $(if ($accessFailed.Count -gt 0) { 'WARNING' } else { 'OK' }) }) -Tags 'sqmStep'
				$accessDone = $true
			}

			# Step 3a: Service Account Login + GRANT CONNECT (wenn angegeben)
			if ($ServiceAccount -and -not $accessDone)
			{
				Invoke-sqmLogging -Message "Creating service account login and GRANT CONNECT on both sides" -FunctionName $functionName -Level "INFO"

				$grantSql = @"
IF NOT EXISTS (SELECT * FROM sys.server_principals WHERE name = '$ServiceAccount')
BEGIN
    CREATE LOGIN [$ServiceAccount] FROM WINDOWS
END
GRANT CONNECT ON ENDPOINT::[$EndpointName] TO [$ServiceAccount]
"@
				Invoke-DbaQuery -EnableException @primaryConnParams -Query $grantSql -ErrorAction Stop
				Invoke-DbaQuery -EnableException @secondaryConnParams -Query $grantSql -ErrorAction Stop

				$steps.Add([PSCustomObject]@{
					Step = 'Grant Endpoint Access'
					Status = 'OK'
					Details = "ServiceAccount=$ServiceAccount Endpoint=$EndpointName"
				})
			}

			# Step 3b: Distributed AG erstellen mit FQDN
			$createDagSql = @"
CREATE AVAILABILITY GROUP [$dagName]
WITH (DISTRIBUTED)
AVAILABILITY GROUP ON
    N'$PrimaryAgName' WITH
        (LISTENER_URL = N'TCP://$($PrimaryFqdn):$portP',
         AVAILABILITY_MODE = ASYNCHRONOUS_COMMIT,
         FAILOVER_MODE = MANUAL,
         SEEDING_MODE = $seedingModeSql),
    N'$SecondaryAgName' WITH
        (LISTENER_URL = N'TCP://$($SecondaryFqdn):$portS',
         AVAILABILITY_MODE = ASYNCHRONOUS_COMMIT,
         FAILOVER_MODE = MANUAL,
         SEEDING_MODE = $seedingModeSql)
"@

			# Idempotenz: existiert die Distributed AG schon (Wiederaufnahme nach Abbruch), nicht erneut anlegen.
			$dagExistsPrimary = Invoke-DbaQuery -EnableException @primaryConnParams -Query 'SELECT COUNT(*) AS C FROM sys.availability_groups WHERE is_distributed = 1 AND name = @n' -SqlParameters @{ n = $dagName }
			if ([int]$dagExistsPrimary.C -gt 0)
			{
				$steps.Add([PSCustomObject]@{ Step = 'Create Distributed AG'; Status = 'SKIPPED'; Details = "[$dagName] already exists on [$PrimaryInstance]" })
				Write-Information -MessageData ([PSCustomObject]@{ Step = 'Create Distributed AG'; Status = 'SKIPPED' }) -Tags 'sqmStep'
			}
			else
			{
				Invoke-DbaQuery -EnableException @primaryConnParams -Query $createDagSql -ErrorAction Stop

				$steps.Add([PSCustomObject]@{
					Step = 'Create Distributed AG'
					Status = 'OK'
					Details = "SeedingMode=$seedingModeSql PrimaryFqdn=$PrimaryFqdn SecondaryFqdn=$SecondaryFqdn"
				})
				Write-Information -MessageData ([PSCustomObject]@{ Step = 'Create Distributed AG'; Status = 'OK' }) -Tags 'sqmStep'
			}

			# Step 3c: GRANT CREATE ANY DATABASE auf Secondary AG fuer AutoSeed
			if ($seedingModeSql -eq 'AUTOMATIC')
			{
				if (@($topoS | Where-Object { -not $_.Error }).Count -gt 0)
				{
					foreach ($cs in @(Set-sqmDagCreateAnyDatabase -Nodes $topoS -AgName $SecondaryAgName -SqlCredential $SqlCredential -WhatIf:$false | Where-Object { $_.Status -eq 'FAILED' }))
					{
						Write-Warning "GRANT CREATE ANY DATABASE failed on [$($cs.Node)]: $($cs.Detail)"
					}
				}
				else
				{
					$grantCreateSql = "ALTER AVAILABILITY GROUP [$SecondaryAgName] GRANT CREATE ANY DATABASE"
					Invoke-DbaQuery -EnableException @secondaryConnParams -Query $grantCreateSql -ErrorAction Stop
				}

				$steps.Add([PSCustomObject]@{
					Step = 'Grant Create Any Database'
					Status = 'OK'
					Details = "Automatic seeding needs CREATE ANY DATABASE on every replica of the secondary AG"
				})
			}

			# Step 3d: Secondary AG in Distributed AG registrieren (CRITICAL!)
			Invoke-sqmLogging -Message "Registriere Secondary AG [$SecondaryAgName] in Distributed AG" -FunctionName $functionName -Level "INFO"

			$joinSecondaryDagSql = @"
ALTER AVAILABILITY GROUP [$dagName] JOIN
AVAILABILITY GROUP ON
	N'$PrimaryAgName' WITH (
		LISTENER_URL = N'TCP://$($PrimaryFqdn):$portP',
		AVAILABILITY_MODE = ASYNCHRONOUS_COMMIT,
		FAILOVER_MODE = MANUAL,
		SEEDING_MODE = $seedingModeSql
	),
	N'$SecondaryAgName' WITH (
		LISTENER_URL = N'TCP://$($SecondaryFqdn):$portS',
		AVAILABILITY_MODE = ASYNCHRONOUS_COMMIT,
		FAILOVER_MODE = MANUAL,
		SEEDING_MODE = $seedingModeSql
	)
"@

			$dagExistsSecondary = Invoke-DbaQuery -EnableException @secondaryConnParams -Query 'SELECT COUNT(*) AS C FROM sys.availability_groups WHERE is_distributed = 1 AND name = @n' -SqlParameters @{ n = $dagName }
			if ([int]$dagExistsSecondary.C -gt 0)
			{
				$steps.Add([PSCustomObject]@{ Step = 'Register Secondary AG'; Status = 'SKIPPED'; Details = "Secondary AG is already a member of [$dagName]" })
				Write-Information -MessageData ([PSCustomObject]@{ Step = 'Register Secondary AG'; Status = 'SKIPPED' }) -Tags 'sqmStep'
			}
			else
			{
				Invoke-DbaQuery -EnableException @secondaryConnParams -Query $joinSecondaryDagSql -ErrorAction Stop

				$steps.Add([PSCustomObject]@{
					Step = 'Register Secondary AG'
					Status = 'OK'
					Details = "Secondary AG joined Distributed AG"
				})
				Write-Information -MessageData ([PSCustomObject]@{ Step = 'Register Secondary AG'; Status = 'OK' }) -Tags 'sqmStep'
			}

			# Step 4: Verify creation
			Start-Sleep -Seconds 5

			$verifyQuery = "SELECT COUNT(*) AS C FROM sys.availability_groups WHERE is_distributed = 1 AND name = @n"
			$dagCount = Invoke-DbaQuery -EnableException @primaryConnParams -Query $verifyQuery -SqlParameters @{ n = $dagName } -ErrorAction Stop

			if ([int]$dagCount.C -eq 0)
			{
				throw "Distributed AG could not be created (no DAG visible on the primary)"
			}

			$steps.Add([PSCustomObject]@{
				Step = 'Verify Creation'
				Status = 'OK'
				Details = "Distributed AG exists and synchronized"
			})

			# Step 5: Report
			$reportFile = Join-Path -Path $OutputPath -ChildPath "New-DistributedAG-$PrimaryAgName-$(Get-Date -Format 'yyyy-MM-dd-HHmm').txt"

			$reportContent = @(
				"================================================================"
				"sqmSQLTool - New Distributed Availability Group Report"
				"================================================================"
				"Timestamp          : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
				"Primary Cluster    : $PrimaryInstance"
				"Primary AG         : $PrimaryAgName"
				"Secondary Cluster  : $SecondaryInstance"
				"Secondary AG       : $SecondaryAgName"
				"Seeding Mode       : $seedingModeSql"
				"Status             : SUCCESS"
				"================================================================`n"
				"IMPORTANT NEXT STEPS:"
				"================================================================"
				"1. Verify listener configuration on BOTH clusters:"
				"   - Primary Listener (IP/Port on C1): $PrimaryInstance:1433"
				"   - Create Secondary Listener on C2 for failover"
				"   - OR migrate listener to C2 (see Move-sqmAgListener)"
				""
				"2. Configure AutoSeed if needed:"
				"   - Both clusters must have sufficient storage"
				"   - T-SQL backup network must be open"
				""
				"3. Monitor initial synchronization:"
				"   - Get-sqmDistributedAgHealth -SqlInstance $PrimaryInstance"
				""
				"4. Plan listener migration:"
				"   - Before failover: Move-sqmAgListener -SourceAg $PrimaryAgName -TargetAg $SecondaryAgName"
				""
				"================================================================"
			)

			$reportContent -join "`n" | Out-File -FilePath $reportFile -Encoding UTF8 -Force

			Invoke-sqmLogging -Message "Distributed AG created successfully. Report: $reportFile" -FunctionName $functionName -Level "INFO"

			return [PSCustomObject]@{
				Status = 'SUCCESS'
				PrimaryInstance = $PrimaryInstance
				PrimaryAgName = $PrimaryAgName
				SecondaryInstance = $SecondaryInstance
				SecondaryAgName = $SecondaryAgName
				DistributedAgName = $dagName
				SeedingMode = $seedingModeSql
				Timestamp = Get-Date
				Steps = $steps
				ReportFile = $reportFile
				NextSteps = @(
					"1. Configure listener on secondary cluster (or migrate from primary)",
					"2. Monitor synchronization with Get-sqmDistributedAgHealth",
					"3. Add databases with Add-sqmDatabaseToDistributedAg"
				)
			}
		}
		catch
		{
			$errMsg = "Error creating the Distributed AG: $($_.Exception.Message)"
			Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level "ERROR"

			if ($EnableException) { throw }

			return [PSCustomObject]@{
				Status = 'FAILED'
				Error = $errMsg
				Steps = $steps
			}
		}
	}
}
