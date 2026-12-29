# PowerShell.IGA.AccessGuard

An Identity Governance and Administration (IGA) PowerShell module for exporting, monitoring, detecting drift, and reconciling Azure Role-Based Access Control (RBAC) role assignments across Subscriptions and Management Groups.

![PowerShell Gallery](https://img.shields.io/powershellgallery/v/PowerShell.IGA.AccessGuard.svg)
![Downloads](https://img.shields.io/powershellgallery/dt/PowerShell.IGA.AccessGuard)
![License](https://img.shields.io/badge/license-MIT-blue.svg)
![Platform](https://img.shields.io/badge/platform-PowerShell%207%2B-lightgrey)



## Table of Contents

- [Key Features](#-key-features)
- [Prerequisites & Requirements](#-prerequisites--requirements)
- [Installation](#installation)
- [CI and PowerShell Gallery releases](#ci-and-powershell-gallery-releases)
- [Connect to Azure and Microsoft Graph](#connect-to-azure-and-microsoft-graph)
- [Microsoft Graph permissions for automation](#microsoft-graph-permissions-for-automation)
- [Exported Functions](#-exported-functions)
- [Export-AzRoleAccessGuard](#1-export-azroleaccessguard)
- [Invoke-AzRoleAccessGuardDrifft](#2-invoke-azroleaccessguarddrifft)
- [Publish JUnit results in Azure DevOps](#publish-junit-results-in-azure-devops)
- [Compare-AzRoleAccessGuardExport](#3-compare-azroleaccessguardexport)
- [Update-AzRoleAccessGuard](#4-update-azroleaccessguard)
- [Clear-AzRoleOrphaned](#5-clear-azroleorphaned)
- [Governance Workflow Example](#-governance-workflow-example)
- [Changelog](CHANGELOG.md)

## 🚀 Key Features

- **Snapshot Export**: Export active Azure RBAC assignments and PIM eligibility schedules across Management Groups and Subscriptions into JSON, HTML, or CSV; export active assignments as deployable AVM-based Bicep.
- **Light and Dark HTML Reports**: Snapshot, drift, comparison, and orphaned assignment HTML reports include a button to switch between light and dark mode. The browser remembers the choice where local storage is available.
- **HTML Report Filter**: HTML reports can be filtered to Management Groups or Subscriptions only, and searched by subscription or management group name or ID.
- **Drift Detection**: Compare current Azure access against a reference baseline snapshot and produce detailed drift reports in Terminal, JSON, HTML, CSV, or JUnit XML (ideal for CI/CD pipelines).
- **Automated Remediation**: Reconcile detected access drift by granting missing role assignments or revoking unauthorized access.
- **Orphaned Access Cleanup**: Identify and clean up orphaned role assignments where security principals no longer exist in Microsoft Entra ID.

---

## 📋 Prerequisites & Requirements

- **PowerShell**: 5.1 (Desktop) or PowerShell 7+ (Core)
- **Required Modules**:
  - `Az.Accounts`
  - `Az.Resources`, with `Get-AzRoleEligibilitySchedule` available.
- The caller needs permission to read role assignments and eligibility schedules at the requested scopes.
- For automation, the service principal or managed identity also needs the Microsoft Graph `Directory.Read.All` application permission. See [Microsoft Graph permissions for automation](#microsoft-graph-permissions-for-automation).

## Installation

Install [PowerShell.IGA.AccessGuard from the PowerShell Gallery](https://www.powershellgallery.com/packages/PowerShell.IGA.AccessGuard)
for the current user, including its required modules:

```powershell
Install-Module -Name PowerShell.IGA.AccessGuard -Repository PSGallery -Scope CurrentUser
Import-Module -Name PowerShell.IGA.AccessGuard
```

## CI and PowerShell Gallery releases

Pull requests targeting `main` validate the module manifest, import the module, and run the
Pester suite. They do not publish. To make the test job a merge requirement, select it in the
branch protection rule for `main`.

To publish, create a GitHub Actions environment named `powershell-gallery` and add an
**environment secret** named `PSGALLERY_API_KEY` containing a Gallery API key scoped to
publish this module. Do not use a plain repository variable. Update the module manifest to an
unpublished version, merge it, and publish a GitHub release from that commit with a matching
tag (for example, `v1.0.1` for version `1.0.1`). The workflow tests the tagged commit again
before publishing. Only the publish step receives the key as an environment variable.

## Connect to Azure and Microsoft Graph

`Export-AzRoleAccessGuard`, `Invoke-AzRoleAccessGuardDrifft`, and `Clear-AzRoleOrphaned`
check that a Microsoft Graph token can be acquired before reading role assignments. If it
cannot, they sign in again with `Connect-AzAccount -AuthScope MicrosoftGraphEndpointResourceId`,
keeping the tenant and Azure cloud of the current Az context, and stop if a token is still
unavailable. Importing the module does not sign in.

If a token cannot be acquired even after signing in, add `-SkipGraphTokenCheck` to run without
the check. The command then warns, because principals that cannot be resolved may be treated as
orphaned: exports and drift reports can omit them, and `Clear-AzRoleOrphaned` can list valid
assignments. Review that list before using `-Remove`.

For local use, you can sign in beforehand with
`Connect-AzAccount -AuthScope MicrosoftGraphEndpointResourceId`, adding `-Tenant` to select a
specific tenant. In pipelines, authenticate before running AccessGuard, because the reconnect
requires an interactive sign-in.

For automation, configure **workload identity federation** and let the platform perform the sign-in.
Grant the identity Azure RBAC access at the scopes it must report on, and the Microsoft Graph
[`Directory.Read.All` application permission](#microsoft-graph-permissions-for-automation).
Obtaining a Graph token does not grant those permissions. Verify directory visibility before
using orphan cleanup: missing principal details can also reflect insufficient directory access.

**GitHub Actions:** configure a federated credential for the repository/branch or environment.
The following steps assume the AccessGuard module is already installed on the runner.

```yaml
permissions:
  contents: read
  id-token: write
jobs:
  report:
    runs-on: ubuntu-latest
    steps:
      - uses: azure/login@v2
        with:
          client-id: ${{ vars.AZURE_CLIENT_ID }}
          tenant-id: ${{ vars.AZURE_TENANT_ID }}
          subscription-id: ${{ vars.AZURE_SUBSCRIPTION_ID }}
          enable-AzPSSession: true
      - uses: azure/powershell@v2
        with:
          azPSVersion: latest
          inlineScript: |
            Import-Module PowerShell.IGA.AccessGuard -ErrorAction Stop
            Export-AzRoleAccessGuard -OutputPath ./baseline
```

**Azure DevOps:** authorize the pipeline to use an Azure Resource Manager service connection
(prefer workload identity federation). Run AccessGuard **inside** the authenticated
`AzurePowerShell@5` task, not in a subsequent plain `pwsh` task. Install the module on the agent first.

```yaml
steps:
- task: AzurePowerShell@5
  inputs:
    azureSubscription: 'your-arm-service-connection'
    ScriptType: InlineScript
    Inline: |
      Import-Module PowerShell.IGA.AccessGuard -ErrorAction Stop
      Export-AzRoleAccessGuard -OutputPath ./baseline
    azurePowerShellVersion: LatestVersion
    pwsh: true
```

### Microsoft Graph permissions for automation

A service principal (including the one behind an Azure DevOps service connection or GitHub
federated credential) or a managed identity needs this permission to resolve the principals in
role assignments:

| API | Permission | Type | Description | Admin consent required |
| --- | --- | --- | --- | --- |
| Microsoft Graph | `Directory.Read.All` | Application | Read directory data | Yes |

**Service principal:** in the Microsoft Entra admin center, open **App registrations**, select the
application, and open **API permissions**. Select **Add a permission** > **Microsoft Graph** >
**Application permissions**, add `Directory.Read.All`, then select **Grant admin consent**. The
permission status must show as granted:

![Microsoft Graph Directory.Read.All application permission with admin consent granted](image/entra-permisions-for-ado-connection.png)

**Managed identity:** the portal has no **API permissions** page for managed identities, so assign
the permission with the `Microsoft.Graph.Applications` PowerShell module. Sign in with an account
that can grant Microsoft Graph application permissions, such as a Privileged Role Administrator.

```powershell
Connect-MgGraph -Scopes 'Application.Read.All', 'AppRoleAssignment.ReadWrite.All'

$identityId = '<managed-identity-object-id>'
$graph = Get-MgServicePrincipal -Filter "appId eq '00000003-0000-0000-c000-000000000000'"
$role = $graph.AppRoles | Where-Object { $_.Value -eq 'Directory.Read.All' -and $_.AllowedMemberTypes -contains 'Application' }

New-MgServicePrincipalAppRoleAssignment -ServicePrincipalId $identityId -PrincipalId $identityId -ResourceId $graph.Id -AppRoleId $role.Id
```

---

## 🛠️ Exported Functions

### 1. `Export-AzRoleAccessGuard`
Exports a snapshot of active Azure RBAC role assignments and PIM eligibility schedules across Subscriptions and Management Groups. JSON, HTML, and CSV include an `AssignmentType` field (`Active` or `Eligibility`). A temporarily activated PIM role can appear as an active assignment as well as an eligibility schedule. Bicep output uses the AVM role-assignment modules and omits eligibility schedules with a warning, orphaned principals, and assignments with missing or unknown role names.

Eligibility schedules use Azure's expanded principal and role details when available. If the role name is missing, the module resolves it with `Get-AzRoleDefinition`; missing principal display details alone do not identify an orphan. Inherited assignments are included only with `-IncludeInherited`.

#### Syntax
```powershell
Export-AzRoleAccessGuard
    [-OutputFormat <String>]
    [-OutputPath <String>]
    [-SubscriptionOnly]
    [-ManagementGroupOnly]
    [-IncludeInherited]
    [-SkipGraphTokenCheck]
```

#### Parameters
- `-OutputFormat`: Format of the output snapshot (`Json`, `Html`, `Csv`, `Bicep`). Default is `Json`.
- `-OutputPath`: Destination file path without file extension. Default is `output` in the module folder.
- `-SubscriptionOnly`: Export role assignments for Subscriptions only.
- `-ManagementGroupOnly`: Export role assignments for Management Groups only.
- `-IncludeInherited`: Include role assignments inherited from parent scopes.
- `-SkipGraphTokenCheck`: Run without the [Microsoft Graph token check](#connect-to-azure-and-microsoft-graph).

#### Examples
```powershell
# Export all Subscriptions and Management Groups baseline to JSON
Export-AzRoleAccessGuard -OutputFormat Json -OutputPath "C:\baselines\azure-rbac-baseline"

# Export Subscriptions only into an HTML report
Export-AzRoleAccessGuard -OutputFormat Html -SubscriptionOnly -OutputPath "C:\reports\sub-rbac"

# Export Management Group and Subscription assignments as an AVM-based Bicep deployment
Export-AzRoleAccessGuard -OutputFormat Bicep -OutputPath "C:\baselines\azure-rbac"
```

The generated Bicep template targets the tenant scope and can be deployed with
`az deployment tenant create --location <location> --template-file C:\baselines\azure-rbac.bicep`.
It references the AVM [management-group scope module](https://github.com/Azure/bicep-registry-modules/tree/main/avm/res/authorization/role-assignment/mg-scope)
and [subscription scope module](https://github.com/Azure/bicep-registry-modules/tree/main/avm/res/authorization/role-assignment/sub-scope),
using versions `0.1.2` and `0.1.1`, respectively. Inherited assignments are emitted once at their
source scope. The template includes Bicep metadata for the generating tool and UTC export time,
separate `// MARK:` sections for management-group and subscription assignments, and one AVM module
per deployable assignment. Orphaned principals and assignments with missing or unknown role names
are omitted; AVM telemetry is disabled in generated modules.

Example output (IDs and timestamp are illustrative):

```bicep
targetScope = 'tenant'

metadata generatedBy = 'PowerShell.IGA.AccessGuard'
metadata exportedAtUtc = '2026-10-02T20:10:14Z'

// MARK: Management Group Role Assignments

module mod_role_assignment_mg_reader_aaaaaaaa_aaaa_aaaa_aaaa_aaaaaaaaaaaa 'br/public:avm/res/authorization/role-assignment/mg-scope:0.1.2' = {
    scope: managementGroup('Platform')
    params: {
        principalId: 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
        roleDefinitionIdOrName: 'Reader'
        managementGroupId: 'Platform'
        principalType: 'Group'
        enableTelemetry: false
    }
}

// MARK: Subscription Role Assignments

module mod_role_assignment_sub_contributor_bbbbbbbb_bbbb_bbbb_bbbb_bbbbbbbbbbbb 'br/public:avm/res/authorization/role-assignment/sub-scope:0.1.1' = {
    scope: subscription('cccccccc-cccc-cccc-cccc-cccccccccccc')
    params: {
        principalId: 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
        roleDefinitionIdOrName: 'Contributor'
        principalType: 'ServicePrincipal'
        enableTelemetry: false
    }
}
```

---

### 2. `Invoke-AzRoleAccessGuardDrifft`
Compares current live Azure RBAC role assignments against a reference baseline file to identify permission drift (added, removed, or modified assignments).

Active and eligibility entries are compared separately, even for the same principal, role, and scope. Older baselines without `AssignmentType` are treated as active-only, so existing eligibility schedules appear as added drift. JSON, HTML, CSV, Terminal, and JUnit reports identify the assignment type.

#### Syntax
```powershell
Invoke-AzRoleAccessGuardDrifft
    [-ReferenceFile] <String>
    [[-OutputPath] <String>]
    [[-OutputFormat] <String>]
    [-SkipGraphTokenCheck]
```

#### Parameters
- `-ReferenceFile`: Path to the baseline snapshot file (JSON) generated by `Export-AzRoleAccessGuard`.
- `-OutputPath`: Destination file path for saving the drift report without extension. Default is `output_diff` in the module folder.
- `-OutputFormat`: Drift report output format (`Terminal`, `Json`, `Html`, `Csv`, `JUnit`, `Bicep`). Default is `Json`.
- `-SkipGraphTokenCheck`: Run without the [Microsoft Graph token check](#connect-to-azure-and-microsoft-graph).

#### Examples
```powershell
# Display drift report directly in the terminal table view
Invoke-AzRoleAccessGuardDrifft -ReferenceFile "C:\baselines\azure-rbac-baseline.json" -OutputFormat Terminal

# Output JUnit XML report for Azure DevOps or GitHub Actions CI/CD pipelines
Invoke-AzRoleAccessGuardDrifft -ReferenceFile "C:\baselines\azure-rbac-baseline.json" -OutputFormat JUnit -OutputPath "./drift-results"

# Export AVM Bicep modules for baseline assignments missing from Azure
Invoke-AzRoleAccessGuardDrifft -ReferenceFile "C:\baselines\azure-rbac-baseline.json" -OutputFormat Bicep -OutputPath "./drift-to-add"
```

Bicep drift output uses the same AVM management-group (`0.1.2`) and subscription (`0.1.1`)
modules as the full export. It includes missing baseline assignments to add. Assignments present in
Azure but absent from the baseline require removal; because these AVM modules only create role
assignments, those changes are excluded and reported as a warning. Eligibility schedules are also
excluded with a warning; the generated template must not convert eligible access into active access.

#### Publish JUnit results in Azure DevOps

On an Azure-authenticated agent with the module installed, generate the JUnit report and publish it
with `PublishTestResults@2`:

```yaml
trigger:
- main

pool:
    vmImage: ubuntu-latest

steps:
- pwsh: |
        $driftParams = @{
            ReferenceFile = "$(Build.SourcesDirectory)/baseline.json"
            OutputFormat = 'JUnit'
            OutputPath = "$(Build.SourcesDirectory)/output_diff"
        }
        Invoke-AzRoleAccessGuardDrifft @driftParams
    displayName: Generate JUnit drift results

- task: PublishTestResults@2
    condition: succeededOrFailed()
    inputs:
        testResultsFormat: JUnit
        testResultsFiles: output_diff.xml
        searchFolder: '$(Build.SourcesDirectory)'
        failTaskOnFailedTests: false
```

The published drift findings appear in the Azure DevOps Tests view:

![Azure DevOps published JUnit drift test results](image/ado-drifft-test-report-v1.png)

---

### 3. `Compare-AzRoleAccessGuardExport`
Compares two previously exported role assignment JSON files, for example a full export (`-IncludeInherited`) against a baseline export, without querying Azure. The HTML report shows scope names when the export files include `ScopeName`; files from earlier versions show IDs only.

#### Syntax
```powershell
Compare-AzRoleAccessGuardExport
    [-FullExportFile] <String>
    [-ExportFile] <String>
    [[-OutputPath] <String>]
    [[-OutputFormat] <String>]
```

#### Parameters
- `-FullExportFile`: Path to the full export file (JSON) treated as the current/actual state.
- `-ExportFile`: Path to the baseline export file (JSON) treated as the reference/desired state.
- `-OutputPath`: Destination file path for saving the comparison report without extension. Default is `output_export_diff` in the module folder.
- `-OutputFormat`: Comparison report output format (`Terminal`, `Json`, `Html`, `Csv`, `JUnit`). Default is `Json`.

#### Examples
```powershell
# Compare a full export against the baseline export and print results to the terminal
Compare-AzRoleAccessGuardExport -FullExportFile "C:\exports\full-export.json" -ExportFile "C:\baselines\azure-rbac-baseline.json" -OutputFormat Terminal

# Write an HTML comparison report
Compare-AzRoleAccessGuardExport -FullExportFile "C:\exports\full-export.json" -ExportFile "C:\baselines\azure-rbac-baseline.json" -OutputFormat Html -OutputPath "./export-comparison"
```

---

### 4. `Update-AzRoleAccessGuard`
Reconciles Azure RBAC assignments by applying corrections specified in a drift report file (`output_diff.json`). Adds missing role assignments and revokes unauthorized ones.

Only active assignments are remediated. Eligibility drift is reported but skipped with a warning and must be managed separately through PIM.

#### Syntax
```powershell
Update-AzRoleAccessGuard
    [[-DriftFile] <String>]
    [-Force]
    [-WhatIf]
    [-Confirm]
```

#### Parameters
- `-DriftFile`: Path to the drift report JSON file produced by `Invoke-AzRoleAccessGuardDrifft`. Default is `output_diff.json` in the module folder.
- `-Force`: Suppresses interactive confirmation prompts for unattended pipelines.
- `-WhatIf`: Previews changes that would be executed without modifying Azure resources.
- `-Confirm`: Prompts for explicit confirmation before performing actions.

#### Examples
```powershell
# Preview reconciliation actions without making actual changes
Update-AzRoleAccessGuard -DriftFile "./output_diff.json" -WhatIf

# Enforce desired state non-interactively
Update-AzRoleAccessGuard -DriftFile "./output_diff.json" -Force
```

---

### 5. `Clear-AzRoleOrphaned`
Identifies and optionally removes orphaned role assignments in Azure (assignments pointing to deleted or missing Entra ID principals).

Eligibility schedules are included only when Azure identifies the principal type as `Unknown`; missing expanded principal details alone are not proof that a principal is deleted. Eligibility schedules are reported but not removed by `-Remove`, which warns and skips them.

#### Syntax
```powershell
Clear-AzRoleOrphaned
    [-Remove]
    [-GenerateReport]
    [-OutputFormat <String>]
    [-OutputPath <String>]
    [-SkipGraphTokenCheck]
    [-WhatIf]
    [-Confirm]
```

#### Parameters
- `-Remove`: Enables removal of identified orphaned role assignments. When omitted, runs in report-only dry-run mode.
- `-GenerateReport`: Exports the orphaned role assignments report file.
- `-OutputFormat`: Format for the report (`Json`, `Html`, `Csv`, `JUnit`). Default is `Json`.
- `-OutputPath`: Base output file path without extension. Default is `.\output_unknow`.
- `-SkipGraphTokenCheck`: Run without the [Microsoft Graph token check](#connect-to-azure-and-microsoft-graph). Valid assignments can then appear orphaned, so review the report before using `-Remove`.

#### Examples
```powershell
# Generate an HTML report of orphaned role assignments without removing them
Clear-AzRoleOrphaned -GenerateReport -OutputFormat Html -OutputPath "./orphaned_report"

# Remove all orphaned role assignments interactively
Clear-AzRoleOrphaned -Remove
```

---

## 🔄 Governance Workflow Example

```mermaid
flowchart TD
    subgraph Step1["1. Export Baseline"]
        A[Live Azure Environment] -->|Export-AzRoleAccessGuard| B[(baseline.json)]
    end

    subgraph Step2["2. Detect Drift"]
        B -->|Reference Baseline| C[Invoke-AzRoleAccessGuardDrifft]
        A -->|Current Live State| C
        C -->|Detect Differences| D[(output_diff.json)]
    end

    subgraph Step3["3. Reconcile to Baseline"]
        D -->|Dry Run Preview| E[Update-AzRoleAccessGuard -WhatIf]
        D -->|Enforce Compliance| F[Update-AzRoleAccessGuard -Force]
        F -->|Remediate Access Drift| A
    end
```

1. **Export Baseline**:
   ```powershell
   Export-AzRoleAccessGuard -OutputFormat Json -OutputPath "./baseline"
   ```
2. **Detect Drift**:
   ```powershell
   Invoke-AzRoleAccessGuardDrifft -ReferenceFile "./baseline.json" -OutputFormat Json -OutputPath "./output_diff"
   ```
3. **Reconcile to Baseline**:
   ```powershell
   Update-AzRoleAccessGuard -DriftFile "./output_diff.json" -WhatIf
   Update-AzRoleAccessGuard -DriftFile "./output_diff.json" -Force
   ```
4. **Clean Up Orphaned Assignments**:
   ```powershell
   Clear-AzRoleOrphaned -Remove -GenerateReport -OutputFormat Html
   ```

