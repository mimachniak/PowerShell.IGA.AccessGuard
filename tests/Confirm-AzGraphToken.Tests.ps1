BeforeAll {
    . (Join-Path $PSScriptRoot '..\src\PowerShell.IGA.AccessGuard\Private\Confirm-AzGraphToken.ps1')
    function Connect-AzAccount { [CmdletBinding()] param($AuthScope, $Tenant, $Environment) }
    function Get-AzContext { }
    function Get-AzAccessToken { [CmdletBinding()] param($ResourceTypeName) }
}

Describe 'Confirm-AzGraphToken' {
    BeforeEach {
        $script:connected = $false
        Mock Connect-AzAccount { $script:connected = $true; 'login result' }
        Mock Get-AzContext { @{ Tenant = @{ Id = 'selected-tenant' }; Environment = @{ Name = 'AzureCloud' } } }
        Mock Get-AzAccessToken { if (-not $script:connected) { throw 'no token' } }
    }

    It 'does not reconnect when a Graph token is available, and returns no output' {
        $script:connected = $true
        @(Confirm-AzGraphToken).Count | Should -Be 0
        Should -Invoke Connect-AzAccount -Times 0 -Exactly
        Should -Invoke Get-AzAccessToken -Times 1 -Exactly -ParameterFilter { $ResourceTypeName -eq 'MSGraph' }
    }

    It 'reconnects to the current tenant and cloud when the token cannot be acquired' {
        @(Confirm-AzGraphToken -WarningAction SilentlyContinue).Count | Should -Be 0
        Should -Invoke Connect-AzAccount -Times 1 -Exactly -ParameterFilter {
            $AuthScope -eq 'MicrosoftGraphEndpointResourceId' -and $Tenant -eq 'selected-tenant' -and $Environment -eq 'AzureCloud'
        }
        Should -Invoke Get-AzAccessToken -Times 2 -Exactly
    }

    It 'reconnects without a tenant when there is no Az context' {
        Mock Get-AzContext { }
        Confirm-AzGraphToken -WarningAction SilentlyContinue
        Should -Invoke Connect-AzAccount -Times 1 -Exactly -ParameterFilter { -not $Tenant -and -not $Environment }
    }

    It 'throws when the token is still unavailable after reconnecting' {
        Mock Get-AzAccessToken { throw 'Token acquisition failed' }
        { Confirm-AzGraphToken -WarningAction SilentlyContinue } | Should -Throw '*Token acquisition failed*-SkipGraphTokenCheck*'
        Should -Invoke Connect-AzAccount -Times 1 -Exactly
    }
}
