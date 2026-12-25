local configPath = "/interface/scripted/cropshipper/cropshippergui.config"
local scriptPath = "/interface/scripted/cropshipper/cropshippergui.lua"
local buybackConfigPath = "/interface/scripted/terramartbuyback/buyback.config"
local marker = "__TERRAMART_BUYBACK_PATCH__"

if not assets.exists(configPath) or not assets.exists(scriptPath) then
  sb.logWarn("TerraMart Buyback: crop shipper assets were not found; the mod was skipped.")
  return
end

local config = assets.json(configPath)
local source = assets.bytes(scriptPath)
if string.find(source, marker, 1, true) then
  return
end

local function hasRussianTranslation()
  local ok, sources = pcall(function()
    return assets.sourcePaths(true)
  end)
  if not ok or type(sources) ~= "table" then return false end

  for _, metadata in pairs(sources) do
    if type(metadata) == "table" then
      local name = tostring(metadata.name or "")
      local workshopId = tostring(metadata.steamContentId or "")
      if name == "RUS_Starbound_MrHimera" or workshopId == "1479502162" then
        return true
      end
    end
  end
  return false
end

local russian = hasRussianTranslation()
local text = russian and {
  buyback = "Выкуп",
  title = "Террамарт: выкуп",
  subtitle = "Выберите отправленный предмет",
  buy = "Выкупить",
  empty = "Нет предметов для выкупа",
  selectItem = "Выберите предмет выше",
  price = "Цена: %d пикс.",
  insufficient = "Нужно %d, есть %d пикс.",
  bought = "Выкуплено",
  unavailable = "Мод предмета выключен",
  unit = "пикс."
} or {
  buyback = "Buyback",
  title = "Terramart Buyback",
  subtitle = "Select a shipped item",
  buy = "Buy back",
  empty = "No items to buy back",
  selectItem = "Choose an item above",
  price = "Price: %d px",
  insufficient = "Need %d px, have %d",
  bought = "Bought back",
  unavailable = "Item's mod is missing",
  unit = "px"
}

local hasShipmentCallback = false
for _, name in ipairs(config.scriptWidgetCallbacks or {}) do
  if name == "triggerShipment" then
    hasShipmentCallback = true
    break
  end
end

if not hasShipmentCallback or type(config.gui) ~= "table" or type(config.gui.itemGrid) ~= "table" then
  sb.logWarn("TerraMart Buyback: could not find the crop shipper grid or shipment callback; the mod was skipped.")
  return
end

if string.lower(tostring(config.gui.itemGrid.type or "")) ~= "itemgrid" then
  sb.logWarn("TerraMart Buyback: unexpected item grid type; the mod was skipped.")
  return
end

local callbackDefinition = string.find(source, "function%s+triggerShipment%s*%(")
if not callbackDefinition then
  sb.logWarn("TerraMart Buyback: triggerShipment function was not found; the mod was skipped.")
  return
end

local saleButton = config.gui.btnShip
local salePosition = type(saleButton) == "table" and saleButton.position or nil
local buybackButton = {
  type = "button",
  base = "/interface/button.png",
  hover = "/interface/buttonhover.png",
  press = "/interface/buttonhover.png",
  caption = text.buyback,
  callback = "terraBuyback",
  position = { 96, 8 }
}

if type(saleButton) == "table" then
  for key, value in pairs(saleButton) do
    if type(value) ~= "table" then
      buybackButton[key] = value
    end
  end
  buybackButton.type = "button"
  buybackButton.caption = text.buyback
  buybackButton.callback = "terraBuyback"
  if type(salePosition) == "table" then
    local x = tonumber(salePosition[1]) or 96
    local y = tonumber(salePosition[2]) or 26
    buybackButton.position = { x, math.max(4, y - 18) }
  end
end

config.gui.terraBuyback = buybackButton
local hasBuybackCallback = false
for _, name in ipairs(config.scriptWidgetCallbacks) do
  if name == "terraBuyback" then
    hasBuybackCallback = true
    break
  end
end
if not hasBuybackCallback then
  config.scriptWidgetCallbacks[#config.scriptWidgetCallbacks + 1] = "terraBuyback"
end

local buybackConfig = assets.json(buybackConfigPath)
buybackConfig.gui.windowtitle.title = text.title
buybackConfig.gui.windowtitle.subtitle = text.subtitle
buybackConfig.gui.buyButton.caption = text.buy
buybackConfig.gui.emptyLabel.value = text.empty
buybackConfig.strings = text
assets.add(buybackConfigPath, buybackConfig)

local generated = [[

-- __TERRAMART_BUYBACK_PATCH__
local __tbProperty = "terraMartBuybackHistory"

local function __tbHistory()
  local history = player.getProperty(__tbProperty, {})
  if type(history) ~= "table" then history = {} end
  local count = tonumber(history.count) or 0
  if count == 0 then
    for key, batch in pairs(history) do
      local index = tonumber(key)
      if index and type(batch) == "table" and type(batch.items) == "table" and index > count then
        count = index
      end
    end
  end
  return history, count
end

local function __tbSnapshotShipmentItems()
  local items = {}
  local ok, slots = pcall(widget.itemGridItems, "itemGrid")
  if not ok or type(slots) ~= "table" then return items end

  for _, descriptor in pairs(slots) do
    if type(descriptor) == "table" and type(descriptor.name) == "string" then
      local count = tonumber(descriptor.count) or 0
      if count > 0 then
        items[#items + 1] = {
          name = descriptor.name,
          count = count,
          parameters = descriptor.parameters or {}
        }
      end
    end
  end
  return items
end

local function __tbEnableButton()
  local _, count = __tbHistory()
  widget.setButtonEnabled("terraBuyback", count > 0)
end

function terraBuyback()
  local containerId = pane.containerEntityId()
  pane.dismiss()
  player.interact("ScriptPane", "/interface/scripted/terramartbuyback/buyback.config", containerId)
end

local __tbOriginalTriggerShipment = triggerShipment
triggerShipment = function(...)
  local items = __tbSnapshotShipmentItems()
  local price = 0
  if type(valueOfContents) == "function" then
    price = tonumber(valueOfContents()) or 0
  end

  if #items > 0 then
    local history, count = __tbHistory()
    if count >= 20 then
      for index = 1, 19 do
        history[tostring(index)] = history[tostring(index + 1)] or history[index + 1]
      end
      history["20"] = nil
      history[20] = nil
      count = 19
    end
    count = count + 1
    local itemRecords = {}
    for _, descriptor in ipairs(items) do
      local unitPrice = self.itemValues and tonumber(self.itemValues[descriptor.name]) or 0
      itemRecords[#itemRecords + 1] = {
        descriptor = descriptor,
        price = unitPrice * descriptor.count
      }
    end
    history[tostring(count)] = { items = itemRecords, price = price }
    history.count = count
    player.setProperty(__tbProperty, history)
    sb.logInfo("TerraMart Buyback: recorded shipment of " .. tostring(#items) .. " stacks for " .. tostring(price) .. " pixels.")
  else
    sb.logWarn("TerraMart Buyback: shipment callback ran, but the shipper grid was empty.")
  end

  local results = table.pack(__tbOriginalTriggerShipment(...))
  return table.unpack(results, 1, results.n)
end

if type(init) == "function" then
  local __tbOriginalInit = init
  init = function(...)
    local results = table.pack(__tbOriginalInit(...))
    __tbEnableButton()
    return table.unpack(results, 1, results.n)
  end
end
]]

assets.add(configPath, config)
assets.add(scriptPath, source .. generated)
sb.logInfo("TerraMart Buyback: added a buyback button to the crop shipper.")
sb.logInfo("TerraMart Buyback: using " .. (russian and "Russian" or "English") .. " interface text.")
