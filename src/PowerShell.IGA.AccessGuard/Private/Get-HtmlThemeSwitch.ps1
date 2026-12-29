# Shared light/dark mode switch for the HTML reports
function Get-HtmlThemeSwitch {
    <#
    .SYNOPSIS
        Returns the styles (for the head) and the button with its script (for the body) that switch a report between light and dark mode.
    #>
    [CmdletBinding()]
    param()

    # Dark rules apply to the screen only, so printed reports stay light
    $style = @'
<style>
    #theme-toggle { float: right; padding: 6px 12px; cursor: pointer; border: 1px solid #ccc; border-radius: 4px; background-color: #f2f2f2; color: #222; }
    @media print { #theme-toggle { display: none; } }
    @media screen {
        html.dark { color-scheme: dark; background-color: #1e1e1e; }
        html.dark body { color: #ddd; }
        html.dark .subtitle { color: #aaa; }
        html.dark h2 { border-bottom-color: #aaa; }
        html.dark details, html.dark th, html.dark td { border-color: #444; }
        html.dark th, html.dark #theme-toggle { background-color: #2d2d2d; }
        html.dark #theme-toggle { border-color: #555; color: #ddd; }
        html.dark tr:nth-child(even) { background-color: #262626; }
        html.dark td.added { background-color: #1b3a1f; color: #a5d6a7; }
        html.dark td.absent, html.dark td.removed { background-color: #4a1c1c; color: #ef9a9a; }
    }
</style>
'@

    # The script runs before the report content, so a saved dark theme does not flash light
    $button = @'
<button type="button" id="theme-toggle">Dark mode</button>
<script>
(function () {
    var button = document.getElementById('theme-toggle');
    var theme = 'light';
    function apply() {
        document.documentElement.classList.toggle('dark', theme === 'dark');
        button.textContent = theme === 'dark' ? 'Light mode' : 'Dark mode';
    }
    try { theme = localStorage.getItem('accessguard-theme') || theme; } catch (e) { }
    apply();
    button.addEventListener('click', function () {
        theme = theme === 'dark' ? 'light' : 'dark';
        apply();
        try { localStorage.setItem('accessguard-theme', theme); } catch (e) { }
    });
})();
</script>
'@

    return [PSCustomObject]@{
        Style  = $style
        Button = $button
    }
}
