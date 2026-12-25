require "/scripts/util.lua"

local historyProperty = "terraMartBuybackHistory"

local function loadHistory()
  local history = player.getProperty(historyProperty, {})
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

local function getBatch(history, index)
  return history[tostring(index)] or history[index]
end

local function safeItemConfig(itemName)
  if type(itemName) ~= "string" then return nil end
  local ok, itemConfig = pcall(function()
    return root.itemConfig(itemName)
  end)
  if not ok or type(itemConfig) ~= "table" then return nil end
  return itemConfig
end

local function fallbackItemValue(descriptor)
  local itemConfig = safeItemConfig(type(descriptor) == "table" and descriptor.name or nil)
  if not itemConfig then return 0 end
  local basePrice = tonumber(itemConfig.config and itemConfig.config.price) or 0
  return math.ceil(basePrice * 0.3) * (tonumber(descriptor.count) or 0)
end

local function migrateLegacyBatches(history, count)
  local changed = false
  for batchIndex = 1, count do
    local batch = getBatch(history, batchIndex)
    if type(batch) == "table" and type(batch.items) == "table" and #batch.items > 0 then
      if type(batch.items[1]) == "table" and batch.items[1].descriptor == nil then
        local oldItems = batch.items
        local weights = {}
        local weightTotal = 0
        for itemIndex, descriptor in ipairs(oldItems) do
          weights[itemIndex] = fallbackItemValue(descriptor)
          weightTotal = weightTotal + weights[itemIndex]
        end

        local totalPrice = tonumber(batch.price) or 0
        local assigned = 0
        local itemRecords = {}
        for itemIndex, descriptor in ipairs(oldItems) do
          local itemPrice
          if #oldItems == 1 then
            itemPrice = totalPrice
          elseif itemIndex == #oldItems then
            itemPrice = totalPrice - assigned
          elseif weightTotal > 0 then
            itemPrice = math.floor(totalPrice * weights[itemIndex] / weightTotal)
            assigned = assigned + itemPrice
          elseif itemIndex == 1 then
            itemPrice = totalPrice
            assigned = totalPrice
          else
            itemPrice = 0
          end

          itemRecords[#itemRecords + 1] = {
            descriptor = {
              name = descriptor.name,
              count = descriptor.count,
              parameters = descriptor.parameters or {}
            },
            price = itemPrice
          }
        end

        batch.items = itemRecords
        history[tostring(batchIndex)] = batch
        changed = true
      end
    end
  end

  if changed then
    history.count = count
    player.setProperty(historyProperty, history)
  end
end

local function removeBatch(history, count, batchIndex)
  for index = batchIndex, count - 1 do
    history[tostring(index)] = getBatch(history, index + 1)
  end
  history[tostring(count)] = nil
  history[count] = nil
  history.count = count - 1
end

local function itemDisplayName(descriptor)
  if type(descriptor) ~= "table" then return "Unknown item" end
  local parameters = type(descriptor.parameters) == "table" and descriptor.parameters or {}
  if type(parameters.shortdescription) == "string" then
    return parameters.shortdescription
  end
  local itemConfig = safeItemConfig(descriptor.name)
  return (itemConfig and itemConfig.config and itemConfig.config.shortdescription) or tostring(descriptor.name or "Unknown item")
end

local function itemIcon(descriptor)
  local itemConfig = safeItemConfig(type(descriptor) == "table" and descriptor.name or nil)
  if not itemConfig then return "/interface/inventory/empty.png" end
  local parameters = type(descriptor.parameters) == "table" and descriptor.parameters or {}
  local icon = parameters.inventoryIcon
  icon = icon or (itemConfig.config and itemConfig.config.inventoryIcon)
  if type(icon) == "table" then
    local first = icon[1]
    if type(first) == "table" then icon = first.image else icon = first end
  end
  if type(icon) ~= "string" then return "/interface/inventory/empty.png" end
  local ok, resolved = pcall(function()
    return util.absolutePath(itemConfig.directory, icon)
  end)
  if not ok or type(resolved) ~= "string" then return "/interface/inventory/empty.png" end
  return resolved
end

local function populateList()
  self.entries = {}
  widget.clearListItems(self.listName)

  local history, count = loadHistory()
  migrateLegacyBatches(history, count)

  for batchIndex = count, 1, -1 do
    local batch = getBatch(history, batchIndex)
    if type(batch) == "table" and type(batch.items) == "table" then
      for itemIndex, record in ipairs(batch.items) do
        if type(record) == "table" and type(record.descriptor) == "table" then
          local descriptor = record.descriptor
          local entry = {
            batchIndex = batchIndex,
            itemIndex = itemIndex,
            descriptor = descriptor,
            price = tonumber(record.price) or 0
          }
          self.entries[#self.entries + 1] = entry

          local row = string.format("%s.%s", self.listName, widget.addListItem(self.listName))
          local iconSet = pcall(function()
            widget.setImage(row .. ".itemIcon", itemIcon(descriptor))
          end)
          if not iconSet then
            pcall(function()
              widget.setImage(row .. ".itemIcon", "/interface/inventory/empty.png")
            end)
          end
          widget.setText(row .. ".itemName", itemDisplayName(descriptor) .. " ×" .. tostring(descriptor.count or 1))
          widget.setText(row .. ".itemPrice", tostring(entry.price) .. " " .. tostring(self.strings.unit or "px"))
          widget.setData(row, #self.entries)
        end
      end
    end
  end

  self.selected = nil
  local hasItems = #self.entries > 0
  widget.setVisible("emptyLabel", not hasItems)
  widget.setVisible("selectedLabel", hasItems)
  widget.setVisible("status", false)
  widget.setButtonEnabled("buyButton", false)
  widget.setText("selectedLabel", self.strings.selectItem or "Choose an item above")
  widget.setText("status", "")
end

function init()
  self.listName = "itemScrollArea.itemList"
  self.strings = config.getParameter("strings", {})
  populateList()
end

function itemSelected()
  local selectedRow = widget.getListSelected(self.listName)
  local entryIndex = selectedRow and tonumber(widget.getData(self.listName .. "." .. selectedRow))
  self.selected = entryIndex and self.entries[entryIndex] or nil

  if self.selected then
    local price = self.selected.price
    local balance = player.currency("money")
    widget.setText("selectedLabel", itemDisplayName(self.selected.descriptor) .. " ×" .. tostring(self.selected.descriptor.count or 1))
    widget.setVisible("selectedLabel", true)
    widget.setVisible("status", true)
    if price > balance then
      widget.setText("status", string.format(self.strings.insufficient or "Need %d px, have %d", price, balance))
      widget.setButtonEnabled("buyButton", false)
    else
      widget.setText("status", string.format(self.strings.price or "Price: %d px", price))
      widget.setButtonEnabled("buyButton", true)
    end
  else
    widget.setText("selectedLabel", self.strings.selectItem or "Choose an item above")
    widget.setText("status", "")
    widget.setVisible("selectedLabel", #self.entries > 0)
    widget.setVisible("status", false)
    widget.setButtonEnabled("buyButton", false)
  end
end

function buySelected()
  local entry = self.selected
  if not entry then return end

  local history, count = loadHistory()
  migrateLegacyBatches(history, count)
  local batch = getBatch(history, entry.batchIndex)
  local record = type(batch) == "table" and type(batch.items) == "table" and batch.items[entry.itemIndex] or nil
  if type(record) ~= "table" or type(record.descriptor) ~= "table" then
    populateList()
    return
  end

  local price = tonumber(record.price) or 0
  if not safeItemConfig(record.descriptor.name) then
    widget.setText("status", self.strings.unavailable or "Item's mod is missing")
    widget.setVisible("status", true)
    return
  end

  if price > 0 and not player.consumeCurrency("money", price) then
    widget.setText("status", string.format(self.strings.insufficient or "Need %d px, have %d", price, player.currency("money")))
    widget.setVisible("status", true)
    return
  end

  player.giveItem(record.descriptor)
  table.remove(batch.items, entry.itemIndex)
  if #batch.items == 0 then
    removeBatch(history, count, entry.batchIndex)
  else
    history[tostring(entry.batchIndex)] = batch
  end
  player.setProperty(historyProperty, history)

  populateList()
  if #self.entries > 0 then
    widget.setText("status", self.strings.bought or "Bought back")
    widget.setVisible("status", true)
  end
end
