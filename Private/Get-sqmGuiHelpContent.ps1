<#
.SYNOPSIS
    Liest Synopsis und Description einer sqmSQLTool-Funktion schnell aus ihrer Quelldatei.
.DESCRIPTION
    Fuer Show-sqmToolGui (Suchindex und Synopsis-Zeile). Get-Help ist fuer 200+ Funktionen
    zu langsam, daher wird die kommentarbasierte Hilfe per Regex aus <Name>.ps1 gelesen.
    Die Quelldatei wird ueber die Modulwurzel aufgeloest (Public, dann Private), nicht ueber
    ScriptBlock.File: ist das Modul aus dem Funktions-Bundle geladen, zeigt ScriptBlock.File
    auf sqmSQLTool.bundle.ps1. Ohne eigene Datei wird der Funktionstext durchsucht.
.PARAMETER Command
    Das FunctionInfo-Objekt der Funktion.
.OUTPUTS
    Hashtable mit Synopsis und Description (leere Strings, wenn nichts gefunden), oder $null,
    wenn keine Quelldatei existiert.
#>
function Get-sqmGuiHelpContent
{
	[CmdletBinding()]
	[OutputType([hashtable])]
	param (
		[Parameter(Mandatory)]
		[System.Management.Automation.CommandInfo]$Command
	)

	$src = $null
	if ($script:sqmModuleRoot)
	{
		foreach ($sub in 'Public', 'Private')
		{
			$candidate = Join-Path $script:sqmModuleRoot "$sub\$($Command.Name).ps1"
			if (Test-Path -LiteralPath $candidate) { $src = [System.IO.File]::ReadAllText($candidate); break }
		}
	}
	# Funktion steckt in einer anders benannten Datei (Sammeldatei wie Invoke-sqmHelpers.ps1):
	# deren ganzen Text zu lesen traefe die Hilfe einer anderen Funktion, im Bundle-Modus die erste
	# des ganzen Bundles. Daher der Funktionstext selbst (findet Hilfe im Funktionsrumpf).
	if (-not $src -and $Command.Definition) { $src = [string]$Command.Definition }
	if (-not $src) { return $null }

	$result = @{ Synopsis = ''; Description = '' }
	if ($src -match '(?ms)\.SYNOPSIS[ \t]*\r?\n(.*?)\r?\n[ \t]*(?:\.[A-Z]|#>)') { $result.Synopsis = $Matches[1] }
	if ($src -match '(?ms)\.DESCRIPTION[ \t]*\r?\n(.*?)\r?\n[ \t]*(?:\.[A-Z]|#>)') { $result.Description = $Matches[1] }
	return $result
}
