param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$GCodePath
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Lib\Common.ps1')
. (Join-Path $PSScriptRoot 'Lib\Read-GCode.ps1')

$ui = Get-GCodeTranslations

try {
    $resolvedPath = (Resolve-Path -LiteralPath $GCodePath).Path
    $extension = [System.IO.Path]::GetExtension($resolvedPath).ToLowerInvariant()
    if ($extension -notin $gcodeExtensions) {
        throw $ui.InvalidFile
    }
    if ($extension -eq '.bgcode') {
        $gcodeData = Read-BGCode -Path $resolvedPath -Ui $ui
    }
    else {
        $gcodeData = Read-TextGCode -Path $resolvedPath
    }
}
catch {
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show(
        $_.Exception.Message,
        $ui.Title,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    exit 1
}

& (Join-Path $PSScriptRoot 'Lib\Show-GCodeWindow.ps1') -FilePath $resolvedPath -Data $gcodeData -Ui $ui
