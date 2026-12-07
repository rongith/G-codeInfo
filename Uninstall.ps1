. (Join-Path $PSScriptRoot 'Lib\Common.ps1')
$ui = Get-GCodeTranslations

$removed = $false
foreach ($extension in $gcodeExtensions) {
    $menuPath = Get-GCodeMenuPath -Extension $extension
    if (Test-Path -LiteralPath $menuPath) {
        Remove-Item -LiteralPath $menuPath -Recurse -Force
        $removed = $true
    }
}
if ($removed) {
    Write-Host $ui.RemovedMessage
}
else {
    Write-Host $ui.NotInstalled
}
