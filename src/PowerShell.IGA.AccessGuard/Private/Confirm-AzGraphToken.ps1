function Confirm-AzGraphToken {
    <#
    .SYNOPSIS
        Ensures a Microsoft Graph token can be acquired, reconnecting to Azure if it cannot.
    #>
    [CmdletBinding()]
    param()

    # Write-Host keeps these messages out of the data returned by the calling function
    Write-host "[Prerequisite] Getting Graph token..." -ForegroundColor Cyan

    try {
        $null = Get-AzAccessToken -ResourceTypeName MSGraph -ErrorAction Stop
    }
    catch {
        Write-Warning "Unable to get a Graph token: $($_.Exception.Message) Reconnecting to Azure..."

        $connect_params = @{ AuthScope = 'MicrosoftGraphEndpointResourceId' }
        $context = Get-AzContext
        if ($context.Tenant.Id) { $connect_params.Tenant = $context.Tenant.Id }
        if ($context.Environment.Name) { $connect_params.Environment = $context.Environment.Name }

        try {
            $null = Connect-AzAccount @connect_params -ErrorAction Stop
            $null = Get-AzAccessToken -ResourceTypeName MSGraph -ErrorAction Stop
        }
        catch {
            throw "Unable to get a Graph token after reconnecting: $($_.Exception.Message) Use -SkipGraphTokenCheck to run without this check."
        }
    }

    Write-host "[Success] Graph token check OK" -ForegroundColor Green
}
