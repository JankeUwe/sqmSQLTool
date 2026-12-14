# =============================================================================
# Invoke-sqmServiceBrokerHelpers.ps1
# Service Broker endpoint for Enable-sqmServiceBroker and Invoke-sqmServiceBrokerAlwaysOn.
# The endpoint is owned by the sa account (SID 0x01, sa may be renamed), never by the
# account running the function.
# =============================================================================

function Get-sqmSsbEndpointCreateSql
{
	<# T-SQL that creates SSBEndpoint (port 4022, Windows authentication) owned by sa. #>
	[CmdletBinding()]
	[OutputType([string])]
	param ()

	return @"
DECLARE @sql nvarchar(max) = N'CREATE ENDPOINT [SSBEndpoint] AUTHORIZATION ' + QUOTENAME(SUSER_SNAME(0x01)) + N'
    STATE = STARTED
    AS TCP (LISTENER_PORT = 4022, LISTENER_IP = ALL)
    FOR SERVICE_BROKER (AUTHENTICATION = WINDOWS)';
EXEC (@sql);
"@
}

function Set-sqmEndpointSaOwner
{
	<#
	Moves an existing endpoint to the sa account if someone else owns it. SQL Server drops every
	permission on an endpoint when its owner changes, so GRANT and DENY are saved and applied again
	in the same transaction. Returns the previous owner, or nothing if the owner was already sa.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param (
		[Parameter(Mandatory = $true)]$Server,
		[Parameter(Mandatory = $true)][string]$EndpointName
	)

	$name = $EndpointName -replace "'", "''"
	$sql = @"
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @name sysname = N'$name', @previous sysname, @id int, @sql nvarchar(max), @grants nvarchar(max) = N'';
SELECT @previous = SUSER_NAME(principal_id), @id = endpoint_id FROM sys.endpoints WHERE name = @name AND principal_id <> 1;
IF @previous IS NOT NULL
BEGIN
    BEGIN TRANSACTION;
    SELECT @grants = @grants
        + CASE p.state WHEN 'D' THEN N'DENY ' ELSE N'GRANT ' END + p.permission_name COLLATE DATABASE_DEFAULT
        + N' ON ENDPOINT::' + QUOTENAME(@name) + N' TO ' + QUOTENAME(SUSER_NAME(p.grantee_principal_id))
        + CASE p.state WHEN 'W' THEN N' WITH GRANT OPTION;' ELSE N';' END
    FROM sys.server_permissions p
    WHERE p.class = 105 AND p.major_id = @id AND p.grantee_principal_id <> 1;
    SET @sql = N'ALTER AUTHORIZATION ON ENDPOINT::' + QUOTENAME(@name) + N' TO ' + QUOTENAME(SUSER_SNAME(0x01));
    EXEC (@sql);
    EXEC (@grants);
    COMMIT TRANSACTION;
    SELECT PreviousOwner = @previous;
END
"@

	$rows = @($Server.Query($sql, 'master'))
	if ($rows.Count -gt 0 -and $rows[0].PreviousOwner) { return [string]$rows[0].PreviousOwner }
}
