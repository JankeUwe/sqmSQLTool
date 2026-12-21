#Requires -Modules Pester

BeforeAll {
	$env:SQMSQLTOOL_SKIP_AUTO_UPDATE = '1'
	Import-Module (Join-Path $PSScriptRoot '..\..\..\sqmSQLTool.psd1') -Force
}

Describe 'Test-sqmUpdatePromptAllowed' {
	BeforeEach {
		Mock -ModuleName sqmSQLTool Test-sqmInteractiveSession { $true }
	}

	It 'fragt nicht bei <Name>' -ForEach @(
		@{ Name = '-File'; Arguments = @('powershell.exe', '-NoProfile', '-File', 'C:\job.ps1') }
		@{ Name = '-Command'; Arguments = @('powershell.exe', '-Command', 'Import-Module sqmSQLTool') }
		@{ Name = '-c'; Arguments = @('pwsh.exe', '-c', 'Get-Date') }
		@{ Name = '-enc'; Arguments = @('powershell.exe', '-enc', 'AAAA') }
		@{ Name = 'Skript ohne Schalter'; Arguments = @('pwsh.exe', 'C:\job.ps1') }
	) {
		InModuleScope sqmSQLTool -Parameters @{ a = $Arguments } {
			param ($a)
			Test-sqmUpdatePromptAllowed -CommandLine $a -SessionId 1 -InputRedirected $false | Should -BeFalse
		}
	}

	It 'fragt bei <Name>' -ForEach @(
		@{ Name = 'normaler Konsole'; Arguments = @('powershell.exe') }
		@{ Name = 'Konsole mit ExecutionPolicy'; Arguments = @('powershell.exe', '-ep', 'Bypass', '-NoLogo') }
		@{ Name = 'NoExit mit Command'; Arguments = @('powershell.exe', '-NoExit', '-Command', 'cd C:\') }
	) {
		InModuleScope sqmSQLTool -Parameters @{ a = $Arguments } {
			param ($a)
			Test-sqmUpdatePromptAllowed -CommandLine $a -SessionId 1 -InputRedirected $false | Should -BeTrue
		}
	}

	It 'fragt nie in Sitzung 0, auch nicht per MessageBox' {
		InModuleScope sqmSQLTool {
			Test-sqmUpdatePromptAllowed -CommandLine 'powershell.exe' -SessionId 0 -InputRedirected $false | Should -BeFalse
			Test-sqmUpdatePromptAllowed -MessageBox -SessionId 0 | Should -BeFalse
		}
	}

	It 'fragt nicht bei umgeleiteter Eingabe' {
		InModuleScope sqmSQLTool {
			Test-sqmUpdatePromptAllowed -CommandLine 'powershell.exe' -SessionId 1 -InputRedirected $true | Should -BeFalse
		}
	}

	It 'fragt nicht, wenn die Sitzung nicht interaktiv ist' {
		Mock -ModuleName sqmSQLTool Test-sqmInteractiveSession { $false }
		InModuleScope sqmSQLTool {
			Test-sqmUpdatePromptAllowed -CommandLine 'powershell.exe' -SessionId 1 -InputRedirected $false | Should -BeFalse
		}
	}
}
