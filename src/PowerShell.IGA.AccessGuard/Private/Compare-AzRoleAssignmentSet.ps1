function Compare-AzRoleAssignmentSet {
    <#
    .SYNOPSIS
        Compares assignments by scope, principal, role and assignment type.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]]$ReferenceAssignments = @(),

        [AllowEmptyCollection()]
        [object[]]$CurrentAssignments = @()
    )

    $getKey = {
        param($assignment)
        $type = if ($assignment.AssignmentType) { $assignment.AssignmentType } else { 'Active' }
        "$($assignment.Scope)|$($assignment.ObjectId)|$($assignment.RoleDefinitionName)|$type"
    }

    $referenceByKey = [ordered]@{}
    foreach ($assignment in $ReferenceAssignments) {
        $referenceByKey[(& $getKey $assignment)] = $assignment
    }

    $currentByKey = [ordered]@{}
    foreach ($assignment in $CurrentAssignments) {
        $currentByKey[(& $getKey $assignment)] = $assignment
    }

    $diff = @()

    foreach ($key in $currentByKey.Keys) {
        if (-not $referenceByKey.Contains($key)) {
            $assignment = $currentByKey[$key]
            $diff += [PSCustomObject]@{
                Status          = 'Added'
                SuggestedAction = if ($assignment.AssignmentType -eq 'Eligibility') { 'Remove eligibility schedule manually' } else { 'Remove role assignment' }
                Assignment      = $assignment
            }
        }
    }

    foreach ($key in $referenceByKey.Keys) {
        if (-not $currentByKey.Contains($key)) {
            $referenceAssignment = $referenceByKey[$key]
            $desiredState = if ($referenceAssignment.Ensure) { [string]$referenceAssignment.Ensure } else { 'Present' }
            if ($desiredState -ne 'Present') { continue }

            $diff += [PSCustomObject]@{
                Status          = 'Removed'
                SuggestedAction = if ($referenceAssignment.AssignmentType -eq 'Eligibility') { 'Add eligibility schedule manually' } else { 'Add role assignment' }
                Assignment      = $referenceAssignment
            }
        }
    }

    return $diff
}
