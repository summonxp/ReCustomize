ReCustomize (CustomizationF5) 1.2.2-test.1

Reopen character customization during gameplay. Edit appearance, inspect the
character with an orbit camera, and save/share named appearance presets.
Hats and accessory experiments are not included.

INSTALL / UPDATE
Close the game. Install compatible UE4SS first (not bundled).
Tested runtime: UE4SS 3.0.1 Beta #0, c838a8ac. Requires
ExecuteInGameThreadWithDelay and IterateGameDirectories.
Extract CustomizationF5 into EchoesofAincrad/Binaries/Win64/ue4ss/Mods.
Confirm Mods/CustomizationF5/Scripts/main.lua and enabled.txt exist.
For elf ears, place the three pakchunk1660-Windows_1_P.* files from EOACustomHeads-pak
together under EchoesofAincrad/Content/Paks/~mods. Use one copy of the trio.
When updating, keep your presets/*.json and extras-*.ini files.
Remove the separate HeadDressTest prototype if previously installed; back up
its accessory INI files first if wanted. Old clothing_trace.lua is unused.

CONTROLS
F5: open/close the editor after loading your character.
Use the native menu's displayed confirmation binding to apply a selection.
Alt / controller R3: full-body or face camera.
Hold right mouse and drag / controller right stick: orbit. Mouse wheel: zoom.
F / controller Y: voice preview where available in the native menu.
Finish: native confirmation/save flow, followed by gameplay input/HUD cleanup.
Closing with F5 is not a separate game-save action.

SAVED PRESETS
Open Extras and click the three-dot button beside the lower edge of the panel
to browse saved appearances.
Click a name to apply it. Save current appearance prompts for a name.
Replacing an existing preset requires confirmation.
Share/import compatible JSON files in CustomizationF5/presets.
The preset browser uses mouse input. No generated thumbnails are included.

1.2.2-test.1 CHANGES
Hold the right mouse button and drag to orbit immediately after a selection or slider edit.
The mouse wheel zooms in both directions, including when the menu handles the wheel event.
Save selection uses the displayed character's Extras profile. Cinematic copies use
the player's head and skin materials when their meshes finish loading.

1.2.1 CHANGES
Extras tab and Presets button come back if the native Finish confirmation is cancelled.
Opt-in input trace (Ctrl+Shift+F9); input-mode recovery waits while right mouse is held.
Preset names starting with a period are rejected clearly; replacing a preset after an
interrupted save no longer fails. A failed F5 open no longer blocks the preset prompt.
Control kinds are checked against their widget class so a game update cannot silently
edit the wrong field. Elf refresh retries for about 4 seconds. Extras shows the reason an
option could not apply. Per-frame polling trimmed (cached key structs, no name lookups).
Package no longer includes personal presets or Extras save files.

1.2.0 CHANGES
Appearance updates follow edits instead of repeating idle appearance scans.
Rapid slider edits are combined before the body mesh refresh.
Synchronizes current clothing slots before appearance refresh, fixing outfits
reverting to the equipment snapshot from game launch.
Stops reading old controls after commits that can rebuild the menu.
Removes temporary clothing diagnostics; excludes hat/accessory prototypes.

NOTES
Back up saves before using mods. Local gameplay is the tested scope.
Custom outfits need valid meshes for the gender you switch to. A missing
counterpart mesh can crash the native character builder.
Gender changes do not reset face/hair/voice in this update.
Ctrl+F5: diagnostics. Ctrl+Alt+F5: restore cosmetics from this editor opening.
Ctrl+Shift+F9: toggle the input trace (off by default). It logs mouse/focus/input-mode
changes to the UE4SS log only while on; use it to report camera input problems.
Ctrl+Shift+F8: head material dump for cinematic/scene head issues.
Uninstalling does not undo appearance changes already saved by the game.
