<#
.SYNOPSIS
    Darf die Update-Pruefung beim Modulimport den Benutzer fragen?

.DESCRIPTION
    Strenger als Test-sqmInteractiveSession: eine automatisierte Ausfuehrung darf nie an der
    Update-Nachfrage haengen. $false bei
      - Sitzung 0 (Dienste: SQL-Agent, geplante Tasks ohne angemeldeten Benutzer)
      - Test-sqmInteractiveSession = $false (nicht interaktiv, -NonInteractive, offene GUI)
      - Skriptaufruf (-File, -Command, -EncodedCommand, *.ps1) ohne -NoExit, z.B. ein geplanter
        Task unter einem angemeldeten Benutzer
      - umgeleiteter Eingabe (niemand kann tippen)

    Mit -MessageBox (Start-sqmToolGui) zaehlen nur Sitzung und UserInteractive: die GUI wird per
    -File gestartet, die Frage erscheint als Fenster.

    Die Parameter ausser -MessageBox sind nur fuer die Unit-Tests gedacht.
#>
function Test-sqmUpdatePromptAllowed
{
	[CmdletBinding()]
	[OutputType([bool])]
	param (
		[switch]$MessageBox,
		[string[]]$CommandLine = [Environment]::GetCommandLineArgs(),
		[int]$SessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId,
		[bool]$InputRedirected = [Console]::IsInputRedirected
	)

	if ($SessionId -eq 0) { return $false }
	if ($MessageBox) { return [Environment]::UserInteractive }
	if (-not (Test-sqmInteractiveSession)) { return $false }
	if ($InputRedirected) { return $false }

	# Erstes Element ist das Programm selbst. PowerShell akzeptiert jede eindeutige Abkuerzung.
	$arguments = @($CommandLine | Select-Object -Skip 1)
	if ($arguments -match '^[-/]noe(x(i(t)?)?)?$') { return $true }
	$scriptSwitch = '^[-/](c(o(m(m(a(n(d)?)?)?)?)?)?|f(i(l(e)?)?)?|e|ec|en(c(o(d(e(d(c(o(m(m(a(n(d)?)?)?)?)?)?)?)?)?)?)?)?)$'
	if ($arguments -match $scriptSwitch) { return $false }
	if ($arguments -match '\.ps1$') { return $false }
	return $true
}
