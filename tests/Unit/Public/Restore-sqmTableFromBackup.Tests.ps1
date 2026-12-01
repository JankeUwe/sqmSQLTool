#Requires -Modules Pester
<#
.SYNOPSIS
    Unit Tests fuer Restore-sqmTableFromBackup.

.DESCRIPTION
    SQL wird ueber einen Invoke-DbaQuery-Mock simuliert, der nach dem Abfragetext antwortet und
    jede Abfrage mitschreibt. Geprueft: Tabellennamen mit Klammern und Suffix, Full/Partial-
    Entscheidung, Platzpruefung, STOPAT, Schutz fremder Zieltabellen, -Force nur fuer eigene
    Tabellen, Schutz beim Loeschen der Kopie. Der echte Restore ist live gegen DEV01 getestet.
#>

BeforeAll {
	. "$PSScriptRoot\..\..\..\tests\TestHelpers.ps1"
	Import-sqmTestModule
}

AfterAll {
	if (Get-Module sqmSQLTool) { Remove-Module sqmSQLTool -Force }
}

Describe 'Restore-sqmTableFromBackup' {

	BeforeEach {
		InModuleScope sqmSQLTool {
			$script:trQueries = [System.Collections.Generic.List[string]]::new()
			$script:trRecovery = 'FULL'
			$script:trTableFilegroups = @('FG_A')
			$script:trFreeBytes = 500GB
			$script:trExistingMarker = $null      # $null = Zieltabelle gibt es nicht; [DBNull] = fremd; Text = eigene
			$script:trSharedFiles = @()

			Mock Invoke-sqmLogging { }
			Mock Write-Warning { }
			Mock Get-sqmRestoreChainFromReplica { [PSCustomObject]@{ Files = @('D:\f.bak', 'D:\l1.trn'); WorkInstance = 'SQL01'; Replicas = @('SQL01') } }
			Mock Get-sqmDatabaseAgMembership { [PSCustomObject]@{ HadrEnabled = $false; IsAgDatabase = $false; AvailabilityGroupName = $null; PrimaryReplica = $null } }
			Mock Connect-DbaInstance { [PSCustomObject]@{ Name = 'SQL01'; Databases = @{ Shop = 1; Scratch = 1 } } }
			Mock Get-DbaDefaultPath { [PSCustomObject]@{ Data = 'E:\Data'; Log = 'L:\Log' } } -RemoveParameterType 'SqlInstance'
			Mock Get-DbaBackupInformation {
				@(
					[PSCustomObject]@{ Database = 'Shop'; Type = 'Database'; FullName = @('D:\f.bak'); Position = 1; FirstLsn = 100; End = [datetime]'2026-11-30 00:10'; RecoveryModel = $script:trRecovery }
					[PSCustomObject]@{ Database = 'Shop'; Type = 'Transaction Log'; FullName = @('D:\l1.trn'); Position = 2; FirstLsn = 200; End = [datetime]'2026-11-30 08:00'; RecoveryModel = $script:trRecovery }
				)
			} -RemoveParameterType 'SqlInstance'
			Mock Select-DbaBackupInformation { $BackupHistory }
			Mock Invoke-DbaQuery {
				$script:trQueries.Add($Query)
				switch -Regex ($Query)
				{
					'RESTORE FILELISTONLY' {
						return @(
							[PSCustomObject]@{ LogicalName = 'Shop'; PhysicalName = 'D:\x\Shop.mdf'; Type = 'D'; FileGroupName = 'PRIMARY'; Size = 1GB; FileId = 1 }
							[PSCustomObject]@{ LogicalName = 'Shop_A'; PhysicalName = 'D:\x\Shop_A.ndf'; Type = 'D'; FileGroupName = 'FG_A'; Size = 2GB; FileId = 3 }
							[PSCustomObject]@{ LogicalName = 'Shop_B'; PhysicalName = 'D:\x\Shop_B.ndf'; Type = 'D'; FileGroupName = 'FG_B'; Size = 50GB; FileId = 4 }
							[PSCustomObject]@{ LogicalName = 'Shop_log'; PhysicalName = 'D:\x\Shop_log.ldf'; Type = 'L'; FileGroupName = $null; Size = 1GB; FileId = 2 }
						)
					}
					'JOIN sys.allocation_units' { return @($script:trTableFilegroups | ForEach-Object { [PSCustomObject]@{ FileGroupName = $_ } }) }
					'dm_os_enumerate_fixed_drives' {
						return @(
							[PSCustomObject]@{ fixed_drive_path = 'E:\'; free_space_in_bytes = [int64]$script:trFreeBytes }
							[PSCustomObject]@{ fixed_drive_path = 'L:\'; free_space_in_bytes = [int64]500GB }
						)
					}
					'sys\.master_files' { return @($script:trSharedFiles) }
					'^RESTORE |DROP DATABASE|sp_addextendedproperty|^DROP TABLE' { return $null }
					'SELECT OBJECT_ID\(' { return @([PSCustomObject]@{ Id = 42 }) }
					'SCHEMA_ID\(' { return @([PSCustomObject]@{ Id = 1 }) }
					'sys\.extended_properties' {
						if ($null -eq $script:trExistingMarker) { return @() }
						return @([PSCustomObject]@{ Id = 7; Marker = $script:trExistingMarker })
					}
					'FROM sys\.columns' { return @([PSCustomObject]@{ name = 'Id' }, [PSCustomObject]@{ name = 'Amount' }) }
					' INTO ' { return @([PSCustomObject]@{ RowsCopied = [int64]123 }) }
					'FROM sys\.indexes i' { return @() }
					default { throw "Unerwartete Abfrage im Test: $Query" }
				}
			} -RemoveParameterType 'SqlInstance'
		}
	}

	Context 'Plan (-WhatIf)' {
		It 'zerlegt Tabellennamen mit Klammern und haengt den Datums-Suffix an' {
			InModuleScope sqmSQLTool {
				$r = @(Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table 'Orders', '[Sales].[Order]]Lines]' -WhatIf)
				$r.Count | Should -Be 2
				$r[0].SourceTable | Should -Be 'dbo.Orders'
				$r[0].TargetTable | Should -Be "dbo.Orders_restore_$((Get-Date).ToString('yyyyMMdd'))"
				$r[1].SourceTable | Should -Be 'Sales.Order]Lines'
				$r[1].Status | Should -Be 'WhatIf'
				@($script:trQueries | Where-Object { $_ -match '^RESTORE DATABASE' }).Count | Should -Be 0
			}
		}

		It 'waehlt Partial, wenn die Tabellen in einer Teilmenge der Filegroups liegen (FULL)' {
			InModuleScope sqmSQLTool {
				$r = Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -WhatIf
				$r.RestoreMode | Should -Be 'Partial'
			}
		}

		It 'waehlt Full bei SIMPLE, bei -NoPartialRestore und wenn die Tabelle live fehlt' {
			InModuleScope sqmSQLTool {
				$script:trRecovery = 'SIMPLE'
				(Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -WhatIf).RestoreMode | Should -Be 'Full'
				$script:trRecovery = 'FULL'
				(Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -NoPartialRestore -WhatIf).RestoreMode | Should -Be 'Full'
				$script:trTableFilegroups = @()
				(Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -WhatIf).RestoreMode | Should -Be 'Full'
			}
		}

		It 'bricht bei zu wenig Platz ab, zaehlt bei Partial aber nur die benoetigten Dateien' {
			InModuleScope sqmSQLTool {
				# Partial braucht 3 GB auf E: (PRIMARY + FG_A), voll waeren es 53 GB
				$script:trFreeBytes = 10GB
				(Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -WhatIf).Status | Should -Be 'WhatIf'
				$r = Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -NoPartialRestore -WhatIf
				$r.Status | Should -Be 'Failed'
				$r.Message | Should -BeLike '*Zu wenig Platz auf E:\*'
			}
		}
	}

	Context 'Ausfuehrung' {
		It 'restauriert partiell mit STOPAT, kopiert per SELECT INTO und loescht die Kopie' {
			InModuleScope sqmSQLTool {
				$t = [datetime]'2026-11-30 07:45'
				$r = Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -RestoreTime $t -Suffix '_x' -Confirm:$false
				$r.Status | Should -Be 'Success'
				$r.Rows | Should -Be 123
				$r.RestorePoint | Should -Be $t
				$r.CopyDropped | Should -BeTrue
				$full = $script:trQueries | Where-Object { $_ -match '^RESTORE DATABASE .* FROM DISK' } | Select-Object -First 1
				$full | Should -BeLike "*FILEGROUP = N'PRIMARY', FILEGROUP = N'FG_A'*PARTIAL, NORECOVERY*"
				$full | Should -BeLike "*MOVE N'Shop_B' TO N'E:\Data\Shop_sqmTR_*_4.ndf'*"
				$script:trQueries | Where-Object { $_ -match '^RESTORE LOG' } | Should -BeLike "*STOPAT = '2026-11-30T07:45:00.000'"
				$script:trQueries | Where-Object { $_ -match ' INTO ' } | Should -BeLike '*SELECT `[Id`], `[Amount`] INTO `[dbo`].`[Orders_x`] FROM `[Shop_sqmTR_*`].`[dbo`].`[Orders`]*'
				@($script:trQueries | Where-Object { $_ -match 'DROP DATABASE' }).Count | Should -Be 1
			}
		}

		It 'ueberschreibt nie eine fremde Tabelle, auch nicht mit -Force' {
			InModuleScope sqmSQLTool {
				$script:trExistingMarker = [DBNull]::Value
				$r = Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -Suffix '' -Force -Confirm:$false
				$r.Status | Should -Be 'Failed'
				$r.Message | Should -BeLike '*nicht von Restore-sqmTableFromBackup angelegt*'
				@($script:trQueries | Where-Object { $_ -match '^DROP TABLE' }).Count | Should -Be 0
			}
		}

		It 'ersetzt eine eigene Tabelle nur mit -Force' {
			InModuleScope sqmSQLTool {
				$script:trExistingMarker = 'Restore-sqmTableFromBackup: frueher'
				(Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -Confirm:$false).Message | Should -BeLike '*Mit -Force ersetzen*'
				@($script:trQueries | Where-Object { $_ -match '^DROP TABLE' }).Count | Should -Be 0
				(Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -Force -Confirm:$false).Status | Should -Be 'Success'
				@($script:trQueries | Where-Object { $_ -match '^DROP TABLE' }).Count | Should -Be 1
			}
		}

		It 'loescht die Kopie nicht, wenn eine ihrer Dateien von einer anderen Datenbank benutzt wird' {
			InModuleScope sqmSQLTool {
				$script:trSharedFiles = @([PSCustomObject]@{ OtherDatabase = 'Shop'; PhysicalName = 'D:\x\Shop_B.ndf' })
				$r = Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -Confirm:$false
				$r.CopyDropped | Should -BeFalse
				@($script:trQueries | Where-Object { $_ -match 'DROP DATABASE' }).Count | Should -Be 0
				Should -Invoke Write-Warning -ParameterFilter { $Message -like '*wird NICHT geloescht*' }
			}
		}

		It 'behaelt die Kopie mit -KeepCopy' {
			InModuleScope sqmSQLTool {
				$r = Restore-sqmTableFromBackup -SqlInstance SQL01 -Database Shop -Table Orders -KeepCopy -Confirm:$false
				$r.CopyDatabase | Should -BeLike 'Shop_sqmTR_*'
				@($script:trQueries | Where-Object { $_ -match 'DROP DATABASE' }).Count | Should -Be 0
			}
		}
	}
}
