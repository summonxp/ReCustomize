# Extras addon pages - API v1

Extras is a fifth main category. Native Head retains its original seven subcategories. Ears is the first Extras page. This build provides independent tile-based pages with mouse and controller input and native-style framing; it does not claim native game behavior for addon pages.

## Adding a page

Put a trusted Lua module in `CustomizationF5/Scripts/extras/my_glasses.lua`. Add `extras.my_glasses` to the returned list in `Scripts/extras_providers.lua`, preserving other entries. Restart the game. Providers are loaded in ReCustomize's Lua environment, avoiding the separate states used by different UE4SS mods.

```lua
return function(registry, context)
    local selected = 1
    registry.register({
        id = 'yourname.glasses', -- unique stable ID; duplicate IDs are rejected
        title = 'Glasses',
        order = 100,
        -- Optional subcategory icon: icon = context.folder .. '/assets/glasses.png',
        choices = {
            {label = 'None'},
            {label = 'Round'}, -- Optional image = absolute PNG path
        },
        current = function() return selected end,
        apply = function(index, edit)
            -- Apply your own cosmetic here. Throw an error on failure.
            selected = index
            edit.log('Glasses choice: ' .. index)
        end,
    })
end
```

Choices and callback indices are 1-based. `current` must return a valid choice index; it runs on page activation. `apply` runs once per confirmed click/A press, not while idle. `edit.session` is the active creator session; do not retain it after closing. `edit.log` writes the mod log. The framework owns navigation, tile visuals and lifecycle; providers own their cosmetic application and any persistence. Definitions are snapshotted when F5 opens. Registry sorting uses order then ID. Invalid providers are logged and skipped.

## Controls

Use the normal main-category controls to reach Extras, or click its plus/Extras tab. Left/right and up/down navigate tiles. A/Enter or clicking a tile applies it. Q/E cycle addon pages. B/Esc returns to the previous main category. Existing Alt/right-stick-click camera controls remain handled by ReCustomize.

## Validation

Local mocked tests cover fifth-tab registration, unchanged Head arrays, addon validation/order, held-input edges, page selection, Back, and F5 cleanup. In-game layout and input verification remain necessary. The release ZIP was not modified.

Presentation update: Extras content is anchored directly to the main switcher canvas, bypassing the cloned field sizing wrapper. Active/hovered Extras icon uses a cycling RGB tint without the native gold rectangle/triangle. Native PlayUISound requests are dispatched for choice movement, apply, page changes and Back. A finite layout measurement is logged after opening for in-game verification.


## Built-in category slots

Ears is functional. Hats, Horns and Tails are reserved information pages until an addon provides options. The plus icon opens More Categories and explains the extension system; it does not create files or fake an equipped item.

A provider can fill a reserved category without creating another tab:

```lua
return function(registry, context)
    local selected = 1
    registry.fill('recustomize.hats', {
        choices = {{label = 'None'}, {label = 'Example hat'}},
        current = function() return selected end,
        apply = function(index, edit)
            -- Implement the actual hat attachment here.
            selected = index
        end,
    })
end
```

Reserved IDs: `recustomize.hats`, `recustomize.horns`, `recustomize.tails`. Filling inherits the provided title/icon/order. Once filled, another provider cannot replace the same category silently. `register` continues to add separate uniquely named categories.

Current presentation preserves the cloned native Head root, subcategory row, key hints, and content switcher. Custom content occupies that content slot, with a five-column grid using 108-unit tiles. The native main tab's Current circle and the white sparkle glyph use separate assets; only the circle animates RGB. Original Head widgets remain untouched.


## Ordering and sound update

The More Categories (+) page is pinned last by ID (`recustomize.add_category`), independently of every provider's numeric order. Addon order values only sort ordinary pages. The Extras tab uses the original textured sparkle icon with a separate transparent RGB ring, not a filled RGB disk. Subcategory icons use 60-unit content inside 64-unit frames, with both native button-style and content padding removed.

Selection/switch/Back sounds first use the native creator sound preset. Missing mappings fall back to the game's loaded InventoryMenu Select/Move/BackOut Wwise events; no external audio is bundled. Audio needs in-game verification.
