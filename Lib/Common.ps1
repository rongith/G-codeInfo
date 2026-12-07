$gcodeExtensions = @('.gcode', '.bgcode')

function Get-GCodeTranslations {
    $language = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
    $directory = Join-Path (Split-Path -Parent $PSScriptRoot) 'Translations'
    $path = Join-Path $directory "$language.psd1"
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $path = Join-Path $directory 'en.psd1'
    }
    Import-PowerShellDataFile -LiteralPath $path
}

function Get-GCodeMenuPath {
    param([string]$Extension)

    "HKCU:\Software\Classes\SystemFileAssociations\$Extension\shell\GCodeInfo"
}

function Get-AssociatedProgram {
    param([string]$Extension)

    try {
        if (-not ('GCodeInfoShellAssociation' -as [type])) {
            $source = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'ShellAssociation.cs') -Raw
            Add-Type -TypeDefinition $source -ErrorAction Stop
        }

        $program = [GCodeInfoShellAssociation]::GetExecutable($Extension)
        if ([string]::IsNullOrWhiteSpace($program)) { return }
        $program = [Environment]::ExpandEnvironmentVariables($program.Trim('"'))
        if (Test-Path -LiteralPath $program -PathType Leaf) { return $program }
    }
    catch {
        # A missing association leaves the caller's fallback icon in place.
    }
}
