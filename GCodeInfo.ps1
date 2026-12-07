param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$GCodePath
)

$ErrorActionPreference = 'Stop'
$languageCode = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
$translationsDirectory = Join-Path $PSScriptRoot 'Translations'
$translationsPath = Join-Path $translationsDirectory ($languageCode + '.psd1')
if (-not (Test-Path -LiteralPath $translationsPath -PathType Leaf)) {
    $translationsPath = Join-Path $translationsDirectory 'en.psd1'
}
$ui = Import-PowerShellDataFile -Path $translationsPath

function Get-GCodeParameters {
    param([string]$Path)

    $parameters = [System.Collections.Generic.List[object]]::new()
    $headerParameters = [System.Collections.Generic.List[object]]::new()
    $thumbnailText = [System.Text.StringBuilder]::new()
    $bestThumbnail = $null
    $bestThumbnailArea = 0
    $thumbnailWidth = 0
    $thumbnailHeight = 0
    $metadataNames = @{
        'filament used [mm]' = $true
        'filament used [cm3]' = $true
        'filament used [g]' = $true
        'filament cost' = $true
        'total filament used [g]' = $true
        'total filament cost' = $true
        'total filament used for wipe tower [g]' = $true
        'estimated printing time (normal mode)' = $true
        'estimated first layer printing time (normal mode)' = $true
    }
    $reader = [System.IO.StreamReader]::new($Path, [System.Text.Encoding]::UTF8, $true)
    $inThumbnail = $false
    $inConfig = $false
    $foundConfig = $false
    $headerEnded = $false
    try {
        $lineNumber = 0
        while ($null -ne ($line = $reader.ReadLine())) {
            $lineNumber++
            $trimmed = $line.Trim()
            if ($trimmed -match '^;\s*thumbnail begin\b') {
                $inThumbnail = $true
                [void]$thumbnailText.Clear()
                $sizeMatch = [regex]::Match($trimmed, 'thumbnail begin\s+(\d+)x(\d+)')
                if ($sizeMatch.Success) {
                    $thumbnailWidth = [int]$sizeMatch.Groups[1].Value
                    $thumbnailHeight = [int]$sizeMatch.Groups[2].Value
                }
                continue
            }
            if ($trimmed -match '^;\s*thumbnail end\b') {
                $inThumbnail = $false
                try {
                    $thumbnailBytes = [System.Convert]::FromBase64String($thumbnailText.ToString())
                    $thumbnailArea = $thumbnailWidth * $thumbnailHeight
                    if ($thumbnailArea -gt $bestThumbnailArea) {
                        $bestThumbnailArea = $thumbnailArea
                        $bestThumbnail = [pscustomobject]@{
                            Bytes  = $thumbnailBytes
                            Width  = $thumbnailWidth
                            Height = $thumbnailHeight
                        }
                    }
                }
                catch {
                    # Ignore incomplete or malformed thumbnail blocks.
                }
                continue
            }
            if ($inThumbnail) {
                if ($trimmed.StartsWith(';')) {
                    [void]$thumbnailText.Append($trimmed.Substring(1).Trim())
                }
                continue
            }

            if ($trimmed -match '^;\s*prusaslicer_config\s*=\s*begin\s*$') {
                $inConfig = $true
                $foundConfig = $true
                continue
            }
            if ($trimmed -match '^;\s*prusaslicer_config\s*=\s*end\s*$') {
                $inConfig = $false
                continue
            }

            if ($inConfig -and $trimmed.StartsWith(';')) {
                $match = [regex]::Match($trimmed.Substring(1).Trim(), '^([^=]+?)\s*=\s*(.*)$')
                if ($match.Success) {
                    $name = $match.Groups[1].Value.Trim()
                    $value = $match.Groups[2].Value.Trim()
                    if ($name.Length -gt 0 -and $name -ne 'objects_info') {
                        $parameters.Add([pscustomobject]@{ Name = $name; Value = $value })
                    }
                }
                continue
            }

            if ($trimmed.StartsWith(';')) {
                $match = [regex]::Match($trimmed.Substring(1).Trim(), '^([^=]+?)\s*=\s*(.*)$')
                if ($match.Success) {
                    $name = $match.Groups[1].Value.Trim()
                    $value = $match.Groups[2].Value.Trim()
                    if ($metadataNames.ContainsKey($name) -and $value.Length -gt 0) {
                        $parameters.Add([pscustomobject]@{ Name = $name; Value = $value })
                    }
                    if (-not $headerEnded -and $lineNumber -lt 1000 -and $name.Length -gt 0) {
                        $headerParameters.Add([pscustomobject]@{ Name = $name; Value = $value })
                    }
                }
                continue
            }

            if (-not [string]::IsNullOrWhiteSpace($trimmed)) { $headerEnded = $true }
        }
    }
    finally {
        $reader.Dispose()
    }
    if (-not $foundConfig) {
        foreach ($parameter in $headerParameters) { $parameters.Add($parameter) }
    }
    return [pscustomobject]@{
        Parameters = $parameters.ToArray()
        Thumbnail  = $bestThumbnail
    }
}

try {
    $resolvedPath = (Resolve-Path -LiteralPath $GCodePath).Path
    if ([System.IO.Path]::GetExtension($resolvedPath) -ine '.gcode') {
        throw $ui.InvalidFile
    }
    $gcodeData = Get-GCodeParameters -Path $resolvedPath
    $parameters = $gcodeData.Parameters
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

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

if (-not ('GCodeInfoShellAssociation' -as [type])) {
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
}

function Get-GCodeProgramIcon {
    param([string]$Path)

    try {
        $programPath = [GCodeInfoShellAssociation]::GetExecutable('.gcode')
        if (-not [string]::IsNullOrWhiteSpace($programPath)) {
            $programPath = [Environment]::ExpandEnvironmentVariables($programPath.Trim('"'))
            if (Test-Path -LiteralPath $programPath -PathType Leaf) {
                $icon = [System.Drawing.Icon]::ExtractAssociatedIcon($programPath)
                if ($null -ne $icon) { return $icon }
            }
        }
    }
    catch { }

    try { return [System.Drawing.Icon]::ExtractAssociatedIcon($Path) }
    catch { return $null }
}

$form = [System.Windows.Forms.Form]::new()
$form.Text = $ui.Title
$form.StartPosition = 'CenterScreen'
$estimatedHeight = 280 + 18 * [Math]::Min($parameters.Count, 20)
$initialHeight = [Math]::Min(650, [Math]::Max(420, $estimatedHeight))
$form.Size = [System.Drawing.Size]::new(900, $initialHeight)
$form.MinimumSize = [System.Drawing.Size]::new(620, 420)
$form.Font = [System.Drawing.Font]::new('Segoe UI', 9)
$programIcon = Get-GCodeProgramIcon -Path $resolvedPath
$programIconImage = $null
if ($null -ne $programIcon) {
    $form.Icon = $programIcon
    $programIconImage = $programIcon.ToBitmap()
}

$layout = [System.Windows.Forms.TableLayoutPanel]::new()
$layout.Dock = 'Fill'
$layout.Padding = [System.Windows.Forms.Padding]::new(12, 12, 12, 4)
$layout.ColumnCount = 1
$layout.RowCount = 3
$previewHeight = 128
# Header, table (remaining space), and footer.
$layout.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Absolute', $previewHeight)) | Out-Null
$layout.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Percent', 100)) | Out-Null
$layout.RowStyles.Add([System.Windows.Forms.RowStyle]::new('AutoSize')) | Out-Null
$form.Controls.Add($layout)

$top = [System.Windows.Forms.TableLayoutPanel]::new()
$top.Dock = 'Fill'
$top.ColumnCount = 4
$top.RowCount = 2
$top.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('AutoSize')) | Out-Null
$top.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('AutoSize')) | Out-Null
$top.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('Percent', 100)) | Out-Null
$top.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('AutoSize')) | Out-Null
$top.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Percent', 100)) | Out-Null
$top.RowStyles.Add([System.Windows.Forms.RowStyle]::new('AutoSize')) | Out-Null
$top.Margin = [System.Windows.Forms.Padding]::new(0)
$layout.Controls.Add($top, 0, 0)

$fileLabel = [System.Windows.Forms.Label]::new()
$fileLabel.Text = $ui.FileLabel
$fileLabel.AutoSize = $true
$fileLabel.Margin = [System.Windows.Forms.Padding]::new(0, 5, 12, 4)
$top.Controls.Add($fileLabel, 1, 0)

$fileIconView = [System.Windows.Forms.PictureBox]::new()
$fileIconView.Width = 24
$fileIconView.Height = 24
$fileIconView.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::CenterImage
$fileIconView.Image = $programIconImage
$fileIconView.Margin = [System.Windows.Forms.Padding]::new(0, 2, 8, 2)
$top.Controls.Add($fileIconView, 0, 0)

$fileValue = [System.Windows.Forms.Label]::new()
$fileValue.Text = [System.IO.Path]::GetFileName($resolvedPath)
$fileValue.AutoSize = $true
$fileValue.Dock = 'Fill'
$fileValue.Margin = [System.Windows.Forms.Padding]::new(0, 5, 0, 4)
$top.Controls.Add($fileValue, 2, 0)
$filePathTip = [System.Windows.Forms.ToolTip]::new()
$filePathTip.SetToolTip($fileValue, $resolvedPath)

$searchLabel = [System.Windows.Forms.Label]::new()
$searchLabel.Text = $ui.FilterLabel
$searchLabel.AutoSize = $true
$searchLabel.Margin = [System.Windows.Forms.Padding]::new(0, 5, 8, 0)

$searchBox = [System.Windows.Forms.TextBox]::new()
$searchBox.Width = 280
$searchBox.Margin = [System.Windows.Forms.Padding]::new(0)

$filterBar = [System.Windows.Forms.FlowLayoutPanel]::new()
$filterBar.Anchor = 'Bottom, Left'
$filterBar.AutoSize = $true
$filterBar.AutoSizeMode = 'GrowAndShrink'
$filterBar.WrapContents = $false
$filterBar.Margin = [System.Windows.Forms.Padding]::new(0)
$filterBar.Controls.Add($searchLabel)
$filterBar.Controls.Add($searchBox)
$top.Controls.Add($filterBar, 0, 1)
$top.SetColumnSpan($filterBar, 3)

$previewPanel = [System.Windows.Forms.Panel]::new()
$previewPanel.Width = 150
$previewPanel.Height = $previewHeight
$previewPanel.Dock = 'Fill'
$previewPanel.Margin = [System.Windows.Forms.Padding]::new(12, 0, 0, 0)
$previewPanel.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
$top.Controls.Add($previewPanel, 3, 0)
$top.SetRowSpan($previewPanel, 2)

$thumbnailView = [System.Windows.Forms.PictureBox]::new()
$thumbnailView.Dock = 'Fill'
$thumbnailView.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
$previewPanel.Controls.Add($thumbnailView)

$emptyThumbnailLabel = [System.Windows.Forms.Label]::new()
$emptyThumbnailLabel.Text = $ui.NoThumbnail
$emptyThumbnailLabel.Dock = 'Fill'
$emptyThumbnailLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$emptyThumbnailLabel.Visible = $true
$previewPanel.Controls.Add($emptyThumbnailLabel)

$thumbnailImage = $null
if ($null -ne $gcodeData.Thumbnail) {
    $thumbnailStream = [System.IO.MemoryStream]::new($gcodeData.Thumbnail.Bytes)
    try {
        $decodedThumbnail = [System.Drawing.Image]::FromStream($thumbnailStream)
        $thumbnailImage = [System.Drawing.Bitmap]::new($decodedThumbnail)
        $decodedThumbnail.Dispose()
        $thumbnailView.Image = $thumbnailImage
        $emptyThumbnailLabel.Visible = $false
    }
    catch {
        $emptyThumbnailLabel.Visible = $true
    }
    finally {
        $thumbnailStream.Dispose()
    }
}

$list = [System.Windows.Forms.ListView]::new()
$list.Dock = 'Fill'
$list.View = [System.Windows.Forms.View]::Details
$list.FullRowSelect = $true
$list.GridLines = $true
$list.HideSelection = $false
$list.MultiSelect = $true
$list.Columns.Add($ui.Parameter, 210) | Out-Null
$list.Columns.Add($ui.Value, 380) | Out-Null
$list.Margin = [System.Windows.Forms.Padding]::new(0, 2, 0, 0)
$resizeColumns = {
    $clientWidth = $list.ClientSize.Width
    if ($clientWidth -lt 1) { return }
    $nameWidth = [Math]::Min(340, [Math]::Max(190, [int]($clientWidth * 0.35)))
    $list.Columns[0].Width = $nameWidth
    $list.Columns[1].Width = [Math]::Max(120, $clientWidth - $nameWidth - 4)
}
$list.Add_SizeChanged($resizeColumns)
$layout.Controls.Add($list, 0, 1)

$bottom = [System.Windows.Forms.TableLayoutPanel]::new()
$bottom.Dock = 'Fill'
$bottom.AutoSize = $true
$bottom.AutoSizeMode = 'GrowAndShrink'
$bottom.ColumnCount = 3
$bottom.RowCount = 1
$bottom.RowStyles.Add([System.Windows.Forms.RowStyle]::new('AutoSize')) | Out-Null
$bottom.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('Percent', 100)) | Out-Null
$bottom.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('AutoSize')) | Out-Null
$bottom.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('AutoSize')) | Out-Null
$bottom.Margin = [System.Windows.Forms.Padding]::new(0, 2, 0, 0)
$layout.Controls.Add($bottom, 0, 2)

$status = [System.Windows.Forms.Label]::new()
$status.AutoSize = $true
$status.Anchor = 'Left'
$status.Margin = [System.Windows.Forms.Padding]::new(0, 0, 8, 0)
$bottom.Controls.Add($status, 0, 0)

$copyButton = [System.Windows.Forms.Button]::new()
$copyButton.Text = $ui.Copy
$copyButton.AutoSize = $true
$copyButton.Enabled = $false
$copyButton.Margin = [System.Windows.Forms.Padding]::new(8, 0, 0, 0)
$bottom.Controls.Add($copyButton, 1, 0)

$exportButton = [System.Windows.Forms.Button]::new()
$exportButton.Text = $ui.Export
$exportButton.AutoSize = $true
$exportButton.Margin = [System.Windows.Forms.Padding]::new(8, 0, 0, 0)
$bottom.Controls.Add($exportButton, 2, 0)

$sortedParameters = $parameters | Sort-Object -Property Name, Value
$refreshList = {
    $query = $searchBox.Text.Trim()
    $list.BeginUpdate()
    $list.Items.Clear()
    foreach ($parameter in $sortedParameters) {
        if ($query.Length -gt 0 -and
            $parameter.Name.IndexOf($query, [System.StringComparison]::OrdinalIgnoreCase) -lt 0 -and
            $parameter.Value.IndexOf($query, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) {
            continue
        }
        $item = [System.Windows.Forms.ListViewItem]::new($parameter.Name)
        [void]$item.SubItems.Add($parameter.Value)
        [void]$list.Items.Add($item)
    }
    $list.EndUpdate()
    $status.Text = $ui.Visible -f $list.Items.Count
}

$searchBox.Add_TextChanged($refreshList)
$list.Add_SelectedIndexChanged({ $copyButton.Enabled = ($list.SelectedItems.Count -gt 0) })
$list.Add_KeyDown({
    param($sender, $eventArgs)
    if ($eventArgs.Control -and $eventArgs.KeyCode -eq [System.Windows.Forms.Keys]::A) {
        $sender.BeginUpdate()
        foreach ($row in $sender.Items) { $row.Selected = $true }
        $sender.EndUpdate()
        $eventArgs.Handled = $true
        $eventArgs.SuppressKeyPress = $true
    }
})
$copyButton.Add_Click({
    $rows = foreach ($item in $list.SelectedItems) {
        "{0}`t{1}" -f $item.Text, $item.SubItems[1].Text
    }
    if ($rows) {
        [System.Windows.Forms.Clipboard]::SetText(($rows -join [Environment]::NewLine))
    }
})
$exportButton.Add_Click({
    $dialog = [System.Windows.Forms.SaveFileDialog]::new()
    $dialog.Filter = $ui.CsvFilter
    $dialog.FileName = [System.IO.Path]::GetFileNameWithoutExtension($resolvedPath) + $ui.CsvSuffix
    if ($dialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
        $exportRows = foreach ($item in $list.Items) {
            [pscustomobject]@{ Name = $item.Text; Value = $item.SubItems[1].Text }
        }
        $exportRows | Export-Csv -LiteralPath $dialog.FileName -NoTypeInformation -Encoding UTF8
    }
    $dialog.Dispose()
})

& $refreshList
if ($parameters.Count -eq 0) {
    $status.Text = $ui.NoParameters
}
[void][System.Windows.Forms.Application]::Run($form)
$filePathTip.Dispose()
$form.Dispose()
if ($null -ne $thumbnailImage) { $thumbnailImage.Dispose() }
if ($null -ne $programIconImage) { $programIconImage.Dispose() }
if ($null -ne $programIcon) { $programIcon.Dispose() }
