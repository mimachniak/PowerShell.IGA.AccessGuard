BeforeAll {
    . (Join-Path $PSScriptRoot '..\src\PowerShell.IGA.AccessGuard\Public\Connect-AzRoleAccessGuard.ps1')
    function Connect-AzAccount { param($AuthScope, $Scope) }
    function Get-AzContext { }
    function Get-AzAccessToken { param($ResourceTypeName, $TenantId) }
}

Describe 'AccessGuard authentication' {
    BeforeEach {
        Mock Connect-AzAccount { 'login result' }
        Mock Get-AzContext { @{ Account = 'pipeline'; Tenant = @{ Id = 'selected-tenant' } } }
        Mock Get-AzAccessToken { @{ Token = 'mock token' } }
    }

    It 'uses the selected tenant without reconnecting or exposing a token' {
        @(Connect-AzRoleAccessGuard).Count | Should -Be 0
        Should -Invoke Connect-AzAccount -Times 0 -Exactly
        Should -Invoke Get-AzAccessToken -Times 1 -Exactly -ParameterFilter {
            $ResourceTypeName -eq 'MSGraph' -and $TenantId -eq 'selected-tenant'
        }
    }

    It 'requests Graph-scoped interactive login only when selected' {
        @(Connect-AzRoleAccessGuard -Interactive).Count | Should -Be 0
        Should -Invoke Connect-AzAccount -Times 1 -Exactly -ParameterFilter {
            $AuthScope -eq 'MicrosoftGraphEndpointResourceId' -and $Scope -eq 'Process'
        }
    }

    It 'fails without an authenticated pipeline context instead of prompting' {
        Mock Get-AzContext { }
        { Connect-AzRoleAccessGuard } | Should -Throw '*No authenticated Az context*'
        Should -Invoke Connect-AzAccount -Times 0 -Exactly
        Should -Invoke Get-AzAccessToken -Times 0 -Exactly
    }

    It 'propagates Graph token failures without falling back to interactive login' {
        Mock Get-AzAccessToken { throw 'Token acquisition failed' }
        { Connect-AzRoleAccessGuard } | Should -Throw '*Token acquisition failed*'
        Should -Invoke Connect-AzAccount -Times 0 -Exactly
    }
}
