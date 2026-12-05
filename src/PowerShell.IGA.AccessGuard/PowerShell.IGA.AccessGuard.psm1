# PowerShell.IGA.AccessGuard.psm1
# PowerShell module for exporting and governing Azure RBAC role assignments
# Author: Michal Machniak
# Version: 1.0.0

# Ensure module imports functions dynamically
$PublicFunctions = Get-ChildItem -Path $PSScriptRoot\Public\*.ps1 -ErrorAction Stop
$PrivateFunctions = Get-ChildItem -Path $PSScriptRoot\Private\*.ps1 -ErrorAction Stop

foreach ($Function in @($PublicFunctions)) {
    try {
        . $Function.FullName
    }
    catch {
        Write-Error "Failed to import function from $($Function.FullName): $_"
    }
}

foreach ($Function in @($PrivateFunctions)) {
    try {
        . $Function.FullName
    }
    catch {
        Write-Error "Failed to import function from $($Function.FullName): $_"
    }
}

# Export only public functions
if ($PublicFunctions) {
    Export-ModuleMember -Function $($PublicFunctions.BaseName)
}
