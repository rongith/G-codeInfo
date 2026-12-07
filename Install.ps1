$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Lib\Common.ps1')
$ui = Get-GCodeTranslations

$appPath = Join-Path $PSScriptRoot 'GCodeInfo.ps1'
if (-not (Test-Path -LiteralPath $appPath -PathType Leaf)) {
    throw ($ui.MissingApp -f $appPath)
}

$powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$command = '"{0}" -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "{1}" "%1"' -f $powershell, $appPath

foreach ($extension in $gcodeExtensions) {
    $menuPath = Get-GCodeMenuPath -Extension $extension
    $commandPath = Join-Path $menuPath 'command'
    $iconPath = Get-AssociatedProgram -Extension $extension
    if (-not $iconPath) { $iconPath = $powershell }

    New-Item -Path $commandPath -Force | Out-Null
    Set-Item -LiteralPath $menuPath -Value $ui.MenuLabel
    New-ItemProperty -LiteralPath $menuPath -Name 'Icon' -Value $iconPath -PropertyType String -Force | Out-Null
    Set-Item -LiteralPath $commandPath -Value $command
}

Write-Host $ui.InstalledMessage
Write-Host $ui.MenuMessage
