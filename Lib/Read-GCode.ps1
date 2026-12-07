$printMetadataNames = @{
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

function ConvertFrom-GCodeSetting {
    param([string]$Line)

    $match = [regex]::Match($Line.Trim(), '^([^=]+?)\s*=\s*(.*)$')
    if (!$match.Success) { return }
    [pscustomobject]@{
        Name  = $match.Groups[1].Value.Trim()
        Value = $match.Groups[2].Value.Trim()
    }
}

function Expand-BGCodePayload {
    param([byte[]]$Payload, [int]$Compression, [int]$UncompressedSize)

    switch ($Compression) {
        0 { return ,$Payload }
        1 { return ,([GCodeInfoBinarySupport]::DecompressDeflate($Payload, $UncompressedSize)) }
    }

    # Heatshrink variants share the same lookahead size.
    $windowBits = if ($Compression -eq 2) { 11 } else { 12 }
    return ,([GCodeInfoBinarySupport]::DecompressHeatshrink($Payload, $UncompressedSize, $windowBits, 4))
}

function Read-BGCode {
    param([string]$Path, [hashtable]$Ui)

    if (-not ('GCodeInfoBinarySupport' -as [type])) {
        Add-Type -AssemblyName System.Drawing
        $source = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'BinarySupport.cs') -Raw
        Add-Type -TypeDefinition $source -ReferencedAssemblies @([System.Drawing.Bitmap].Assembly.Location)
    }

    $parameters = [System.Collections.Generic.List[object]]::new()
    $slicerParameters = [System.Collections.Generic.List[object]]::new()
    $extraParameters = [System.Collections.Generic.List[object]]::new()
    $thumbnail = $null
    $thumbnailArea = 0
    $slicerInfo = $null
    $file = [System.IO.File]::OpenRead($Path)
    $reader = [System.IO.BinaryReader]::new($file)
    try {
        $magicBytes = $reader.ReadBytes(4)
        if ($magicBytes.Length -ne 4) { throw $ui.InvalidFile }
        $magic = [System.Text.Encoding]::ASCII.GetString($magicBytes)
        if ($magic -cne 'GCDE') { throw $ui.InvalidFile }
        $version = $reader.ReadUInt32()
        if ($version -ne 1) { throw $ui.UnsupportedBGCode }
        $checksumType = $reader.ReadUInt16()
        if ($checksumType -gt 1) { throw $ui.UnsupportedBGCode }
        $checksumSize = if ($checksumType -eq 1) { 4 } else { 0 }
        $maxBlockSize = 64MB

        while ($file.Position -lt $file.Length) {
            if (($file.Length - $file.Position) -lt 8) { throw $ui.InvalidFile }
            $blockType = $reader.ReadUInt16()
            $compression = $reader.ReadUInt16()
            $uncompressedSize = [long]$reader.ReadUInt32()
            $compressedSize = $uncompressedSize
            if ($compression -ne 0) { $compressedSize = [long]$reader.ReadUInt32() }
            if ($compression -gt 3 -or $blockType -gt 5) { throw $ui.InvalidFile }
            if ($compressedSize -gt $maxBlockSize -or $uncompressedSize -gt $maxBlockSize) { throw $ui.InvalidFile }

            # Thumbnails have three fields. The other blocks have one encoding field.
            $parameterSize = if ($blockType -eq 5) { 6 } else { 2 }
            $blockEnd = $file.Position + $parameterSize + $compressedSize + $checksumSize
            if ($blockEnd -gt $file.Length) { throw $ui.InvalidFile }
            if ($blockType -eq 1) {
                # The reader doesn't use the printing commands.
                $file.Position = $blockEnd
                continue
            }
            $blockParameters = $reader.ReadBytes($parameterSize)
            $payload = $reader.ReadBytes([int]$compressedSize)
            $file.Position = $blockEnd

            if ($blockType -eq 5) {
                $format = [BitConverter]::ToUInt16($blockParameters, 0)
                $width = [BitConverter]::ToUInt16($blockParameters, 2)
                $height = [BitConverter]::ToUInt16($blockParameters, 4)
                if ($width -gt 0 -and $height -gt 0 -and ($width * $height) -gt $thumbnailArea) {
                    $imageBytes = Expand-BGCodePayload -Payload $payload -Compression $compression -UncompressedSize $uncompressedSize
                    if ($format -eq 2) { $imageBytes = [GCodeInfoBinarySupport]::QoiToPng($imageBytes, $width, $height) }
                    if ($format -le 2) {
                        $thumbnailArea = $width * $height
                        $thumbnail = [pscustomobject]@{ Bytes = $imageBytes; Width = $width; Height = $height }
                    }
                }
            }
            else {
                # The remaining block types contain slicer, printer or print metadata.
                $encoding = [BitConverter]::ToUInt16($blockParameters, 0)
                $metadataBytes = Expand-BGCodePayload -Payload $payload -Compression $compression -UncompressedSize $uncompressedSize
                $metadataText = [System.Text.Encoding]::UTF8.GetString($metadataBytes).Trim([char]0, [char]0xFEFF)
                if ($blockType -eq 0) {
                    if ($encoding -eq 0) {
                        foreach ($line in ($metadataText -split "`r?`n")) {
                            $setting = ConvertFrom-GCodeSetting $line
                            if ($setting.Name -eq 'Producer') {
                                $slicerInfo = $setting.Value
                                break
                            }
                        }
                    }
                    continue
                }
                if ($blockType -eq 2 -and $encoding -eq 1) {
                    $json = ConvertFrom-Json -InputObject $metadataText
                    foreach ($property in $json.PSObject.Properties) {
                        $name = $property.Name
                        $value = $property.Value
                        if ($name.Length -eq 0 -or $name -eq 'objects_info') { continue }
                        if ($null -eq $value) { $displayValue = '' }
                        elseif ($value -is [string]) { $displayValue = $value }
                        elseif ($value -is [bool]) { $displayValue = $value.ToString().ToLowerInvariant() }
                        else { $displayValue = ConvertTo-Json -InputObject $value -Compress -Depth 20 }
                        $slicerParameters.Add([pscustomobject]@{ Name = $name; Value = $displayValue })
                    }
                    continue
                }
                if ($encoding -ne 0) { continue }
                foreach ($line in ($metadataText -split "`r?`n")) {
                    $setting = ConvertFrom-GCodeSetting $line
                    if (!$setting -or !$setting.Name -or $setting.Name -eq 'objects_info') { continue }
                    if ($blockType -eq 2) {
                        $slicerParameters.Add($setting)
                    }
                    elseif ($printMetadataNames.ContainsKey($setting.Name)) {
                        $extraParameters.Add($setting)
                    }
                }
            }
        }
    }
    finally {
        $reader.Dispose()
        $file.Dispose()
    }

    $knownNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($parameter in $slicerParameters) {
        $parameters.Add($parameter)
        [void]$knownNames.Add($parameter.Name)
    }
    foreach ($parameter in $extraParameters) {
        if ($knownNames.Add($parameter.Name)) { $parameters.Add($parameter) }
    }
    return [pscustomobject]@{
        Parameters = $parameters.ToArray()
        Thumbnail = $thumbnail
        SlicerInfo = $slicerInfo
    }
}

function Read-TextGCode {
    param([string]$Path)

    $parameters = [System.Collections.Generic.List[object]]::new()
    $headerParameters = [System.Collections.Generic.List[object]]::new()
    $trailingParameters = [System.Collections.Generic.List[object]]::new()
    $thumbnailText = [System.Text.StringBuilder]::new()
    $bestThumbnail = $null
    $bestThumbnailArea = 0
    $slicerInfo = $null
    $thumbnailWidth = 0
    $thumbnailHeight = 0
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
            $slicerMatch = [regex]::Match($trimmed, '^;\s*generated by\s+(.+)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            if ($slicerMatch.Success) {
                $slicerInfo = [regex]::Replace($slicerMatch.Groups[1].Value, '\s+on\s+.*$', '').Trim()
            }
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

            if ($trimmed.StartsWith(';')) {
                $setting = ConvertFrom-GCodeSetting ($trimmed.Substring(1))
                if (!$setting -or !$setting.Name) { continue }

                if ($inConfig) {
                    if ($setting.Name -ne 'objects_info') { $parameters.Add($setting) }
                    continue
                }
                if ($setting.Name -match '^[A-Za-z][A-Za-z0-9_]*$') {
                    $trailingParameters.Add($setting)
                }
                if ($printMetadataNames.ContainsKey($setting.Name) -and $setting.Value.Length -gt 0) {
                    $parameters.Add($setting)
                }
                if (-not $headerEnded -and $lineNumber -lt 1000) {
                    $headerParameters.Add($setting)
                }
                continue
            }

            if (-not [string]::IsNullOrWhiteSpace($trimmed)) {
                $headerEnded = $true
                # Only settings after the last G-code command form the legacy Slic3r config block.
                $trailingParameters.Clear()
            }
        }
    }
    finally {
        $reader.Dispose()
    }
    if (-not $foundConfig) {
        if ($trailingParameters.Count -gt 0) {
            $knownNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($parameter in $parameters) { [void]$knownNames.Add($parameter.Name) }
            foreach ($parameter in $trailingParameters) {
                if ($knownNames.Add($parameter.Name)) { $parameters.Add($parameter) }
            }
        }
        else {
            foreach ($parameter in $headerParameters) { $parameters.Add($parameter) }
        }
    }
    return [pscustomobject]@{
        Parameters = $parameters.ToArray()
        Thumbnail  = $bestThumbnail
        SlicerInfo = $slicerInfo
    }
}
