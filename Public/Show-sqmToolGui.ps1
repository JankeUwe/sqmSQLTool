function Show-sqmToolGui
{
<#
.SYNOPSIS
    Launches a small graphical interface (WinForms) for all sqmSQLTool functions.
.DESCRIPTION
    Shows every exported module function grouped by category in a tree. After selecting a
    function its parameters are generated automatically as input fields. The user can fill in
    values, see a live command preview and run the command directly, copy it to the clipboard
    or display its help.

    The grouping comes from Public\category-map.ps1. Functions without an entry land under
    "Other". Read-only functions (Get-/Test-) are safe to run; state-changing functions that
    support -WhatIf get a "WhatIf (simulation)" option. It is OFF by default, so "Run" actually
    executes - enable the checkbox deliberately to only simulate.

    The search box also accepts plain-language phrases instead of a function name (e.g.
    "Datenbank restoren" or "Platte ist voll"). Entries without wildcards (*/?) are matched
    against name, Synopsis, Description and parameter names of every function, boosted by
    Public\nlp-synonyms.ps1 for colloquial wording that isn't in the help text verbatim. Results
    are shown ranked under "Best matches" instead of grouped by category. Selecting a suggestion
    works exactly like picking a function from the tree - nothing is ever run automatically.

    The interface uses a Visual Studio "Dark" colour scheme.
.PARAMETER Filter
    Optional initial filter for the function list. Accepts a wildcard pattern (e.g. '*AlwaysOn*')
    or a plain-language phrase (e.g. 'Datenbank restoren').
.EXAMPLE
    Show-sqmToolGui
    Opens the graphical interface with all functions.
.EXAMPLE
    Show-sqmToolGui -Filter '*AlwaysOn*'
    Opens the interface filtered directly to Always-On functions.
.EXAMPLE
    Show-sqmToolGui -Filter 'Datenbank restoren'
    Opens the interface with ranked suggestions for restoring a database, without needing to
    know the function name (Invoke-sqmRestoreDatabase).
.NOTES
    Requires Windows PowerShell with WinForms (System.Windows.Forms). Runs synchronously in the
    current runspace: long operations block the interface while they execute.

    New commands rarely need a Public\nlp-synonyms.ps1 entry - Synopsis/Description text is
    already searched. Add an entry there only for colloquial wording that wouldn't otherwise
    match (conjugations, slang, symptom descriptions like "Platte voll").
#>
	[CmdletBinding()]
	param (
		[string]$Filter = '*'
	)

	Add-Type -AssemblyName System.Windows.Forms
	Add-Type -AssemblyName System.Drawing

	# --- Visual Studio "Dark" colour palette ---------------------------------------
	$cWindow = [System.Drawing.Color]::FromArgb(30, 30, 30)    # editors / tree / output
	$cPanel  = [System.Drawing.Color]::FromArgb(45, 45, 48)    # form / panels
	$cText   = [System.Drawing.Color]::FromArgb(220, 220, 220) # foreground
	$cDim    = [System.Drawing.Color]::FromArgb(153, 153, 153) # secondary text
	$cBtn    = [System.Drawing.Color]::FromArgb(62, 62, 66)    # buttons
	$cAccent = [System.Drawing.Color]::FromArgb(0, 122, 204)   # VS blue
	$cBorder = [System.Drawing.Color]::FromArgb(63, 63, 70)

	$styleButton = {
		param ($b)
		$b.FlatStyle = 'Flat'
		$b.BackColor = $cBtn
		$b.ForeColor = $cText
		$b.FlatAppearance.BorderColor = $cBorder
		$b.FlatAppearance.MouseOverBackColor = $cAccent
	}

	# --- Load category mapping -------------------------------------------------------
	# Begleitdateien liegen in Public\. $PSScriptRoot zeigt nur bei Einzelladung dorthin,
	# aus dem Funktions-Bundle geladen auf die Modulwurzel.
	$guiPublicDir = if ($script:sqmModuleRoot) { Join-Path $script:sqmModuleRoot 'Public' } else { $PSScriptRoot }
	$categoryMap = @{ }
	$mapFile = Join-Path $guiPublicDir 'category-map.ps1'
	if (Test-Path $mapFile)
	{
		. $mapFile   # defines $categoryMap
	}

	# --- Load plain-language synonym boost table for the search box -----------------
	$sqmNlpSynonyms = @{ }
	$synFile = Join-Path $guiPublicDir 'nlp-synonyms.ps1'
	if (Test-Path $synFile)
	{
		. $synFile   # defines $sqmNlpSynonyms
	}

	# --- Discover functions ---------------------------------------------------------
	# Authoritative source = the manifest's FunctionsToExport (the declared public API).
	# Never enumerate Get-Command alone: if the module was imported via the bare .psm1,
	# internal helpers (and even dbatools cmdlets) would leak in under "Other".
	$module = Get-Module -Name 'sqmSQLTool'
	if (-not $module)
	{
		[System.Windows.Forms.MessageBox]::Show(
			"No sqmSQLTool functions were found. Please run 'Import-Module sqmSQLTool' first.",
			'sqmSQLTool', 'OK', 'Warning') | Out-Null
		return
	}
	$publicNames = @()
	$manifestPath = Join-Path $module.ModuleBase 'sqmSQLTool.psd1'
	if (Test-Path $manifestPath)
	{
		$publicNames = (Import-PowerShellDataFile $manifestPath).FunctionsToExport
	}
	if (-not $publicNames) { $publicNames = $module.ExportedFunctions.Keys }

	# ExportedFunctions statt Get-Command je Name: 224 Einzelaufrufe kosteten 1,5 s beim GUI-Start,
	# der Zugriff auf die Export-Tabelle wenige Millisekunden.
	$exported = $module.ExportedFunctions
	$commands = @($publicNames | Where-Object { $exported.ContainsKey($_) } | ForEach-Object { $exported[$_] }) |
	Sort-Object Name
	if (-not $commands)
	{
		[System.Windows.Forms.MessageBox]::Show(
			"No sqmSQLTool functions were found. Please run 'Import-Module sqmSQLTool' first.",
			'sqmSQLTool', 'OK', 'Warning') | Out-Null
		return
	}

	# Function -> category (fallback: Other)
	$funcByCat = @{ }
	foreach ($c in $commands)
	{
		$cat = if ($categoryMap.ContainsKey($c.Name)) { $categoryMap[$c.Name] } else { 'Other' }
		if (-not $funcByCat.ContainsKey($cat)) { $funcByCat[$cat] = [System.Collections.Generic.List[string]]::new() }
		$funcByCat[$cat].Add($c.Name)
	}

	# --- Search index for plain-language queries -------------------------------------
	# Combines name + Synopsis + Description + parameter names + category into one
	# lowercase blob per function, so a free-text query like "Datenbank wiederherstellen"
	# can match on wording used in the help text even when it isn't in the function name.
	# Built once here (96 short file reads, sub-second) rather than per keystroke.
	# Name and Body are kept separate (not one blob) so a word found in the function
	# name itself can be weighted much higher than a word merely mentioned somewhere
	# in its help text - otherwise generic domain words diluted the ranking badly.
	$script:searchIndex = @{ }
	foreach ($c in $commands)
	{
		$body = ''
		$help = Get-sqmGuiHelpContent -Command $c
		if ($help)
		{
			if ($help.Synopsis) { $body += ' ' + $help.Synopsis }
			if ($help.Description) { $body += ' ' + $help.Description }
		}
		$body += ' ' + ($c.Parameters.Keys -join ' ')
		$cat = if ($categoryMap.ContainsKey($c.Name)) { $categoryMap[$c.Name] } else { 'Other' }
		$body += ' ' + $cat
		$script:searchIndex[$c.Name] = @{ Name = $c.Name.ToLowerInvariant(); Body = $body.ToLowerInvariant() }
	}

	# German filler words that would otherwise dilute keyword scoring without adding
	# any signal (e.g. "Ich will eine Datenbank restoren" -> only "datenbank"/"restoren" count).
	$sqmNlpStopWords = @(
		'ich', 'will', 'wir', 'du', 'sie', 'eine', 'einen', 'einer', 'eines', 'der', 'die', 'das',
		'und', 'oder', 'für', 'fuer', 'mit', 'von', 'auf', 'ist', 'sind', 'soll', 'sollte',
		'möchte', 'moechte', 'kann', 'kannst', 'wie', 'was', 'wo', 'bitte', 'mal', 'doch', 'auch',
		'bei', 'zum', 'zur', 'den', 'dem', 'des'
	)

	# --- Main window ---------------------------------------------------------------
	$form = New-Object System.Windows.Forms.Form
	$yearSpan = "2025-$((Get-Date).ToString('yy'))"
	$form.Text = "sqmSQLTool - Function Browser  v$($module.Version)  [$($commands.Count)]   |   powershelldba.de - Janke (c) $yearSpan"
	$form.Size = New-Object System.Drawing.Size(1400, 900)
	$form.StartPosition = 'CenterScreen'
	$form.MinimumSize = New-Object System.Drawing.Size(1000, 650)
	$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)
	$form.BackColor = $cPanel
	$form.ForeColor = $cText

	# One shared ToolTip instance for the whole form (no per-parameter handle leak)
	$tip = New-Object System.Windows.Forms.ToolTip

	# Split: left (tree) / right (details). 33 / 66 ratio, kept on resize.
	$split = New-Object System.Windows.Forms.SplitContainer
	$split.Dock = 'Fill'
	$split.FixedPanel = 'None'
	$split.Panel1MinSize = 220
	$split.BackColor = $cBorder
	$form.Controls.Add($split)

	# --- Left side: search box + TreeView ------------------------------------------
	$searchBox = New-Object System.Windows.Forms.TextBox
	$searchBox.Dock = 'Top'
	$searchBox.Margin = '3,3,3,3'
	$searchBox.BackColor = $cWindow
	$searchBox.ForeColor = $cText
	$searchBox.BorderStyle = 'FixedSingle'
	$lblSearch = New-Object System.Windows.Forms.Label
	$lblSearch.Text = 'Search (name, wildcard, or plain language):'
	$lblSearch.Dock = 'Top'
	$lblSearch.Height = 18
	$lblSearch.ForeColor = $cDim
	$tipSearch = New-Object System.Windows.Forms.ToolTip
	$tipSearch.SetToolTip($searchBox, "Type a function name/wildcard (e.g. *AlwaysOn*) or describe what you want to do, e.g. 'Datenbank restoren' or 'Platte ist voll'.")

	$tree = New-Object System.Windows.Forms.TreeView
	$tree.Dock = 'Fill'
	$tree.HideSelection = $false
	$tree.Font = New-Object System.Drawing.Font('Segoe UI', 9)
	$tree.BackColor = $cWindow
	$tree.ForeColor = $cText
	$tree.BorderStyle = 'None'
	$tree.LineColor = $cDim

	$split.Panel1.Controls.Add($tree)
	$split.Panel1.Controls.Add($searchBox)
	$split.Panel1.Controls.Add($lblSearch)
	$split.Panel1.BackColor = $cPanel

	# (Re-)populate the tree from a filter. Two modes:
	#  - wildcard/empty  -> classic behaviour: name match, grouped by category (unchanged).
	#  - plain phrase    -> keyword search across name/Synopsis/Description/parameters,
	#                       boosted by nlp-synonyms.ps1, shown as a single ranked list.
	$populateTree = {
		param ($flt)
		$tree.BeginUpdate()
		$tree.Nodes.Clear()
		if ([string]::IsNullOrWhiteSpace($flt)) { $flt = '*' }

		if ($flt -eq '*' -or $flt -match '[\*\?]')
		{
			foreach ($cat in ($funcByCat.Keys | Sort-Object))
			{
				$matched = $funcByCat[$cat] | Where-Object { $_ -like $flt }
				if (-not $matched) { continue }
				$catNode = $tree.Nodes.Add("$cat  ($($matched.Count))")
				$catNode.Tag = $null
				foreach ($fn in ($matched | Sort-Object))
				{
					$n = $catNode.Nodes.Add($fn)
					$n.Tag = $fn
				}
			}
		}
		else
		{
			$queryLower = $flt.ToLowerInvariant()
			$words = ($queryLower -split '[^\p{L}\p{N}]+') |
			Where-Object { $_.Length -ge 3 -and $sqmNlpStopWords -notcontains $_ }

			# Synonym boost: ALL words of a multi-word key must appear among the query
			# tokens (order/gaps don't matter), so "Platte ist voll" still matches the
			# key "platte voll" even though "ist" sits in between.
			$boost = @{ }
			foreach ($synKey in $sqmNlpSynonyms.Keys)
			{
				$keyWords = $synKey -split '\s+'
				$allPresent = $true
				foreach ($kw in $keyWords) { if ($words -notcontains $kw) { $allPresent = $false; break } }
				if ($allPresent)
				{
					foreach ($fn in $sqmNlpSynonyms[$synKey]) { $boost[$fn] = $boost[$fn] + 3 }
				}
			}

			# A word found in the function name itself is a much stronger signal than one
			# merely mentioned in the help text (e.g. "Failover" -> Invoke-sqmFailover should
			# clearly outrank AG functions that just mention failover in passing).
			$scores = @{ }
			foreach ($fn in $commands.Name)
			{
				$idx = $script:searchIndex[$fn]
				$score = 0
				foreach ($w in $words)
				{
					if ($idx.Name -like "*$w*") { $score += 4 }
					if ($idx.Body -like "*$w*") { $score += 1 }
				}
				if ($boost.ContainsKey($fn)) { $score += $boost[$fn] }
				if ($score -gt 0) { $scores[$fn] = $score }
			}

			if ($scores.Count -eq 0)
			{
				$noneNode = $tree.Nodes.Add('No matches - try different words or a name fragment')
				$noneNode.Tag = $null
			}
			else
			{
				$ranked = $scores.Keys | Sort-Object @{ Expression = { $scores[$_] }; Descending = $true }, @{ Expression = { $_ } }
				$shown = $ranked | Select-Object -First 10
				$topNode = $tree.Nodes.Add("Best matches  ($($shown.Count) of $($scores.Count))")
				$topNode.Tag = $null
				foreach ($fn in $shown)
				{
					$n = $topNode.Nodes.Add($fn)
					$n.Tag = $fn
				}
			}
		}
		if ($tree.Nodes.Count -le 4) { $tree.ExpandAll() }
		$tree.EndUpdate()
	}

	# --- Right side: layout --------------------------------------------------------
	$right = New-Object System.Windows.Forms.TableLayoutPanel
	$right.Dock = 'Fill'
	$right.ColumnCount = 1
	$right.RowCount = 4
	$right.Padding = '6,6,6,6'
	$right.BackColor = $cPanel
	[void]$right.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 130)))  # header
	[void]$right.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 40)))     # parameters
	[void]$right.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 122)))   # preview + options + buttons
	[void]$right.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 60)))     # output (also shows Help text)
	$split.Panel2.Controls.Add($right)
	$split.Panel2.BackColor = $cPanel

	# Header: function name + synopsis
	$header = New-Object System.Windows.Forms.Panel
	$header.Dock = 'Fill'
	$lblFunc = New-Object System.Windows.Forms.Label
	$lblFunc.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
	$lblFunc.Dock = 'Top'
	$lblFunc.Height = 26
	$lblFunc.Text = 'Select a function on the left'
	$lblFunc.ForeColor = $cText
	$lblSyn = New-Object System.Windows.Forms.Label
	$lblSyn.Dock = 'Fill'
	$lblSyn.ForeColor = $cDim
	$lblSyn.AutoSize = $false
	$lblSyn.Padding = '0,4,0,0'
	$header.Controls.Add($lblSyn)
	$header.Controls.Add($lblFunc)
	$right.Controls.Add($header, 0, 0)

	# Parameter area (scrollable). FlowLayoutPanel mit einem festen Zeilen-Panel pro Parameter
	# -> Label und Eingabe stehen garantiert auf einer Linie (kein TableLayout-Zentrieren).
	$paramPanel = New-Object System.Windows.Forms.FlowLayoutPanel
	$paramPanel.Dock = 'Fill'
	$paramPanel.AutoScroll = $true
	$paramPanel.FlowDirection = 'TopDown'
	$paramPanel.WrapContents = $false
	$paramPanel.BackColor = $cPanel
	$grpParams = New-Object System.Windows.Forms.GroupBox
	$grpParams.Text = 'Parameters'
	$grpParams.Dock = 'Fill'
	$grpParams.ForeColor = $cText
	$grpParams.Controls.Add($paramPanel)
	$right.Controls.Add($grpParams, 0, 1)

	# Preview + buttons
	$midPanel = New-Object System.Windows.Forms.Panel
	$midPanel.Dock = 'Fill'
	$preview = New-Object System.Windows.Forms.TextBox
	$preview.Multiline = $true
	$preview.ReadOnly = $true
	$preview.Dock = 'Top'
	$preview.Height = 56
	$preview.ScrollBars = 'Vertical'
	$preview.BackColor = $cWindow
	$preview.ForeColor = [System.Drawing.Color]::FromArgb(86, 156, 214) # VS string blue
	$preview.BorderStyle = 'FixedSingle'
	$preview.Font = New-Object System.Drawing.Font('Consolas', 9)

	$btnPanel = New-Object System.Windows.Forms.FlowLayoutPanel
	$btnPanel.Dock = 'Bottom'
	$btnPanel.Height = 34
	$btnRun = New-Object System.Windows.Forms.Button
	$btnRun.Text = 'Run command'
	$btnRun.Width = 130
	$btnRun.Enabled = $false
	$btnCopy = New-Object System.Windows.Forms.Button
	$btnCopy.Text = 'Copy to clipboard'
	$btnCopy.Width = 130
	$btnCopy.Enabled = $false
	$btnHelp = New-Object System.Windows.Forms.Button
	$btnHelp.Text = 'Help'
	$btnHelp.Width = 80
	$btnHelp.Enabled = $false
	foreach ($b in @($btnRun, $btnCopy, $btnHelp)) { & $styleButton $b }
	$btnPanel.Controls.AddRange(@($btnRun, $btnCopy, $btnHelp))

	# WhatIf on its own line (full label always visible)
	$optPanel = New-Object System.Windows.Forms.Panel
	$optPanel.Dock = 'Bottom'
	$optPanel.Height = 26
	$chkWhatIf = New-Object System.Windows.Forms.CheckBox
	$chkWhatIf.Text = 'WhatIf (simulation - shows what would happen, changes nothing)'
	$chkWhatIf.Dock = 'Fill'
	$chkWhatIf.TextAlign = 'MiddleLeft'
	$chkWhatIf.Checked = $false
	$chkWhatIf.Visible = $false
	$chkWhatIf.ForeColor = $cText
	$optPanel.Controls.Add($chkWhatIf)

	# Dock order: buttons (very bottom) -> options (above buttons) -> preview (fills top)
	$midPanel.Controls.Add($btnPanel)
	$midPanel.Controls.Add($optPanel)
	$midPanel.Controls.Add($preview)
	$right.Controls.Add($midPanel, 0, 2)

	# Output area
	$grpOut = New-Object System.Windows.Forms.GroupBox
	$grpOut.Text = 'Output'
	$grpOut.Dock = 'Fill'
	$grpOut.ForeColor = $cText
	$output = New-Object System.Windows.Forms.TextBox
	$output.Multiline = $true
	$output.ReadOnly = $true
	$output.Dock = 'Fill'
	$output.ScrollBars = 'Both'
	$output.WordWrap = $false
	$output.BackColor = $cWindow
	$output.ForeColor = $cText
	$output.BorderStyle = 'FixedSingle'
	$output.Font = New-Object System.Drawing.Font('Consolas', 9)
	$btnCopyOutput = New-Object System.Windows.Forms.Button
	$btnCopyOutput.Text = 'Copy output'
	$btnCopyOutput.Dock = 'Top'
	$btnCopyOutput.Height = 24
	& $styleButton $btnCopyOutput
	$btnCopyOutput.Add_Click({
			if ($output.Text) { [System.Windows.Forms.Clipboard]::SetText($output.Text) }
		})
	# Fill control added first, Top control added second - see MSDN docking order remark.
	$grpOut.Controls.Add($output)
	$grpOut.Controls.Add($btnCopyOutput)
	$right.Controls.Add($grpOut, 0, 3)

	# --- State of the currently selected function ----------------------------------
	# Controls: regular inputs (textbox/checkbox/combobox). Creds: PSCredential parameters.
	$script:guiState = @{ Command = $null; Controls = @{ }; Creds = @{ } }
	$script:synCache = @{ }
	$common = [System.Management.Automation.PSCmdlet]::CommonParameters +
	[System.Management.Automation.PSCmdlet]::OptionalCommonParameters

	# [hashtable]/[hashtable[]] parameters (e.g. New-sqmAgentCommandJob -Command) cannot be bound from
	# plain text. Accept either a hashtable literal (@{FunctionName='X'; Parameters=@{...}}) or a plain
	# command line ("Copy-sqmBackupToAgPeer -SourcePath F:\x -Recurse"; several steps separated by ';')
	# and convert it to @{ FunctionName; Parameters } entries. Static values only - nothing is executed.
	$convertToHashtableParam = {
		param([string]$Text)
		$tokens = $null; $errs = $null
		$ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errs)
		if ($errs -and $errs.Count -gt 0) { throw "Cannot parse input: $($errs[0].Message)" }
		$getValue = {
			param($node)
			if ($node -is [System.Management.Automation.Language.StringConstantExpressionAst]) { return $node.Value }
			if ($node -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) { return $node.SafeGetValue() }
			if ($node -is [System.Management.Automation.Language.VariableExpressionAst])
			{
				switch ($node.VariablePath.UserPath.ToLower()) { 'true' { return $true } 'false' { return $false } 'null' { return $null } }
				throw "Variable '`$$($node.VariablePath.UserPath)' is not allowed here (only `$true/`$false/`$null)."
			}
			return $node.SafeGetValue()
		}
		$result = [System.Collections.Generic.List[hashtable]]::new()
		foreach ($st in $ast.EndBlock.Statements)
		{
			$expr = if ($st -is [System.Management.Automation.Language.PipelineAst] -and $st.PipelineElements.Count -eq 1) { $st.PipelineElements[0] } else { $null }
			if ($expr -is [System.Management.Automation.Language.CommandExpressionAst])
			{
				$val = $expr.Expression.SafeGetValue()
				foreach ($v in @($val)) { $result.Add([hashtable]$v) }
			}
			elseif ($expr -is [System.Management.Automation.Language.CommandAst])
			{
				$els = @($expr.CommandElements)
				$entry = @{ FunctionName = [string]$els[0].Value; Parameters = @{ } }
				for ($i = 1; $i -lt $els.Count; $i++)
				{
					$el = $els[$i]
					if ($el -isnot [System.Management.Automation.Language.CommandParameterAst]) { throw "Unexpected positional value '$($el.Extent.Text)' - use -Name value." }
					if ($el.Argument) { $entry.Parameters[$el.ParameterName] = & $getValue $el.Argument }
					elseif (($i + 1) -lt $els.Count -and $els[$i + 1] -isnot [System.Management.Automation.Language.CommandParameterAst])
					{
						$i++
						$entry.Parameters[$el.ParameterName] = & $getValue $els[$i]
					}
					else { $entry.Parameters[$el.ParameterName] = $true }
				}
				$result.Add($entry)
			}
			else { throw "Unsupported input: $($st.Extent.Text)" }
		}
		if ($result.Count -eq 0) { throw 'No command found.' }
		return , $result.ToArray()
	}

	# Build the command preview from the inputs ------------------------------------
	$buildCommand = {
		if (-not $script:guiState.Command) { return $null }
		$fn = $script:guiState.Command.Name
		$parts = [System.Collections.Generic.List[string]]::new()
		$parts.Add($fn)
		foreach ($pname in $script:guiState.Controls.Keys)
		{
			$ctrl = $script:guiState.Controls[$pname]
			if ($ctrl -is [System.Windows.Forms.CheckBox])
			{
				# [switch] parameters default to $false, so presence alone (no value) means $true -
				# omitting when unchecked reproduces that default. A [bool] parameter can default to
				# $true (e.g. Invoke-sqmSplunkConfiguration's -KeepService) - there, omitting on
				# uncheck would silently fall back to the same $true default and the checkbox could
				# never actually express $false. [bool] params must always pass their explicit value.
				$pType = $script:guiState.Command.Parameters[$pname].ParameterType
				if ($pType -eq [bool]) { $parts.Add("-$pname `$$($ctrl.Checked.ToString().ToLower())") }
				elseif ($ctrl.Checked) { $parts.Add("-$pname") }
			}
			elseif ($ctrl -is [System.Windows.Forms.ComboBox])
			{
				if ($ctrl.SelectedItem) { $parts.Add("-$pname $($ctrl.SelectedItem)") }
			}
			elseif ($ctrl -is [System.Windows.Forms.DateTimePicker])
			{
				if ($ctrl.Checked) { $parts.Add("-$pname '" + $ctrl.Value.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) + "'") }
			}
			else
			{
				$val = $ctrl.Text
				if (-not [string]::IsNullOrWhiteSpace($val))
				{
					# Array-typed parameters (e.g. [string[]]$Database) get a single-line textbox
					# same as scalars, so a comma/semicolon-separated entry like "DB1, DB2" must be
					# split here - otherwise it is quoted as ONE literal value and, once bound by
					# PowerShell, becomes a one-element array containing the whole string instead of
					# two separate database names (see the matching fix in the Run button handler).
					$pType = $script:guiState.Command.Parameters[$pname].ParameterType
					if ($pType -eq [hashtable] -or $pType -eq [hashtable[]])
					{
						# Show the converted literal so the preview is copy-paste runnable.
						try
						{
							$entries = & $convertToHashtableParam $val
							$lit = foreach ($e in $entries)
							{
								$pp = foreach ($k in $e.Parameters.Keys)
								{
									$v = $e.Parameters[$k]
									$vt = if ($v -is [bool]) { "`$$($v.ToString().ToLower())" }
									elseif ($v -is [System.Array]) { '@(' + (($v | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ',') + ')' }
									elseif ($v -is [int] -or $v -is [long] -or $v -is [double]) { "$v" }
									else { "'" + ([string]$v -replace "'", "''") + "'" }
									"$k = $vt"
								}
								"@{ FunctionName = '$($e.FunctionName)'; Parameters = @{ $($pp -join '; ') } }"
							}
							$parts.Add("-$pname " + $(if (@($lit).Count -gt 1) { '@(' + (@($lit) -join ', ') + ')' } else { $lit }))
						}
						catch { $parts.Add("-$pname <invalid: $($_.Exception.Message)>") }
					}
					elseif ($pType.IsArray)
					{
						$items = @($val -split '\s*[,;]\s*' | Where-Object { $_ -ne '' })
						$quoted = $items | ForEach-Object { if ($_ -match '[\s'']') { "'" + ($_ -replace "'", "''") + "'" } else { $_ } }
						$parts.Add("-$pname " + ($quoted -join ' '))
					}
					else
					{
						if ($val -match '[\s'']') { $val = "'" + ($val -replace "'", "''") + "'" }
						$parts.Add("-$pname $val")
					}
				}
			}
		}
		foreach ($cn in $script:guiState.Creds.Keys)
		{
			$cred = $script:guiState.Creds[$cn].Cred
			if ($cred) { $parts.Add("-$cn (Get-Credential -UserName '$($cred.UserName)' -Message '...')") }
		}
		if ($chkWhatIf.Visible -and $chkWhatIf.Checked) { $parts.Add('-WhatIf') }
		return ($parts -join ' ')
	}

	$updatePreview = { $preview.Text = (& $buildCommand) }

	# Evaluate a parameter's PowerShell-source default value expression (e.g. the
	# "(Join-Path (Get-sqmDefaultOutputPath) 'WaitStatistics')" behind -OutputPath) so the GUI can
	# pre-fill the textbox with the same directory the function would use anyway. CommandParameterInfo
	# has no DefaultValue property for advanced functions, so this walks the function's own AST to
	# find the parameter's default expression and evaluates it. Get-sqmDefaultOutputPath is a private
	# (non-exported) helper, invisible to a plain InvokeScript() in this runspace's global scope, so
	# the extracted expression is bound to the OWNING MODULE's session state via NewBoundScriptBlock -
	# safe here because the expression always comes from this trusted module's own source, never
	# from user input.
	$getParamDefaultText = {
		param ($cmd, $pname)
		try
		{
			$paramAst = $cmd.ScriptBlock.Ast.FindAll({
					param ($n) $n -is [System.Management.Automation.Language.ParameterAst] -and $n.Name.VariablePath.UserPath -eq $pname
				}, $true) | Select-Object -First 1
			if (-not $paramAst -or -not $paramAst.DefaultValue) { return $null }
			$val = $null
			try { $val = $paramAst.DefaultValue.SafeGetValue() }
			catch
			{
				try
				{
					$sb = [scriptblock]::Create($paramAst.DefaultValue.Extent.Text)
					if ($cmd.Module) { $sb = $cmd.Module.NewBoundScriptBlock($sb) }
					$val = & $sb | Select-Object -First 1
				}
				catch { $val = $null }
			}
			if ([string]::IsNullOrWhiteSpace([string]$val)) { return $null }
			return [string]$val
		}
		catch { return $null }
	}

	# Build the parameter fields for a function -------------------------------------
	$loadFunction = {
		param ($fnName)
		$cmd = Get-Command $fnName -ErrorAction SilentlyContinue
		if (-not $cmd) { return }
		# A running repeat belongs to the previous function - stop it before the panel is rebuilt
		if ($script:guiState.Repeat) { & $stopRepeat }
		$script:guiState.Command = $cmd
		$script:guiState.Controls = @{ }
		$script:guiState.Creds = @{ }

		$lblFunc.Text = $fnName
		# Synopsis schnell aus der Quelldatei (Get-Help ist viel langsamer), gecacht.
		if (-not $script:synCache.ContainsKey($fnName))
		{
			$syn = ''
			$help = Get-sqmGuiHelpContent -Command $cmd
			if ($help -and $help.Synopsis)
			{
				$syn = ($help.Synopsis -replace '(?m)^\s+', '').Trim()
			}
			$script:synCache[$fnName] = $syn
		}
		$lblSyn.Text = $script:synCache[$fnName]

		# Show WhatIf only when the function supports ShouldProcess.
		# WICHTIG: NICHT vorab anhaken - sonst laeuft "Run" bei ShouldProcess-Befehlen ungewollt
		# als Simulation. Die Simulation ist opt-in (Anwender hakt bewusst an).
		$supportsWhatIf = $cmd.Parameters.ContainsKey('WhatIf')
		$chkWhatIf.Visible = $supportsWhatIf
		$chkWhatIf.Checked = $false

		$paramPanel.SuspendLayout()
		$paramPanel.Controls.Clear()
		$row = 0
		foreach ($p in $cmd.Parameters.Values)
		{
			if ($common -contains $p.Name) { continue }
			if ($p.Name -in @('WhatIf', 'Confirm')) { continue }
			# [Parameter(DontShow)]: nur fuer alte Aufrufe erhalten (z.B. -IncludeAgentJobs neben
			# -SkipAgentJobs), im Formular waeren beide Felder widerspruechlich.
			if (@($p.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] -and $_.DontShow }).Count -gt 0) { continue }

			# Mandatory-ness must be judged per ParameterSet, not "mandatory in ANY attribute" -
			# a parameter that's only Mandatory within ONE set (e.g. BackupFile in 'SingleFile'
			# vs. BackupFiles in 'Sequence' for Invoke-sqmRestoreDatabase) is an ALTERNATIVE to
			# another parameter, not something the user must fill in on top of it. The old check
			# here flagged BOTH BackupFile and BackupFiles with the bold "*" required-marker,
			# even though only one of them needs a value - exactly the same bug class already
			# fixed below for the Run-button validation (see comment near $isValueFilled), just
			# never applied to the label. Only mark "*" when mandatory in EVERY set the command
			# has (unconditionally required); alternatives get a lighter "+" hint instead, with
			# the alternative set(s) named in the tooltip.
			# Denominator MUST be the total number of parameter sets the COMMAND has (not just the
			# sets this parameter happens to be a member of) - BackupFile belongs to only the
			# 'SingleFile' set, so "mandatory in every set it's a member of" is trivially true for
			# it alone and would wrongly still classify it as unconditionally required. Comparing
			# against the command's full set count correctly reflects "you only need this if you
			# picked that particular set".
			$totalSets = $cmd.ParameterSets.Count
			$mandatoryInSets = @($cmd.ParameterSets | Where-Object { ($_.Parameters | Where-Object Name -eq $p.Name).IsMandatory })
			$isMandatory = ($mandatoryInSets.Count -gt 0) -and ($mandatoryInSets.Count -eq $totalSets)
			$isAlternative = ($mandatoryInSets.Count -gt 0) -and ($mandatoryInSets.Count -lt $totalSets)

			# ValidateSet -> allowed values for a dropdown
			$validValues = $null
			$vsAttr = $p.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | Select-Object -First 1
			if ($vsAttr) { $validValues = $vsAttr.ValidValues }

			$lbl = New-Object System.Windows.Forms.Label
			$lbl.Text = $p.Name + $(if ($isMandatory) { ' *' } elseif ($isAlternative) { ' +' } else { '' })
			$lbl.AutoSize = $false
			$lbl.Location = New-Object System.Drawing.Point(3, 6)
			$lbl.Width = 185
			$lbl.Height = 20
			$lbl.TextAlign = 'MiddleLeft'
			$lbl.ForeColor = if ($isMandatory -or $isAlternative) { $cText } else { $cDim }
			if ($isMandatory) { $lbl.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold) }
			$tipText = "$($p.ParameterType.Name)"
			if ($p.ParameterType.IsArray) { $tipText += ' - comma-separated for multiple values' }
			if ($isAlternative)
			{
				$altSetNames = ($mandatoryInSets | Select-Object -ExpandProperty Name) -join ', '
				$tipText += " - required together with the other parameters of: $altSetNames (alternative to another parameter)"
			}
			$tip.SetToolTip($lbl, $tipText)

			$pt = $p.ParameterType
			$isCred = $false
			$extraCtrl = $null
			if ($pt -eq [switch] -or $pt -eq [bool])
			{
				$ctrl = New-Object System.Windows.Forms.CheckBox
				$ctrl.AutoSize = $true
				$ctrl.ForeColor = $cText
				if ($pt -eq [bool])
				{
					# Unlike [switch] (always defaults to $false), a [bool] parameter can default to
					# $true (e.g. -KeepService) - since the checkbox now always passes its explicit
					# value (see $buildCommand), it must start out reflecting that real default,
					# otherwise leaving it untouched would silently send $false instead.
					$defaultText = & $getParamDefaultText $cmd $p.Name
					if ($defaultText -eq 'True') { $ctrl.Checked = $true }
				}
				$ctrl.Add_CheckedChanged($updatePreview)
			}
			elseif ($validValues -or $pt.IsEnum)
			{
				$ctrl = New-Object System.Windows.Forms.ComboBox
				$ctrl.DropDownStyle = 'DropDownList'
				$ctrl.Width = 280
				$ctrl.BackColor = $cWindow
				$ctrl.ForeColor = $cText
				$ctrl.FlatStyle = 'Flat'
				[void]$ctrl.Items.Add('')
				$values = if ($validValues) { $validValues } else { [Enum]::GetNames($pt) }
				foreach ($ev in $values) { [void]$ctrl.Items.Add($ev) }
				$ctrl.Add_SelectedIndexChanged($updatePreview)
			}
			elseif ($pt -eq [datetime] -or $pt -eq [Nullable[datetime]])
			{
				# Date/time picker instead of free text. The tick box is the "value set" switch:
				# unchecked = parameter not passed (optional parameters stay optional).
				$ctrl = New-Object System.Windows.Forms.DateTimePicker
				$ctrl.Format = 'Custom'
				$ctrl.CustomFormat = 'yyyy-MM-dd HH:mm'
				$ctrl.ShowCheckBox = $true
				$ctrl.ShowUpDown = $false
				$ctrl.Width = 180
				$ctrl.Value = [datetime]::Now.Date.AddHours([datetime]::Now.Hour + 1)
				$ctrl.Checked = $false
				$ctrl.Add_ValueChanged($updatePreview)
			}
			elseif ($pt.Name -eq 'PSCredential')
			{
				# Credential: read-only username box + Set.../Clear buttons; the PSCredential
				# object is stored in $guiState.Creds, not in Controls.
				$isCred = $true
				$ctrl = New-Object System.Windows.Forms.FlowLayoutPanel
				$ctrl.AutoSize = $false
				$ctrl.Width = 320
				$ctrl.Height = 26
				$ctrl.WrapContents = $false
				$ctrl.Margin = '0,0,0,0'
				$txtUser = New-Object System.Windows.Forms.TextBox
				$txtUser.Width = 190
				$txtUser.ReadOnly = $true
				$txtUser.BackColor = $cWindow
				$txtUser.ForeColor = $cText
				$txtUser.BorderStyle = 'FixedSingle'
				$btnSet = New-Object System.Windows.Forms.Button
				$btnSet.Text = 'Set...'
				$btnSet.Width = 60
				& $styleButton $btnSet
				$btnClr = New-Object System.Windows.Forms.Button
				$btnClr.Text = 'Clear'
				$btnClr.Width = 55
				& $styleButton $btnClr
				$pn = $p.Name
				$btnSet.Add_Click({
						$c = Get-Credential -Message "Credential for -$pn" -ErrorAction SilentlyContinue
						if ($c) { $script:guiState.Creds[$pn].Cred = $c; $txtUser.Text = $c.UserName; & $updatePreview }
					}.GetNewClosure())
				$btnClr.Add_Click({
						$script:guiState.Creds[$pn].Cred = $null; $txtUser.Text = ''; & $updatePreview
					}.GetNewClosure())
				$ctrl.Controls.AddRange(@($txtUser, $btnSet, $btnClr))
				$script:guiState.Creds[$pn] = @{ Cred = $null }
			}
			else
			{
				$ctrl = New-Object System.Windows.Forms.TextBox
				$ctrl.Width = 320
				$ctrl.BackColor = $cWindow
				$ctrl.ForeColor = $cText
				$ctrl.BorderStyle = 'FixedSingle'
				# Pre-fill instance parameters with the current machine name
				if ($p.Name -in @('SqlInstance', 'Instance')) { $ctrl.Text = $env:COMPUTERNAME }

				# Nur Text-/Textarray-Parameter: der Name allein reicht nicht, -MaxLogFiles, -MaxFiles oder
				# -MaxRolloverFiles sind Zahlen und bekamen faelschlich einen Datei-Dialog.
				if ($p.Name -match 'Files?$' -and ($pt -eq [string] -or $pt -eq [string[]]))
				{
					# File-path parameter (e.g. BackupFile/BackupFiles on Invoke-sqmRestoreDatabase) -
					# offer an OpenFileDialog instead of forcing the user to type/paste a path.
					# Array-typed parameters allow picking several files at once; the picked names are
					# joined the same comma-separated way the textbox already expects (see $buildCommand).
					$pName = $p.Name
					$isArrayParam = $pt.IsArray
					$btnBrowse = New-Object System.Windows.Forms.Button
					$btnBrowse.Text = 'Browse...'
					$btnBrowse.Width = 100
					& $styleButton $btnBrowse
					$btnBrowse.Add_Click({
							$dlg = New-Object System.Windows.Forms.OpenFileDialog
							$dlg.Title = "Select file$(if ($isArrayParam) { '(s)' }) for -$pName"
							$dlg.Multiselect = $isArrayParam
							$dlg.CheckFileExists = $true
							if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK)
							{
								# Setting .Text fires Add_TextChanged($updatePreview) below already - an
								# extra explicit "& $updatePreview" call here re-invoked that SAME captured
								# scriptblock a second time within the same event-handler call stack, which
								# corrupted it (PowerShell/.NET event-delegate reentrancy) and crashed the
								# GUI with "The expression after '&' ... produced an object that was not
								# valid" the next time it ran. Do not add it back.
								$ctrl.Text = ($dlg.FileNames -join ', ')
							}
						}.GetNewClosure())
					$extraCtrl = $btnBrowse
				}
				elseif ($p.Name -eq 'OutputPath')
				{
					# Functions that write an HTML/CSV report default -OutputPath to a directory built
					# from Get-sqmDefaultOutputPath in their own source; show that same default in the
					# textbox instead of leaving it blank, and offer a folder/file picker seeded with it.
					$defaultText = & $getParamDefaultText $cmd $p.Name
					if ($defaultText) { $ctrl.Text = $defaultText }
					$btnBrowse = New-Object System.Windows.Forms.Button
					$btnBrowse.Text = 'Browse...'
					$btnBrowse.Width = 100
					& $styleButton $btnBrowse
					$btnBrowse.Add_Click({
							$current = $ctrl.Text
							if ($current -and [System.IO.Path]::HasExtension($current))
							{
								# Default resolves to a full report file (e.g. Get-sqmAgentJobHistory's
								# "...\AgentJobHistory_<timestamp>.csv") rather than a directory.
								$dlg = New-Object System.Windows.Forms.SaveFileDialog
								$dlg.Title = 'Select output file'
								$dlg.Filter = 'HTML/CSV (*.html;*.csv)|*.html;*.csv|All files (*.*)|*.*'
								$dlg.OverwritePrompt = $false
								$dlg.FileName = $current
								if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK)
								{
									# See the OpenFileDialog handler above: .Text already triggers
									# Add_TextChanged($updatePreview) - do not also call it explicitly here.
									$ctrl.Text = $dlg.FileName
								}
							}
							else
							{
								$dlg = New-Object System.Windows.Forms.FolderBrowserDialog
								$dlg.Description = 'Select output folder'
								if ($current -and (Test-Path $current)) { $dlg.SelectedPath = $current }
								if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK)
								{
									$ctrl.Text = $dlg.SelectedPath
								}
							}
						}.GetNewClosure())
					$extraCtrl = $btnBrowse
				}
				elseif ($cmd.Name -eq 'Invoke-sqmCollationChange' -and $p.Name -eq 'NewCollation')
				{
					# Valid collations are instance/version-specific (sys.fn_helpcollations()) - a
					# static dropdown would go stale or offer collations the target doesn't actually
					# support. Query them live from the -SqlInstance/-SqlCredential the user already
					# entered above instead, via a small filterable picker (see Get-sqmSupportedCollations).
					$btnList = New-Object System.Windows.Forms.Button
					$btnList.Text = 'List...'
					$btnList.Width = 100
					& $styleButton $btnList
					# GetNewClosure() only captures variables LOCAL to the current scope - the palette
					# and $styleButton live in the parent (function) scope and would be $null inside the
					# click handler ("Cannot convert null to type System.Drawing.Color"). Copy them here.
					$cWindow = $cWindow; $cPanel = $cPanel; $cText = $cText; $cDim = $cDim
					$cBtn = $cBtn; $cAccent = $cAccent; $cBorder = $cBorder; $styleButton = $styleButton
					$btnList.Add_Click({
							# $script:guiState is torn down/rebuilt (Add_AfterSelect AND Add_NodeMouseClick
							# both fire $loadFunction on the same tree click, see below) between this
							# button being created and being clicked - guard against .Controls/.Creds not
							# being the populated hashtable yet instead of throwing "Cannot index into a
							# null array" on a null-scoped access.
							$instCtrl = if ($script:guiState -and $script:guiState.Controls) { $script:guiState.Controls['SqlInstance'] }
							else { $null }
							$inst = if ($instCtrl -and -not [string]::IsNullOrWhiteSpace($instCtrl.Text)) { $instCtrl.Text }
							else { $env:COMPUTERNAME }
							$credObj = if ($script:guiState -and $script:guiState.Creds -and $script:guiState.Creds.ContainsKey('SqlCredential')) { $script:guiState.Creds['SqlCredential'].Cred }
							else { $null }

							try
							{
								$collParams = @{ SqlInstance = $inst; EnableException = $true }
								if ($credObj) { $collParams['SqlCredential'] = $credObj }
								$names = @(Get-sqmSupportedCollations @collParams | Select-Object -ExpandProperty Name)
							}
							catch
							{
								[System.Windows.Forms.MessageBox]::Show(
									"Collations could not be retrieved from '$inst':`n$($_.Exception.Message)",
									'sqmSQLTool', 'OK', 'Warning') | Out-Null
								return
							}
							if (-not $names) { return }

							$pick = New-Object System.Windows.Forms.Form
							$pick.Text = "Collations on $inst"
							$pick.Size = New-Object System.Drawing.Size(480, 520)
							$pick.StartPosition = 'CenterParent'
							$pick.BackColor = $cPanel
							$pick.ForeColor = $cText
							$pick.FormBorderStyle = 'FixedDialog'
							$pick.MaximizeBox = $false
							$pick.MinimizeBox = $false

							$txtFilter = New-Object System.Windows.Forms.TextBox
							$txtFilter.Location = New-Object System.Drawing.Point(10, 10)
							$txtFilter.Width = 440
							$txtFilter.BackColor = $cWindow
							$txtFilter.ForeColor = $cText
							$txtFilter.BorderStyle = 'FixedSingle'
							$pick.Controls.Add($txtFilter)

							$lst = New-Object System.Windows.Forms.ListBox
							$lst.Location = New-Object System.Drawing.Point(10, 38)
							$lst.Size = New-Object System.Drawing.Size(440, 372)
							$lst.BackColor = $cWindow
							$lst.ForeColor = $cText
							$lst.BorderStyle = 'FixedSingle'
							foreach ($n in $names) { [void]$lst.Items.Add($n) }
							if ($ctrl.Text -and $lst.Items.Contains($ctrl.Text)) { $lst.SelectedItem = $ctrl.Text }
							$pick.Controls.Add($lst)

							$lblCount = New-Object System.Windows.Forms.Label
							$lblCount.Location = New-Object System.Drawing.Point(10, 416)
							$lblCount.Width = 350
							$lblCount.ForeColor = $cDim
							$lblCount.Text = "$($names.Count) collations on $inst"
							$pick.Controls.Add($lblCount)

							$txtFilter.Add_TextChanged({
									$f = $txtFilter.Text
									$lst.BeginUpdate()
									$lst.Items.Clear()
									$hits = if ([string]::IsNullOrWhiteSpace($f)) { $names }
									else { $names | Where-Object { $_ -like "*$f*" } }
									foreach ($n in $hits) { [void]$lst.Items.Add($n) }
									$lst.EndUpdate()
									$lblCount.Text = "$($hits.Count) of $($names.Count) collations on $inst"
								}.GetNewClosure())

							$btnOk = New-Object System.Windows.Forms.Button
							$btnOk.Text = 'OK'
							$btnOk.Location = New-Object System.Drawing.Point(290, 448)
							$btnOk.Width = 75
							& $styleButton $btnOk
							$btnOk.DialogResult = [System.Windows.Forms.DialogResult]::OK
							$pick.Controls.Add($btnOk)

							$btnCancel = New-Object System.Windows.Forms.Button
							$btnCancel.Text = 'Cancel'
							$btnCancel.Location = New-Object System.Drawing.Point(375, 448)
							$btnCancel.Width = 75
							& $styleButton $btnCancel
							$btnCancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
							$pick.Controls.Add($btnCancel)

							$lst.Add_DoubleClick({
									$pick.DialogResult = [System.Windows.Forms.DialogResult]::OK; $pick.Close()
								}.GetNewClosure())

							$pick.AcceptButton = $btnOk
							$pick.CancelButton = $btnCancel

							if ($pick.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK -and $lst.SelectedItem)
							{
								# Setting .Text fires Add_TextChanged($updatePreview) already registered below.
								$ctrl.Text = [string]$lst.SelectedItem
							}
						}.GetNewClosure())
					$extraCtrl = $btnList
				}
				$ctrl.Add_TextChanged($updatePreview)
			}
			# Ein Zeilen-Panel pro Parameter: Label links, Eingabe rechts, auf einer Linie.
			$rowP = New-Object System.Windows.Forms.Panel
			$rowP.Width = if ($extraCtrl) { 660 } else { 540 }
			$rowP.Height = 30
			$rowP.Margin = '0,0,0,2'
			$rowP.BackColor = $cPanel
			# Control vertikal mittig zur Zeile positionieren (CheckBox kleiner als Textbox)
			$ctrlHeight = if ($ctrl -is [System.Windows.Forms.CheckBox]) { 18 } else { $ctrl.Height }
			$ctrl.Location = New-Object System.Drawing.Point(195, [Math]::Max(2, [int]((30 - $ctrlHeight) / 2)))
			$rowP.Controls.Add($lbl)
			$rowP.Controls.Add($ctrl)
			if ($extraCtrl)
			{
				$extraCtrl.Location = New-Object System.Drawing.Point(535, [Math]::Max(2, [int]((30 - $extraCtrl.Height) / 2)))
				$rowP.Controls.Add($extraCtrl)
			}
			$paramPanel.Controls.Add($rowP)
			if (-not $isCred) { $script:guiState.Controls[$p.Name] = $ctrl }
			$row++
		}
		# Spezialfall JobName/BackupType: New-sqmBackupMaintenanceJob (und jede andere Funktion mit
		# derselben Kombination) soll den Jobnamen automatisch aus der Konfiguration befuellen,
		# abhaengig von der gewaehlten BackupType-Auswahl (FULL/DIFF/LOG) - siehe Set-sqmConfig
		# -BackupMaintenanceJobNameFull/-Diff/-Log. Der Anwender muss den Namen so im Regelfall
		# nicht mehr selbst eintippen, kann ihn danach aber weiterhin frei ueberschreiben.
		if ($script:guiState.Controls.ContainsKey('JobName') -and $script:guiState.Controls.ContainsKey('BackupType'))
		{
			$jobNameCtrl = $script:guiState.Controls['JobName']
			$backupTypeCtrl = $script:guiState.Controls['BackupType']
			# Keys muessen exakt den in Set-sqmConfig definierten entsprechen
			# (BackupMaintenanceJobNameFull/-Diff/-Log) - siehe New-sqmBackupMaintenanceJob.
			$cfgKeyByType = @{ FULL = 'BackupMaintenanceJobNameFull'; DIFF = 'BackupMaintenanceJobNameDiff'; LOG = 'BackupMaintenanceJobNameLog' }
			$backupTypeCtrl.Add_SelectedIndexChanged({
					$sel = [string]$backupTypeCtrl.SelectedItem
					if (-not $sel -or -not $cfgKeyByType.ContainsKey($sel)) { return }
					$cfgVal = (Get-sqmConfig)[$cfgKeyByType[$sel]]
					$jobNameCtrl.Text = if ($cfgVal) { $cfgVal } else { "sqm-BackupMaintenance-$sel" }
				}.GetNewClosure())
		}

		# Spezialfall Product/RoleName (Install-sqmDiscoveryRole): das Feld RoleName wird je nach Produkt mit
		# dem konfigurierten Standardnamen vorbelegt (Set-sqmConfig -DiscoveryRoleName<Produkt>; Standard
		# SNOWDISCO / Qualis_Scan / SCOM_HealthService). Ein vom Anwender geaenderter Name bleibt stehen:
		# nur ein leeres Feld oder der zuletzt vorbelegte Name wird beim Produktwechsel ersetzt.
		if ($script:guiState.Controls.ContainsKey('RoleName') -and $script:guiState.Controls.ContainsKey('Product') -and $cmd.Name -eq 'Install-sqmDiscoveryRole')
		{
			$roleCtrl = $script:guiState.Controls['RoleName']
			$productCtrl = $script:guiState.Controls['Product']
			$roleByProduct = @{ }
			foreach ($offer in @(Get-sqmDiscoveryProductList)) { $roleByProduct[[string]$offer.Product] = [string]$offer.RoleName }
			# Ohne Auswahl gilt wie in der Funktion ServiceNow
			$roleState = @{ Last = $roleByProduct['ServiceNow'] }
			$roleCtrl.Text = $roleState.Last
			$productCtrl.Add_SelectedIndexChanged({
					$sel = [string]$productCtrl.SelectedItem
					$new = if ($sel -and $roleByProduct.ContainsKey($sel)) { $roleByProduct[$sel] } else { $roleByProduct['ServiceNow'] }
					if ([string]::IsNullOrWhiteSpace($roleCtrl.Text) -or $roleCtrl.Text -eq $roleState.Last)
					{
						$roleCtrl.Text = $new
					}
					$roleState.Last = $new
				}.GetNewClosure())
		}

		# Spezialfall Mode/KeepService: Invoke-sqmSplunkConfiguration's -KeepService only has any
		# effect in -Mode Remove (see the function's own Remove branch) - greyed out otherwise so the
		# GUI doesn't suggest it does something in Set/Test mode.
		if ($script:guiState.Controls.ContainsKey('Mode') -and $script:guiState.Controls.ContainsKey('KeepService'))
		{
			$modeCtrl = $script:guiState.Controls['Mode']
			$keepSvcCtrl = $script:guiState.Controls['KeepService']
			$updateKeepServiceEnabled = {
				$keepSvcCtrl.Enabled = ([string]$modeCtrl.SelectedItem -eq 'Remove')
			}.GetNewClosure()
			$modeCtrl.Add_SelectedIndexChanged($updateKeepServiceEnabled)
			& $updateKeepServiceEnabled
		}

		if ($row -eq 0)
		{
			$none = New-Object System.Windows.Forms.Label
			$none.Text = '(No parameters)'
			$none.AutoSize = $true
			$none.ForeColor = $cDim
			$paramPanel.Controls.Add($none)
		}
		$paramPanel.ResumeLayout()

		$btnRun.Enabled = $true
		$btnCopy.Enabled = $true
		$btnHelp.Enabled = $true
		& $updatePreview

		# Output sofort aktualisieren: Funktionsname + Synopsis + Befehlsvorschau
		$sep = '-' * [Math]::Max($fnName.Length, 12)
		$output.Text = "$fnName`r`n$sep`r`n$($script:synCache[$fnName])`r`n`r`nVorschau:`r`n  $(& $buildCommand)`r`n"
	}

	# --- Events --------------------------------------------------------------------
	$tree.Add_AfterSelect({
			$node = $tree.SelectedNode
			if ($node -and $node.Tag) { & $loadFunction $node.Tag }
		})

	# Auch ein erneuter Klick auf einen bereits ausgewaehlten Funktions-Node aktualisiert sofort
	$tree.Add_NodeMouseClick({
			param ($sender, $e)
			if ($e.Node -and $e.Node.Tag) { & $loadFunction $e.Node.Tag }
		})

	$searchBox.Add_TextChanged({ & $populateTree $searchBox.Text })

	$btnCopy.Add_Click({
			$cmd = & $buildCommand
			if ($cmd) { [System.Windows.Forms.Clipboard]::SetText($cmd) }
		})

	$btnHelp.Add_Click({
			if ($script:guiState.Command)
			{
				$h = Get-Help $script:guiState.Command.Name -Full -ErrorAction SilentlyContinue | Out-String
				$output.Text = $h
			}
		})

	# A parameter that is Mandatory only within one ParameterSetName (e.g. BackupFile in the
	# 'SingleFile' set vs. BackupFiles in the 'Sequence' set of Invoke-sqmRestoreDatabase) is a
	# per-set alternative, not something the caller must fill in on top of the other. Checking
	# "is this parameter Mandatory in ANY of its ParameterAttributes" - as this used to do - flags
	# every such alternative as globally required, so Run refused to fire unless the user filled
	# in ALL of them simultaneously, even though the underlying function only accepts one at a
	# time and throws "Parameter set cannot be resolved" if both are passed. Validate instead the
	# way PowerShell itself binds: the command can run as soon as AT LEAST ONE of its parameter
	# sets has every one of ITS mandatory parameters filled in.
	$isValueFilled = {
		param ($pname)
		if ($script:guiState.Creds.ContainsKey($pname)) { return [bool]$script:guiState.Creds[$pname].Cred }
		if (-not $script:guiState.Controls.ContainsKey($pname)) { return $false }
		$ctrl = $script:guiState.Controls[$pname]
		if ($ctrl -is [System.Windows.Forms.CheckBox]) { return $ctrl.Checked }
		if ($ctrl -is [System.Windows.Forms.ComboBox]) { return [bool]$ctrl.SelectedItem }
		if ($ctrl -is [System.Windows.Forms.DateTimePicker]) { return $ctrl.Checked }
		return -not [string]::IsNullOrWhiteSpace($ctrl.Text)
	}

	$btnRun.Add_Click({
			if ($script:guiState.Repeat) { & $stopRepeat; return }
			if (-not $script:guiState.Command) { return }
			# Validate mandatory fields - per parameter set, see $isValueFilled above.
			$paramSets = $script:guiState.Command.ParameterSets
			$missing = @()
			$satisfiedAny = $false
			foreach ($ps in $paramSets)
			{
				$setMandatory = @($ps.Parameters | Where-Object { $_.IsMandatory -and $_.Name -notin @('WhatIf', 'Confirm') -and $common -notcontains $_.Name })
				$setMissing = @($setMandatory | Where-Object { -not (& $isValueFilled $_.Name) } | Select-Object -ExpandProperty Name)
				if ($setMissing.Count -eq 0) { $satisfiedAny = $true; break }
				$missing += , $setMissing
			}
			if (-not $satisfiedAny)
			{
				# Multiple parameter sets: show each still-incomplete combination as its own
				# alternative so the user knows filling in EITHER is enough, not all of them.
				# $missing/$paramSets are guarded against $null/empty here defensively - indexing
				# a genuinely $null array (as opposed to merely empty) throws a RuntimeException
				# in Windows PowerShell that bypasses this handler's own try/catch entirely (it
				# only wraps the actual command invocation below), so a crash here previously
				# reached the GUI's top-level unhandled-exception handler with no useful detail.
				$lines = if ($paramSets -and $paramSets.Count -gt 1)
				{
					for ($i = 0; $i -lt $paramSets.Count; $i++)
					{
						$m = if ($missing -and $i -lt $missing.Count) { $missing[$i] } else { @() }
						"  [$($paramSets[$i].Name)] $($m -join ', ')"
					}
				}
				elseif ($missing -and $missing.Count -gt 0)
				{
					$missing[0] | ForEach-Object { "  - $_" }
				}
				else
				{
					@('  - (unable to determine which parameters are missing)')
				}
				[System.Windows.Forms.MessageBox]::Show("Required parameters missing:`n$($lines -join "`n")", 'Incomplete input', 'OK', 'Warning') | Out-Null
				return
			}

			# Build parameter hashtable (splatting)
			$params = @{ }
			foreach ($pname in $script:guiState.Controls.Keys)
			{
				$ctrl = $script:guiState.Controls[$pname]
				if ($ctrl -is [System.Windows.Forms.CheckBox])
				{
					# See matching comment in $buildCommand: a [bool] param's default can be $true, so
					# it must always be passed explicitly - omitting it on uncheck would silently keep
					# that $true default instead of expressing $false.
					$pType = $script:guiState.Command.Parameters[$pname].ParameterType
					if ($pType -eq [bool]) { $params[$pname] = $ctrl.Checked }
					elseif ($ctrl.Checked) { $params[$pname] = $true }
				}
				elseif ($ctrl -is [System.Windows.Forms.ComboBox]) { if ($ctrl.SelectedItem) { $params[$pname] = [string]$ctrl.SelectedItem } }
				elseif ($ctrl -is [System.Windows.Forms.DateTimePicker]) { if ($ctrl.Checked) { $params[$pname] = [datetime]$ctrl.Value } }
				else
				{
					if (-not [string]::IsNullOrWhiteSpace($ctrl.Text))
					{
						# Split comma/semicolon-separated input into a real array for array-typed
						# parameters - see matching comment in $buildCommand for why this is needed.
						$pType = $script:guiState.Command.Parameters[$pname].ParameterType
						if ($pType -eq [hashtable] -or $pType -eq [hashtable[]])
						{
							try
							{
								$converted = & $convertToHashtableParam $ctrl.Text
								$params[$pname] = if ($pType -eq [hashtable]) { $converted[0] } else { [hashtable[]]$converted }
							}
							catch
							{
								[System.Windows.Forms.MessageBox]::Show("Parameter -${pname}: $($_.Exception.Message)`n`nExpected: FunctionName -Param value ... (steps separated by ';') or @{ FunctionName = '...'; Parameters = @{ ... } }", 'Invalid input', 'OK', 'Warning') | Out-Null
								return
							}
						}
						elseif ($pType.IsArray)
						{
							$params[$pname] = @($ctrl.Text -split '\s*[,;]\s*' | Where-Object { $_ -ne '' })
						}
						else
						{
							$params[$pname] = $ctrl.Text
						}
					}
				}
			}
			foreach ($cn in $script:guiState.Creds.Keys)
			{
				if ($script:guiState.Creds[$cn].Cred) { $params[$cn] = $script:guiState.Creds[$cn].Cred }
			}
			if ($chkWhatIf.Visible -and $chkWhatIf.Checked) { $params['WhatIf'] = $true }

			$fn = $script:guiState.Command.Name
			$cmdLine = & $buildCommand

			# ConfirmImpact >= $ConfirmPreference (e.g. Invoke-sqmFailover, 'High') makes ShouldProcess
			# ask "Are you sure?" in the console window BEHIND the form - the synchronous Run then
			# waited there unseen and the GUI looked frozen. Ask here instead, then suppress the
			# console prompt (-Confirm:$false also covers nested dbatools ShouldProcess calls).
			if ($script:guiState.Command.Parameters.ContainsKey('Confirm'))
			{
				if (-not $params.ContainsKey('WhatIf'))
				{
					$cba = $script:guiState.Command.ScriptBlock.Attributes |
						Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] } | Select-Object -First 1
					$impact = if ($cba) { $cba.ConfirmImpact } else { [System.Management.Automation.ConfirmImpact]::Medium }
					if ($ConfirmPreference -ne 'None' -and $impact -ne 'None' -and $impact -ge $ConfirmPreference)
					{
						$answer = [System.Windows.Forms.MessageBox]::Show("Really run?`n`n$cmdLine", "Confirm: $fn", 'YesNo', 'Warning', 'Button2')
						if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
					}
				}
				$params['Confirm'] = $false
			}

			# -Continuous (Get-sqmOperationStatus) loops until Ctrl+C. Called synchronously below it
			# never returned: the form froze and the captured output was never shown. Instead run the
			# command once per timer tick without -Continuous; the Run button turns into a Stop button.
			if ($params.ContainsKey('Continuous') -and $params['Continuous'])
			{
				$params.Remove('Continuous')
				$intervalSec = 5
				if ($params.ContainsKey('RefreshSeconds')) { [void][int]::TryParse([string]$params['RefreshSeconds'], [ref]$intervalSec) }
				if ($intervalSec -lt 1) { $intervalSec = 1 }
				$script:guiState.Repeat = @{ Fn = $fn; Params = $params; CmdLine = $cmdLine; Interval = $intervalSec }
				$btnRun.Text = 'Stop repeat'
				& $runRepeatTick
				# Tick handler may have been stopped meanwhile (function switched) - only arm if still active
				if ($script:guiState.Repeat)
				{
					$repeatTimer.Interval = $intervalSec * 1000
					$repeatTimer.Start()
				}
				return
			}

			$output.Text = ">> $cmdLine`r`n`r`n"
			$form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
			$btnRun.Enabled = $false
			try
			{
				& $invokeAndRender $fn $params
			}
			finally
			{
				$form.Cursor = [System.Windows.Forms.Cursors]::Default
				$btnRun.Enabled = $true
			}
		})

	# --- Invocation + output rendering (used by Run and by the repeat timer) --------
	# Detect connection/network errors and report them clearly. SQL Server returns
	# localized error text (e.g. German "Fehler bei der Anmeldung fuer den Benutzer"
	# instead of "Login failed for user") when the instance's server locale isn't
	# English, so the English-only patterns below silently missed those - the GUI fell
	# through to the generic "ERROR: ..." line instead of the clearer connection message.
	$connHint = '(?i)network-related|server was not found|login failed|certificate chain|untrusted|timeout|connect to|connection.*(fail|refused|reset)|sql server.*not (found|accessible)|named pipes|tcp provider|fehler bei der anmeldung|netzwerkbezogen|zertifikatkette|zeit.?ueberschreitung|keine verbindung'
	$invokeAndRender = {
		param ($fn, $params)
			try
			{
				# Merge Warning/Verbose/Information into the captured stream alongside Error - a
				# console-hosted GUI runs in the window BEHIND the form, so anything left on those
				# streams (e.g. dbatools' non-terminating Write-Warning on a failed restore, which
				# never throws without -EnableException) would silently print to that hidden console
				# instead of the GUI's own Output panel.
				$records = & $fn @params 3>&1 4>&1 6>&1 2>&1
				$errRecords = $records | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }
				$warnRecords = $records | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }
				$normal = $records | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] -and $_ -isnot [System.Management.Automation.WarningRecord] }

				$txt = ($normal | Out-String)
				if ($txt.Trim()) { $output.AppendText($txt) }

				foreach ($wr in $warnRecords) { $output.AppendText("WARNING: $($wr.Message)`r`n") }

				foreach ($er in $errRecords)
				{
					$msg = "$($er.Exception.Message) $($er.Exception.InnerException.Message)"
					if ($msg -match $connHint)
					{
						$output.AppendText("`r`nSQL CONNECTION FAILED`r`nInstance '$($params['SqlInstance'])' is unreachable or login was refused.`r`nDetails: $($er.Exception.Message)`r`n")
					}
					else
					{
						$output.AppendText("`r`nERROR: $($er.Exception.Message)`r`n")
					}
				}
				if (-not $txt.Trim() -and -not $errRecords -and -not $warnRecords) { $output.AppendText("(No result / no output)`r`n") }
			}
			catch
			{
				$msg = "$($_.Exception.Message) $($_.Exception.InnerException.Message)"
				if ($msg -match $connHint)
				{
					$output.AppendText("SQL CONNECTION FAILED`r`nInstance '$($params['SqlInstance'])' is unreachable or login was refused.`r`nDetails: $($_.Exception.Message)`r`n")
				}
				else
				{
					$output.AppendText("ERROR ($($_.Exception.GetType().Name)): $($_.Exception.Message)`r`n")
				}
			}
	}

	# Repeat mode: one run per tick. A Forms timer ticks on the UI thread and does not re-enter while
	# a tick's query is still running, so a slow/unreachable server just stretches the interval.
	$repeatTimer = New-Object System.Windows.Forms.Timer
	$runRepeatTick = {
		$r = $script:guiState.Repeat
		if (-not $r) { return }
		$output.Text = ">> $($r.CmdLine)`r`n" +
		"Repeat every $($r.Interval) s, last refresh $(Get-Date -Format 'HH:mm:ss') - 'Stop repeat' ends it`r`n`r`n"
		$form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
		try { & $invokeAndRender $r.Fn $r.Params }
		finally { $form.Cursor = [System.Windows.Forms.Cursors]::Default }
	}
	$stopRepeat = {
		$repeatTimer.Stop()
		$script:guiState.Repeat = $null
		$btnRun.Text = 'Run command'
	}
	$repeatTimer.Add_Tick({ & $runRepeatTick })
	$form.Add_FormClosing({ & $stopRepeat })

	# Keep the 33 / 66 split ratio on show and on resize
	$applySplit = {
		if ($split.Width -gt ($split.Panel1MinSize + $split.Panel2MinSize + 10))
		{
			$split.SplitterDistance = [int]($split.Width * 0.33)
		}
	}
	$split.Add_SizeChanged($applySplit)

	# Bring the window to the front after loading and set the split ratio
	$form.Add_Shown({
			& $applySplit
			$form.Activate()
			$form.BringToFront()
			$form.TopMost = $true
			$form.TopMost = $false
		})

	# --- Initial population --------------------------------------------------------
	$searchBox.Text = if ($Filter -eq '*') { '' } else { $Filter }
	& $populateTree $searchBox.Text

	# While the form is open, Read-Host would ask in the console window BEHIND the form and the
	# synchronous Run would hang there unseen. Test-sqmInteractiveSession reports $false for the
	# GUI, so functions that would ask stop with a clear message (e.g. AG list) instead.
	$script:sqmGuiActive = $true
	try { [void]$form.ShowDialog() }
	finally { $script:sqmGuiActive = $false }
	$tip.Dispose()
	$form.Dispose()
}
