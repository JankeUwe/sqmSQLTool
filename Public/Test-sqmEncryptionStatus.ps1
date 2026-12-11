<#
.SYNOPSIS
    Checks how well a SQL Server instance is encrypted (connections, endpoints, data at rest, backups) and returns prioritised recommendations.

.DESCRIPTION
    Reads the encryption configuration of one or more instances with read-only T-SQL (no WinRM needed)
    and rates every check as OK, Info, Warning or Critical. Each finding carries a recommendation and,
    where one exists, a ready-to-use command or T-SQL template.

    Data in transit
      - Force Encryption (clients may otherwise connect unencrypted)
      - Strict Encryption / TDS 8.0 (SQL Server 2022 and later)
      - Server certificate: configured or auto-generated self-signed
      - Currently open remote connections without encryption (snapshot, see Get-sqmUnencryptedConnection)
      - Authentication scheme of remote connections (NTLM vs. Kerberos)
      - Availability group / mirroring and Service Broker endpoints (encryption mode and algorithm)
      - Linked servers that use deprecated providers
      - With -CheckOperatingSystem: SCHANNEL protocols (TLS 1.0/1.1/1.2) and the bound certificate
        (store, private key, expiry, host name, key size, signature, chain)

    Data at rest
      - Transparent Data Encryption (TDE) coverage of user databases, key algorithm and progress
      - TDE certificate: private key backup recorded in SQL Server, expiry
      - Backup encryption of the recent backup history (msdb), TDE databases count as protected
        (msdb cannot show a backup taken before TDE was enabled, so such a backup is not recognised)

    Data level
      - With -IncludeColumnEncryption: Always Encrypted columns and keys, user-created symmetric keys

    Cost: all checks read catalog views and DMVs (sys.dm_server_registry, sys.dm_exec_connections,
    sys.databases, sys.dm_database_encryption_keys, sys.certificates, msdb.dbo.backupset for the last
    -BackupDays). No table or index data is scanned. -IncludeColumnEncryption runs one small catalog
    query per user database and is off by default.

    Limits (stated so the result is not over-read):
      - Open connections are a snapshot. A client that connects only at night is not seen.
      - The TLS protocol version of a connection is not exposed by SQL Server; use -CheckOperatingSystem
        for the protocol configuration of the host.
      - Backups written by external agents (VDI) appear in msdb without key information even if the
        agent encrypts them.
      - Disk or volume encryption (BitLocker) and EKM/HSM key storage are not evaluated.

.PARAMETER SqlInstance
    SQL Server instance(s). Pipeline-capable. Default: current computer name.

.PARAMETER SqlCredential
    PSCredential for the SQL connection.

.PARAMETER Database
    Limit the TDE, backup and column checks to these databases. Default: all.

.PARAMETER ExcludeDatabase
    Exclude these databases from the TDE, backup and column checks (for example demo or scratch databases).

.PARAMETER BackupDays
    Number of days of backup history that is checked for encryption. Default: 30.

.PARAMETER CertWarnDays
    TDE certificates that expire within this number of days are reported as Info. Default: 60.
    The OS check uses the same limit as Warning for the TLS certificate.

.PARAMETER IncludeColumnEncryption
    Also look for Always Encrypted columns, column encryption keys and user-created symmetric keys.

.PARAMETER CheckOperatingSystem
    Also checks the Windows host: SCHANNEL protocol state and the certificate bound to the instance.
    Runs locally when the instance is on this computer, otherwise through PowerShell remoting.
    Skipped on Linux hosts. A failure is reported as a Warning finding, not as an error.

.PARAMETER ComputerName
    Host for -CheckOperatingSystem if it cannot be derived from -SqlInstance (aliases, ports, containers).

.PARAMETER Credential
    PSCredential for the remoting connection of -CheckOperatingSystem.

.PARAMETER AsFindings
    Return one object per finding instead of one object per instance.

.PARAMETER OutputPath
    Folder for the HTML, TXT and CSV report, which is always written. Default: <module output path>\EncryptionStatus.

.PARAMETER NoOpen
    Do not open the HTML report after it is written.

.PARAMETER EnableException
    Throw on a connection or query error instead of returning a result with Status 'Error'.

.OUTPUTS
    [PSCustomObject] per instance: SqlInstance, ServerName, ProductVersion, Edition, HostPlatform,
    Status (OK | Warning | Critical | Error), CriticalCount, WarningCount, InfoCount, OkCount,
    Findings, Recommendations, Message.
    With -AsFindings, per finding: SqlInstance, Category, Check, Status, Detail, Recommendation, Fix.

.EXAMPLE
    Test-sqmEncryptionStatus -SqlInstance SQL01

    Checks SQL01 and returns a summary object with findings and recommendations.

.EXAMPLE
    Test-sqmEncryptionStatus -SqlInstance SQL01 -AsFindings | Where-Object Status -in 'Warning','Critical' | Format-List

    Only the findings that need action, with detail, recommendation and command.

.EXAMPLE
    'SQL01','SQL02\INST1' | Test-sqmEncryptionStatus -CheckOperatingSystem -NoOpen

    Two instances including TLS protocols and certificate of the hosts. The HTML/TXT/CSV report is written to the default folder and not opened.

.NOTES
    Prerequisites : dbatools, Windows PowerShell 5.1 or PowerShell 7.
    Permissions   : VIEW SERVER STATE (SQL Server 2022: VIEW SERVER PERFORMANCE STATE) and read access to
                    msdb. Without it the connection and TDE state checks are not reliable; the function
                    reports that as a Warning instead of returning a clean result.
    Related       : Get-sqmUnencryptedConnection, Get-sqmTlsStatus, Get-sqmCertificateReport,
                    Set-sqmSqlTlsCertificate, Get-sqmSpnReport.
#>
function Test-sqmEncryptionStatus
{
	[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'None')]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $false, ValueFromPipeline = $true, Position = 0)]
		[string[]]$SqlInstance = @($env:COMPUTERNAME),

		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$SqlCredential,

		[Parameter(Mandatory = $false)]
		[string[]]$Database,

		[Parameter(Mandatory = $false)]
		[string[]]$ExcludeDatabase,

		[Parameter(Mandatory = $false)]
		[ValidateRange(1, 3650)]
		[int]$BackupDays = 30,

		[Parameter(Mandatory = $false)]
		[ValidateRange(1, 3650)]
		[int]$CertWarnDays = 60,

		[Parameter(Mandatory = $false)]
		[switch]$IncludeColumnEncryption,

		[Parameter(Mandatory = $false)]
		[switch]$CheckOperatingSystem,

		[Parameter(Mandatory = $false)]
		[string]$ComputerName,

		[Parameter(Mandatory = $false)]
		[System.Management.Automation.PSCredential]$Credential,

		[Parameter(Mandatory = $false)]
		[switch]$AsFindings,

		[Parameter(Mandatory = $false)]
		[string]$OutputPath = (Join-Path (Get-sqmDefaultOutputPath) 'EncryptionStatus'),

		[Parameter(Mandatory = $false)]
		[switch]$NoOpen,

		[Parameter(Mandatory = $false)]
		[switch]$EnableException
	)

	begin
	{
		$functionName = $MyInvocation.MyCommand.Name
		$instanceResults = New-Object 'System.Collections.Generic.List[object]'
		$allFindings = New-Object 'System.Collections.Generic.List[object]'
		$severityRank = @{ Critical = 3; Warning = 2; Info = 1; OK = 0 }

		Invoke-sqmLogging -Message "Start $functionName | Instances=$($SqlInstance -join ',') | OS=$([bool]$CheckOperatingSystem)" `
						  -FunctionName $functionName -Level 'INFO'

		# --- small helpers (names are unique on purpose: PowerShell variables are case-insensitive) ---
		function _EncText
		{
			param ($Value)
			if ($null -eq $Value -or $Value -is [System.DBNull]) { return '' }
			return [string]$Value
		}

		function _EncNum
		{
			param ($Value)
			if ($null -eq $Value -or $Value -is [System.DBNull]) { return [int64]0 }
			return [int64]$Value
		}

		function _EncFinding
		{
			param (
				[string]$Instance, [string]$Category, [string]$Check, [string]$Status,
				[string]$Detail, [string]$Recommendation = '', [string]$Fix = ''
			)
			[PSCustomObject]@{
				SqlInstance    = $Instance
				Category       = $Category
				Check          = $Check
				Status         = $Status
				Detail         = $Detail
				Recommendation = $Recommendation
				Fix            = $Fix
			}
		}

		function _EncNameList
		{
			param ([string[]]$Names, [int]$Max = 8)
			$list = @($Names)
			if ($list.Count -le $Max) { return ($list -join ', ') }
			return (($list | Select-Object -First $Max) -join ', ') + " (+$($list.Count - $Max) more)"
		}

		# Host part of an instance string: "tcp:HOST\INST,1433" -> HOST
		function _EncHostPart
		{
			param ([string]$Instance)
			$h = $Instance -replace '^(tcp|np|lpc):', ''
			return ($h -split '[\\,]')[0]
		}

		function _EncIsLocalHost
		{
			param ([string]$HostName)
			if (-not $HostName) { return $false }
			$h = $HostName.ToLower()
			$me = $env:COMPUTERNAME.ToLower()
			return ($h -in @('.', 'localhost', '127.0.0.1', '::1', $me)) -or $h.StartsWith("$me.")
		}

		# --- T-SQL (each query starts with a marker comment, tests match on it) ---
		$queryInstance = @'
/* enc:instance */
SELECT
    CAST(SERVERPROPERTY('ServerName') AS nvarchar(256)) AS ServerName,
    CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(64)) AS ProductVersion,
    CAST(SERVERPROPERTY('ProductMajorVersion') AS int) AS MajorVersion,
    CAST(SERVERPROPERTY('Edition') AS nvarchar(128)) AS Edition,
    CAST(SERVERPROPERTY('EngineEdition') AS int) AS EngineEdition,
    CAST(SERVERPROPERTY('IsIntegratedSecurityOnly') AS int) AS IntegratedOnly,
    (SELECT TOP (1) CAST(value_data AS nvarchar(256)) FROM sys.dm_server_registry
      WHERE registry_key LIKE N'%SuperSocketNetLib' AND value_name = N'ForceEncryption') AS ForceEncryption,
    (SELECT TOP (1) CAST(value_data AS nvarchar(256)) FROM sys.dm_server_registry
      WHERE registry_key LIKE N'%SuperSocketNetLib' AND value_name = N'ForceStrictEncryption') AS ForceStrictEncryption,
    (SELECT TOP (1) CAST(value_data AS nvarchar(256)) FROM sys.dm_server_registry
      WHERE registry_key LIKE N'%SuperSocketNetLib' AND value_name = N'Certificate') AS Certificate,
    (SELECT COUNT(*) FROM sys.dm_server_registry
      WHERE registry_key LIKE N'%SuperSocketNetLib' AND value_name = N'ForceEncryption') AS RegistryRows,
    CASE WHEN IS_SRVROLEMEMBER(N'sysadmin') = 1 THEN 1
         ELSE ISNULL(HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW SERVER PERFORMANCE STATE'),
                     HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW SERVER STATE')) END AS HasViewServerState
'@

		$queryRegRead = @'
/* enc:regread */
CREATE TABLE #enc_reg (value nvarchar(128), data nvarchar(256));
INSERT #enc_reg EXEC master.sys.xp_instance_regread N'HKEY_LOCAL_MACHINE',
    N'Software\Microsoft\MSSQLServer\MSSQLServer\SuperSocketNetLib', N'ForceEncryption';
SELECT TOP (1) CAST(data AS nvarchar(256)) AS ForceEncryption FROM #enc_reg;
DROP TABLE #enc_reg;
'@

		$queryHost = @'
/* enc:host */
IF OBJECT_ID(N'sys.dm_os_host_info') IS NOT NULL
    EXEC (N'SELECT host_platform AS HostPlatform FROM sys.dm_os_host_info')
ELSE
    SELECT N'Windows' AS HostPlatform
'@

		$queryConnections = @'
/* enc:connections */
SELECT
    c.net_transport AS NetTransport,
    c.auth_scheme AS AuthScheme,
    c.encrypt_option AS EncryptOption,
    CASE WHEN c.net_transport = 'Shared memory' OR c.client_net_address IN ('127.0.0.1', '::1')
              OR c.client_net_address = c.local_net_address THEN 1 ELSE 0 END AS IsLocal,
    ISNULL(s.program_name, N'') AS ProgramName,
    COUNT(*) AS Cnt
FROM sys.dm_exec_connections c
LEFT JOIN sys.dm_exec_sessions s ON s.session_id = c.session_id
WHERE c.net_transport <> 'Session' AND c.session_id <> @@SPID
GROUP BY c.net_transport, c.auth_scheme, c.encrypt_option,
    CASE WHEN c.net_transport = 'Shared memory' OR c.client_net_address IN ('127.0.0.1', '::1')
              OR c.client_net_address = c.local_net_address THEN 1 ELSE 0 END,
    ISNULL(s.program_name, N'')
'@

		$queryEndpoints = @'
/* enc:endpoints */
SELECT e.name AS EndpointName, N'DATABASE_MIRRORING' AS EndpointType, e.state_desc AS StateDesc,
       m.connection_auth_desc AS ConnectionAuth, m.encryption_algorithm_desc AS EncryptionAlgorithm,
       m.is_encryption_enabled AS IsEncryptionEnabled
FROM sys.endpoints e
JOIN sys.database_mirroring_endpoints m ON m.endpoint_id = e.endpoint_id
UNION ALL
SELECT e.name, N'SERVICE_BROKER', e.state_desc, b.connection_auth_desc, b.encryption_algorithm_desc,
       CAST(NULL AS bit)
FROM sys.endpoints e
JOIN sys.service_broker_endpoints b ON b.endpoint_id = e.endpoint_id
'@

		$queryLinked = @'
/* enc:linked */
SELECT name AS ServerName, provider AS Provider, ISNULL(provider_string, N'') AS ProviderString
FROM sys.servers WHERE is_linked = 1
'@

		$queryDatabases = @'
/* enc:databases */
SELECT d.name AS DatabaseName, d.database_id AS DatabaseId, d.state_desc AS StateDesc,
       d.is_encrypted AS IsEncrypted,
       k.encryption_state AS EncryptionState, k.percent_complete AS PercentComplete,
       k.key_algorithm AS KeyAlgorithm, k.key_length AS KeyLength, k.encryptor_type AS EncryptorType,
       CONVERT(varchar(100), k.encryptor_thumbprint, 2) AS EncryptorThumbprint
FROM sys.databases d
LEFT JOIN sys.dm_database_encryption_keys k ON k.database_id = d.database_id
WHERE d.source_database_id IS NULL
'@

		$queryCertificates = @'
/* enc:certificates */
SELECT name AS CertName, CONVERT(varchar(100), thumbprint, 2) AS Thumbprint,
       expiry_date AS ExpiryDate, pvt_key_last_backup_date AS PvtKeyLastBackup
FROM master.sys.certificates
'@

		$queryBackups = @'
/* enc:backups */
SELECT bs.database_name AS DatabaseName, COUNT(*) AS Backups,
       SUM(CASE WHEN bs.key_algorithm IS NOT NULL THEN 1 ELSE 0 END) AS EncryptedBackups,
       MAX(bs.backup_finish_date) AS LastBackup
FROM msdb.dbo.backupset bs
WHERE bs.backup_finish_date >= DATEADD(DAY, -@Days, GETDATE())
  AND bs.type IN ('D', 'I', 'L')
  AND bs.database_name <> N'tempdb'
GROUP BY bs.database_name
'@

		$queryColumns = @'
/* enc:columns */
SELECT
    (SELECT COUNT(*) FROM sys.column_encryption_keys) AS CekCount,
    (SELECT COUNT(*) FROM sys.columns WHERE encryption_type IS NOT NULL) AS EncryptedColumns,
    (SELECT COUNT(*) FROM sys.symmetric_keys WHERE name NOT LIKE N'##%') AS SymmetricKeys
'@

		# --- operating system check, runs locally or remotely and must be self-contained ---
		$osBlock = {
			param ([string]$Thumbprint)

			$out = @{ Protocols = @{}; Cert = $null; Fqdn = ''; Error = '' }

			foreach ($proto in @('TLS 1.0', 'TLS 1.1', 'TLS 1.2', 'TLS 1.3'))
			{
				$state = 'NotConfigured'
				$path = "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\$proto\Server"
				if (Test-Path -Path $path)
				{
					$props = Get-ItemProperty -Path $path -ErrorAction SilentlyContinue
					if ($null -ne $props -and $null -ne $props.Enabled)
					{
						# 0xFFFFFFFF reads as -1: any non-zero value means enabled
						$state = if ([int]$props.Enabled -ne 0) { 'Enabled' } else { 'Disabled' }
					}
					elseif ($null -ne $props -and $null -ne $props.DisabledByDefault -and [int]$props.DisabledByDefault -ne 0)
					{
						$state = 'Disabled'
					}
				}
				$out.Protocols[$proto] = $state
			}

			try { $out.Fqdn = [System.Net.Dns]::GetHostEntry([System.Net.Dns]::GetHostName()).HostName }
			catch { $out.Fqdn = $env:COMPUTERNAME }

			if ($Thumbprint)
			{
				$cert = Get-Item -Path ('Cert:\LocalMachine\My\' + $Thumbprint.ToUpper()) -ErrorAction SilentlyContinue
				if ($cert)
				{
					$dnsNames = @()
					$sanExt = $cert.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.17' } | Select-Object -First 1
					if ($sanExt)
					{
						# Format() is localised ("DNS Name=" / "DNS-Name="), so match loosely
						$dnsNames = @([regex]::Matches($sanExt.Format($false), 'DNS[^=,]{0,8}=([^,\s]+)') | ForEach-Object { $_.Groups[1].Value })
					}
					$cn = $cert.GetNameInfo([System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)
					if ($cn) { $dnsNames += $cn }

					$ekus = @()
					$ekuExt = $cert.Extensions | Where-Object { $_ -is [System.Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension] } | Select-Object -First 1
					if ($ekuExt) { $ekus = @($ekuExt.EnhancedKeyUsages | ForEach-Object { $_.Value }) }

					$keySize = 0
					try
					{
						$rsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($cert)
						if ($rsa) { $keySize = [int]$rsa.KeySize }
					}
					catch { $keySize = 0 }

					$chain = New-Object System.Security.Cryptography.X509Certificates.X509Chain
					$chain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::NoCheck
					$chainOk = $chain.Build($cert)

					$out.Cert = @{
						Subject      = $cert.Subject
						NotAfter     = $cert.NotAfter
						HasPrivKey   = [bool]$cert.HasPrivateKey
						DnsNames     = @($dnsNames | Select-Object -Unique)
						Ekus         = @($ekus)
						KeySize      = $keySize
						SignatureAlg = [string]$cert.SignatureAlgorithm.FriendlyName
						ChainOk      = [bool]$chainOk
						SelfSigned   = ($cert.Subject -eq $cert.Issuer)
					}
				}
			}
			return $out
		}
	}

	process
	{
		foreach ($instance in $SqlInstance)
		{
			try
			{
				Invoke-sqmLogging -Message "[$instance] Checking encryption ..." -FunctionName $functionName -Level 'INFO'

				$connParams = @{ SqlInstance = $instance }
				if ($SqlCredential) { $connParams['SqlCredential'] = $SqlCredential }

				$findings = New-Object 'System.Collections.Generic.List[object]'

				# ---------------------------------------------------------------- instance facts
				$inst = @(Invoke-DbaQuery @connParams -Query $queryInstance -As PSObject -EnableException) | Select-Object -First 1
				if ($null -eq $inst) { throw "No answer to the instance query from '$instance'." }

				$engineEdition = [int](_EncNum $inst.EngineEdition)
				if ($engineEdition -in @(5, 6, 11))
				{
					throw "Azure SQL Database and Synapse are not supported (EngineEdition $engineEdition). Encryption there is managed by the service."
				}

				$major = [int](_EncNum $inst.MajorVersion)
				$edition = _EncText $inst.Edition
				$permOk = ($null -eq $inst.HasViewServerState) -or ($inst.HasViewServerState -is [System.DBNull]) -or ([int]$inst.HasViewServerState -eq 1)

				$hostRow = @(Invoke-DbaQuery @connParams -Query $queryHost -As PSObject -EnableException) | Select-Object -First 1
				$hostPlatform = if ($hostRow) { _EncText $hostRow.HostPlatform } else { 'Windows' }
				if (-not $hostPlatform) { $hostPlatform = 'Windows' }

				$fe = _EncText $inst.ForceEncryption
				$strictText = _EncText $inst.ForceStrictEncryption
				$thumb = (_EncText $inst.Certificate).Replace(' ', '').ToUpper()
				$forceEnc = if ($fe -ne '') { $fe -eq '1' } else { $null }
				$forceStrict = if ($strictText -ne '') { $strictText -eq '1' } else { $null }
				$forceEncViaRegRead = $false
				if ($null -eq $forceEnc -and $hostPlatform -eq 'Windows')
				{
					# sys.dm_server_registry returned no row: ask the registry directly before giving up
					try
					{
						$rr = @(Invoke-DbaQuery @connParams -Query $queryRegRead -As PSObject -EnableException) | Select-Object -First 1
						if ($rr -and (_EncText $rr.ForceEncryption) -ne '')
						{
							$forceEnc = (_EncText $rr.ForceEncryption) -eq '1'
							$forceEncViaRegRead = $true
						}
					}
					catch { Write-Verbose "xp_instance_regread fallback failed: $($_.Exception.Message)" }
				}
				$instRef = "'$instance'"

				if (-not $permOk)
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'General' -Check 'Permissions' -Status 'Warning' `
							-Detail 'The login lacks VIEW SERVER STATE (VIEW SERVER PERFORMANCE STATE on SQL Server 2022). The open-connection and TDE detail checks are not reliable.' `
							-Recommendation 'Run the check with a login that has VIEW SERVER STATE, otherwise a clean result means nothing.' `
							-Fix "GRANT VIEW SERVER STATE TO [<login>];"))
				}

				# ---------------------------------------------------------------- in transit: force encryption
				if ($null -eq $forceEnc -and $hostPlatform -ne 'Windows')
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Force Encryption' -Status 'Info' `
							-Detail "ForceEncryption is not readable on a $hostPlatform host (the value lives in mssql.conf)." `
							-Recommendation 'Check network.forceencryption in mssql.conf (mssql-conf set network.forceencryption 1).'))
				}
				elseif ($null -eq $forceEnc)
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Force Encryption' -Status 'Info' `
							-Detail $(if ($permOk) { 'No ForceEncryption value is set in the registry (neither sys.dm_server_registry nor xp_instance_regread returned one). SQL Server then uses its default, which is off, so the client decides whether a connection is encrypted.' } else { 'ForceEncryption is not readable (sys.dm_server_registry returned no row, the login lacks VIEW SERVER STATE).' }) `
							-Recommendation $(if ($permOk) { 'Bind a certificate from a trusted CA and enable Force Encryption once the clients are known (see Unencrypted remote connections). Setting it writes the value to the registry.' } else { 'Run the check with a login that has VIEW SERVER STATE.' })))
				}
				elseif ($forceEnc)
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Force Encryption' -Status 'OK' `
							-Detail 'Force Encryption is on: every connection must use TLS.'))
				}
				else
				{
					$certArg = if ($thumb) { $thumb } else { '<thumbprint>' }
					$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Force Encryption' -Status 'Warning' `
							-Detail 'Force Encryption is off: the client decides whether a connection is encrypted. An application without Encrypt=True talks in clear text.' `
							-Recommendation 'Bind a certificate from a trusted CA and enable Force Encryption. Find the clients that still connect unencrypted first so that no application breaks. The service must be restarted.' `
							-Fix "Get-sqmUnencryptedConnection -SqlInstance $instRef; Set-sqmSqlTlsCertificate -SqlInstance $instRef -Thumbprint '$certArg' -ForceEncryption -Restart"))
				}

				# ---------------------------------------------------------------- in transit: strict encryption
				if ($major -ge 16)
				{
					if ($forceStrict -eq $true)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Strict Encryption (TDS 8.0)' -Status 'OK' `
								-Detail 'Force Strict Encryption is on: TLS is negotiated before the TDS handshake.'))
					}
					else
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Strict Encryption (TDS 8.0)' -Status 'Info' `
								-Detail "This version ($(_EncText $inst.ProductVersion)) supports strict encryption (TDS 8.0, TLS before the handshake), but it is not forced." `
								-Recommendation 'Plan Force Strict Encryption in SQL Server Configuration Manager once all clients use current drivers (Encrypt=Strict). Older drivers cannot connect to a strict-only instance.'))
					}
				}
				else
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Strict Encryption (TDS 8.0)' -Status 'Info' `
							-Detail "Strict encryption (TDS 8.0) needs SQL Server 2022 or later (this is version $(_EncText $inst.ProductVersion))." `
							-Recommendation 'Consider it when planning the next upgrade.'))
				}

				# ---------------------------------------------------------------- in transit: certificate
				$osRequested = [bool]$CheckOperatingSystem
				$certApplies = ($hostPlatform -eq 'Windows') -and ($null -ne $forceEnc)
				if ($certApplies -and -not $thumb)
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Server certificate' -Status 'Warning' `
							-Detail 'No certificate is configured. SQL Server generates a self-signed certificate at startup. Traffic is encrypted, but clients cannot verify the server, so they must use TrustServerCertificate=True and are open to man-in-the-middle attacks.' `
							-Recommendation 'Request a certificate with the server FQDN (and listener / availability group names in the SAN) from your CA, install it in the machine store and bind it to the instance. Then set clients to Encrypt=True with TrustServerCertificate=False.' `
							-Fix 'New-sqmCertificateRequest, Install-sqmCertificate, then Set-sqmSqlTlsCertificate -Thumbprint <thumbprint>'))
				}
				elseif ($certApplies -and -not $osRequested)
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Server certificate' -Status 'Info' `
							-Detail "Certificate $thumb is bound. Validity, host name and key are checked only with -CheckOperatingSystem." `
							-Recommendation 'Run with -CheckOperatingSystem (or Get-sqmTlsStatus) to verify expiry, private key and host name.'))
				}

				# ---------------------------------------------------------------- in transit: open connections
				if ($permOk)
				{
					$connRows = @(Invoke-DbaQuery @connParams -Query $queryConnections -As PSObject -EnableException)
					$remoteRows = @($connRows | Where-Object { [int](_EncNum $_.IsLocal) -eq 0 })
					$remoteTotal = [int](($remoteRows | Measure-Object -Property Cnt -Sum).Sum)
					$plainRows = @($remoteRows | Where-Object { (_EncText $_.EncryptOption) -eq 'FALSE' })
					$plainTotal = [int](($plainRows | Measure-Object -Property Cnt -Sum).Sum)

					if ($plainTotal -gt 0)
					{
						$top = @($plainRows | Group-Object { (_EncText $_.ProgramName) } |
								Sort-Object { ($_.Group | Measure-Object -Property Cnt -Sum).Sum } -Descending | Select-Object -First 5 |
								ForEach-Object { "$(if ($_.Name) { $_.Name } else { '(no program name)' }) x$(($_.Group | Measure-Object -Property Cnt -Sum).Sum)" })
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Unencrypted remote connections' -Status 'Warning' `
								-Detail ("$plainTotal of $remoteTotal remote connections are not encrypted right now. Top programs: $($top -join '; ')." + $(if ($null -eq $forceEnc) { ' Because unencrypted remote connections are accepted, Force Encryption is evidently not active.' } else { '' })) `
								-Recommendation 'Set Encrypt=True (or Strict) in the connection strings of these applications and use a trusted certificate, then enable Force Encryption. This is a snapshot: repeat at different times of day.' `
								-Fix "Get-sqmUnencryptedConnection -SqlInstance $instRef"))
					}
					elseif ($remoteTotal -gt 0)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Unencrypted remote connections' -Status 'OK' `
								-Detail "All $remoteTotal remote connections are encrypted right now (snapshot)."))
					}
					else
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Unencrypted remote connections' -Status 'Info' `
								-Detail 'No remote connection is open right now, so there is nothing to judge (snapshot).'))
					}

					# authentication scheme of remote connections
					$ntlm = [int](($remoteRows | Where-Object { (_EncText $_.AuthScheme) -eq 'NTLM' } | Measure-Object -Property Cnt -Sum).Sum)
					$kerb = [int](($remoteRows | Where-Object { (_EncText $_.AuthScheme) -eq 'KERBEROS' } | Measure-Object -Property Cnt -Sum).Sum)
					if ($ntlm -gt 0)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Authentication scheme' -Status 'Info' `
								-Detail "$ntlm remote connections use NTLM, $kerb use Kerberos. NTLM offers no mutual authentication and is the usual sign of missing or duplicate SPNs." `
								-Recommendation 'Check the SPNs of the service account and the DNS names the clients use; Kerberos should be the normal case in a domain.' `
								-Fix 'Get-sqmSpnReport'))
					}
					elseif ($kerb -gt 0)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Authentication scheme' -Status 'OK' `
								-Detail "All Windows-authenticated remote connections use Kerberos ($kerb)."))
					}
				}

				# ---------------------------------------------------------------- in transit: endpoints
				$endpointRows = @(Invoke-DbaQuery @connParams -Query $queryEndpoints -As PSObject -EnableException)
				foreach ($ep in $endpointRows)
				{
					$epName = _EncText $ep.EndpointName
					$epType = _EncText $ep.EndpointType
					$alg = (_EncText $ep.EncryptionAlgorithm).ToUpper()
					$epState = _EncText $ep.StateDesc
					$auth = _EncText $ep.ConnectionAuth
					$epKind = if ($epType -eq 'SERVICE_BROKER') { 'SERVICE_BROKER' } else { 'DATABASE_MIRRORING' }
					$fixText = "ALTER ENDPOINT [$epName] FOR $epKind (ENCRYPTION = REQUIRED ALGORITHM AES);"
					$replicaNote = ' Change it on every replica; the connection is re-established briefly.'
					$check = "Endpoint $epName ($epType)"

					if ($alg -eq 'NONE' -or $alg -eq '')
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check $check -Status 'Critical' `
								-Detail "Endpoint encryption is disabled ($epState, auth: $auth). Replication or broker traffic travels in clear text." `
								-Recommendation ('Require encryption with AES.' + $replicaNote) -Fix $fixText))
					}
					elseif ($alg -match 'NONE')
					{
						# ENCRYPTION = SUPPORTED reads as 'NONE, AES': a peer that does not ask for encryption gets none
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check $check -Status 'Warning' `
								-Detail "Endpoint encryption is only supported, not required (algorithm: $alg; $epState, auth: $auth). A partner that does not ask for encryption talks in clear text." `
								-Recommendation ('Require encryption with AES.' + $replicaNote) -Fix $fixText))
					}
					elseif ($alg -match 'RC4')
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check $check -Status 'Warning' `
								-Detail "Endpoint allows RC4 (algorithm: $alg; $epState, auth: $auth). RC4 is deprecated." `
								-Recommendation ('Restrict the endpoint to AES.' + $replicaNote) -Fix $fixText))
					}
					else
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check $check -Status 'OK' `
								-Detail "Endpoint encryption: $alg ($epState, auth: $auth)."))
					}
				}

				# ---------------------------------------------------------------- in transit: linked servers
				$linkedRows = @(Invoke-DbaQuery @connParams -Query $queryLinked -As PSObject -EnableException)
				if ($linkedRows.Count -gt 0)
				{
					$legacy = @($linkedRows | Where-Object { (_EncText $_.Provider) -match '^(SQLOLEDB|SQLNCLI\d*)$' } | ForEach-Object { "$(_EncText $_.ServerName) ($(_EncText $_.Provider))" })
					if ($legacy.Count -gt 0)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Linked servers' -Status 'Warning' `
								-Detail "$($legacy.Count) of $($linkedRows.Count) linked servers use a deprecated provider: $(_EncNameList -Names $legacy)." `
								-Recommendation 'Switch to the Microsoft OLE DB Driver for SQL Server (MSOLEDBSQL) and set Encrypt=Yes in the provider string. SQLOLEDB and the Native Client are deprecated and no longer updated.'))
					}
					else
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Linked servers' -Status 'Info' `
								-Detail "$($linkedRows.Count) linked servers, none with a deprecated SQL Server provider. Whether their connections are encrypted depends on the driver default and the provider string." `
								-Recommendation 'Set Encrypt=Yes (and a trusted certificate on the remote side) explicitly in the provider string of linked servers to SQL Server.'))
					}
				}

				# ---------------------------------------------------------------- in transit: operating system
				if ($osRequested)
				{
					if ($hostPlatform -ne 'Windows')
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Operating system (TLS)' -Status 'Info' `
								-Detail "The host runs $hostPlatform; SCHANNEL and the certificate store checks apply to Windows only."))
					}
					else
					{
						$osHost = if ($ComputerName) { $ComputerName } else { _EncHostPart -Instance $instance }
						try
						{
							if (_EncIsLocalHost -HostName $osHost)
							{
								$os = & $osBlock $thumb
							}
							else
							{
								$icParams = @{ ComputerName = $osHost; ScriptBlock = $osBlock; ArgumentList = @($thumb); ErrorAction = 'Stop' }
								if ($Credential) { $icParams['Credential'] = $Credential }
								$os = Invoke-Command @icParams
							}

							# protocols
							$p10 = [string]$os.Protocols['TLS 1.0']; $p11 = [string]$os.Protocols['TLS 1.1']
							$p12 = [string]$os.Protocols['TLS 1.2']; $p13 = [string]$os.Protocols['TLS 1.3']
							$protoText = "TLS 1.0: $p10, TLS 1.1: $p11, TLS 1.2: $p12, TLS 1.3: $p13 (SCHANNEL server side on $osHost)"
							if ($p12 -eq 'Disabled')
							{
								$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Operating system (TLS protocols)' -Status 'Critical' `
										-Detail "TLS 1.2 is disabled. $protoText." `
										-Recommendation 'Enable TLS 1.2: clients cannot negotiate a secure connection with SQL Server otherwise.'))
							}
							elseif ($p10 -eq 'Enabled' -or $p11 -eq 'Enabled')
							{
								$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Operating system (TLS protocols)' -Status 'Warning' `
										-Detail "TLS 1.0 or 1.1 is enabled. $protoText." `
										-Recommendation 'Disable TLS 1.0 and 1.1 (SCHANNEL: Enabled=0 and DisabledByDefault=1 under Protocols\TLS 1.x\Server, or by GPO). Test old clients, SSIS, linked servers and third-party tools first. A restart is required.'))
							}
							elseif ($p10 -eq 'NotConfigured' -or $p11 -eq 'NotConfigured')
							{
								$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Operating system (TLS protocols)' -Status 'Info' `
										-Detail "TLS 1.0/1.1 are not configured explicitly, so the Windows default applies, which depends on the Windows version. $protoText." `
										-Recommendation 'Disable TLS 1.0 and 1.1 explicitly (SCHANNEL registry or GPO) so the state does not depend on the OS default.'))
							}
							else
							{
								$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Operating system (TLS protocols)' -Status 'OK' `
										-Detail "TLS 1.0 and 1.1 are disabled. $protoText."))
							}

							# certificate
							if ($thumb)
							{
								if ($null -eq $os.Cert)
								{
									$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Server certificate' -Status 'Critical' `
											-Detail "Certificate $thumb is bound to the instance but not in Cert:\LocalMachine\My on $osHost. SQL Server falls back to a self-signed certificate or fails to start the endpoint." `
											-Recommendation 'Install the certificate with its private key in the machine store or bind the right one.' `
											-Fix "Set-sqmSqlTlsCertificate -SqlInstance $instRef -Thumbprint '<thumbprint>' -Restart"))
								}
								else
								{
									$c = $os.Cert
									$issues = New-Object 'System.Collections.Generic.List[object]'
									$daysLeft = [int][math]::Truncate(([datetime]$c.NotAfter - (Get-Date)).TotalDays)
									if ($daysLeft -lt 0) { $issues.Add(@('Critical', "expired $([math]::Abs($daysLeft)) days ago")) }
									elseif ($daysLeft -lt $CertWarnDays) { $issues.Add(@('Warning', "expires in $daysLeft days")) }
									if (-not $c.HasPrivKey) { $issues.Add(@('Critical', 'no private key available')) }
									$names = @($c.DnsNames | ForEach-Object { ([string]$_).ToLower() })
									$wanted = @($osHost.ToLower(), ([string]$os.Fqdn).ToLower()) | Where-Object { $_ }
									$nameMatch = $false
									foreach ($n in $names) { foreach ($w in $wanted) { if ($w -like $n -or $n -eq $w -or $w.StartsWith(($n -replace '^\*\.', '') + '.') -or $w -eq ($n -split '\.')[0]) { $nameMatch = $true } } }
									if ($names.Count -gt 0 -and -not $nameMatch) { $issues.Add(@('Warning', "host name $osHost is not in the certificate names ($(_EncNameList -Names $names -Max 4))")) }
									if ($c.Ekus.Count -gt 0 -and ($c.Ekus -notcontains '1.3.6.1.5.5.7.3.1')) { $issues.Add(@('Warning', 'no Server Authentication usage')) }
									if ($c.KeySize -gt 0 -and $c.KeySize -lt 2048) { $issues.Add(@('Warning', "RSA key only $($c.KeySize) bit")) }
									if ($c.SignatureAlg -match 'sha1|md5') { $issues.Add(@('Warning', "weak signature $($c.SignatureAlg)")) }
									if (-not $c.ChainOk) { $issues.Add(@('Warning', $(if ($c.SelfSigned) { 'self-signed, clients cannot validate it without importing it' } else { 'chain does not build on this host' }))) }

									$worst = 'OK'
									foreach ($i in $issues) { if ($severityRank[$i[0]] -gt $severityRank[$worst]) { $worst = $i[0] } }
									$detail = "$($c.Subject), valid until $(([datetime]$c.NotAfter).ToString('yyyy-MM-dd')), key $($c.KeySize) bit, $($c.SignatureAlg)"
									if ($issues.Count -gt 0) { $detail += '. Problems: ' + (($issues | ForEach-Object { $_[1] }) -join '; ') }
									$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Server certificate' -Status $worst -Detail $detail `
											-Recommendation $(if ($worst -eq 'OK') { '' } else { 'Replace the certificate with one from a trusted CA that has the server FQDN (and listener names) in the SAN, an RSA key of at least 2048 bit, SHA-256 and the Server Authentication usage. Renew it before it expires.' }) `
											-Fix $(if ($worst -eq 'OK') { '' } else { 'Set-sqmSqlTlsCertificate -SqlInstance ' + $instRef + " -Thumbprint '<new thumbprint>' -Restart" })))
								}
							}
						}
						catch
						{
							Invoke-sqmLogging -Message "[$instance] OS check on '$osHost' failed: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING'
							$findings.Add((_EncFinding -Instance $instance -Category 'Transit' -Check 'Operating system (TLS)' -Status 'Warning' `
									-Detail "The OS check on '$osHost' failed: $($_.Exception.Message)" `
									-Recommendation 'Run the check on the host itself, pass -ComputerName / -Credential for remoting, or use Get-sqmTlsStatus there.'))
						}
					}
				}

				# ---------------------------------------------------------------- at rest: TDE
				$dbRows = @(Invoke-DbaQuery @connParams -Query $queryDatabases -As PSObject -EnableException)
				$userDbs = @($dbRows | Where-Object { [int](_EncNum $_.DatabaseId) -gt 4 })
				if ($Database) { $userDbs = @($userDbs | Where-Object { $Database -contains (_EncText $_.DatabaseName) }) }
				if ($ExcludeDatabase) { $userDbs = @($userDbs | Where-Object { $ExcludeDatabase -notcontains (_EncText $_.DatabaseName) }) }
				$onlineDbs = @($userDbs | Where-Object { (_EncText $_.StateDesc) -eq 'ONLINE' })
				$offlineCount = $userDbs.Count - $onlineDbs.Count

				$tdeSupported = $true
				$tdeReason = ''
				if ($engineEdition -eq 4) { $tdeSupported = $false; $tdeReason = 'Express edition does not support TDE' }
				elseif ($engineEdition -eq 2 -and $major -gt 0 -and $major -lt 15) { $tdeSupported = $false; $tdeReason = 'TDE needs Enterprise edition before SQL Server 2019' }

				$encDbs = @($onlineDbs | Where-Object { [int](_EncNum $_.IsEncrypted) -eq 1 })
				$plainDbs = @($onlineDbs | Where-Object { [int](_EncNum $_.IsEncrypted) -ne 1 })
				$offlineNote = if ($offlineCount -gt 0) { " $offlineCount databases are not online and were not judged." } else { '' }

				if ($onlineDbs.Count -eq 0)
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'TDE coverage' -Status 'Info' `
							-Detail "No user database to judge.$offlineNote"))
				}
				elseif ($plainDbs.Count -eq 0)
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'TDE coverage' -Status 'OK' `
							-Detail "All $($encDbs.Count) user databases are encrypted with TDE.$offlineNote"))
				}
				elseif (-not $tdeSupported)
				{
					$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'TDE coverage' -Status 'Info' `
							-Detail "$tdeReason ($edition). $($plainDbs.Count) user databases are not encrypted at rest.$offlineNote" `
							-Recommendation 'Protect the files with volume encryption (BitLocker) and encrypt the backups (BACKUP ... WITH ENCRYPTION), or move to an edition that supports TDE.'))
				}
				else
				{
					$names = @($plainDbs | ForEach-Object { _EncText $_.DatabaseName })
					$sample = if ($names.Count -gt 0) { $names[0] } else { '<database>' }
					$tdeFix = "USE master; CREATE MASTER KEY ENCRYPTION BY PASSWORD = N'<strong password>';  -- only if master has none`n" +
					"CREATE CERTIFICATE TDE_Cert WITH SUBJECT = N'TDE certificate';`n" +
					"BACKUP CERTIFICATE TDE_Cert TO FILE = N'<secure path>\TDE_Cert.cer' WITH PRIVATE KEY (FILE = N'<secure path>\TDE_Cert.pvk', ENCRYPTION BY PASSWORD = N'<strong password>');  -- do this before encrypting`n" +
					"USE [$sample]; CREATE DATABASE ENCRYPTION KEY WITH ALGORITHM = AES_256 ENCRYPTION BY SERVER CERTIFICATE TDE_Cert;`n" +
					"ALTER DATABASE [$sample] SET ENCRYPTION ON;"
					$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'TDE coverage' -Status 'Warning' `
							-Detail "$($plainDbs.Count) of $($onlineDbs.Count) user databases are not encrypted at rest: $(_EncNameList -Names $names).$offlineNote" `
							-Recommendation 'Encrypt databases that hold personal or confidential data with TDE. Back up the certificate and its private key BEFORE enabling it and store it away from the database backups; without it a restore on another server is impossible. Use -ExcludeDatabase for databases that need no protection.' `
							-Fix $tdeFix))
				}

				# TDE algorithm and progress
				if ($encDbs.Count -gt 0)
				{
					$weak = @($encDbs | Where-Object { (_EncText $_.KeyAlgorithm) -match 'TRIPLE_DES|DES' -and (_EncText $_.KeyAlgorithm) -notmatch 'AES' })
					$short = @($encDbs | Where-Object { (_EncText $_.KeyAlgorithm) -match 'AES' -and [int](_EncNum $_.KeyLength) -gt 0 -and [int](_EncNum $_.KeyLength) -lt 256 })
					$busy = @($encDbs | Where-Object { [int](_EncNum $_.EncryptionState) -in @(2, 4, 5, 6) })
					if ($weak.Count -gt 0)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'TDE key algorithm' -Status 'Warning' `
								-Detail "$($weak.Count) database(s) use Triple DES: $(_EncNameList -Names @($weak | ForEach-Object { _EncText $_.DatabaseName }))." `
								-Recommendation 'Regenerate the database encryption key with AES_256. SQL Server re-encrypts the database in the background (a scan of all pages, so plan it for a quiet period).' `
								-Fix 'USE [<database>]; ALTER DATABASE ENCRYPTION KEY REGENERATE WITH ALGORITHM = AES_256;'))
					}
					elseif ($short.Count -gt 0)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'TDE key algorithm' -Status 'Info' `
								-Detail "$($short.Count) database(s) use AES with a key shorter than 256 bit: $(_EncNameList -Names @($short | ForEach-Object { _EncText $_.DatabaseName }))." `
								-Recommendation 'AES_128 is not broken, but AES_256 is the usual policy requirement.' `
								-Fix 'USE [<database>]; ALTER DATABASE ENCRYPTION KEY REGENERATE WITH ALGORITHM = AES_256;'))
					}
					else
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'TDE key algorithm' -Status 'OK' -Detail 'All TDE databases use AES_256.'))
					}
					if ($busy.Count -gt 0)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'TDE progress' -Status 'Info' `
								-Detail "Encryption or key change is still running for: $(_EncNameList -Names @($busy | ForEach-Object { "$(_EncText $_.DatabaseName) ($([int](_EncNum $_.PercentComplete)) %)" }))." `
								-Recommendation 'Wait for it to finish before backing up or restoring these databases elsewhere.'))
					}

					# TDE certificate: private key backup and expiry
					$certRows = @(Invoke-DbaQuery @connParams -Query $queryCertificates -As PSObject -EnableException)
					$byThumb = @{}
					foreach ($cr in $certRows) { $byThumb[(_EncText $cr.Thumbprint).ToUpper()] = $cr }
					$usedThumbs = @($encDbs | Where-Object { (_EncText $_.EncryptorType) -like 'CERTIFICATE*' -and (_EncText $_.EncryptorThumbprint) } |
							ForEach-Object { (_EncText $_.EncryptorThumbprint).ToUpper() } | Select-Object -Unique)
					$ekmCount = @($encDbs | Where-Object { (_EncText $_.EncryptorType) -like 'ASYMMETRIC*' }).Count
					if ($ekmCount -gt 0)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'TDE protector' -Status 'Info' `
								-Detail "$ekmCount database(s) are protected by an asymmetric key (EKM/HSM). Key backup and rotation are managed outside SQL Server." `
								-Recommendation 'Make sure the key provider has its own backup and access control.'))
					}
					foreach ($ut in $usedThumbs)
					{
						$cr = $byThumb[$ut]
						$users = @($encDbs | Where-Object { (_EncText $_.EncryptorThumbprint).ToUpper() -eq $ut } | ForEach-Object { _EncText $_.DatabaseName })
						if ($null -eq $cr)
						{
							$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check "TDE certificate $ut" -Status 'Info' `
									-Detail "The certificate protecting $(_EncNameList -Names $users -Max 4) is not visible in master.sys.certificates for this login, so backup and expiry were not judged."))
							continue
						}
						$certName = _EncText $cr.CertName
						$parts = New-Object 'System.Collections.Generic.List[object]'
						$backupDate = if ($cr.PvtKeyLastBackup -is [System.DBNull] -or $null -eq $cr.PvtKeyLastBackup) { $null } else { [datetime]$cr.PvtKeyLastBackup }
						if ($null -eq $backupDate) { $parts.Add(@('Critical', 'SQL Server has no record that the private key was ever backed up')) }
						$expiry = if ($cr.ExpiryDate -is [System.DBNull] -or $null -eq $cr.ExpiryDate) { $null } else { [datetime]$cr.ExpiryDate }
						if ($null -ne $expiry)
						{
							$left = [int][math]::Truncate(($expiry - (Get-Date)).TotalDays)
							if ($left -lt 0) { $parts.Add(@('Warning', "expired $([math]::Abs($left)) days ago (TDE keeps working, but key-management policies are violated)")) }
							elseif ($left -lt $CertWarnDays) { $parts.Add(@('Info', "expires in $left days")) }
						}
						$worstTde = 'OK'
						foreach ($pp in $parts) { if ($severityRank[$pp[0]] -gt $severityRank[$worstTde]) { $worstTde = $pp[0] } }
						$detailTde = "Certificate $certName protects $(_EncNameList -Names $users -Max 4)"
						if ($null -ne $backupDate) { $detailTde += "; private key backup recorded $($backupDate.ToString('yyyy-MM-dd'))" }
						if ($null -ne $expiry) { $detailTde += "; valid until $($expiry.ToString('yyyy-MM-dd'))" }
						if ($parts.Count -gt 0) { $detailTde += '. Problems: ' + (($parts | ForEach-Object { $_[1] }) -join '; ') }
						$recTde = ''
						$fixTde = ''
						if ($worstTde -eq 'Critical')
						{
							$recTde = 'Back up the certificate and its private key now and store the files and the password away from the server and the database backups. Without them an encrypted backup cannot be restored on another server. (The date is only recorded for BACKUP CERTIFICATE run on this instance.)'
							$fixTde = "USE master; BACKUP CERTIFICATE [$certName] TO FILE = N'<secure path>\$certName.cer' WITH PRIVATE KEY (FILE = N'<secure path>\$certName.pvk', ENCRYPTION BY PASSWORD = N'<strong password>');"
						}
						elseif ($worstTde -in @('Warning', 'Info'))
						{
							$recTde = 'Plan a certificate rotation: create a new certificate, back it up, re-protect the database encryption keys with it and keep the old certificate for as long as backups made under it must be restorable.'
							$fixTde = "USE [<database>]; ALTER DATABASE ENCRYPTION KEY ENCRYPTION BY SERVER CERTIFICATE [<new certificate>];"
						}
						$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check "TDE certificate $certName" -Status $worstTde -Detail $detailTde -Recommendation $recTde -Fix $fixTde))
					}
				}

				# ---------------------------------------------------------------- at rest: backups
				try
				{
					$bkRows = @(Invoke-DbaQuery @connParams -Query $queryBackups -SqlParameter @{ Days = $BackupDays } -As PSObject -EnableException)
					$tdeNames = @($encDbs | ForEach-Object { _EncText $_.DatabaseName })
					$tdeBackupNote = ''
					if ($Database) { $bkRows = @($bkRows | Where-Object { $Database -contains (_EncText $_.DatabaseName) }) }
					if ($ExcludeDatabase) { $bkRows = @($bkRows | Where-Object { $ExcludeDatabase -notcontains (_EncText $_.DatabaseName) }) }
					if (@($bkRows | Where-Object { $tdeNames -contains (_EncText $_.DatabaseName) }).Count -gt 0)
					{
						$tdeBackupNote = ' msdb does not show whether a backup was taken before TDE was enabled; such a backup is not encrypted.'
					}
					if ($bkRows.Count -eq 0)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'Backup encryption' -Status 'Info' `
								-Detail "No backup history in msdb for the last $BackupDays days (or it is written by an external agent that does not record it)."))
					}
					else
					{
						$gaps = @($bkRows | Where-Object { [int](_EncNum $_.EncryptedBackups) -lt [int](_EncNum $_.Backups) -and ($tdeNames -notcontains (_EncText $_.DatabaseName)) })
						$gapNames = @($gaps | ForEach-Object { "$(_EncText $_.DatabaseName) ($([int](_EncNum $_.Backups) - [int](_EncNum $_.EncryptedBackups))/$(_EncNum $_.Backups))" })
						if ($gaps.Count -gt 0)
						{
							$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'Backup encryption' -Status 'Warning' `
									-Detail "$($gaps.Count) of $($bkRows.Count) databases have unencrypted backups in the last $BackupDays days (unencrypted/total): $(_EncNameList -Names $gapNames). TDE databases count as protected.$tdeBackupNote" `
									-Recommendation 'Encrypt the backups (AES_256 with a certificate or asymmetric key) and back up that certificate separately. With Ola Hallengren use @Encrypt = ''Y'', @EncryptionAlgorithm = ''AES_256'', @ServerCertificate. Backups of external agents are not visible here.' `
									-Fix "BACKUP DATABASE [<database>] TO DISK = N'<path>' WITH COMPRESSION, ENCRYPTION (ALGORITHM = AES_256, SERVER CERTIFICATE = [<backup certificate>]);"))
						}
						else
						{
							$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'Backup encryption' -Status 'OK' `
									-Detail "All backups of $($bkRows.Count) databases in the last $BackupDays days are encrypted or belong to TDE databases.$tdeBackupNote"))
						}
					}
				}
				catch
				{
					Invoke-sqmLogging -Message "[$instance] Backup history not readable: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING'
					$findings.Add((_EncFinding -Instance $instance -Category 'AtRest' -Check 'Backup encryption' -Status 'Info' `
							-Detail "The backup history could not be read: $($_.Exception.Message)" `
							-Recommendation 'Backup encryption needs SQL Server 2014 or later and read access to msdb.dbo.backupset.'))
				}

				# ---------------------------------------------------------------- data level: column encryption
				if ($IncludeColumnEncryption)
				{
					if ($major -gt 0 -and $major -lt 13)
					{
						$findings.Add((_EncFinding -Instance $instance -Category 'DataLevel' -Check 'Always Encrypted' -Status 'Info' `
								-Detail 'Always Encrypted needs SQL Server 2016 or later.'))
					}
					else
					{
						$cekTotal = 0; $colTotal = 0; $symTotal = 0; $withAe = New-Object 'System.Collections.Generic.List[string]'
						foreach ($cdb in $onlineDbs)
						{
							$cdbName = _EncText $cdb.DatabaseName
							$colRow = @(Invoke-DbaQuery @connParams -Database $cdbName -Query $queryColumns -As PSObject -EnableException) | Select-Object -First 1
							if ($colRow)
							{
								$cekTotal += [int](_EncNum $colRow.CekCount)
								$colTotal += [int](_EncNum $colRow.EncryptedColumns)
								$symTotal += [int](_EncNum $colRow.SymmetricKeys)
								if ([int](_EncNum $colRow.EncryptedColumns) -gt 0) { $withAe.Add($cdbName) }
							}
						}
						if ($colTotal -gt 0)
						{
							$findings.Add((_EncFinding -Instance $instance -Category 'DataLevel' -Check 'Always Encrypted' -Status 'OK' `
									-Detail "$colTotal Always Encrypted columns in $($withAe.Count) databases ($(_EncNameList -Names $withAe.ToArray())), $cekTotal column encryption keys, $symTotal user-created symmetric keys."))
						}
						else
						{
							$findings.Add((_EncFinding -Instance $instance -Category 'DataLevel' -Check 'Always Encrypted' -Status 'Info' `
									-Detail "No Always Encrypted columns found ($symTotal user-created symmetric keys for cell-level encryption)." `
									-Recommendation 'TDE and TLS do not protect against a DBA or anyone with a sysadmin login. For data that even administrators must not read (card numbers, health data) consider Always Encrypted, ideally with secure enclaves.'))
						}
					}
				}

				# ---------------------------------------------------------------- summarise
				$critical = @($findings | Where-Object Status -eq 'Critical').Count
				$warning = @($findings | Where-Object Status -eq 'Warning').Count
				$info = @($findings | Where-Object Status -eq 'Info').Count
				$okCount = @($findings | Where-Object Status -eq 'OK').Count
				$status = if ($critical -gt 0) { 'Critical' } elseif ($warning -gt 0) { 'Warning' } else { 'OK' }

				$recs = @($findings | Where-Object { $_.Status -in @('Critical', 'Warning', 'Info') -and $_.Recommendation } |
						Sort-Object @{ Expression = { - $severityRank[$_.Status] } } |
						ForEach-Object { "[$($_.Status)] $($_.Check): $($_.Recommendation)" })

				$message = "$instance : $status. $critical critical, $warning warning, $info info, $okCount ok."
				Invoke-sqmLogging -Message "[$instance] $message" -FunctionName $functionName -Level $(if ($status -eq 'OK') { 'INFO' } else { 'WARNING' })

				foreach ($f in $findings) { $allFindings.Add($f) }
				$instanceResults.Add([PSCustomObject]@{
						SqlInstance     = $instance
						ServerName      = _EncText $inst.ServerName
						ProductVersion  = _EncText $inst.ProductVersion
						Edition         = $edition
						HostPlatform    = $hostPlatform
						Status          = $status
						CriticalCount   = $critical
						WarningCount    = $warning
						InfoCount       = $info
						OkCount         = $okCount
						Findings        = $findings.ToArray()
						Recommendations = $recs
						Message         = $message
					})
			}
			catch
			{
				$errMsg = "Encryption check of '$instance' failed: $($_.Exception.Message)"
				Invoke-sqmLogging -Message $errMsg -FunctionName $functionName -Level 'ERROR'
				if ($EnableException) { throw }

				$errFinding = _EncFinding -Instance $instance -Category 'General' -Check 'Connection' -Status 'Critical' -Detail $errMsg
				$allFindings.Add($errFinding)
				$instanceResults.Add([PSCustomObject]@{
						SqlInstance     = $instance
						ServerName      = ''
						ProductVersion  = ''
						Edition         = ''
						HostPlatform    = ''
						Status          = 'Error'
						CriticalCount   = 1
						WarningCount    = 0
						InfoCount       = 0
						OkCount         = 0
						Findings        = @($errFinding)
						Recommendations = @()
						Message         = $errMsg
					})
			}
		}
	}

	end
	{
		if ($instanceResults.Count -gt 0)
		{
			$instanceList = $SqlInstance -join ', '
			if ($PSCmdlet.ShouldProcess($instanceList, "Write encryption report to $OutputPath"))
			{
				try
				{
					if (-not (Test-Path $OutputPath)) { New-Item -ItemType Directory -Path $OutputPath -Force -ErrorAction Stop | Out-Null }
					$timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
					$stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
					$safeInst = ($SqlInstance -join '_') -replace '[\\/:*?"<>|,]', '_'
					if ($safeInst.Length -gt 60) { $safeInst = $safeInst.Substring(0, 60) }
					$base = Join-Path $OutputPath "EncryptionStatus_${safeInst}_${stamp}"
					$txtFile = "$base.txt"; $csvFile = "$base.csv"; $htmlFile = "$base.html"

					$lines = New-Object 'System.Collections.Generic.List[string]'
					$lines.Add('# sqmSQLTool - Encryption status')
					$lines.Add("# $(Get-sqmReportReference)")
					$lines.Add("# Instance(s): $instanceList")
					$lines.Add("# Created    : $timestamp")
					$lines.Add('')
					foreach ($r in $instanceResults)
					{
						$lines.Add("== $($r.SqlInstance) : $($r.Status) ($($r.CriticalCount) critical, $($r.WarningCount) warning, $($r.InfoCount) info, $($r.OkCount) ok)")
						foreach ($f in ($r.Findings | Sort-Object @{ Expression = { - $severityRank[$_.Status] } }, Category))
						{
							$lines.Add(("  [{0}] {1} / {2}" -f $f.Status, $f.Category, $f.Check))
							$lines.Add("      $($f.Detail)")
							if ($f.Recommendation) { $lines.Add("      Recommendation: $($f.Recommendation)") }
							if ($f.Fix) { $lines.Add("      Command: $($f.Fix -replace "`n", "`n               ")") }
						}
						$lines.Add('')
					}
					$lines | Out-File -FilePath $txtFile -Encoding UTF8 -Force
					$allFindings.ToArray() | Export-Csv -Path $csvFile -Encoding UTF8 -NoTypeInformation -Force

					$enc = { param ($v) [System.Net.WebUtility]::HtmlEncode([string]$v) }
					$cls = @{ Critical = 'crit'; Warning = 'warn'; OK = 'ok' }
					$body = New-Object 'System.Text.StringBuilder'
					foreach ($r in $instanceResults)
					{
						$rc = $cls[$r.Status]
						[void]$body.Append("<h2>$(& $enc $r.SqlInstance) : <span class='$rc'>$($r.Status)</span></h2>")
						[void]$body.Append("<p>$(& $enc $r.Edition) $(& $enc $r.ProductVersion) | $($r.CriticalCount) critical, $($r.WarningCount) warning, $($r.InfoCount) info, $($r.OkCount) ok</p>")
						[void]$body.Append('<table><tr><th>Status</th><th>Area</th><th>Check</th><th>Detail</th><th>Recommendation</th></tr>')
						foreach ($f in ($r.Findings | Sort-Object @{ Expression = { - $severityRank[$_.Status] } }, Category))
						{
							$fc = if ($cls[$f.Status]) { " class='$($cls[$f.Status])'" } else { '' }
							$rec = & $enc $f.Recommendation
							if ($f.Fix) { $rec += "<br><code>$((& $enc $f.Fix) -replace "`n", '<br>')</code>" }
							[void]$body.Append("<tr><td$fc>$($f.Status)</td><td>$(& $enc $f.Category)</td><td>$(& $enc $f.Check)</td><td>$(& $enc $f.Detail)</td><td>$rec</td></tr>")
						}
						[void]$body.Append('</table>')
					}
					[void]$body.Append("<p>Open connections are a snapshot. Disk encryption (BitLocker) and EKM key storage are not evaluated.</p>")
					$html = ConvertTo-sqmHtmlReport -Title 'Encryption status' -Subtitle "Instance(s): $instanceList | Created: $timestamp" -BodyHtml $body.ToString()
					$html | Out-File -FilePath $htmlFile -Encoding UTF8 -Force

					Invoke-sqmOpenReport -HtmlFile $htmlFile -TxtFile $txtFile -NoOpen:$NoOpen
					Invoke-sqmLogging -Message "Report written: $htmlFile" -FunctionName $functionName -Level 'INFO'
				}
				catch
				{
					Invoke-sqmLogging -Message "Report could not be written: $($_.Exception.Message)" -FunctionName $functionName -Level 'WARNING'
					Write-Warning "Report could not be written: $($_.Exception.Message)"
				}
			}
		}

		Invoke-sqmLogging -Message "$functionName finished. Instances: $($instanceResults.Count), findings: $($allFindings.Count)." -FunctionName $functionName -Level 'INFO'
		if ($AsFindings) { return $allFindings.ToArray() }
		return $instanceResults.ToArray()
	}
}
