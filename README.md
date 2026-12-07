# GCodeInfo

A Windows application that displays print settings embedded in PrusaSlicer `.gcode` and `.bgcode` files, plus legacy `.gcode` files from Prusa's Slic3r.

## Example window

![GCodeInfo window example](docs/screenshots/Screenshot-01.png)

## Installation

1. Keep this folder in a permanent location.
2. Open PowerShell in this folder and run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1`.
3. Right-click a `.gcode` or `.bgcode` file and choose the GCodeInfo command. In Windows 11, it may be under **Show more options**.

The installer adds the command to the current Windows user's context menu. If you move this folder, run `Install.ps1` again to update the menu entry.

## Features

GCodeInfo reads the complete `prusaslicer_config` block or the legacy settings block at the end of a text G-code file. For BGCode, it reads the embedded slicer, printer and print metadata blocks and supports the format's Deflate and Heatshrink compression. It also displays the largest embedded PNG, JPG or QOI thumbnail, while ignoring object geometry data.

The largest embedded thumbnail appears in the upper-right corner. A compact filter sits directly above the full-width parameter table. The table is sorted by name. Press `Ctrl+A` while the table has focus to select all rows; **Copy selected** copies only selected rows. The initial window height adapts to the number of parameters.

The interface language follows the Windows UI language when a matching translation is available; English is the fallback. Translation files are stored one per language in the `Translations` folder, including `en.psd1`, `fr.psd1`, and Breton KLT `br.psd1`. To add a language, copy one of those files, translate its entries, and name it with the two-letter language code.

## Uninstallation

Run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1`. This removes the context-menu entry; the application files remain in this folder.

## Source files

- `GCodeInfo.ps1` opens the file and launches the window.
- `Lib/Read-GCode.ps1` extracts settings and thumbnails from both formats. `Lib/BinarySupport.cs` handles BGCode compression and QOI thumbnails.
- `Lib/Show-GCodeWindow.ps1` defines the window and its controls.
- `Lib/Common.ps1` loads translations and shares the Windows menu and icon logic across scripts. `Lib/ShellAssociation.cs` looks up the program associated with each extension.
