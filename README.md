# GCodeInfo

A Windows application that displays print settings embedded in PrusaSlicer `.gcode` files.

## Example window

![GCodeInfo window example](docs/screenshots/Screenshot-01.png)

## Installation

1. Keep this folder in a permanent location.
2. Open PowerShell in this folder and run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1`.
3. Right-click a `.gcode` file and choose the GCodeInfo command. In Windows 11, it may be under **Show more options**.

The installer adds the command to the current Windows user's context menu. If you move this folder, run `Install.ps1` again to update the menu entry.

## Features

GCodeInfo reads the complete `prusaslicer_config` block, even when it appears at the end of the file. It also reads start parameters and useful metadata, while ignoring Base64 thumbnails as settings and object geometry data.

The largest embedded thumbnail appears in the upper-right corner. A compact filter sits directly above the full-width parameter table. The table is sorted by name. Press `Ctrl+A` while the table has focus to select all rows; **Copy selected** copies only selected rows. The initial window height adapts to the number of parameters.

The interface language follows the Windows UI language when a matching translation is available; English is the fallback. Translation files are stored one per language in the `Translations` folder (for example, `Translations/en.psd1` and `Translations/fr.psd1`). To add a language, copy one of those files, translate its entries, and name it with the two-letter language code.

## Uninstallation

Run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1`. This removes the context-menu entry; the application files remain in this folder.
