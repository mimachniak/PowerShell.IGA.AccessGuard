<!-- markdownlint-disable MD024 -->
# Changelog

## [1.0.1] - Unreleased

### Added

- Microsoft Graph token check before export, drift detection and orphaned assignment reports, reconnecting with `Connect-AzAccount -AuthScope MicrosoftGraphEndpointResourceId` if it fails.
- `-SkipGraphTokenCheck` switch on `Export-AzRoleAccessGuard`, `Invoke-AzRoleAccessGuardDrifft` and `Clear-AzRoleOrphaned` to run without that check.
- Light/dark mode switch in HTML reports.
- Scope filter in HTML reports by Management Group or Subscription type, name or ID.
- `ScopeName` field in JSON exports, so comparison HTML reports can show and filter by scope name.
- PIM eligibility schedules in export, drift detection and orphaned assignment reports.
- `AssignmentType` field (`Active` or `Eligibility`) in JSON, HTML, CSV, Terminal and JUnit reports.
- `AssignmentScope` field in JSON export and drift documents to keep the source scope of inherited assignments.
- Pester tests for authentication and role eligibility.
- GitHub Actions workflow that tests pull requests and publishes releases to the PowerShell Gallery.

### Changed

- Active and eligibility assignments are compared separately. Baselines without `AssignmentType` are treated as active-only, so existing eligibility schedules are reported as added drift.
- `Update-AzRoleAccessGuard`, `Clear-AzRoleOrphaned -Remove` and Bicep output handle active assignments only and skip eligibility schedules with a warning.
- Export and drift detection now require `Get-AzRoleEligibilitySchedule` and permission to read eligibility schedules.
- Errors while reading role assignments now stop the command instead of continuing with incomplete results.

### Fixed

- Removed the `15.2` minimum version requirement for `Az.Accounts` and `Az.Resources`, which could not be satisfied.
- Removed the `#Requires -Modules Az` statements that required the full `Az` module.
- Module loading on case-sensitive file systems (`Public` and `Private` folder names).
- Comparison and remediation of inherited assignments use the scope where the role is assigned.

## [1.0.0] - 2026-09-06

### Added

- Initial release. 
- Genetate Azure role assigment on Managment Groups and Subscription
- Clear Orpahnge Objects - with report mode
- Add test support for azurfe DevOps for Driffts
- Generate Drifft base on exported baseline 
- Compare two exported files without querying Azure (`Compare-AzRoleAccessGuardExport`)
- Support export. html, json, csv
- Support drifft: html, jsn, csv, junit
- Update Role assigment base on baseline and drifft
- Add bicep export that can be used for deployment