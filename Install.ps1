$ErrorActionPreference = 'Stop'

$languageCode = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
$translationsDirectory = Join-Path $PSScriptRoot 'Translations'
$translationsPath = Join-Path $translationsDirectory ($languageCode + '.psd1')
if (-not (Test-Path -LiteralPath $translationsPath -PathType Leaf)) {
    $translationsPath = Join-Path $translationsDirectory 'en.psd1'
}
$ui = Import-PowerShellDataFile -Path $translationsPath

$appPath = Join-Path $PSScriptRoot 'GCodeInfo.ps1'
if (-not (Test-Path -LiteralPath $appPath -PathType Leaf)) {
    throw ($ui.MissingApp -f $appPath)
}

$menuPath = 'HKCU:\Software\Classes\SystemFileAssociations\.gcode\shell\GCodeInfo'
$commandPath = Join-Path $menuPath 'command'
$powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$command = '"{0}" -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "{1}" "%1"' -f $powershell, $appPath
$iconPath = $powershell

try {
    Add-Type -TypeDefinition @'
using System.Text;
using System.Runtime.InteropServices;

public static class GCodeInfoShellAssociation
{
    [DllImport("Shlwapi.dll", CharSet = CharSet.Unicode, PreserveSig = true)]
    private static extern int AssocQueryString(int flags, int str, string association, string extra, StringBuilder output, ref uint outputLength);

    public static string GetExecutable(string extension)
    {
        uint length = 0;
        AssocQueryString(0, 2, extension, "open", null, ref length);
        if (length == 0) return null;
        StringBuilder output = new StringBuilder((int)length);
        int result = AssocQueryString(0, 2, extension, "open", output, ref length);
        return result >= 0 ? output.ToString() : null;
    }
}
'@
    $associatedProgram = [GCodeInfoShellAssociation]::GetExecutable('.gcode')
    if (-not [string]::IsNullOrWhiteSpace($associatedProgram)) {
        $associatedProgram = [Environment]::ExpandEnvironmentVariables($associatedProgram.Trim('"'))
        if (Test-Path -LiteralPath $associatedProgram -PathType Leaf) { $iconPath = $associatedProgram }
    }
}
catch { }

New-Item -Path $commandPath -Force | Out-Null
Set-Item -LiteralPath $menuPath -Value $ui.MenuLabel
New-ItemProperty -LiteralPath $menuPath -Name 'Icon' -Value $iconPath -PropertyType String -Force | Out-Null
Set-Item -LiteralPath $commandPath -Value $command

Write-Host $ui.InstalledMessage
Write-Host $ui.MenuMessage
