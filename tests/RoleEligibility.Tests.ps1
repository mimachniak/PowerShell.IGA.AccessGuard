BeforeAll {
    $moduleRoot = Join-Path $PSScriptRoot '..\src\PowerShell.IGA.AccessGuard'
    Get-ChildItem (Join-Path $moduleRoot 'Private\*.ps1') | ForEach-Object { . $_.FullName }
    . (Join-Path $moduleRoot 'Public\Update-AzRoleAccessGuard.ps1')
    . (Join-Path $moduleRoot 'Public\Export-AzRoleAccessGuard.ps1')
    . (Join-Path $moduleRoot 'Public\Compare-AzRoleAccessGuardExport.ps1')
    . (Join-Path $moduleRoot 'Public\Invoke-AzRoleAccessGuardDrifft.ps1')
    . (Join-Path $moduleRoot 'Public\Clear-AzRoleOrphaned.ps1')

    function Get-AzAccessToken { [CmdletBinding()] param($ResourceTypeName) }
    function Get-AzSubscription { }
    function Get-AzManagementGroup { }
    function Get-AzRoleAssignment { param($Scope, [switch]$AtScope) }
    function Get-AzRoleEligibilitySchedule { param($Scope, $Filter) }
    function Get-AzRoleDefinition { param($Id, $Scope) }
    function New-AzRoleAssignment { param($ObjectId, $Scope, $RoleDefinitionName) }
    function Remove-AzRoleAssignment { param($ObjectId, $Scope, $RoleDefinitionName) }

    $scope = '/subscriptions/sub1'
    $parent = '/providers/Microsoft.Management/managementGroups/parent'
    $schedule = [PSCustomObject]@{
        Id = 'schedule1'; Scope = $scope; PrincipalId = 'principal1'; PrincipalType = 'User'
        PrincipalDisplayName = 'Alice'; PrincipalEmail = 'alice@example.test'
        RoleDefinitionId = '/providers/Microsoft.Authorization/roleDefinitions/role1'
        RoleDefinitionDisplayName = 'Reader'
    }
    $active = [PSCustomObject]@{
        Scope = $scope; ObjectId = 'principal1'; ObjectType = 'User'; DisplayName = 'Alice'
        SignInName = 'alice@example.test'; RoleDefinitionName = 'Reader'
    }
}

Describe 'PIM eligibility reports' {
    BeforeEach {
        Mock Get-AzSubscription { [PSCustomObject]@{ Id = 'sub1'; Name = 'Subscription'; State = 'Enabled' } }
        Mock Get-AzManagementGroup { [PSCustomObject]@{ Id = $parent; DisplayName = 'Parent' } }
        Mock Get-AzRoleAssignment { if ($Scope -eq $scope) { $active } }
        Mock Get-AzRoleEligibilitySchedule {
            if ($Scope -eq $scope) {
                $schedule
                $inherited = $schedule.PSObject.Copy()
                $inherited.Scope = $parent
                $inherited
                $child = $schedule.PSObject.Copy()
                $child.Scope = "$scope/resourceGroups/child"
                $child
            }
        }
    }

    It 'skips the Graph token check with a warning in <Command>' -ForEach @(
        @{ Command = 'Export-AzRoleAccessGuard'; Arguments = @{ OutputPath = 'TestDrive:\skip' } }
        @{ Command = 'Invoke-AzRoleAccessGuardDrifft'; Arguments = @{ ReferenceFile = 'TestDrive:\missing.json' } }
        @{ Command = 'Clear-AzRoleOrphaned'; Arguments = @{} }
    ) {
        Mock Confirm-AzGraphToken { throw 'should not be checked' }
        $null = & $Command @Arguments -SkipGraphTokenCheck -WarningVariable warnings -WarningAction SilentlyContinue
        Should -Invoke Confirm-AzGraphToken -Times 0 -Exactly
        $warnings -join ' ' | Should -Match 'Graph token check skipped'
    }

    It 'adds the light/dark mode switch to snapshot and drift HTML reports' {
        $drift = [ordered]@{ ManagementGroup = [ordered]@{}; Subscription = [ordered]@{} }
        $document = [PSCustomObject]@{ displayName = 'Subscriptions'; resources = @() }
        foreach ($html in (ConvertTo-GroupedHtmlReport -Title 'Test' -Documents $document), (ConvertTo-DriftGroupedHtmlReport -Title 'Test' -DriftResult $drift)) {
            $html | Should -Match 'html\.dark body'
            $html | Should -Match '<body><button type="button" id="theme-toggle">'
        }
    }

    It 'adds the scope filter and marks scope sections in snapshot and drift HTML reports' {
        $report = Get-AzRoleAssignmentReport
        $drift = [ordered]@{ ManagementGroup = [ordered]@{}; Subscription = [ordered]@{} }
        foreach ($html in (ConvertTo-GroupedHtmlReport -Title 'Test' -Documents $report.Documents), (ConvertTo-DriftGroupedHtmlReport -Title 'Test' -DriftResult $drift)) {
            $html | Should -Match 'id="scope-search"'
            $html | Should -Match "<section data-scope-type='ManagementGroup'><h2>"
            $html | Should -Match "<section data-scope-type='Subscription'><h2>"
        }
    }

    It 'collects active and direct eligibility records and excludes inherited and child scopes' {
        $report = Get-AzRoleAssignmentReport -SubscriptionOnly
        $report.Subscriptions['sub1'].Count | Should -Be 2
        $report.Subscriptions['sub1'].AssignmentType | Should -Be @('Active', 'Eligibility')
        Should -Invoke Get-AzRoleEligibilitySchedule -Times 1 -ParameterFilter { $Scope -eq '/subscriptions/sub1' -and $Filter -eq 'atScope()' }
    }

    It 'includes inherited eligibility but not a child scope when requested' {
        $report = Get-AzRoleAssignmentReport -SubscriptionOnly -IncludeInherited
        $eligibility = @($report.Subscriptions['sub1'] | Where-Object AssignmentType -eq 'Eligibility')
        $eligibility.Count | Should -Be 2
        @($eligibility | Where-Object Inherited).Count | Should -Be 1
        $eligibility[1].InheritedFrom | Should -Be $parent
    }

    It 'queries management group eligibility and propagates query errors' {
        Mock Get-AzRoleEligibilitySchedule { throw 'access denied' }
        { Get-AzRoleAssignmentReport -ManagementGroupOnly } | Should -Throw '*access denied*'
        Should -Invoke Get-AzRoleEligibilitySchedule -Times 1 -ParameterFilter { $Scope -eq $parent -and $Filter -eq 'atScope()' }
    }

    It 'includes direct management group eligibility and classifies explicit unknown principals as orphaned' {
        $mgSchedule = $schedule.PSObject.Copy()
        $mgSchedule.Scope = $parent
        $orphan = $mgSchedule.PSObject.Copy()
        $orphan.PrincipalId = 'deleted'
        $orphan.PrincipalType = 'Unknown'
        Mock Get-AzRoleEligibilitySchedule { $mgSchedule; $orphan }
        $report = Get-AzRoleAssignmentReport -ManagementGroupOnly
        $report.ManagementGroups[$parent].Count | Should -Be 1
        $report.ManagementGroups[$parent][0].AssignmentType | Should -Be 'Eligibility'
        $orphanReport = Get-AzRoleAssignmentReport -ManagementGroupOnly -OrphanedOnly
        $orphanReport.ManagementGroups[$parent].Count | Should -Be 1
        $orphanReport.ManagementGroups[$parent][0].ObjectId | Should -Be 'deleted'
    }

    It 'resolves a missing role display name without treating missing principal details as orphaned' {
        Mock Get-AzRoleDefinition { [PSCustomObject]@{ Name = 'Reader' } }
        $item = $schedule.PSObject.Copy()
        $item.RoleDefinitionDisplayName = $null
        $item.PrincipalDisplayName = $null
        $item.PrincipalEmail = $null
        $result = @(ConvertFrom-RoleEligibilitySchedule -Schedules @($item) -Scope $scope)
        $result.Count | Should -Be 1
        $result[0].RoleDefinitionName | Should -Be 'Reader'
        @(ConvertFrom-RoleEligibilitySchedule -Schedules @($item) -Scope $scope -OrphanedOnly).Count | Should -Be 0
    }

    It 'preserves both types in documents, flat reports, HTML and round trips inherited scopes' {
        $report = Get-AzRoleAssignmentReport -SubscriptionOnly -IncludeInherited
        $document = $report.Documents[0]
        $rows = @(New-FlatRoleAssignmentList -Documents @($document))
        $rows.AssignmentType | Should -Be @('Active', 'Eligibility', 'Eligibility')
        $html = ConvertTo-GroupedHtmlReport -Title 'Test' -Documents @($document)
        $html | Should -Match '<th>AssignmentType</th>'
        $html | Should -Match '<td>Eligibility</td>'
        $parsed = ConvertFrom-RoleAssignmentExportDocument -ExportData ($document | ConvertTo-Json -Depth 10 | ConvertFrom-Json)
        $parsed.Subscription.sub1[2].Scope | Should -Be $parent
        $parsed.Subscription.sub1[2].AssignmentType | Should -Be 'Eligibility'
    }

    It 'writes snapshots and compares saved JSON reports with assignment types' {
        $baselinePath = Join-Path $TestDrive 'baseline'
        $currentPath = Join-Path $TestDrive 'current'
        $comparisonPath = Join-Path $TestDrive 'comparison'
        Mock Get-AzRoleEligibilitySchedule { }
        $null = Export-AzRoleAccessGuard -SubscriptionOnly -OutputPath $baselinePath
        Mock Get-AzRoleEligibilitySchedule { $schedule }
        $null = Export-AzRoleAccessGuard -SubscriptionOnly -OutputPath $currentPath
        $null = Export-AzRoleAccessGuard -SubscriptionOnly -OutputFormat Csv -OutputPath $currentPath
        $csv = @(Import-Csv "$currentPath.csv")
        $csv.AssignmentType | Should -Be @('Active', 'Eligibility')
        $null = Compare-AzRoleAccessGuardExport -FullExportFile "$currentPath.json" -ExportFile "$baselinePath.json" -OutputPath $comparisonPath
        $comparison = @(Get-Content "$comparisonPath.json" -Raw | ConvertFrom-Json)
        $comparison[1].resources[0].properties.AssignmentType | Should -Be 'Eligibility'
        $null = Compare-AzRoleAccessGuardExport -FullExportFile "$currentPath.json" -ExportFile "$baselinePath.json" -OutputFormat Html -OutputPath $comparisonPath
        "$comparisonPath.html" | Should -FileContentMatch 'sub1 \(Subscription\)'
    }

    It 'compares eligibility separately and treats old entries as active' {
        $eligible = @(ConvertFrom-RoleEligibilitySchedule -Schedules @($schedule) -Scope $scope)[0]
        $diff = @(Compare-AzRoleAssignmentSet -ReferenceAssignments @($active) -CurrentAssignments @($active, $eligible))
        $diff.Count | Should -Be 1
        $diff[0].Assignment.AssignmentType | Should -Be 'Eligibility'
        $diff[0].SuggestedAction | Should -Match 'manually'
        @(Compare-AzRoleAssignmentSet -ReferenceAssignments @($active) -CurrentAssignments @($eligible)).Count | Should -Be 2
    }

    It 'includes assignment type in drift outputs' {
        $eligible = @(ConvertFrom-RoleEligibilitySchedule -Schedules @($schedule) -Scope $scope)[0]
        $diff = @(Compare-AzRoleAssignmentSet -ReferenceAssignments @() -CurrentAssignments @($eligible))
        $drift = [ordered]@{ ManagementGroup = [ordered]@{}; Subscription = [ordered]@{ sub1 = $diff } }
        $documents = @(ConvertTo-RoleAssignmentDriftDocuments -DriftResult $drift)
        $documents[1].resources[0].properties.AssignmentType | Should -Be 'Eligibility'
        @(New-FlatDriftResultList -DriftResult $drift)[0].AssignmentType | Should -Be 'Eligibility'
        (ConvertTo-DriftGroupedHtmlReport -Title 'Test' -DriftResult $drift) | Should -Match '<td>Eligibility</td>'
        $xml = [xml](ConvertTo-DriftJUnitXml -ScopeResults @([PSCustomObject]@{ Section = 'Subscription'; ScopeId = 'sub1'; Diff = $diff }))
        $xml.testsuites.testsuite.testcase.failure.message | Should -Match 'AssignmentType: Eligibility'
    }

    It 'never emits or remediates eligibility as an active assignment' {
        $eligible = @(ConvertFrom-RoleEligibilitySchedule -Schedules @($schedule) -Scope $scope)[0]
        $bicep = ConvertTo-RoleAssignmentBicep -SubscriptionData ([ordered]@{ sub1 = @($active, $eligible) }) -WarningVariable warnings -WarningAction SilentlyContinue
        ([regex]::Matches($bicep, 'module mod_role_assignment')).Count | Should -Be 1
        $warnings.Count | Should -BeGreaterThan 0

        $diff = @(Compare-AzRoleAssignmentSet -ReferenceAssignments @($eligible) -CurrentAssignments @())
        $drift = [ordered]@{ ManagementGroup = [ordered]@{}; Subscription = [ordered]@{ sub1 = $diff } }
        $file = Join-Path $TestDrive 'drift.json'
        @(ConvertTo-RoleAssignmentDriftDocuments -DriftResult $drift) | ConvertTo-Json -Depth 10 | Set-Content $file
        Mock New-AzRoleAssignment { throw 'should not execute' }
        Mock Remove-AzRoleAssignment { throw 'should not execute' }
        $result = @(Update-AzRoleAccessGuard -DriftFile $file -Force -WarningAction SilentlyContinue)
        $result.Count | Should -Be 0
        Should -Invoke New-AzRoleAssignment -Times 0
        Should -Invoke Remove-AzRoleAssignment -Times 0
    }

    It 'still remediates legacy active drift entries without assignment type' {
        $legacy = [PSCustomObject]@{ ManagementGroup = [PSCustomObject]@{}; Subscription = [PSCustomObject]@{
            sub1 = @([PSCustomObject]@{ Status = 'Removed'; Assignment = $active })
        } }
        $file = Join-Path $TestDrive 'legacy.json'
        $legacy | ConvertTo-Json -Depth 10 | Set-Content $file
        Mock New-AzRoleAssignment { }
        $result = @(Update-AzRoleAccessGuard -DriftFile $file -Force)
        $result.Count | Should -Be 1
        Should -Invoke New-AzRoleAssignment -Times 1
    }
}
