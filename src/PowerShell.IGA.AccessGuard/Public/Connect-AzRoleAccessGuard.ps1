function Connect-AzRoleAccessGuard {
    <#
    .SYNOPSIS
        Checks Microsoft Graph token acquisition for the current Az context, or signs in interactively.
    .DESCRIPTION
        By default, uses the existing Azure PowerShell session without calling Connect-AzAccount.
        Use -Interactive for local sign-in. No access token is returned.
    .PARAMETER Interactive
        Sign in with Connect-AzAccount for the current process before checking the token.
    .EXAMPLE
        Connect-AzRoleAccessGuard -Interactive

        Signs in locally and checks Microsoft Graph token acquisition.
    .EXAMPLE
        Connect-AzRoleAccessGuard

        Reuses the existing Az session, for example a pipeline service connection.
    #>
    [CmdletBinding()]
    param(
        [switch]$Interactive
    )

    if ($Interactive) {
        $null = Connect-AzAccount -AuthScope MicrosoftGraphEndpointResourceId -Scope Process -ErrorAction Stop
    }

    $context = Get-AzContext -ErrorAction Stop
    if (-not $context.Account -or -not $context.Tenant.Id) {
        throw 'No authenticated Az context. Use -Interactive locally, or authenticate Azure PowerShell with the pipeline service connection first.'
    }

    $null = Get-AzAccessToken -ResourceTypeName MSGraph -TenantId $context.Tenant.Id -ErrorAction Stop
}
