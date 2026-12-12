# Renegade X Canvas HUD and menus

Run the main menu, pause menu, and in-game HUD on UE3 Canvas. The original
Scaleform UI remains selectable. The purchase terminal has its own setting.

This branch targets the August 2026 Totem Arts SDK snapshot. The repository
also contains older SDK files. **Apply only the overlay** listed in
[tools/canvas-files.json](tools/canvas-files.json). Keep your SDK's engine,
maps, packages, Scaleform classes, and assets in place.

## Install from a checkout

Use PowerShell in the root of this checkout with Python 3.9 or later.
Set `$sdk` to a backup or working copy of the SDK directory that contains
`Binaries`, `Development` and `UDKGame`.

```powershell
$sdk = 'C:\Games\SdkRenX\SVNRenX'
python tools\canvas.py check $sdk
python tools\canvas.py install $sdk
```

The installer checks the original file hashes and accepts files that already
match the overlay. A missing or edited source stops the install before any
file is written. If you have local changes, keep them and merge the
[patch against a clean SDK](#prepare-a-handoff) with your development tree.

For an overlay ZIP, extract the `Development` and `UDKGame` directories
directly into a clean copy of the matching SDK. ZIP extraction skips the
installer's conflict checks. The repository's **Code → Download ZIP**
contains unrelated files and is unsuitable as an overlay.

## Build and run

Close the game and editor, then rebuild the UnrealScript packages. Keep the
original GFx assets installed for the fallback renderer and shared game data.

```powershell
$udk = Join-Path $sdk 'Binaries\Win64\UDK.exe'
$build = Start-Process -FilePath $udk -WorkingDirectory $sdk -WindowStyle Hidden -ArgumentList 'make -full -unattended -nopause -log=CanvasBuild.log' -PassThru -Wait
if ($build.ExitCode -ne 0) { throw 'Check UDKGame\Logs\CanvasBuild.log' }
Start-Process -FilePath $udk -WorkingDirectory $sdk -ArgumentList 'RenX-MenuMap -windowed -ResX=1280 -ResY=720 -nosteam -dx9'
```

Use **Win64** for playtesting. The unmodified Win32 SDK ran out of address
space loading the menu map on the test machine. The stock build also reports
two warnings in `Rx_Hud_Button.uc` for a missing button material.

### If the skirmish list is empty

The menu reads the SDK's registered map providers. Some SDK copies include
the multiplayer test level without its provider. If the level exists, this
optional command registers it without replacing an existing INI.

```powershell
$level = Join-Path $sdk 'UDKGame\Content\Maps\RenX\CNC-TestMap_MP.udk'
$provider = Join-Path $sdk 'UDKGame\Config\CNC-TestMap_MP.ini'
if ((Test-Path -LiteralPath $level) -and !(Test-Path -LiteralPath $provider)) {
    Copy-Item -LiteralPath .\tools\examples\CNC-TestMap_MP.ini -Destination $provider
}
```

Restart the game and choose **Skirmish → Multiplayer Test**. The test map
lacks a terrain image, so its radar uses a grid. Install matching maps and
their own provider INIs to test authored terrain. The overlay contains no
maps or cooked game content.

## Switch renderers

In Canvas, open **Settings → Interface → HUD and menus**, choose
**Canvas** or **Scaleform**, and apply. The new selection takes effect
when the next map or menu loads. You can also use the console command
`SetCanvasHUD true` or `SetCanvasHUD false` with either renderer.

For a local override, close the game and set this entry in
`UDKGame\Config\UDKRenegadeX.ini`. The distributed default lives in
`DefaultRenegadeX.ini`.

```ini
[RenX_Game.Rx_HUD_Config]
bUseCanvasHUD=true
```

The [migration notes](CANVAS_HUD_MIGRATION.md) describe layout overrides,
the [gameplay checklist](CANVAS_HUD_PARITY_CHECKLIST.md), and test coverage.
The [main menu](CANVAS_MAIN_MENU_PARITY.md) and
[pause menu](CANVAS_PAUSE_MENU_PARITY.md) guides cover controls and limits.

## Prepare a handoff

Create a source ZIP from the checkout or generate a unified diff against
a separate, clean SDK. Both operations use only the manifest and require
new output filenames. The pull request compares the branch with the older
repository baseline. For integration into the SDK, use the SDK-based diff.

```powershell
python -B -m unittest discover -s tools
python tools\canvas.py zip RenX-Canvas-Overlay.zip
python tools\canvas.py patch 'C:\Games\CleanSDK\SVNRenX' RenX-Canvas.patch
```

Run `git apply --check <path-to-patch>` from the root of the target tree
before applying the patch. A newer SVN revision may need a manual merge.
