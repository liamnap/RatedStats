local _, RSTATS = ...
local eventFrame = CreateFrame("Frame")
local COLOR_HEX = "b69e86"

eventFrame:RegisterEvent("ADDON_LOADED")

local function MinimapSettings()
    -- Match LoadData even when UnitFullName returns an empty realm during login.
    local name, realm = UnitName("player"), GetRealmName()
    if not name or name == "" or not realm or realm == "" then return end

    local key = name .. "-" .. realm
    local db = RSTATS.Database
    db[key] = db[key] or {}
    local char = db[key]
    char.modules = char.modules or {}
    if not char.minimap then
        -- Older versions could store the button under a normalized realm name.
        local oldRealm = GetNormalizedRealmName()
        local old = oldRealm and oldRealm ~= "" and db[name .. "-" .. oldRealm]
        local previous = old and old.minimap
        char.minimap = {
            hide = previous and previous.hide or false,
            minimapPos = previous and previous.minimapPos or 220,
        }
    end
    return char.minimap
end

local function PlaceOnMinimap(btn, angle)
    if not Minimap or not Minimap.GetWidth then return end
    angle = tonumber(angle) or 220
    local radius = (Minimap:GetWidth() / 2) + 6
    local rad = math.rad(angle)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
end

function RSTATS:InitializeMinimapIcon()
    local mm = MinimapSettings()
    if not mm then return end
    if RSTATS.MinimapButton then
        if mm.hide then
            RSTATS.MinimapButton:Hide()
        else
            RSTATS.MinimapButton:Show()
            PlaceOnMinimap(RSTATS.MinimapButton, mm.minimapPos)
        end
        return
    end

    local btn = CreateFrame("Button", "RatedStats_MinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:EnableMouse(true)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")

    -- Blizzard-style minimap button visuals: background + border + masked icon.
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetAllPoints(btn)
    btn.bg = bg

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    -- The tracking border texture is meant to be larger than the 32x32 button.
    -- If you SetAllPoints it, you shrink the ring and it looks wrong.
    border:ClearAllPoints()
    border:SetPoint("CENTER", btn, "CENTER", 10.5, -10.5)
    border:SetSize(54, 54)
    btn.border = border

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\RatedStats\\RatedStats.tga")
    -- Inset so it sits inside the border ring (matches other minimap buttons).
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 6, -6)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -6, 6)
    btn.icon = icon

    -- Circular-ish mask so the icon doesn't look like a hard square.
    local mask = btn:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    btn.iconMask = mask

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(btn)
    hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    hl:SetBlendMode("ADD")

    btn:SetScript("OnClick", function(_, button)
        if button == "LeftButton" then
            if RSTATS and RSTATS.Config and RSTATS.Config.Toggle then
                RSTATS.Config:Toggle()
            end
            return
        end

        -- RightButton
        if IsShiftKeyDown() and RSTATS and RSTATS.OpenSettings then
            RSTATS:OpenSettings()
            return
        end

        local module = "RatedStats_Achiev"
        local state = C_AddOns.GetAddOnEnableState(module, nil)
        if state > 0 then
            C_AddOns.DisableAddOn(module)
            print("RatedStats: Achiev module disabled. Reload required.")
        else
            C_AddOns.EnableAddOn(module)
            C_AddOns.LoadAddOn(module)
            print("RatedStats: Achiev module enabled.")
        end
        ReloadUI()
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(string.format("|cff%s%s|r", COLOR_HEX, "Rated Stats"))
        GameTooltip:AddLine(string.format("|cff%s%s|r to open your Rated Stats history.", COLOR_HEX, "Left-click"))

        local module = "RatedStats_Achiev"
        local enabled = (C_AddOns.GetAddOnEnableState(module, nil) > 0)
        local stateText = enabled and "|cff00ff00Enabled|r" or "|cffff0000Disabled|r"
        GameTooltip:AddLine(string.format("|cff%sRight-click|r to toggle Achievements Tracking: %s", COLOR_HEX, stateText))
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("|cff%sShift+Right-click|r for Settings", COLOR_HEX))

        if RSTATS.CurrencyTracker and RSTATS.CurrencyTracker.GetCurrencySummary then
            local currency = RSTATS.CurrencyTracker:GetCurrencySummary()
            local honorIcon = currency.honorIconFileID and ("|T" .. currency.honorIconFileID .. ":14:14:0:0|t ") or ""
            local conquestIcon = currency.conquestIconFileID and ("|T" .. currency.conquestIconFileID .. ":14:14:0:0|t ") or ""

            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format("|cff%s%s|r", COLOR_HEX, "Honor and Conquest Tracking"))
            GameTooltip:AddDoubleLine(
                honorIcon .. string.format("|cff%s%s|r", COLOR_HEX, "Honor"),
                string.format("%d / %d / %d", currency.honorCurrent, currency.honorWeekly, currency.honorSeason),
                1, 1, 1,
                1, 1, 1
            )
            GameTooltip:AddDoubleLine(
                conquestIcon .. string.format("|cff%s%s|r", COLOR_HEX, "Conquest"),
                string.format("%d / %d / %d", currency.conquestCurrent, currency.conquestWeekly, currency.conquestSeason),
                1, 1, 1,
                1, 1, 1
            )
            GameTooltip:AddDoubleLine(
                " ",
                "Current / Weekly / Total",
                1, 1, 1,
                0.7, 0.7, 0.7
            )
        end
        
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local function UpdatePosition(s)
        local settings = MinimapSettings()
        if not settings then return end
        local mx, my = Minimap:GetCenter()
        if not mx or not my then return end

        local cx, cy = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        cx, cy = cx / scale, cy / scale

        local dx, dy = (cx - mx), (cy - my)
        local ang = math.deg(math.atan2(dy, dx))
        if ang < 0 then ang = ang + 360 end

        settings.minimapPos = ang
        PlaceOnMinimap(s, ang)
    end

    btn:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", UpdatePosition)
    end)

    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        UpdatePosition(self)
    end)

    RSTATS.MinimapButton = btn

    if mm.hide then
        btn:Hide()
    else
        btn:Show()
        PlaceOnMinimap(btn, mm.minimapPos)
    end
end

eventFrame:SetScript("OnEvent", function(self, event, addonName)
    if event == "ADDON_LOADED" then
        if addonName ~= "RatedStats" then return end
        RSTATS_Database = RSTATS_Database or {}
        RSTATS.Database = RSTATS_Database
        self:UnregisterEvent("ADDON_LOADED")
        self:RegisterEvent("PLAYER_LOGIN")
    else
        self:UnregisterEvent("PLAYER_LOGIN")
    end
    RSTATS:InitializeMinimapIcon()
end)
