param([string]$FilePath, [pscustomobject]$Data, [hashtable]$Ui)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

function Get-GCodeProgramIcon {
    param([string]$Path)

    try {
        $programPath = Get-AssociatedProgram -Extension ([IO.Path]::GetExtension($Path))
        if ($programPath) {
            $icon = [System.Drawing.Icon]::ExtractAssociatedIcon($programPath)
            if ($null -ne $icon) { return $icon }
        }
    }
    catch { }

    try { return [System.Drawing.Icon]::ExtractAssociatedIcon($Path) }
    catch { return $null }
}

$form = [System.Windows.Forms.Form]::new()
$form.Text = $ui.Title
$form.StartPosition = 'CenterScreen'
$estimatedHeight = 280 + 18 * [Math]::Min($Data.Parameters.Count, 20)
$initialHeight = [Math]::Min(650, [Math]::Max(420, $estimatedHeight))
$form.Size = [System.Drawing.Size]::new(900, $initialHeight)
$form.MinimumSize = [System.Drawing.Size]::new(620, 420)
$form.Font = [System.Drawing.Font]::new('Segoe UI', 9)
$programIcon = Get-GCodeProgramIcon -Path $FilePath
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

# Header: file name and filter on the left, preview on the right.
$top = [System.Windows.Forms.TableLayoutPanel]::new()
$top.Dock = 'Fill'
$top.ColumnCount = 4
$top.RowCount = 3
$top.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('AutoSize')) | Out-Null
$top.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('AutoSize')) | Out-Null
$top.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('Percent', 100)) | Out-Null
$top.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('AutoSize')) | Out-Null
$top.RowStyles.Add([System.Windows.Forms.RowStyle]::new('AutoSize')) | Out-Null
$top.RowStyles.Add([System.Windows.Forms.RowStyle]::new('AutoSize')) | Out-Null
$top.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Percent', 100)) | Out-Null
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
$fileValue.Text = [System.IO.Path]::GetFileName($FilePath)
$fileValue.AutoSize = $true
$fileValue.Dock = 'Fill'
$fileValue.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$fileValue.Margin = [System.Windows.Forms.Padding]::new(0, 5, 0, 4)
$top.Controls.Add($fileValue, 2, 0)
$filePathTip = [System.Windows.Forms.ToolTip]::new()
$filePathTip.SetToolTip($fileValue, $FilePath)

$slicerName = if ([string]::IsNullOrWhiteSpace($Data.SlicerInfo)) { $ui.SlicerUnknown } else { $Data.SlicerInfo }
$slicerInfoLabel = [System.Windows.Forms.Label]::new()
$slicerInfoLabel.Text = $ui.SlicerLabel -f $slicerName
$slicerInfoLabel.AutoSize = $true
$slicerInfoLabel.Anchor = 'Left'
$slicerInfoLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$slicerInfoLabel.Margin = [System.Windows.Forms.Padding]::new(0, 0, 0, 4)
$top.Controls.Add($slicerInfoLabel, 2, 1)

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
$top.Controls.Add($filterBar, 0, 2)
$top.SetColumnSpan($filterBar, 3)

$previewPanel = [System.Windows.Forms.Panel]::new()
$previewPanel.Width = 150
$previewPanel.Height = $previewHeight
$previewPanel.Dock = 'Fill'
$previewPanel.Margin = [System.Windows.Forms.Padding]::new(12, 0, 0, 0)
$previewPanel.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
$top.Controls.Add($previewPanel, 3, 0)
$top.SetRowSpan($previewPanel, 3)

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
if ($null -ne $Data.Thumbnail) {
    $thumbnailStream = [System.IO.MemoryStream]::new($Data.Thumbnail.Bytes)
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

# Parameter table.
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

# Footer: status, copy and export.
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

# Table filtering, selection and export.
$sortedParameters = $Data.Parameters | Sort-Object -Property Name, Value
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
    $dialog.FileName = [System.IO.Path]::GetFileNameWithoutExtension($FilePath) + $ui.CsvSuffix
    if ($dialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
        $exportRows = foreach ($item in $list.Items) {
            [pscustomobject]@{ Name = $item.Text; Value = $item.SubItems[1].Text }
        }
        $exportRows | Export-Csv -LiteralPath $dialog.FileName -NoTypeInformation -Encoding UTF8
    }
    $dialog.Dispose()
})

& $refreshList
if ($Data.Parameters.Count -eq 0) {
    $status.Text = $ui.NoParameters
}
[void][System.Windows.Forms.Application]::Run($form)
$filePathTip.Dispose()
$form.Dispose()
if ($null -ne $thumbnailImage) { $thumbnailImage.Dispose() }
if ($null -ne $programIconImage) { $programIconImage.Dispose() }
if ($null -ne $programIcon) { $programIcon.Dispose() }
