
require("scripts/autotracking/item_mapping")
require("scripts/autotracking/location_mapping")
require("scripts/autotracking/equipment_mapping")
require("scripts/autotracking/globals")

CUR_INDEX = -1
--SLOT_DATA = nil

ALL_LOCATIONS = {}
SLOT_DATA = {}

MANUAL_CHECKED = true
ROOM_SEED = "default"
TROLL_PLAYER = false

if Highlight then
    HIGHLIGHT_LEVEL= {
        [0] = Highlight.Unspecified,
        [10] = Highlight.NoPriority,
        [20] = Highlight.Avoid,
        [30] = Highlight.Priority,
        [40] = Highlight.None,
        [100] = Highlight.None, --Filler
        [101] = Highlight.Priority, --Progression
        [102] = Highlight.NoPriority, --Useful
        [104] = Highlight.Avoid, --Trap
    }
end

Troll_Lookup = {
    ["solarcell"] = true,
    ["earthor"] = true,
}

function dump_table(o, depth)
    if depth == nil then
        depth = 0
    end
    if type(o) == 'table' then
        local tabs = ('\t'):rep(depth)
        local tabs2 = ('\t'):rep(depth + 1)
        local s = '{\n'
        for k, v in pairs(o) do
            if type(k) ~= 'number' then
                k = '"' .. k .. '"'
            end
            s = s .. tabs2 .. '[' .. k .. '] = ' .. dump_table(v, depth + 1) .. ',\n'
        end
        return s .. tabs .. '}'
    else
        return tostring(o)
    end
end

function LocationHandler(location)
    if MANUAL_CHECKED then
        local custom_storage_item = Tracker:FindObjectForCode("manual_location_storage").ItemState
        if not custom_storage_item then
            return
        end
        if Archipelago.PlayerNumber == -1 then -- not connected
            if ROOM_SEED ~= "default" then -- seed is from previous connection
                ROOM_SEED = "default"
                custom_storage_item.MANUAL_LOCATIONS["default"] = {}
            else -- seed is default
            end
        end
        local full_path = location.FullID
        if not custom_storage_item.MANUAL_LOCATIONS[ROOM_SEED] then
            custom_storage_item.MANUAL_LOCATIONS[ROOM_SEED] = {}
        end
        if location.AvailableChestCount < location.ChestCount then --add to list
            -- print("add to list")
            custom_storage_item.MANUAL_LOCATIONS[ROOM_SEED][full_path] = location.AvailableChestCount
        else --remove from list of set back to max chestcount
            -- print("remove from list")
            custom_storage_item.MANUAL_LOCATIONS[ROOM_SEED][full_path] = nil
        end
    end
    -- local custom_storage_item = Tracker:FindObjectForCode("manual_location_storage").ItemState
    -- print(dump_table(storage_item.ItemState.MANUAL_LOCATIONS))
    ForceUpdate() -- 
end

function ForceUpdate()
    local update = Tracker:FindObjectForCode("update")
    if update == nil then
        return
    end
    update.Active = not update.Active
end

function onClearHandler(slot_data)
    local clear_timer = os.clock()
    
    ScriptHost:RemoveWatchForCode("StateChange")
    -- Disable tracker updates.
    Tracker.BulkUpdate = true
    -- Use a protected call so that tracker updates always get enabled again, even if an error occurred.
    local ok, err = pcall(onClear, slot_data)
    -- Enable tracker updates again.
    if ok then
        -- Defer re-enabling tracker updates until the next frame, which doesn't happen until all received items/cleared
        -- locations from AP have been processed.
        local handlerName = "AP onClearHandler"
        local function frameCallback()
            ScriptHost:AddWatchForCode("StateChange", "*", StateChanged)
            ScriptHost:RemoveOnFrameHandler(handlerName)
            Tracker.BulkUpdate = false
            ForceUpdate()
            print(string.format("Time taken total: %.2f", os.clock() - clear_timer))
        end
        ScriptHost:AddOnFrameHandler(handlerName, frameCallback)
    else
        Tracker.BulkUpdate = false
        print("Error: onClear failed:")
        print(err)
    end
end

function preOnClear()
    PLAYER_ID = Archipelago.PlayerNumber or -1
	TEAM_NUMBER = Archipelago.TeamNumber or 0
    if Archipelago.PlayerNumber > -1 then
        for key, _ in pairs(Troll_Lookup) do
            if string.find(string.lower(Archipelago:GetPlayerAlias(PLAYER_ID)), key, 1, true) ~= nil then
                TROLL_PLAYER = true
                break
            end
        end
        if #ALL_LOCATIONS > 0 then
            ALL_LOCATIONS = {}
        end
        for _, value in pairs(Archipelago.MissingLocations) do
            table.insert(ALL_LOCATIONS, #ALL_LOCATIONS + 1, value)
        end

        for _, value in pairs(Archipelago.CheckedLocations) do
            table.insert(ALL_LOCATIONS, #ALL_LOCATIONS + 1, value)
        end
        HINTS_ID = "_read_hints_"..TEAM_NUMBER.."_"..PLAYER_ID
        Archipelago:SetNotify({HINTS_ID})
        Archipelago:Get({HINTS_ID})
    end


    -- print(Archipelago.Seed)
    local seed_base = (Archipelago.Seed or tostring(#ALL_LOCATIONS)).."_"..Archipelago.TeamNumber.."_"..Archipelago.PlayerNumber
    if ROOM_SEED == "default" or ROOM_SEED ~= seed_base then -- seed is default or from previous connection

        ROOM_SEED = seed_base --something like 2345_0_12
        for _, custom_item_code in pairs({"manual_location_storage"}) do -- add more to the table if you created more storage cache items
            local custom_storage_item = Tracker:FindObjectForCode(custom_item_code).ItemState
            if custom_storage_item then
                if #custom_storage_item.MANUAL_LOCATIONS > 10 then
                    custom_storage_item.MANUAL_LOCATIONS[custom_storage_item.MANUAL_LOCATIONS_ORDER[1]] = nil
                    table.remove(custom_storage_item.MANUAL_LOCATIONS_ORDER, 1)
                end
                if custom_storage_item.MANUAL_LOCATIONS[ROOM_SEED] == nil then
                    custom_storage_item.MANUAL_LOCATIONS[ROOM_SEED] = {}
                    table.insert(custom_storage_item.MANUAL_LOCATIONS_ORDER, ROOM_SEED)
                end
            end
        end
    else -- seed is from previous connection
        -- do nothing
    end
end

function onClear(slot_data)
    MANUAL_CHECKED = false
    local custom_storage_item = Tracker:FindObjectForCode("manual_location_storage").ItemState
    if custom_storage_item == nil then
        CreateLuaManualStorageItem("manual_location_storage")
        custom_storage_item = Tracker:FindObjectForCode("manual_location_storage").ItemState
    end
    -- repeat that here for every cache-storage item you create just to be save
    
    preOnClear()
    
    ScriptHost:RemoveWatchForCode("StateChanged")
    ScriptHost:RemoveOnLocationSectionHandler("location_section_change_handler")
    --SLOT_DATA = slot_data
    CUR_INDEX = -1
    -- reset locations
    for _, location_array in pairs(LOCATION_MAPPING) do
        for _, location in pairs(location_array) do
            if location then
                local location_obj = Tracker:FindObjectForCode(location)
                if location_obj then
                    if location:sub(1, 1) == "@" then
                        if custom_storage_item.MANUAL_LOCATIONS[ROOM_SEED][location_obj.FullID] then
                            location_obj.AvailableChestCount = custom_storage_item.MANUAL_LOCATIONS[ROOM_SEED][location_obj.FullID]
                        else
                            location_obj.AvailableChestCount = location_obj.ChestCount
                        end
                    else
                        location_obj.Active = false
                    end
                end
            end
        end
    end
    -- reset items
    for _, item_array in pairs(ITEM_MAPPING) do
        for _, item_pair in pairs(item_array) do
            item_code = item_pair[1]
            item_type = item_pair[2]
            -- print("on clear", item_code, item_type)
            local item_obj = Tracker:FindObjectForCode(item_code)
            if item_obj then
                if item_obj.Type == "toggle" then
                    item_obj.Active = false
                elseif item_obj.Type == "progressive" then
                    item_obj.CurrentStage = 0
                elseif item_obj.Type == "consumable" then
                    if item_obj.MinCount then
                        item_obj.AcquiredCount = item_obj.MinCount
                    else
                        item_obj.AcquiredCount = 0
                    end
                elseif item_obj.Type == "progressive_toggle" then
                    item_obj.CurrentStage = 0
                    item_obj.Active = false
                end
            end
        end
    end
    PLAYER_ID = Archipelago.PlayerNumber or -1
    TEAM_NUMBER = Archipelago.TeamNumber or 0
    SLOT_DATA = slot_data
    
    ResetCustomItems()
    autoFill()

    if Archipelago.PlayerNumber > -1 then
        if #ALL_LOCATIONS > 0 then
            ALL_LOCATIONS = {}
        end
        for _, value in pairs(Archipelago.MissingLocations) do
            table.insert(ALL_LOCATIONS, #ALL_LOCATIONS + 1, value)
        end

        for _, value in pairs(Archipelago.CheckedLocations) do
            table.insert(ALL_LOCATIONS, #ALL_LOCATIONS + 1, value)
        end

        HINTS_ID = "_read_hints_"..TEAM_NUMBER.."_"..PLAYER_ID
        Archipelago:SetNotify({HINTS_ID})
        Archipelago:Get({HINTS_ID})
    end
    ScriptHost:AddOnFrameHandler("load handler", OnFrameHandler)
    MANUAL_CHECKED = true
end

function onItem(index, item_id, item_name, player_number)
    if index <= CUR_INDEX then
        return
    end
    local is_local = player_number == Archipelago.PlayerNumber
    CUR_INDEX = index;
    local item = ITEM_MAPPING[item_id]
    if not item or not item[1] then
        --print(string.format("onItem: could not find item mapping for id %s", item_id))
        return
    end
    for _, item_pair in pairs(item) do
        item_code = item_pair[1]
        item_type = item_pair[2]
        local item_obj = Tracker:FindObjectForCode(item_code)
        if item_obj then
            if item_obj.Type == "toggle" then
                -- print("toggle")
                item_obj.Active = true
            elseif item_obj.Type == "progressive" then
                -- print("progressive")
                if item_obj.Active == true then
                    item_obj.CurrentStage = item_obj.CurrentStage + 1
                else
                    item_obj.Active = true
                end
            elseif item_obj.Type == "consumable" then
                -- print("consumable")
                item_obj.AcquiredCount = item_obj.AcquiredCount + item_obj.Increment * (tonumber(item_pair[3]) or 1)
            elseif item_obj.Type == "progressive_toggle" then
                -- print("progressive_toggle")
                if item_obj.Active then
                    item_obj.CurrentStage = item_obj.CurrentStage + 1
                else
                    item_obj.Active = true
                end
            end

            -- Update equipment counts
            AddEquipmentAvailability(item_code)
        else
            print(string.format("onItem: could not find object for code %s", item_code[1]))
        end
    end
end

--called when a location gets cleared
function onLocation(location_id, location_name)
    MANUAL_CHECKED = false
    local location_array = LOCATION_MAPPING[location_id]
    if not location_array or not location_array[1] then
        print(string.format("onLocation: could not find location mapping for id %s", location_id))
        return
    end

    for _, location in pairs(location_array) do
        local location_obj = Tracker:FindObjectForCode(location)
        -- print(location, location_obj)
        if location_obj then
            if location:sub(1, 1) == "@" then
                location_obj.AvailableChestCount = location_obj.AvailableChestCount - 1
            else
                location_obj.Active = true
            end
        else
            print(string.format("onLocation: could not find location_object for code %s", location))
        end
    end
    MANUAL_CHECKED = true
end

function ResetCustomItems()
    
    local all_equipment = Tracker:FindObjectForCode("AllEquipment")
    if all_equipment then
        all_equipment.AcquiredCount = 0
    end

    for char_index, character in pairs(CHARACTER_INDEX_TO_NAME) do
        -- All Equipment
        local all_equipment = Tracker:FindObjectForCode("All".. character .. "Equipment")
        if all_equipment then
            all_equipment.AcquiredCount = 0
        end

        for episode = 1, 6 do
            -- Overall Equipment
            local overall_equipment = Tracker:FindObjectForCode(character .. "Episode" .. episode .. "Equipment")
            if overall_equipment then
                overall_equipment.AcquiredCount = 0
            end

            -- Chest Equipment
            local chest_equipment = Tracker:FindObjectForCode(character .. "Episode" .. episode .. "ChestEquipment")
            if chest_equipment then 
                chest_equipment.AcquiredCount = 0
            end

            -- Shop Equipment
            local shop_equipment = Tracker:FindObjectForCode(character .. "Episode" .. episode .. "ShopEquipment")
            if shop_equipment then
                shop_equipment.AcquiredCount = 0
            end

            -- Trade Equipment
            local trade_equipment = Tracker:FindObjectForCode(character .. "Episode" .. episode .. "TradeEquipment")
            if trade_equipment then
                trade_equipment.AcquiredCount = 0
            end
        end
    end
end

-- this Autofill function is meant as an example on how to do the reading from slotdata and mapping the values to 
-- your own settings
function autoFill()
    if SLOT_DATA == nil  then
        print("its fucked")
        return
    end
    -- print(dump_table(SLOT_DATA))

    -- Checks per chest
    if SLOT_DATA["checks_per_chest"] then
        local checks_per_chest = Tracker:FindObjectForCode("checksperchest")
        if checks_per_chest then
            checks_per_chest.AcquiredCount = SLOT_DATA["checks_per_chest"]
        end
    end

    -- Checks per shop
    if SLOT_DATA["checks_per_shop"] then
        local checks_per_shop = Tracker:FindObjectForCode("checkspershop")
        if checks_per_shop then
            checks_per_shop.AcquiredCount = SLOT_DATA["checks_per_shop"]
        end
    end

    -- Checks per trade
    if SLOT_DATA["checks_per_trade"] then
        local checks_per_trade = Tracker:FindObjectForCode("checkspertrade")
        if checks_per_trade then
            checks_per_trade.AcquiredCount = SLOT_DATA["checks_per_trade"]
        end
    end


    -- Levelsanity (T/F)
    if SLOT_DATA["levelsanity"] then
        local levelsanity = Tracker:FindObjectForCode("levelsanity")
        if levelsanity then
            levelsanity.Active = SLOT_DATA["levelsanity"]
        end
    end

    -- Episode progression (0 = vanilla, 1 = open-world)
    if SLOT_DATA["episode_progression"] then
        local episode_progression = Tracker:FindObjectForCode("episodeprogression")
        if episode_progression then
            episode_progression.CurrentStage = SLOT_DATA["episode_progression"]
        end
    end

    -- Equipment Availability (0 = vanilla, 1 = open)
    if SLOT_DATA["equipment_availability"] then
        local equipment_availability = Tracker:FindObjectForCode("equipmentavailability")
        if equipment_availability then
            equipment_availability.CurrentStage = SLOT_DATA["equipment_availability"]
        end
    end

    -- Use equipment from any character (T/F)
    if SLOT_DATA["use_equipment_from_any_character"] then
        local use_equipment_from_any_character = Tracker:FindObjectForCode("useequipmentfromanycharacter")
        if use_equipment_from_any_character then
            use_equipment_from_any_character.Active = SLOT_DATA["use_equipment_from_any_character"]
        end
    end

    -- Split Dice
    if SLOT_DATA["split_dice"] then
        local split_dice = Tracker:FindObjectForCode("splitdice")
        if split_dice then
            split_dice.Active = SLOT_DATA["split_dice"]
            if split_dice.Active then
                -- Dice shards per die
                if SLOT_DATA["dice_shards_per_die"] then
                    local dice_shards_per_die = Tracker:FindObjectForCode("diceshardsperdie")
                    if dice_shards_per_die then
                        dice_shards_per_die.AcquiredCount = SLOT_DATA["dice_shards_per_die"]
                    end
                end

                -- Bonus dice shards
                if SLOT_DATA["spare_dice_shards"] then
                    local bonus_dice_shards = Tracker:FindObjectForCode("bonusdiceshards")
                    if bonus_dice_shards then
                        bonus_dice_shards.AcquiredCount = SLOT_DATA["spare_dice_shards"]
                    end
                end
            else
                -- Dice shards per die
                if SLOT_DATA["dice_shards_per_die"] then
                    local dice_shards_per_die = Tracker:FindObjectForCode("diceshardsperdie")
                    if dice_shards_per_die then
                        dice_shards_per_die.AcquiredCount = 0
                    end
                end

                -- Bonus dice shards
                if SLOT_DATA["spare_dice_shards"] then
                    local bonus_dice_shards = Tracker:FindObjectForCode("bonusdiceshards")
                    if bonus_dice_shards then
                        bonus_dice_shards.AcquiredCount = 0
                    end
                end
            end
        end
    end

    -- Goal
    if SLOT_DATA["goal"] then
        local goal = Tracker:FindObjectForCode("goal")
        if goal then
            goal.CurrentStage = SLOT_DATA["goal"]
            if goal.CurrentStage == 1 and SLOT_DATA["episode_goal"] then
                local episode_goal = Tracker:FindObjectForCode("episodegoal")
                if episode_goal then
                    episode_goal.AcquiredCount = SLOT_DATA["episode_goal"]
                end
            end
        end
    end

    -- Character
    if SLOT_DATA["character"] then
        local characterwarrior = Tracker:FindObjectForCode("characterwarrior")
        if characterwarrior then
            characterwarrior.Active = has_value(SLOT_DATA["character"], "Warrior")
        end
        
        local characterthief = Tracker:FindObjectForCode("characterthief")
        if characterthief then
            characterthief.Active = has_value(SLOT_DATA["character"], "Thief")
        end
        
        local characterrobot = Tracker:FindObjectForCode("characterrobot")
        if characterrobot then
            characterrobot.Active = has_value(SLOT_DATA["character"], "Robot")
        end
        
        local characterinventor = Tracker:FindObjectForCode("characterinventor")
        if characterinventor then
            characterinventor.Active = has_value(SLOT_DATA["character"], "Inventor")
        end
        
        local characterwitch = Tracker:FindObjectForCode("characterwitch")
        if characterwitch then
            characterwitch.Active = has_value(SLOT_DATA["character"], "Witch")
        end
        
        local characterjester = Tracker:FindObjectForCode("characterjester")
        if characterjester then
            characterjester.Active = has_value(SLOT_DATA["character"], "Jester")
        end
    end

end

function has_value (tab, val)
    for index, value in ipairs(tab) do
        if value == val then
            return true
        end
    end

    return false
end

function AddEquipmentAvailability(equipment)
    local all_equipment = Tracker:FindObjectForCode("AllEquipment")
    if all_equipment and next(EQUIPMENT_MAPPING[equipment]) ~= nil then
        all_equipment.AcquiredCount = all_equipment.AcquiredCount + 1
    end

    local use_equipment_from_any_character = Tracker:FindObjectForCode("useequipmentfromanycharacter")

    for _, character_name in ipairs(CHARACTER_INDEX_TO_NAME) do
        local all_character_equipment = Tracker:FindObjectForCode("All" .. character_name .. "Equipment")
        if (all_character_equipment and next(EQUIPMENT_MAPPING[equipment][character_name]['episode']) ~= nil)
            or (all_character_equipment and use_equipment_from_any_character and use_equipment_from_any_character.Active) then
            all_character_equipment.AcquiredCount = all_character_equipment.AcquiredCount + 1
        end

        for i = 1, 6 do
            AddEpisodeEquipmentAvailability(equipment, character_name, i)
        end
    end

end

function AddEpisodeEquipmentAvailability(equipment, character, episode)
    local eq = EQUIPMENT_MAPPING[equipment][character]

    local is_equipment_open = false
    local equipment_availability = Tracker:FindObjectForCode("equipmentavailability")
    if not equipment_availability then
        return
    else
        is_equipment_open = equipment_availability.CurrentStage == 1
    end
    
    local use_equipment_from_any_character = Tracker:FindObjectForCode("useequipmentfromanycharacter")
    if not use_equipment_from_any_character then
        return
    end

    if not (next(eq['episode']) ~= nil) and not use_equipment_from_any_character.Active then
        return
    end
    
    if not is_equipment_open and (not eq or not eq['episode']) then
        return
    end

    if not is_equipment_open and not has_value(eq['episode'], episode) then
        return
    end

    -- Overall Equipment
    local overall_equipment = Tracker:FindObjectForCode(character .. "Episode" .. episode .. "Equipment")
    if overall_equipment then
        overall_equipment.AcquiredCount = overall_equipment.AcquiredCount + 1
    end

    -- Chest Equipment
    if is_equipment_open or has_value(eq['location_types'], 'chest') then
        local chest_equipment = Tracker:FindObjectForCode(character .. "Episode" .. episode .. "ChestEquipment")
        if chest_equipment then 
            chest_equipment.AcquiredCount = chest_equipment.AcquiredCount + 1
        end
    end

    -- Shop Equipment
    if is_equipment_open or has_value(eq['location_types'], 'shop') then
        local shop_equipment = Tracker:FindObjectForCode(character .. "Episode" .. episode .. "ShopEquipment")
        if shop_equipment then
            shop_equipment.AcquiredCount = shop_equipment.AcquiredCount + 1
        end
    end

    -- Trade Equipment
    if is_equipment_open or has_value(eq['location_types'], 'trade') then
        local trade_equipment = Tracker:FindObjectForCode(character .. "Episode" .. episode .. "TradeEquipment")
        if trade_equipment then
            trade_equipment.AcquiredCount = trade_equipment.AcquiredCount + 1
        end
    end
end

function OnNotify(key, value, old_value)
    print("OnNotify", key, value, old_value)
    if value ~= old_value and key == HINTS_ID then
        Tracker.BulkUpdate = true
        for _, hint in ipairs(value) do
            if hint.finding_player == Archipelago.PlayerNumber then
                if hint.status == 0 then
                    UpdateHints(hint.location, 100+hint.item_flags)
                else
                    UpdateHints(hint.location, hint.status)
                end
            end
        end
        Tracker.BulkUpdate = false
    end
end

function OnNotifyLaunch(key, value)
    if key == HINTS_ID then
        Tracker.BulkUpdate = true
        for _, hint in ipairs(value) do
            if hint.finding_player == Archipelago.PlayerNumber then
                if hint.status == 0 then
                    UpdateHints(hint.location, 100+hint.item_flags)
                else
                    UpdateHints(hint.location, hint.status)
                end
            end
        end
        Tracker.BulkUpdate = false
    end
end

function UpdateHints(locationID, status) -->
    if Highlight then
        -- print(locationID, status)
        local location_table = LOCATION_MAPPING[locationID]
        for _, location in ipairs(location_table) do
            if location:sub(1, 1) == "@" then
                local obj = Tracker:FindObjectForCode(location)

                if obj then
                    if TROLL_PLAYER and HIGHLIGHT_LEVEL[status] == Highlight.Avoid then
                        obj.Highlight = HIGHLIGHT_LEVEL[30]
                    else
                        obj.Highlight = HIGHLIGHT_LEVEL[status]
                    end
                else
                    print(string.format("No object found for code: %s", location))
                end
            end
        end
    end
end


-- ScriptHost:AddWatchForCode("settings autofill handler", "autofill_settings", autoFill)
-- Archipelago:AddClearHandler("clear handler", onClearHandler)
-- Archipelago:AddItemHandler("item handler", onItem)
-- Archipelago:AddLocationHandler("location handler", onLocation)

-- Archipelago:AddSetReplyHandler("notify handler", OnNotify)
-- Archipelago:AddRetrievedHandler("notify launch handler", OnNotifyLaunch)



--doc
--hint layout
-- {
--     ["receiving_player"] = 1,
--     ["class"] = Hint,
--     ["finding_player"] = 1,
--     ["location"] = 67361,
--     ["found"] = false,
--     ["item_flags"] = 2, --bitflag --> 0=filler, 1=progression, 2=useful, 4=trap
--     ["status"] = 40, --bitflag --> 0=Unspecified, 10=NoPriority, 20=Avoid, 30=Priority, 40=None
--     ["entrance"] = ,
--     ["item"] = 66062,
-- } 
