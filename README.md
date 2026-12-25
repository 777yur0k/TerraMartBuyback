# TerraMart Buyback

Separate module for **OpenStarbound**. Adds a buyback button to the Terramart crop shipper.

After shipping, items appear in the buyback list. Select a row and click **Buy back** to purchase that stack for the same pixel amount paid by the shipper. Items sold for zero pixels are free to recover. If the player lacks pixels, the button is disabled and the entry remains in the list.

## Install

Copy the `TerraMartBuyback` folder into the `mods` folder of OpenStarbound. For example:

```text
Starbound/mods/TerraMartBuyback/
```

The module has no third-party dependencies and requires OpenStarbound.

## History

The history is saved with the character and survives relogging and restarts. The latest 20 shipments are kept. Each row represents one stack from a shipment and can be bought back separately.

If an item came from a mod that is no longer installed, its history entry stays available and the UI reports that the item's mod is missing. Reinstalling that mod makes the item eligible for buyback again.

## Language

The interface defaults to English. It switches to Russian when the `RUS_Starbound_MrHimera` translation mod (Steam Workshop ID `1479502162`) is installed. Item names come from their item configs, so they follow any translation patches that modify those names.

Created with AI Codex
