$languageCode = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
$translationsDirectory = Join-Path $PSScriptRoot 'Translations'
$translationsPath = Join-Path $translationsDirectory ($languageCode + '.psd1')
if (-not (Test-Path -LiteralPath $translationsPath -PathType Leaf)) {
    $translationsPath = Join-Path $translationsDirectory 'en.psd1'
}
$ui = Import-PowerShellDataFile -Path $translationsPath

$menuPath = 'HKCU:\Software\Classes\SystemFileAssociations\.gcode\shell\GCodeInfo'
if (Test-Path -LiteralPath $menuPath) {
    Remove-Item -LiteralPath $menuPath -Recurse -Force
    Write-Host $ui.RemovedMessage
}
else {
    Write-Host $ui.NotInstalled
}