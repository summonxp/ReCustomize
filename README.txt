CustomizationF5 - First public release v1.0.0

Customize your existing character with the original character creator, live
appearance updates, full-body/face camera views, voice preview and portable presets.

REQUIREMENTS
Echoes of Aincrad on Windows PC.
UE4SS with ExecuteInGameThreadWithDelay and IterateGameDirectories support.
Tested runtime: UE4SS v3.0.1 Beta #0, build c838a8ac.
A build without the required timer API will refuse to start this mod.
UE4SS is not bundled. No other mod is required.

INSTALL
1. Install a compatible UE4SS build for the game.
2. Copy the CustomizationF5 folder from this ZIP into:
   EchoesofAincrad\Binaries\Win64\ue4ss\Mods
3. Keep enabled.txt, Scripts and presets inside CustomizationF5.
4. Start the game, load into local gameplay, then press F5.

UPDATING
Exit the game. Replace the Scripts folder and README.txt with the new versions.
Keep your existing presets folder and its JSON files.
Remove any previously installed preset_portrait.lua, portrait_png.lua,
portrait_config.lua and preset_grid.lua modules; this release does not use them.
Do not install a second copy under a different mod-folder name.

CONTROLS
F5: open/close editor.
Alt / controller right-stick click: full-body/face view.
G / J or controller right stick: orbit camera.
F / controller Y: preview voice.
Square up-arrow on Presets page (or P): saved presets.
Saved-preset browser: mouse controls. Click a name to apply; click Save current
appearance to save a named preset. Existing names require replacement confirmation.

SAVING
Use the creator's native Finish confirmation/save flow to save gameplay changes.
F5 closes the editor; it is not a separate game-save command.
Saving a preset writes an appearance JSON file, not a game save.

SHARING PRESETS
Copy your named JSON file from CustomizationF5\presets to share it.
Import compatible JSON files into that folder, then reopen the preset browser.
Files contain appearance data only. Native-style custom thumbnails are not included.

EXTRA CONTROLS
Ctrl+Alt+P: standalone preset-save dialog outside the editor.
Ctrl+F5: log diagnostics.
Ctrl+Alt+F5: restore appearance captured before this editor opening.

BETA NOTES
Back up your save before testing. This release was developed for local gameplay;
online/multiplayer use is untested. Future game updates may require a mod update.
Finish/HUD/input restoration has been revised; the final v1.0.0 refactor still needs
in-game confirmation. Lua syntax, preset validation/storage and cleanup regression
checks pass. Testing cannot guarantee compatibility with every other mod/runtime.
If a problem occurs, preserve ue4ss\UE4SS.log before restarting and include the
mod version, UE4SS build and exact steps in your report.

UNINSTALL
Exit the game and remove CustomizationF5 from ue4ss\Mods. Keep a copy of your
presets if wanted. Removing the mod does not undo changes already saved in game.
