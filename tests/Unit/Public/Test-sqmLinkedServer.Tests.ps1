#Requires -Modules Pester
<#
.SYNOPSIS
    Tests for Test-sqmLinkedServer (filter, per-server result, error handling, report).
#>

BeforeAll {
    . "$PSScriptRoot\..\..\TestHelpers.ps1"
    Import-sqmTestModule

    function global:New-LstRow {
        param ([string]$Name, [bool]$UsesSelf = $false, [string]$RemoteName = '')
        [PSCustomObject]@{
            LinkedServer = $Name; Provider = 'MSOLEDBSQL'; DataSource = "$Name.example.test"; CatalogName = [DBNull]::Value
            DataAccess = $true; RpcOut = $false; UsesSelf = $UsesSelf; RemoteName = $RemoteName
            HasDefaultMapping = $true; TestedAs = 'sa'
        }
    }

    Mock -ModuleName sqmSQLTool Invoke-sqmLogging { }
    Mock -ModuleName sqmSQLTool Invoke-sqmOpenReport { }
    $script:Out = Join-Path ([System.IO.Path]::GetTempPath()) ('lst_{0}' -f [guid]::NewGuid().ToString('N'))
}

AfterAll {
    if (Test-Path $script:Out) { Remove-Item $script:Out -Recurse -Force }
}

Describe 'Test-sqmLinkedServer' {

    BeforeEach {
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery {
            if ($Query -like '*lst:list*') { return @((New-LstRow -Name 'GOOD' -UsesSelf $true), (New-LstRow -Name 'BAD' -RemoteName 'reader')) }
            if ($SqlParameter.Name -eq 'BAD' -and $EnableException) { throw 'Login failed for user reader' }
        }
    }

    It 'returns one result per linked server and keeps going after a failure' {
        $result = @(Test-sqmLinkedServer -SqlInstance SQL01 -OutputPath $script:Out -NoOpen)

        $result.Count | Should -Be 2
        ($result | Where-Object LinkedServer -eq 'GOOD').Status | Should -Be 'OK'
        $bad = $result | Where-Object LinkedServer -eq 'BAD'
        $bad.Status | Should -Be 'Failed'
        $bad.Message | Should -Match 'Login failed'
        $bad.LoginMapping | Should -Be 'Remote login reader'
    }

    It 'applies the name filter and the exclusion' {
        @(Test-sqmLinkedServer -SqlInstance SQL01 -LinkedServer 'G*' -OutputPath $script:Out -NoOpen).LinkedServer | Should -Be 'GOOD'
        @(Test-sqmLinkedServer -SqlInstance SQL01 -ExcludeLinkedServer 'B*' -OutputPath $script:Out -NoOpen).LinkedServer | Should -Be 'GOOD'
    }

    It 'writes an HTML and a CSV report' {
        $null = Test-sqmLinkedServer -SqlInstance SQL01 -OutputPath $script:Out -NoOpen

        @(Get-ChildItem $script:Out -Filter '*.html').Count | Should -BeGreaterThan 0
        @(Get-ChildItem $script:Out -Filter '*.csv').Count | Should -BeGreaterThan 0
    }

    It 'returns an Error result when the instance cannot be read' {
        Mock -ModuleName sqmSQLTool Invoke-DbaQuery { throw 'network path not found' }

        $result = @(Test-sqmLinkedServer -SqlInstance SQL99 -OutputPath $script:Out -NoOpen)

        $result[0].Status | Should -Be 'Error'
        { Test-sqmLinkedServer -SqlInstance SQL99 -OutputPath $script:Out -NoOpen -EnableException } | Should -Throw -ExpectedMessage '*network path*'
    }
}
