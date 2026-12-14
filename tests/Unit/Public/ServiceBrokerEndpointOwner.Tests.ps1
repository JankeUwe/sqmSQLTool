#Requires -Modules Pester
<#
.SYNOPSIS
    Endpoint owner of Enable-sqmServiceBroker / Invoke-sqmServiceBrokerAlwaysOn: SSBEndpoint belongs to sa
    (SID 0x01), never to the account running the function. The T-SQL was also checked live against SQL Server 2025.
#>

BeforeAll {
	. "$PSScriptRoot\..\..\..\tests\TestHelpers.ps1"
	Import-sqmTestModule
}

AfterAll {
	if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
	$env:SQMSQLTOOL_SKIP_AUTO_UPDATE = $null
}

Describe 'Service Broker endpoint owner' {
	It 'creates SSBEndpoint with AUTHORIZATION of the account with SID 0x01' {
		InModuleScope sqmSQLTool {
			$sql = Get-sqmSsbEndpointCreateSql
			$sql | Should -Match 'CREATE ENDPOINT \[SSBEndpoint\] AUTHORIZATION'
			$sql | Should -Match 'QUOTENAME\(SUSER_SNAME\(0x01\)\)'
			$sql | Should -Match 'LISTENER_PORT = 4022'
		}
	}

	It 'moves a foreign owner to sa, saves the permissions and returns the previous owner' {
		InModuleScope sqmSQLTool {
			$script:sql = $null
			$server = New-Object psobject
			$server | Add-Member ScriptMethod Query { param ($q, $db) $script:sql = $q; [PSCustomObject]@{ PreviousOwner = 'CORP\dba' } }
			Set-sqmEndpointSaOwner -Server $server -EndpointName 'SSBEndpoint' | Should -Be 'CORP\dba'
			$script:sql | Should -Match 'ALTER AUTHORIZATION ON ENDPOINT::'
			$script:sql | Should -Match 'sys\.server_permissions'
			$script:sql | Should -Match 'SUSER_SNAME\(0x01\)'
			# the login is only reported, never removed
			$script:sql | Should -Not -Match 'DROP LOGIN'
		}
	}

	It 'returns nothing when the owner is already sa' {
		InModuleScope sqmSQLTool {
			$server = New-Object psobject
			$server | Add-Member ScriptMethod Query { param ($q, $db) }
			Set-sqmEndpointSaOwner -Server $server -EndpointName 'SSBEndpoint' | Should -BeNullOrEmpty
		}
	}

	It 'no function creates an endpoint without AUTHORIZATION' {
		$files = Get-ChildItem "$PSScriptRoot\..\..\..\Public", "$PSScriptRoot\..\..\..\Private" -Filter *.ps1
		$bad = @(foreach ($f in $files)
			{
				$text = Get-Content $f.FullName -Raw
				foreach ($m in [regex]::Matches($text, '(?m)^[^#\r\n]*CREATE ENDPOINT \[[^\r\n]*(\r?\n[^\r\n]*){0,1}'))
				{
					if ($m.Value -notmatch 'AUTHORIZATION') { $f.Name }
				}
			})
		$bad | Should -BeNullOrEmpty
	}
}
