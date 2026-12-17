<#
.SYNOPSIS
    Reads the certificates of LocalMachine\My and the TLS binding of a SQL Server instance.

.DESCRIPTION
    Used by New-sqmCertificateRequest. Runs locally, or through Invoke-Command when the
    instance is on another computer. Returns one object with BoundThumbprint, HostNames
    and Certificates.
#>
function Get-sqmSqlTlsCandidate
{
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param (
		[Parameter(Mandatory = $true)]
		[string]$SqlInstance
	)

	$hostPart = ($SqlInstance -split '[\\,]')[0]
	$instancePart = if ($SqlInstance -match '\\([^,]+)') { $Matches[1] } else { 'MSSQLSERVER' }

	$reader = {
		param ($InstanceName)

		$bound = $null
		$sqlRoot = 'HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server'
		$names = Get-ItemProperty -Path "$sqlRoot\Instance Names\SQL" -ErrorAction SilentlyContinue
		if ($names -and $names.$InstanceName)
		{
			$bound = (Get-ItemProperty -Path "$sqlRoot\$($names.$InstanceName)\MSSQLServer\SuperSocketNetLib" -ErrorAction SilentlyContinue).Certificate
		}

		$fqdn = $env:COMPUTERNAME
		try { $fqdn = [System.Net.Dns]::GetHostEntry($env:COMPUTERNAME).HostName }
		catch { Write-Verbose "FQDN not resolvable: $($_.Exception.Message)" }

		$certificates = foreach ($cert in Get-ChildItem -Path 'Cert:\LocalMachine\My')
		{
			$san = $cert.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.17' } | Select-Object -First 1
			# Format() ist sprachabhaengig ("DNS Name=" / "DNS-Name="), deshalb nur die Werte auswerten
			$ips = if ($san) { [regex]::Matches($san.Format($true), '=(\d{1,3}(\.\d{1,3}){3})') | ForEach-Object { $_.Groups[1].Value } }
			$eku = $cert.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.37' } | Select-Object -First 1
			[PSCustomObject]@{
				Thumbprint    = $cert.Thumbprint
				Subject	      = $cert.Subject
				Issuer	      = $cert.Issuer
				NotAfter	  = $cert.NotAfter
				HasPrivateKey = $cert.HasPrivateKey
				ServerAuth    = [bool]($eku -and ($eku.EnhancedKeyUsages | Where-Object { $_.Value -eq '1.3.6.1.5.5.7.3.1' }))
				DnsNames	  = @($cert.DnsNameList | ForEach-Object { $_.Unicode })
				IpAddresses   = @($ips)
			}
		}

		[PSCustomObject]@{
			BoundThumbprint = $bound
			HostNames	    = @($env:COMPUTERNAME, $fqdn)
			Certificates    = @($certificates)
		}
	}

	$localNames = @('.', 'localhost', '(local)', $env:COMPUTERNAME)
	if ($localNames -contains $hostPart -or $hostPart -like "$($env:COMPUTERNAME).*")
	{
		& $reader $instancePart
	}
	else
	{
		Invoke-Command -ComputerName $hostPart -ScriptBlock $reader -ArgumentList $instancePart -ErrorAction Stop
	}
}
