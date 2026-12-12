local _, RSTATS = ...

RSTATS.CurrencyTracker = RSTATS.CurrencyTracker or {}
local CurrencyTracker = RSTATS.CurrencyTracker

local HONOR_CURRENCY_ID = 1792
local CONQUEST_CURRENCY_ID = 1602

-- Some clients omit Enum.CurrencySource. Use the documented event IDs there.
local currencySource = Enum and Enum.CurrencySource
local ACCOUNT_TRANSFER = (currencySource and currencySource.AccountTransfer) or 65
local ITEM_REFUND = (currencySource and currencySource.ItemRefund) or 2

local function GetPlayerKey()
    return UnitName("player") .. "-" .. GetRealmName()
end

local function GetPlayerDB()
    RSTATS.Database = RSTATS.Database or {}
    local key = GetPlayerKey()
    RSTATS.Database[key] = RSTATS.Database[key] or {}
    return RSTATS.Database[key]
end

local function GetHonorSeason(quantity, change)
    local db = GetPlayerDB()
    local season = GetCurrentArenaSeason()
    local record = db.seasonHonor

    -- Zero indicates off-season. Keep the last season until a new one begins.
    if not record then
        record = { id = season or 0, earned = 0 }
        db.seasonHonor = record
    elseif season and season > 0 and season ~= record.id then
        record = { id = season, earned = 0, initialized = true }
        db.seasonHonor = record
    end

    -- Seed new characters and untracked v3.356 totals once, even if the balance is zero.
    if not record.initialized then
        if record.earned > 0 then
            record.initialized = true
        else
            if quantity == nil then
                local info = C_CurrencyInfo.GetCurrencyInfo(HONOR_CURRENCY_ID)
                quantity = info and info.quantity
            end
            if quantity ~= nil then
                -- The event balance already includes this transaction.
                record.earned = math.max(0, quantity - (change or 0))
                record.initialized = true
            end
        end
    end
    return record
end

local function RecordHonorGain(quantity, change, source)
    local record = GetHonorSeason(quantity, change)
    if not change or change <= 0 then return end
    if source == ACCOUNT_TRANSFER or source == ITEM_REFUND then
        return
    end

    record.earned = record.earned + change
end

local function FormatCap(info)
    if not info or info.maxQuantity == nil then return "-" end
    if info.maxQuantity > 0 then return tostring(info.maxQuantity), info.maxQuantity end
    return "∞"
end

CurrencyTracker.totalsLabel = "Current / Cap / Total"

function CurrencyTracker:GetCurrencySummary()
    local honorInfo = C_CurrencyInfo.GetCurrencyInfo(HONOR_CURRENCY_ID)
    local conquestInfo = C_CurrencyInfo.GetCurrencyInfo(CONQUEST_CURRENCY_ID)
    local honorCurrent = honorInfo and (tonumber(honorInfo.quantity) or 0) or 0
    local honorSeason = GetHonorSeason(honorInfo and honorInfo.quantity).earned
    local honorIconFileID = honorInfo and honorInfo.iconFileID or nil
    local conquestCurrent = conquestInfo and (tonumber(conquestInfo.quantity) or 0) or 0
    local conquestSeason = conquestInfo and (tonumber(conquestInfo.totalEarned) or 0) or 0
    local conquestIconFileID = conquestInfo and conquestInfo.iconFileID or nil
    local honorCap, honorMax = FormatCap(honorInfo)
    local conquestCap, conquestMax = FormatCap(conquestInfo)
    return {
        honorText = string.format("%d / %s / %d", honorCurrent, honorCap, honorSeason),
        conquestText = string.format("%d / %s / %d", conquestCurrent, conquestCap, conquestSeason),
        honorCurrent = honorCurrent,
        honorCap = honorCap,
        honorMax = honorMax,
        honorSeason = honorSeason,
        honorIconFileID = honorIconFileID,
        conquestCurrent = conquestCurrent,
        conquestCap = conquestCap,
        conquestMax = conquestMax,
        conquestSeason = conquestSeason,
        conquestIconFileID = conquestIconFileID,
    }
end

local function GetCurrencyData(currencyID)
    if not C_CurrencyInfo or not C_CurrencyInfo.GetCurrencyInfo then
        return nil
    end

    local info = C_CurrencyInfo.GetCurrencyInfo(currencyID)
    if not info then
        return nil
    end

    return {
        name = info.name or "",
        quantity = tonumber(info.quantity) or 0,
        quantityEarnedThisWeek = tonumber(info.quantityEarnedThisWeek) or 0,
        totalEarned = tonumber(info.totalEarned) or 0,
        maxQuantity = tonumber(info.maxQuantity) or 0,
        maxWeeklyQuantity = tonumber(info.maxWeeklyQuantity) or 0,
        canEarnPerWeek = info.canEarnPerWeek and true or false,
        iconFileID = info.iconFileID,
    }
end

local function IsCurrencyCapped(info)
    if not info then
        return false
    end

    if info.maxQuantity > 0 and info.quantity >= info.maxQuantity then
        return true
    end

    if info.maxWeeklyQuantity > 0 and info.quantityEarnedThisWeek >= info.maxWeeklyQuantity then
        return true
    end

    return false
end

local function UpdateBar(bar, current, maximum, total, text)
    local limit = maximum or (total > 0 and total or math.max(1, current))
    bar:SetMinMaxValues(0, limit)
    bar:SetValue(math.min(current, limit))
    bar.text:SetText(text)
end

local function SetStatusBarMask(statusBar, atlas, point, x, y)
    if not statusBar then
        return
    end

    local texture = statusBar:GetStatusBarTexture()
    if not texture or not texture.AddMaskTexture then
        return
    end

    local mask = statusBar:CreateMaskTexture(nil, "OVERLAY")
    mask:SetAtlas(atlas, true)
    mask:SetPoint(point, x, y)
    texture:AddMaskTexture(mask)
    statusBar._rsMask = mask
end

local function CreateTrackedBar(parent, width, height, point, relativeTo, relativePoint, x, y, r, g, b)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(width, height)
    bar:SetPoint(point, relativeTo, relativePoint, x, y)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:SetStatusBarColor(r, g, b)

    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.45)

    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.text:SetFont(GetUnicodeSafeFont(), 6, "OUTLINE")
    bar.text:SetPoint("CENTER", bar, "CENTER", 0, 0.25)
    bar.text:SetWidth(width - 6)
    bar.text:SetJustifyH("CENTER")

    return bar
end

function CurrencyTracker:Refresh()
    if not self.frame then
        return
    end

    local currency = self:GetCurrencySummary()
    if self.frame.portrait then
        SetPortraitTexture(self.frame.portrait, "player")
    end

    UpdateBar(self.frame.honorBar, currency.honorCurrent, currency.honorMax,
        currency.honorSeason, currency.honorText)
    -- Blizzard measures capped Conquest progress against cumulative earnings.
    local progress = currency.conquestMax and currency.conquestSeason or currency.conquestCurrent
    UpdateBar(self.frame.conquestBar, progress, currency.conquestMax,
        currency.conquestSeason, currency.conquestText)
end

function CurrencyTracker:Create(parent)
    if self.frame then
        self.frame:SetParent(parent)
        self.frame:Show()
        self:Refresh()
        return self.frame
    end

    local f = CreateFrame("Frame", "RatedStatsCurrencyTrackerFrame", parent)
    f:SetSize(174, 75)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", 29, -84)
    f:SetFrameStrata(parent:GetFrameStrata())
    f:SetFrameLevel((parent:GetFrameLevel() or 1) + 20)

    f.container = CreateFrame("Frame", nil, f)
    f.container:SetAllPoints()

    f.portrait = f.container:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.portrait:SetSize(45, 45)
    f.portrait:SetPoint("TOPLEFT", 18, -14)

    f.portraitMask = f.container:CreateMaskTexture(nil, "BACKGROUND", nil, 2)
    f.portraitMask:SetAtlas("UI-HUD-UnitFrame-Player-Portrait-Mask", true)
    f.portraitMask:SetSize(45, 45)
    f.portraitMask:SetPoint("TOPLEFT", 18, -14)
    f.portrait:AddMaskTexture(f.portraitMask)

    f.frameTexture = f.container:CreateTexture(nil, "BACKGROUND", nil, 3)
    f.frameTexture:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn", true)
    f.frameTexture:SetScale(0.75)
    f.frameTexture:SetPoint("CENTER", f, "CENTER", 0, 0)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetFont(GetUnicodeSafeFont(), 8, "OUTLINE")
    f.title:SetWidth(90)
    f.title:SetJustifyH("LEFT")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 64, -20)
    f.title:SetText("Honor and Conquest")

    f.totalsLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.totalsLabel:SetFont(GetUnicodeSafeFont(), 8, "OUTLINE")
    f.totalsLabel:SetWidth(93)
    f.totalsLabel:SetJustifyH("CENTER")
    f.totalsLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 62, -7)
    f.totalsLabel:SetText(self.totalsLabel)

    f.honorBar = CreateTrackedBar(f, 95, 15, "TOPLEFT", f, "TOPLEFT", 62, -30, 0.85, 0.18, 0.18)
    SetStatusBarMask(f.honorBar, "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health-Mask", "TOPLEFT", -1, 3)

    f.conquestBar = CreateTrackedBar(f, 95, 8, "TOPLEFT", f, "TOPLEFT", 62, -47, 1.00, 0.82, 0.00)
    SetStatusBarMask(f.conquestBar, "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask", "TOPLEFT", -1, 1)

    self.frame = f
    self:Refresh()

    return f
end

function CurrencyTracker:HandleCapReminder()
    local db = GetPlayerDB()
    db.currencyCapReminderCounter = db.currencyCapReminderCounter or {}

    local tracked = {
        [HONOR_CURRENCY_ID] = GetCurrencyData(HONOR_CURRENCY_ID),
        [CONQUEST_CURRENCY_ID] = GetCurrencyData(CONQUEST_CURRENCY_ID),
    }

    for currencyID, info in pairs(tracked) do
        if IsCurrencyCapped(info) then
            db.currencyCapReminderCounter[currencyID] = (db.currencyCapReminderCounter[currencyID] or 0) + 1

            local counter = db.currencyCapReminderCounter[currencyID]

            if counter == 1 or counter % 5 == 0 then
                print(
                    RSTATS:ColorText("Rated Stats: ")
                    .. "|cffffffff"
                    .. (info.name or "Currency")
                    .. " is capped, spend now on gear, recipes, sockets or transfer to an alt!|r"
                )
            end
        else
            db.currencyCapReminderCounter[currencyID] = 0
        end
    end
end

do
    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
    eventFrame:RegisterEvent("PVP_MATCH_COMPLETE")

    eventFrame:SetScript("OnEvent", function(_, event, currencyID, quantity, change, source)
        if event == "PLAYER_ENTERING_WORLD" then
            GetHonorSeason()
            C_Timer.After(2, function()
                if CurrencyTracker then
                    CurrencyTracker:Refresh()
                end
            end)
            return
        end

        if event == "CURRENCY_DISPLAY_UPDATE" then
            if currencyID == HONOR_CURRENCY_ID and IsLoggedIn() then
                RecordHonorGain(quantity, change, source)
            end
            if not currencyID or currencyID == HONOR_CURRENCY_ID or currencyID == CONQUEST_CURRENCY_ID then
                CurrencyTracker:Refresh()
            end
            return
        end

        if event == "PVP_MATCH_COMPLETE" then
            C_Timer.After(2, function()
                CurrencyTracker:Refresh()
                CurrencyTracker:HandleCapReminder()
            end)
        end
    end)
end
