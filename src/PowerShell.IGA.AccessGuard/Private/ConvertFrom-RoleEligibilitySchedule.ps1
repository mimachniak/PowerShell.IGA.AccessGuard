function ConvertFrom-RoleEligibilitySchedule {
    <#
    .SYNOPSIS
        Converts PIM eligibility schedules for a scope into AccessGuard role assignment objects.
    .DESCRIPTION
        Skips schedules defined below the scope, and inherited ones unless -IncludeInherited is set.
        With -OrphanedOnly, returns only direct schedules whose principal type is Unknown.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]]$Schedules,
        [Parameter(Mandatory)]
        [string]$Scope,
        [switch]$IncludeInherited,
        [switch]$OrphanedOnly
    )

    foreach ($schedule in $Schedules) {
        if ($null -eq $schedule) { continue }
        if (-not $schedule.Scope -or -not $schedule.PrincipalId -or -not $schedule.RoleDefinitionId) {
            throw "Eligibility schedule '$($schedule.Id)' is missing its scope, principal ID, or role definition ID."
        }

        if ($schedule.Scope.StartsWith("$($Scope.TrimEnd('/'))/", [System.StringComparison]::OrdinalIgnoreCase)) { continue }
        $is_inherited = $schedule.Scope -ne $Scope
        $is_orphaned = $schedule.PrincipalType -eq 'Unknown'
        if ($OrphanedOnly) {
            if (-not $is_orphaned -or $is_inherited) { continue }
        }
        elseif ($is_orphaned -or ($is_inherited -and -not $IncludeInherited)) {
            continue
        }

        $role_name = $schedule.RoleDefinitionDisplayName
        if (-not $role_name) {
            $role_id = ($schedule.RoleDefinitionId -split '/')[-1]
            $definition = Get-AzRoleDefinition -Id $role_id -Scope $schedule.Scope -ErrorAction Stop
            if (-not $definition.Name) {
                throw "Unable to resolve role definition '$($schedule.RoleDefinitionId)' for eligibility schedule '$($schedule.Id)'."
            }
            $role_name = $definition.Name
        }

        [PSCustomObject]@{
            Scope              = $schedule.Scope
            Inherited          = $is_inherited
            InheritedFrom      = if ($is_inherited) { $schedule.Scope } else { $null }
            DisplayName        = if ($is_orphaned) { 'Orphaned' } else { $schedule.PrincipalDisplayName }
            SignInName         = if ($is_orphaned) { 'Orphaned' } else { $schedule.PrincipalEmail }
            ObjectId           = $schedule.PrincipalId
            ObjectType         = $schedule.PrincipalType
            RoleDefinitionName = $role_name
            AssignmentType     = 'Eligibility'
        }
    }
}
