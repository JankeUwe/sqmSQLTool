<#	
	===========================================================================
	 Created with: 	SAPIEN Technologies, Inc., PowerShell Studio 2021 v5.8.183
	 Created on:   	21.04.2026 15:37
	 Created by:   	Janke
	 Organization: 	dtcSoftware
	 Filename:     	sqmSQLTool.psd1
	 -------------------------------------------------------------------------
	 Module Manifest
	-------------------------------------------------------------------------
	 Module Name: sqmSQLTool
	===========================================================================
#>

@{
	# Script module or binary module file associated with this manifest
	RootModule			   = 'sqmSQLTool.psm1'
	
	# Version number of this module.
	ModuleVersion		   = '1.9.276.0'
	
	# ID used to uniquely identify this module
	GUID				   = 'c4b10ba2-aee2-4d8d-ad86-a6e97c346ba6'
	
	Author				   = 'Uwe Janke'

	# Company or vendor of this module
	CompanyName		       = 'dtcSoftware'

	# Copyright statement for this module
	Copyright			   = '(c) 2026 Uwe Janke. MIT License.'

	# Description of the functionality provided by this module
	Description		       = 'SQL Server administration toolkit built on dbatools. Provides reporting, health checks, maintenance automation and security auditing for SQL Server environments.'
	
	# KORREKTUR #8: Minimum PS-Version auf 5.1 angehoben
	# (Modul nutzt Generic.List, dbatools, Hashtable-Methoden - alles setzt PS 5.1 voraus)
	PowerShellVersion	   = '5.1'
	
	# Minimum version of the .NET Framework required by this module
	DotNetFrameworkVersion = '4.5'
	
	# Minimum version of the common language runtime (CLR) required by this module
	CLRVersion			   = '4.0'
	
	# Processor architecture (None, X86, Amd64, IA64) required by this module
	ProcessorArchitecture  = 'None'
	
	# Modules that must be imported into the global environment prior to importing this module
	#
	# dbatools MaximumVersion 2.999.999: dbatools 3.0 is announced as a C# module (binary
	# cmdlets instead of PowerShell functions) and is likely to change return objects/behavior.
	# The cap stops Update-Module dbatools from silently jumping to an incompatible major
	# version before this module has been tested and cleared against it.
	RequiredModules	       = @(@{ ModuleName = "dbatools"; MaximumVersion = "2.999.999" })
	
	# Assemblies that must be loaded prior to importing this module
	RequiredAssemblies	   = @()
	
	# Script files (.ps1) that are run in the caller's environment prior to importing this module
	ScriptsToProcess	   = @()
	
	# Type files (.ps1xml) to be loaded when importing this module
	TypesToProcess		   = @()
	
	# Format files (.ps1xml) to be loaded when importing this module
	FormatsToProcess	   = @()
	
	# Modules to import as nested modules of the module specified in ModuleToProcess
	NestedModules		   = @()
	
	# FunctionsToExport: Explizite Liste ALLER public Funktionen
	# Diese Liste steuert den Export vollstaendig — Export-ModuleMember wird in .psm1 NICHT aufgerufen.
	# Grund: Export-ModuleMember loest eine PowerShell WARNING aus wenn Funktionsnamen Bindestriche
	# enthalten (Verb-Noun Pattern). Die WARNING ist harmlos aber verunsichert Anwender.
	# Loesung: Nur .psd1 steuert den Export. Private Funktionen stehen nicht in dieser Liste
	# und bleiben damit automatisch privat.
	FunctionsToExport	   = @(
		'Add-sqmDatabaseToAG',
		'Add-sqmDatabaseToDistributedAg',
		'Compare-sqmAlwaysOnLogins',
		'Compare-sqmAlwaysOnRoles',
		'Compare-sqmConfigBaseline',
		'Compare-sqmServerConfiguration',
		'Complete-sqmListenerMigration',
		'Copy-sqmBackupFile',
		'Copy-sqmBackupToAgPeer',
		'Copy-sqmBackupToArchive',
		'Copy-sqmLogins',
		'Copy-sqmNTFSPermissions',
		'Copy-sqmToCentralPath',
		'Enable-sqmMonitoringAccess',
		'Enable-sqmServiceBroker',
		'Export-sqmAlwaysOnConfiguration',
		'Export-sqmDatabaseDocumentation',
		'Export-sqmDatabaseLogins',
		'Export-sqmDatabaseSettings',
		'Export-sqmServerConfiguration',
		'Find-sqmADUser',
		'Find-sqmAgentJobReference',
		'Find-sqmDatabaseObject',
		'Get-sqmADAccountStatus',
		'Get-sqmServersFromOU',
		'Get-sqmADGroupMembers',
		'Get-sqmADGroupMembersRecursive',
		'Get-sqmADMemberGroups',
		'Get-sqmAgentJobHistory',
		'Get-sqmAgentJobScheduleReport',
		'Get-sqmAgRedoDiagnosis',
		'Get-sqmAlwaysOnFailoverHistory',
		'Get-sqmAlwaysOnHealthReport',
		'Get-sqmAlwaysOnQueueStatus',
		'Get-sqmAutoGrowthReport',
		'Get-sqmBlockingHistory',
		'Get-sqmBlockingReport',
		'Get-sqmCertificateReport',
		'Get-sqmClusterInfo',
		'Get-sqmConfig',
		'Get-sqmConnectionStats',
		'Get-sqmDatabaseCollationReport',
		'Get-sqmBackupExcludeReport',
		'Get-sqmDatabaseHealth',
		'Get-sqmDatabaseRestoreHistory',
		'Get-sqmDatabaseSpaceReport',
		'Get-sqmDbOwnerRisk',
		'Get-sqmDeadlockReport',
		'Get-sqmDistributedAgHealth',
		'Get-sqmDiskBlockSize',
		'Get-sqmDiskInfoByDriveLetter',
		'Get-sqmDiskPartitionMap',
		'Get-sqmDiskSpaceReport',
		'Get-sqmErrorLog',
		'Get-sqmFileGrowthHistory',
		'Get-sqmFileLatencyReport',
		'Get-sqmHpuAllowGroup',
		'Get-sqmIndexFragmentation',
		'Get-sqmIndexHealth',
		'Get-sqmIndexUsageReport',
		'Get-sqmLinkedServerUsage',
		'Test-sqmLinkedServer',
		'Get-sqmLoginLastAccess',
		'Get-sqmLoginPermissions',
		'Get-sqmLoginSettings',
		'Get-sqmLongRunningQueries',
		'Get-sqmMasterDbCustomObjects',
		'Get-sqmMemoryDump',
		'Get-sqmMissingIndexes',
		'Get-sqmOperationStatus',
		'Get-sqmOrphanedFiles',
		'Get-sqmPerfCounters',
		'Get-sqmPlanCacheReport',
		'Get-sqmPlanInsights',
		'Get-sqmProviderInventory',
		'Get-sqmServerHardwareReport',
		'Get-sqmSaLogin',
		'Get-sqmServerSetting',
		'Get-sqmServerUtilization',
		'Get-sqmSpnReport',
		'Get-sqmStatisticsHealth',
		'Get-sqmSetOptionRisk',
		'Get-sqmSQLInstanceCheck',
		'Get-sqmSupportedCollations',
		'Get-sqmServiceBrokerHealth',
		'Get-sqmSysadminAccounts',
		'Grant-sqmTemporarySysadmin',
		'Grant-sqmVolumeAccess',
		'Invoke-sqmTempSysadminAction',
		'Get-sqmTempDbRecommendation',
		'Get-sqmTlsStatus',
		'Get-sqmUnencryptedConnection',
		'Get-sqmTsmConfiguration',
		'Get-sqmWaitStatistics',
		'Get-sqmWhoIsActive',
		'Import-sqmDatabaseLogins',
		'Import-sqmDatabaseSettings',
		'Import-sqmServerConfiguration',
		'Install-sqmAdModule',
		'Install-sqmCertificate',
		'Install-sqmCertificateToStore',
		'Install-sqmDb2Driver',
		'Install-sqmDiscoveryRole',
		'Install-sqmJdbcDriver',
		'Install-sqmOdbcDriver',
		'Install-sqmOlaMaintenanceSolution',
		'Install-sqmSsrsReportServer',
		'Install-sqmStandardJob',
		'Invoke-sqmCollationChange',
		'Invoke-sqmConfigRollback',
		'Invoke-sqmDatabaseStandardization',
		'Invoke-sqmDeployScripts',
		'Invoke-sqmDistributedFailover',
		'Invoke-sqmExtendedEvents',
		'Invoke-sqmHealthReport',
		'Invoke-sqmIndexOptimize',
		'Invoke-sqmFailover',
		'Invoke-sqmFormatDrive64k',
		'Invoke-sqmInstanceInventory',
		'Invoke-sqmLogging',
		'Invoke-sqmLoginAudit',
		'Invoke-sqmLogShrink',
		'Invoke-sqmMonitoringKey',
		'Invoke-sqmNtfsSetup',
		'Invoke-sqmPatchAnalysis',
		'Invoke-sqmPerfBaseline',
		'Invoke-sqmPreferredPrimaryCheck',
		'Invoke-sqmQueryStore',
		'Invoke-sqmRestoreDatabase',
		'Invoke-sqmRestoreTest',
		'Invoke-sqmSaObfuscation',
		'Invoke-sqmAlwaysOnSetup',
		'Invoke-sqmServiceBrokerAlwaysOn',
		'Invoke-sqmSetDatabaseRecoveryMode',
		'Invoke-sqmSetupReport',
		'Invoke-sqmSignModule',
		'Invoke-sqmSplunkConfiguration',
		'Invoke-sqmSqlAlwaysOnAutoseeding',
		'Invoke-sqmSsisCatalogMigration',
		'Invoke-sqmSsisConfiguration',
		'Invoke-sqmSsrsMigration',
		'Invoke-sqmTsmConfiguration',
		'Invoke-sqmUpdateStatistics',
		'Invoke-sqmUserDatabaseBackup',
		'Move-sqmAlwaysOnListener',
		'Move-sqmDatabaseFile',
		'New-sqmAgentCommandJob',
		'New-sqmAgentProxy',
		'New-sqmAlwaysOnRepairJob',
		'New-sqmAvailabilityGroup',
		'New-sqmBackupMaintenanceJob',
		'New-sqmCertificateRequest',
		'New-sqmDistributedAvailabilityGroup',
		'New-sqmOlaMaintenanceJobs',
		'New-sqmOlaSysDbBackupJob',
		'New-sqmOlaUsrDbBackupJob',
		'New-sqmAlwaysOnLoginSyncJob',
		'New-sqmPreferredPrimaryJob',
		'New-sqmRandomSaPassword',
		'New-sqmRestoreDatabaseJob',
		'New-sqmRestoreTestJob',
		'New-sqmSqlCertificate',
		'Invoke-sqmListenerMigrationPrep',
		'Remove-sqmAdOrphanLogin',
		'Remove-sqmDatabaseFromAG',
		'Remove-sqmMasterDbCustomObjects',
		'Register-sqmAuditSession',
		'Set-sqmServerAudit',
		'Get-sqmServerAuditLog',
		'Register-sqmBackupExcludeTrigger',
		'Register-sqmBlockedProcessMonitor',
		'Repair-sqmAlwaysOnDatabases',
		'Repair-sqmDagEndpointAccess',
		'Repair-sqmDbOwnerRisk',
		'Repair-sqmServerName',
		'Repair-sqmSsasSerializeError',
		'Repair-sqmTempDbStartup',
		'Restore-sqmSysadminAccess',
		'Restore-sqmTableFromBackup',
		'Save-sqmConfigBaseline',
		'Set-sqmBackupExcludePermission',
		'Set-sqmConfig',
		'Set-sqmDatabaseOwner',
		'Set-sqmDiscoveryWmiAccess',
		'Set-sqmMaxDop',
		'Set-sqmMaxMemory',
		'Set-sqmSqlPolicyState',
		'Set-sqmSqlTlsCertificate',
		'Get-sqmSsasDeploymentMode',
		'Set-sqmSsasDeploymentMode',
		'Set-sqmSsrsConfiguration',
		'Set-sqmSsrsHttpsCertificate',
		'Set-sqmTcpPort',
		'Set-sqmTempDbFileCount',
		'Set-sqmTempDbFileSize',
		'Show-sqmBackupExcludeForm',
		'Show-sqmDistributedAgGui',
		'Show-sqmToolGui',
		'Show-sqmWhoIsActiveMonitor',
		'Sync-sqmAgNode',
		'Sync-sqmBackupExcludeTable',
		'Stop-sqmSqlProcess',
		'Sync-sqmDatabaseLogins',
		'Sync-sqmLoginsToAlwaysOn',
		'Test-sqmBackupIntegrity',
		'Test-sqmBackupStatus',
		'Test-sqmCostThreshold',
		'Test-sqmDiscoveryAccess',
		'Test-sqmDistributedAgMigrationPrerequisite',
		'Test-sqmDistributedAgReadiness',
		'Test-sqmDriverInstalled',
		'Test-sqmEncryptionStatus',
		'Test-sqmLoginGroupAccess',
		'Test-sqmMaxDop',
		'Test-sqmMaxMemory',
		'Test-sqmNetworkStability',
		'Test-sqmOlaInstallation',
		'Test-sqmSQLFirewall',
		'Test-sqmSqlInstanceInstalled',
		'Test-sqmSsasDirectoryPermissions',
		'Test-sqmSSISPackageCompatibility',
		'Test-sqmTdpBackup',
		'Test-sqmTdpConfiguration',
		'Test-sqmTempDbFileCount',
		'Test-sqmTsmConnection',
		'Uninstall-sqmDb2Driver',
		'Uninstall-sqmJdbcDriver',
		'Uninstall-sqmOdbcDriver',
		'Unlock-sqmSqlLogin',
		'Update-sqmModule',
		'Write-sqmSetupEvent'
	)
	
	# KORREKTUR #9: Keine Cmdlets im Modul - explizit leer statt '*'
	CmdletsToExport	       = @()
	
	# KORREKTUR #9: Keine Variablen exportieren - explizit leer statt '*'
	VariablesToExport	   = @()

	# KORREKTUR #9: Keine Aliases - explizit leer statt '*'
	# Ausnahme: Set-sqmSqlDirectoryPermissions -> Invoke-sqmNtfsSetup (Alias fuer bessere
	# Auffindbarkeit unter Get-Command -Noun *DirectoryPermissions* / *Permission*; siehe
	# Set-Alias am Ende von Public\Invoke-sqmNtfsSetup.ps1)
	AliasesToExport	       = @('Set-sqmSqlDirectoryPermissions', 'Prepare-sqmListenerForMigration', 'New-sqmAutoLoginSyncJob')
	
	# List of all modules packaged with this module
	ModuleList			   = @()
	
	# List of all files packaged with this module
	FileList			   = @()
	
	# Private data to pass to the module specified in ModuleToProcess.
	PrivateData		       = @{
		PSData = @{
			# Tags applied to this module. These help with module discovery in online galleries.
			Tags = @('SQLServer', 'DBA', 'Automation')

			# A URL to the license for this module.
			LicenseUri = 'https://github.com/JankeUwe/sqmSQLTool/blob/main/LICENSE'

			# A URL to the main website for this project.
			ProjectUri = 'https://github.com/JankeUwe/sqmSQLTool'

			# A URL to an icon representing this module.
			# IconUri = ''

			# ReleaseNotes of this module
			ReleaseNotes = 'See CHANGELOG.md: https://github.com/JankeUwe/sqmSQLTool/blob/main/CHANGELOG.md'

			# External module dependencies
			ExternalModuleDependencies = @('dbatools')
		}
	}
}


