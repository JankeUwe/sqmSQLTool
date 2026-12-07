#Requires -Modules Pester
<#
.SYNOPSIS
    Unit Tests fuer Test-sqmNetworkStability (echte Messung gegen Loopback mit einem lokalen TcpListener).

.DESCRIPTION
    Geprueft: stabile Strecke = OK mit Kennzahlen ohne Verlust, geschlossener Port = Critical, nicht aufloesbarer Name =
    Status Error bzw. Exception mit -EnableException, mehrere Ziele ueber die Pipeline, Port 0 misst nur ICMP.
#>

BeforeAll {
	. "$PSScriptRoot\..\..\..\tests\TestHelpers.ps1"
	Import-sqmTestModule
	$script:listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
	$script:listener.Start()
	$script:openPort = $script:listener.LocalEndpoint.Port
	$closed = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
	$closed.Start(); $script:closedPort = $closed.LocalEndpoint.Port; $closed.Stop()
}

AfterAll {
	if ($script:listener) { $script:listener.Stop() }
	if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
}

Describe 'Test-sqmNetworkStability' {

	It 'reports a stable loopback path as OK with statistics' {
		$r = Test-sqmNetworkStability -Target '127.0.0.1' -Port $script:openPort -Count 5 -IntervalMilliseconds 50 -MaxAvgLatencyMs 1000 -MaxJitterMs 1000
		$r.Status | Should -Be 'OK'
		$r.Samples | Should -Be 5
		$r.Icmp.Sent | Should -Be 5
		$r.Tcp.Count | Should -Be 1
		$r.Tcp[0].Port | Should -Be $script:openPort
		$r.Tcp[0].LossPercent | Should -Be 0
		$r.Tcp[0].MinMs | Should -BeLessOrEqual $r.Tcp[0].MaxMs
		$r.ResolvedAddress | Should -Be '127.0.0.1'
	}

	It 'reports a closed TCP port as Critical' {
		$r = Test-sqmNetworkStability -Target '127.0.0.1' -Port $script:closedPort -Count 3 -IntervalMilliseconds 50 -TimeoutMilliseconds 500
		$r.Status | Should -Be 'Critical'
		$r.Tcp[0].Received | Should -Be 0
		($r.Findings -join ' ') | Should -Match "TCP $($script:closedPort) : no response"
	}

	It 'measures ICMP only with -Port 0' {
		$r = Test-sqmNetworkStability -Target '127.0.0.1' -Port 0 -Count 3 -IntervalMilliseconds 50 -MaxAvgLatencyMs 1000 -MaxJitterMs 1000
		@($r.Tcp).Count | Should -Be 0
		$r.Icmp.Sent | Should -Be 3
	}

	It 'returns Status Error for an unresolvable name' {
		$r = Test-sqmNetworkStability -Target 'does-not-exist.invalid' -Count 2
		$r.Status | Should -Be 'Error'
		$r.Message | Should -Match 'Name resolution failed'
	}

	It 'throws with -EnableException for an unresolvable name' {
		{ Test-sqmNetworkStability -Target 'does-not-exist.invalid' -Count 2 -EnableException } |
			Should -Throw -ExpectedMessage '*Name resolution failed*'
	}

	It 'returns one result per target from the pipeline' {
		$r = @('127.0.0.1', 'localhost') | Test-sqmNetworkStability -Port 0 -Count 2 -IntervalMilliseconds 50
		$r.Count | Should -Be 2
	}
}
