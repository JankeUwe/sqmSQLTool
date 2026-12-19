BeforeAll {
    . (Join-Path $PSScriptRoot '..\..\TestHelpers.ps1')
    Import-sqmTestModule
}

Describe 'Set-sqmServerAudit' {
    BeforeEach {
        InModuleScope sqmSQLTool {
            $script:dbatoolsAvailable = $true
            $script:sql = [System.Collections.Generic.List[string]]::new()
            Mock Invoke-sqmLogging { }
            Mock Invoke-DbaQuery {
                $script:sql.Add($Query)
                if ($Query -match 'ErrorLogFileName') { return [pscustomobject]@{ f = 'D:\Log\ERRORLOG' } }
            }
        }
    }

    It 'creates audit, server specification and switches it on' {
        InModuleScope sqmSQLTool {
            Set-sqmServerAudit -SqlInstance SQL01 -Confirm:$false | Out-Null
            $all = $script:sql -join "`n"
            $all | Should -Match 'CREATE SERVER AUDIT \[sqm_Audit\] TO FILE \(FILEPATH = N''D:\\Log\\'''
            $all | Should -Match 'ADD \(AUDIT_CHANGE_GROUP\)'
            $all | Should -Match 'ADD \(FAILED_LOGIN_GROUP\)'
            $all | Should -Match 'ALTER SERVER AUDIT \[sqm_Audit\] WITH \(STATE = ON\)'
        }
    }

    It 'filters only successful logins of the excluded account and quotes its name' {
        InModuleScope sqmSQLTool {
            Set-sqmServerAudit -SqlInstance SQL01 -ExcludeLoginNoise "o'brien" -Confirm:$false | Out-Null
            $create = $script:sql | Where-Object { $_ -match '^CREATE SERVER AUDIT \[' }
            $create | Should -Match "WHERE NOT \(\(server_principal_name = N'o''brien'\) AND action_id = 1397311308\)"
        }
    }

    It 'changes nothing with -WhatIf' {
        InModuleScope sqmSQLTool {
            $r = Set-sqmServerAudit -SqlInstance SQL01 -WhatIf
            $r.Action | Should -Be 'WhatIfSkipped'
            @($script:sql | Where-Object { $_ -match 'CREATE |ALTER |DROP ' }).Count | Should -Be 0
        }
    }

    It 'rejects -Database without -ObjectName' {
        { Set-sqmServerAudit -SqlInstance SQL01 -Database HR } | Should -Throw -ExpectedMessage '*ObjectName*'
    }
}

Describe 'Get-sqmServerAuditLog' {
    BeforeEach {
        InModuleScope sqmSQLTool {
            $script:dbatoolsAvailable = $true
            $script:sql = [System.Collections.Generic.List[string]]::new()
            Mock Invoke-sqmLogging { }
            Mock Invoke-DbaQuery {
                $script:sql.Add($Query)
                if ($Query -match 'fn_get_audit_file')
                {
                    return [pscustomobject]@{
                        event_time = [datetime]'2026-01-15T10:00:00'; action_id = 'AL  '; action_name = 'ALTER'; succeeded = $true
                        session_server_principal_name = 'sa'; server_principal_name = 'jdoe'; database_name = 'master'
                        schema_name = ''; object_name = 'sqm_Audit'; statement = 'x'; client_ip = '1.2.3.4'; application_name = 'app'
                    }
                }
                return [pscustomobject]@{ audit_guid = [guid]'f428b1c5-88c8-44d1-9564-ebdf551aa9d9'; log_file_path = 'D:\Audit\' }
            }
        }
    }

    It 'reads only the files of this audit and returns both login names' {
        InModuleScope sqmSQLTool {
            $r = Get-sqmServerAuditLog -SqlInstance SQL01
            $r.ConnectedAs | Should -Be 'sa'
            $r.ActingAs | Should -Be 'jdoe'
            $r.EventTimeUtc.Kind | Should -Be 'Utc'
            ($script:sql -join "`n") | Should -Match 'D:\\Audit\\sqm_Audit_F428B1C5-88C8-44D1-9564-EBDF551AA9D9\*\.sqlaudit'
        }
    }

    It 'does not join away events without an exact action match' {
        InModuleScope sqmSQLTool {
            Get-sqmServerAuditLog -SqlInstance SQL01 | Out-Null
            ($script:sql -join "`n") | Should -Match 'OUTER APPLY'
        }
    }

    It 'applies filters in the query and escapes values' {
        InModuleScope sqmSQLTool {
            Get-sqmServerAuditLog -SqlInstance SQL01 -Login "o'brien" -FailedOnly -ExcludeSuccessfulLogins | Out-Null
            $q = $script:sql | Where-Object { $_ -match 'fn_get_audit_file' }
            $q | Should -Match "server_principal_name = N'o''brien'"
            $q | Should -Match 'f\.succeeded = 0'
            $q | Should -Match "f\.action_id <> 'LGIS'"
        }
    }
}
