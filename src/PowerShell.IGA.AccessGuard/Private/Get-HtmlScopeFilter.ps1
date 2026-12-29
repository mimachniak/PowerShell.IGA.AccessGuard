# Shared Management Group / Subscription filter for the HTML reports
function Get-HtmlScopeFilter {
    <#
    .SYNOPSIS
        Returns the styles, filter controls and script that filter a report by scope type, name or ID.
    .DESCRIPTION
        The script filters elements marked with data-scope-type, so it must be placed after the report content.
    #>
    [CmdletBinding()]
    param()

    $style = @'
<style>
    .report-filter { display: flex; flex-wrap: wrap; gap: 8px; margin-top: 12px; }
    .report-filter select, .report-filter input { padding: 5px 8px; font: inherit; font-size: 13px; }
    .report-filter input { min-width: 320px; }
    @media print { .report-filter { display: none; } }
</style>
'@

    $control = @'
<div class="report-filter">
    <select id="scope-type" aria-label="Scope type" autocomplete="off">
        <option value="all">All scopes</option>
        <option value="ManagementGroup">Management Groups</option>
        <option value="Subscription">Subscriptions</option>
    </select>
    <input type="search" id="scope-search" aria-label="Scope name or ID" placeholder="Filter by subscription or management group name or ID" autocomplete="off">
</div>
<p id="scope-none" hidden><em>No matching scopes.</em></p>
'@

    $script = @'
<script>
(function () {
    var type = document.getElementById('scope-type');
    var search = document.getElementById('scope-search');
    var sections = document.querySelectorAll('section[data-scope-type]');
    function apply() {
        var text = search.value.trim().toLowerCase();
        var visible = 0;
        sections.forEach(function (section) {
            var matches = 0;
            section.querySelectorAll('details').forEach(function (scope) {
                // The trailing assignment count is not part of the scope name or ID
                var label = scope.querySelector('summary').textContent.replace(/ \(\d+\)$/, '');
                scope.hidden = label.toLowerCase().indexOf(text) < 0;
                if (!scope.hidden) { matches++; }
            });
            section.hidden = (type.value !== 'all' && type.value !== section.dataset.scopeType) || (text !== '' && matches === 0);
            if (!section.hidden) { visible++; }
        });
        document.getElementById('scope-none').hidden = visible > 0;
    }
    type.addEventListener('change', apply);
    search.addEventListener('input', apply);
})();
</script>
'@

    return [PSCustomObject]@{
        Style   = $style
        Control = $control
        Script  = $script
    }
}
