-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   RAPS AUTO PLANT - MULTIBOT                                             ║
-- ║   Lucifer Lua v2.86 | UTF-8                                              ║
-- ║   >>> EDIT QUICK CONFIG SAJA <<<                                         ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   ⚡ QUICK CONFIG — EDIT DI SINI                                          ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local QuickConfig = {
    -- ═══ 1. WEBHOOK DISCORD (isi minimal 1) ═══
    MainWebhook   = "",   -- dashboard live per bot
    NotifWebhook  = "",   -- alert: ban, disconnect, storage kosong
    ResultWebhook = "",   -- report world selesai

    -- ═══ 2. SEED STORAGE (wajib untuk refill) ═══
    -- Format: "NAMAWORLD|DOORID" atau "NAMAWORLD:DOORID"
    SeedStorages = {
        -- "SEEDSTORE1|DOOR1",
        -- "SEEDSTORE2|DOOR2",
    },

    -- ═══ 3. WORLD LIST ═══
    WorldFile    = "plant_worlds.txt",   -- file: NAMA:DOOR per baris
    BotsPerWorld = 2,                     -- 2 bot: 1 atas-kiri, 1 bawah-kanan

    -- ═══ 4. SEED ═══
    AutoDetectSeed = true,   -- true = auto deteksi dari tas
    SeedId         = 0,      -- isi kalau AutoDetectSeed = false

    -- ═══ 5. FITUR ON/OFF ═══
    AutoCollect     = true,
    AvoidFireWorlds = true,
    CleanToxicWaste = true,
    AutoSwitchProxy = true,
    ReturnLeftover  = true,
}

local Config = {
    -- PLANTING
    PlantDelayMs    = 120,
    HitDelayMs      = 160,
    CheckTileBefore = true,
    RetryRefused    = true,
    MaxRetryPerTile = 3,
    MaxRefillCount  = 5,

    -- AUTO COLLECT
    CollectRange    = 3,
    CollectInterval = 60,
    IgnoreGems      = false,
    IgnoreEssences  = false,

    -- WORLD QUEUE
    WorldQueueFile    = "plant_queue.txt",
    WorldDoneFile     = "plant_done.txt",
    WorldFailFile     = "plant_failed.txt",
    WorldNukeFile     = "plant_nuked.txt",
    pendingTimeoutMin = 10,

    -- STORAGE
    SeedFullAt      = 200,
    SeedTakeAmount  = 200,

    -- CONNECTION
    DynamicDelay     = true,
    ReEnterIfStuck   = true,
    MaxStuckSec      = 15,
    ReconnectWaitSec = 15,

    -- MULTI-BOT COORDINATION
    PartnerTimeoutSec = 180,   -- tunggu partner max 3 menit
    MaxSweeps         = 5,     -- max sweep ulang

    -- WEBHOOK
    webhookRefreshSec   = 10,
    timezoneOffsetHours = 7,
    timezoneLabel       = "WIB",

    -- FILES
    FileBotStats    = "plant_bot_stats.txt",
    FileActiveWorld = "plant_active_world.txt",
    FileWebhookMsg  = "plant_webhook_msg.txt",
    FileLog         = "plant_log.txt",
    FileQueueLock   = "plant_queue.lock",
}

for k, v in pairs(QuickConfig) do Config[k] = v end

Config.Emoji = {
    online   = "<a:online:1238169279900418180>",
    offline  = "<a:offline:1238169277895278733>",
    alert    = "<a:AttentionAnimated:1191701337071685673>",
    warn     = "<a:alert:1380172534946725938>",
    done     = "<a:Verified:1507378662104764436>",
    bot      = "<a:bot:1445681649726521395>",
    world    = "<a:World:1095730627103441086>",
    seed     = "<a:Sprout:1521529181870231783>",
    time     = "<a:HourglassNotDone:1494430051738062858>",
    ping     = "<a:latency:1186908877783056384>",
    storage  = "<a:Package:1060579117625520228>",
    tree     = "<a:Tree:1234567890123456789>",
    door     = "<a:door:1496121926094033057>",
}

Config.Thumbnail = {
    monitor = "https://cdn.discordapp.com/emojis/958670636434219018.gif",
    alert   = "https://cdn.discordapp.com/emojis/981898314423341116.gif",
    result  = "https://cdn.discordapp.com/emojis/993775478798307368.gif",
}

Config.WebhookProfile = {
    monitor = { name = "{bot} • Plant Monitor", avatar = "https://cdn.discordapp.com/emojis/958670636434219018.png" },
    notif   = { name = "{bot} • Plant Notif",   avatar = "https://cdn.discordapp.com/emojis/981898314423341116.png" },
    result  = { name = "{bot} • Plant Result",  avatar = "https://cdn.discordapp.com/emojis/993775478798307368.png" },
}

local ITEM_WHITE_DOOR    = 6
local ITEM_BEDROCK       = 8
local ITEM_DOOR          = 12
local ITEM_PLATFORM      = 102
local ITEM_ENTRANCE      = 224
local ITEM_SIGNAL_JAMMER = 226

Config.ToxicWasteIds = { 5024, 5026, 5028, 5030, 5032, 5034, 5036, 5038, 5040, 5042, 5044 }

local UNBREAKABLE = { [ITEM_WHITE_DOOR] = true, [ITEM_BEDROCK] = true, [ITEM_SIGNAL_JAMMER] = true, [ITEM_ENTRANCE] = true }
local PASSABLE = { [ITEM_WHITE_DOOR] = true, [ITEM_DOOR] = true, [ITEM_ENTRANCE] = true, [ITEM_PLATFORM] = true }

local BotRngState          = {}
local BotRuntimeData       = {}
local CurrentWorkerBot     = nil
local liveWebhookTick      = nil
local staleMsSinceCheck    = 0
local StorageLockHeartbeat = nil
local ProxyManagerCache    = nil

local luciferSleep = sleep
local function sleep(ms)
    local remaining = tonumber(ms) or 0
    repeat
        local step = math.min(remaining, 200)
        if step > 0 then luciferSleep(step) end
        remaining = remaining - step
        staleMsSinceCheck = staleMsSinceCheck + math.max(step, 1)
        if liveWebhookTick ~= nil and staleMsSinceCheck >= 1000 then
            staleMsSinceCheck = 0
            pcall(liveWebhookTick)
        end
    until remaining <= 0
end

local function Try(fn) local ok, value = pcall(fn); if ok then return value end end
local function removeColorSafe(t) if type(t) ~= "string" then return "" end; return removeColor(t) end
local function Count(id) return Try(function() return getInventory():getItemCount(id) end) or 0 end
local function CurrentWorld() return string.upper(tostring(Try(function() return getWorld().name end) or "")) end
local function GetTile(x, y) local t = getTile(x, y); return t and t.fg or -1 end
local function GetBg(x, y) local t = getTile(x, y); return t and t.bg or -1 end
local function Pos() local me = getLocal(); if not me then return 0, 0 end; return math.floor(me.posx / 32), math.floor(me.posy / 32) end
local function InBounds(x, y) return x >= 0 and x <= 99 and y >= 0 and y <= 59 end

local function getNextBotRandom(bot, minVal, maxVal)
    local key = removeColorSafe(bot.name):upper()
    if BotRngState[key] == nil then
        local hash = 2166136261
        for i = 1, #key do hash = (hash * 16777619 + key:byte(i) * (i * 97)) % 2147483647 end
        BotRngState[key] = hash % 2147483647
        if BotRngState[key] <= 0 then BotRngState[key] = 123456789 end
    end
    BotRngState[key] = (BotRngState[key] * 1103515245 + 12345) % 2147483648
    local span = (maxVal - minVal) + 1
    if span <= 1 then return minVal end
    return minVal + (BotRngState[key] % span)
end

local function perBotFilePath(baseFile, keyName)
    local cleanKey = removeColorSafe(keyName):upper():gsub("[^%w_%-]", "_")
    local stem = baseFile:gsub("%.txt$", "")
    return stem .. "_" .. cleanKey .. ".txt"
end

local function dataRead(fileName) return read(fileName) or "" end
local function dataWrite(fileName, content) return write(fileName, content) end
local function dataAppend(fileName, content) return append(fileName, content) end

local function getKeyValueFromFile(filePath, keyName)
    local fileName = perBotFilePath(filePath, keyName)
    local raw = (dataRead(fileName) or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if raw == "-" or raw == "" then return nil end
    return raw
end

local function setKeyValueInFile(filePath, keyName, valStr)
    local value = (valStr ~= nil and tostring(valStr) ~= "") and tostring(valStr) or "-"
    dataWrite(perBotFilePath(filePath, keyName), value)
end

local function localDate(fmt, t)
    local offset = math.floor((tonumber(Config.timezoneOffsetHours) or 7) * 3600)
    return os.date("!" .. fmt, (t or os.time()) + offset)
end

local function formatDuration(sec)
    sec = math.max(0, math.floor(sec or 0))
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if h > 0 then return string.format("%dj %02dm", h, m) end
    return string.format("%dm %02ds", m, s)
end

local function emo(key) return (Config.Emoji or {})[key] or "" end

local function jsonEscape(s)
    s = tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\r", ""):gsub("\n", "\\n"):gsub("\t", "\\t"):gsub("[\1-\31]", "")
    return s
end
local function jsonStr(s) return '"' .. jsonEscape(s) .. '"' end
local function clip(s, maxLen) s = tostring(s or ""); if #s > maxLen then return s:sub(1, maxLen - 3) .. "..." end; return s end

local function parseWorldEntry(line)
    local clean = (line or ""):gsub("%s+", "")
    if clean == "" then return nil end
    local name, door = clean:match("^([^:|]+)[:|]?(.*)$")
    if name and name ~= "" then return string.upper(name), door or "" end
end

local function isConnected(st) return st == BotStatus.online or st == BotStatus.player_entered or st == BotStatus.high_ping or st == BotStatus.high_load end
local function isBanned(st) return st == BotStatus.account_banned or st == BotStatus.account_suspended or st == BotStatus.location_banned end

local function getOrInitBotData(bot)
    local key = removeColorSafe(bot.name):upper()
    if BotRuntimeData[key] == nil then
        BotRuntimeData[key] = {
            activeWorld    = getKeyValueFromFile(Config.FileActiveWorld, bot.name) or "-",
            activity       = "Inisialisasi...", lastHookTime = 0, msgId = nil,
            oldMsgId       = getKeyValueFromFile(Config.FileWebhookMsg, bot.name),
            hookFails      = 0, startTime = os.time(), worldStart = nil, worldStartWorld = nil,
            seedsPlanted   = 0, treesPlanted = 0, lastPlantTime = 0, stuckSince = nil,
            stuckCheckX    = 0, stuckCheckY = 0, backpackLoaded = false, worldsDone = 0,
            worldsFailed   = 0, disconnectReported = false, banReported = false,
        }
    end
    return BotRuntimeData[key]
end

local function setBotActivity(bot, activityText, targetWorld)
    local data = getOrInitBotData(bot)
    data.activity = activityText
    if targetWorld ~= nil then data.activeWorld = targetWorld; setKeyValueInFile(Config.FileActiveWorld, bot.name, targetWorld) end
    pcall(function() bot.custom_status = activityText end)
end

local function devLog(bot, title, text)
    dataAppend(perBotFilePath("plant_dev_log.txt", bot and bot.name or "-"), localDate("%Y-%m-%d %H:%M:%S") .. "  " .. tostring(title) .. " | " .. tostring(text) .. "\n")
end

local function addHistory(msg) dataAppend(Config.FileLog, string.format("[%s] %s\n", localDate("%H:%M:%S"), tostring(msg))) end
-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   ❌ BAGIAN 6: WORLD QUEUE (MULTIBOT)                                    ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local WorldQueue = {}

function WorldQueue.me(bot) return removeColorSafe(bot.name):upper() end

function WorldQueue.lock(bot)
    local me = WorldQueue.me(bot)
    for _ = 1, 120 do
        local raw = dataRead(Config.FileQueueLock)
        local holder, t = raw:match("^([^|]*)|(%d+)")
        t = tonumber(t) or 0
        if holder == nil or holder == "" or holder == me or (os.time() - t) > 20 then
            dataWrite(Config.FileQueueLock, me .. "|" .. tostring(os.time()))
            sleep(250 + getNextBotRandom(bot, 0, 250))
            if dataRead(Config.FileQueueLock):match("^([^|]*)|") == me then return true end
        end
        sleep(400 + getNextBotRandom(bot, 0, 400))
    end
    return false
end

function WorldQueue.unlock(bot)
    if dataRead(Config.FileQueueLock):match("^([^|]*)|") == WorldQueue.me(bot) then dataWrite(Config.FileQueueLock, "") end
end

function WorldQueue.botDown(name)
    if name == nil or name == "" then return false end
    local ok, b = pcall(getBot, name)
    if not ok or b == nil then return true end
    local st = b.status
    return isBanned(st) or st == BotStatus.offline or st == BotStatus.stopped
end

local function parseQueueLine(line)
    local p = {}
    for part in (line .. "|"):gmatch("([^|]*)|") do p[#p + 1] = part end
    if p[1] == nil or p[1] == "" then return nil end
    return { world = p[1]:upper(), door = p[2] or "", bot = (p[3] or ""):upper(), stage = p[4] or "", time = tonumber(p[5]) or 0, zona = p[6] or "top" }
end

function WorldQueue.readPending()
    local map = {}
    for line in dataRead(Config.WorldQueueFile):gmatch("[^\r\n]+") do
        local r = parseQueueLine(line)
        if r then map[r.world] = r end
    end
    return map
end

function WorldQueue.writePending(map)
    local lines = {}
    for _, r in pairs(map) do
        lines[#lines + 1] = table.concat({ r.world, r.door or "", r.bot or "", r.stage or "", tostring(r.time or 0), r.zona or "top" }, "|")
    end
    dataWrite(Config.WorldQueueFile, table.concat(lines, "\n") .. ((#lines > 0) and "\n" or ""))
end

local function readDoneSet()
    local done = {}
    for line in dataRead(Config.WorldDoneFile):gmatch("[^\r\n]+") do local name = line:match("^([^|]+)"); if name then done[name:upper()] = true end end
    return done
end

local function readFailedSet()
    local failed = {}
    for line in dataRead(Config.WorldFailFile):gmatch("[^\r\n]+") do local name = line:match("^([^|]+)"); if name then failed[name:upper()] = true end end
    return failed
end

local function readNukeSet()
    local nuke = {}
    for line in dataRead(Config.WorldNukeFile):gmatch("[^\r\n]+") do local name = line:match("^([^|]+)"); if name then nuke[name:upper()] = true end end
    return nuke
end

function WorldQueue.readWorldFile()
    local list = {}
    for line in dataRead(Config.WorldFile):gmatch("[^\r\n]+") do
        local name, door = parseWorldEntry(line)
        if name then table.insert(list, { world = name, door = door or "" }) end
    end
    return list
end

local function countBotInWorld(pending, worldName)
    local n = 0
    for _, r in pairs(pending) do
        if r.world == worldName and r.bot ~= "" and not WorldQueue.botDown(r.bot) then n = n + 1 end
    end
    return n
end

function WorldQueue.claim(bot)
    if not WorldQueue.lock(bot) then return nil end
    local me = WorldQueue.me(bot)
    local done, failed, nuke = readDoneSet(), readFailedSet(), readNukeSet()
    local pending = WorldQueue.readPending()

    for world, _ in pairs(pending) do if done[world] or failed[world] or nuke[world] then pending[world] = nil end end

    local chosen, source = nil, nil
    for _, r in pairs(pending) do if r.bot == me then chosen, source = r, "lanjut"; break end end
    if chosen == nil then
        local timeoutSec = (Config.pendingTimeoutMin or 10) * 60
        for _, r in pairs(pending) do
            if (os.time() - r.time) > timeoutSec or WorldQueue.botDown(r.bot) then
                chosen, source = r, "ambil alih dari " .. r.bot; break
            end
        end
    end
    if chosen == nil then
        local worldList = WorldQueue.readWorldFile()
        for _, entry in ipairs(worldList) do
            local w = entry.world
            if not done[w] and not failed[w] and not nuke[w] and pending[w] == nil then
                if countBotInWorld(pending, w) < (Config.BotsPerWorld or 1) then
                    chosen = { world = w, door = entry.door, stage = "mulai", time = os.time() }
                    source = "baru"; break
                end
            end
        end
    end

    if chosen ~= nil then
        local myZona = "top"
        for _, r in pairs(pending) do
            if r.world == chosen.world and r.bot ~= "" and r.bot ~= me then
                if r.zona == "top" then myZona = "bottom" end
                break
            end
        end
        pending[chosen.world] = { world = chosen.world, door = chosen.door or "", bot = me, stage = "dir_" .. myZona, time = os.time(), zona = myZona }
        WorldQueue.writePending(pending)
    end

    WorldQueue.unlock(bot)
    if chosen == nil then return nil end
    return chosen.world, chosen.door, source
end

function WorldQueue.heartbeat(bot, world, stage)
    if not WorldQueue.lock(bot) then return true end
    local me = WorldQueue.me(bot)
    local pending = WorldQueue.readPending()
    local r = pending[world:upper()]
    local still = (r ~= nil and r.bot == me)
    if still then
        r.time = os.time()
        if stage ~= nil then r.stage = stage end
        WorldQueue.writePending(pending)
    end
    WorldQueue.unlock(bot)
    return still
end

function WorldQueue.finish(bot, world, doorId, status, note)
    WorldQueue.lock(bot)
    if status == "done" then
        local doneSet = readDoneSet()
        if doneSet[world:upper()] then WorldQueue.unlock(bot); return false end
    end
    local pending = WorldQueue.readPending()
    pending[world:upper()] = nil
    WorldQueue.writePending(pending)

    local targetFile = Config.WorldDoneFile
    if status == "failed" then targetFile = Config.WorldFailFile
    elseif status == "nuked" then targetFile = Config.WorldNukeFile end

    dataAppend(targetFile, table.concat({ world:upper(), tostring(doorId or ""), WorldQueue.me(bot), tostring(os.time()), tostring(note or "") }, "|") .. "\n")
    WorldQueue.unlock(bot)
    return true
end

-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   ❌ BAGIAN 7: STORAGE LOCK                                              ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local StorageLock = {}
local STORAGE_LOCK_TTL_SEC, STORAGE_LOCK_HEARTBEAT_SEC, STORAGE_LOCK_OFFLINE_SEC = 45, 5, 15
local StorageLockState = {}

local function getStorageLockState(bot)
    local key = removeColorSafe(bot.name):upper()
    if StorageLockState[key] == nil then StorageLockState[key] = { held = false, lastBeat = 0, offlineSince = nil } end
    return StorageLockState[key], key
end

local function readStorageLock()
    local raw = dataRead(Config.FileQueueLock:gsub("%.lock$", ".storage.lock"))
    if raw == nil or raw == "" then return nil, 0 end
    local holder, stamp = raw:match("^%s*([^|\r\n]+)|?(%d*)")
    if holder == nil or holder == "" then return nil, 0 end
    return holder:upper(), tonumber(stamp) or 0
end

local function writeStorageLock(key) dataWrite(Config.FileQueueLock:gsub("%.lock$", ".storage.lock"), key .. "|" .. tostring(os.time())) end

function StorageLock.release(bot)
    local state, key = getStorageLockState(bot)
    state.held, state.offlineSince = false, nil
    if readStorageLock() == key then writeStorageLock("") end
end

StorageLockHeartbeat = function(bot)
    local state, key = getStorageLockState(bot)
    if not state.held then return end
    local now = os.time()
    if (now - state.lastBeat) < STORAGE_LOCK_HEARTBEAT_SEC then return end
    state.lastBeat = now
    if not isConnected(bot.status) then
        if state.offlineSince == nil then state.offlineSince = now end
        if (now - state.offlineSince) >= STORAGE_LOCK_OFFLINE_SEC then StorageLock.release(bot); return end
    else state.offlineSince = nil end

    local holder = readStorageLock()
    if holder == nil then sleep(120); holder = readStorageLock() end
    if holder == key or holder == nil then writeStorageLock(key) else state.held = false end
end

function StorageLock.acquire(bot)
    local state, key = getStorageLockState(bot)
    if state.held then
        local holder, stamp = readStorageLock()
        if holder == key and (os.time() - stamp) <= STORAGE_LOCK_TTL_SEC then writeStorageLock(key); state.lastBeat = os.time(); return true end
        state.held = false
    end
    local shownHolder = nil
    while true do
        local holder, stamp = readStorageLock()
        if holder == nil then sleep(120); holder, stamp = readStorageLock() end
        local now = os.time()
        local isFree = (holder == nil) or (holder == key) or ((now - stamp) > STORAGE_LOCK_TTL_SEC)
        if isFree then
            writeStorageLock(key); sleep(350 + getNextBotRandom(bot, 0, 250))
            if readStorageLock() == key then
                sleep(250)
                if readStorageLock() == key then state.held = true; state.lastBeat = os.time(); state.offlineSince = nil; return true end
            end
        elseif shownHolder ~= holder then
            shownHolder = holder; setBotActivity(bot, "Antre storage (giliran " .. tostring(holder) .. ")...")
        end
        sleep(900 + getNextBotRandom(bot, 100, 500))
    end
end

-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   ❌ BAGIAN 8 & 9: PROXY & CONNECTION                                    ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local Proxy = {}
local function getProxyManager()
    if ProxyManagerCache ~= nil then return ProxyManagerCache end
    local ok, mgr = pcall(function() return getProxyManager() end)
    if ok and mgr ~= nil then ProxyManagerCache = mgr; return mgr end
    return nil
end

function Proxy.trySwitch(bot)
    if not Config.AutoSwitchProxy then return false end
    local mgr = getProxyManager()
    if mgr == nil then return false end
    local ok = pcall(function() if mgr.switch ~= nil then mgr:switch() end end)
    if ok then setBotActivity(bot, "Proxy switched, reconnect..."); addHistory("Bot " .. removeColorSafe(bot.name) .. ": proxy switched"); return true end
    return false
end

function Proxy.shouldSwitch(st) return Config.AutoSwitchProxy and (st == BotStatus.location_banned or st == BotStatus.http_block or st == BotStatus.network_restricted or st == BotStatus.advanced_account_protection) end

local Conn = {}
function Conn.onStop()
    for key, state in pairs(StorageLockState) do
        if state.held then state.held = false; if readStorageLock() == key then writeStorageLock("") end end
    end
end

function Conn.waitOnline(bot, maxWaitSec)
    local start, maxWait = os.time(), maxWaitSec or 60
    while bot.status ~= BotStatus.online do
        if isBanned(bot.status) then return false, "banned" end
        if (os.time() - start) > maxWait then return false, "timeout" end
        if Proxy.shouldSwitch(bot.status) then Proxy.trySwitch(bot) end
        sleep(2000)
    end
    return true, "ok"
end

function Conn.waitBackpack(bot, maxWaitSec)
    local start, maxWait = os.time(), maxWaitSec or 30
    while (os.time() - start) <= maxWait do
        local inv = Try(function() return bot:getInventory() end)
        if inv ~= nil and inv.itemcount ~= nil and inv.itemcount > 0 then return true end
        sleep(500)
    end
    return false
end

-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   ❌ BAGIAN 10, 11, 12: SEED & INVENTORY & REFILL                        ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local Seed = {}
local SeedCache = {}

local function isSeedItem(itemId)
    local info = Try(function() return getInfo(itemId) end)
    if info == nil or info.name == nil then return false end
    return tostring(info.name):lower():find("seed", 1, true) ~= nil
end

function Seed.detect(bot)
    local cacheKey = removeColorSafe(bot.name):upper()
    if not Config.AutoDetectSeed then
        if Config.SeedId == 0 then return nil, "SeedId = 0", 0 end
        local info = Try(function() return getInfo(Config.SeedId) end)
        return Config.SeedId, info and info.name or ("ID " .. tostring(Config.SeedId)), Count(Config.SeedId)
    end

    local cached = SeedCache[cacheKey]
    if cached ~= nil and cached.count > 0 then
        local currentCount = Count(cached.id)
        if currentCount > 0 then cached.count = currentCount; return cached.id, cached.name, currentCount end
    end

    local inv = Try(function() return bot:getInventory() end)
    if inv == nil then return nil, "Inventory belum load", 0 end

    local bestId, bestName, bestCount = nil, nil, 0
    local ok = pcall(function()
        for _, item in ipairs(inv:getItems()) do
            if isSeedItem(item.id) and item.count > bestCount then
                bestId = item.id; bestName = (getInfo(item.id) or {}).name or ("ID " .. item.id); bestCount = item.count
            end
        end
    end)
    if not ok then
        for _, id in ipairs({ 3, 5, 11, 15 }) do
            local c = Count(id)
            if c > bestCount then bestId = id; bestName = (getInfo(id) or {}).name or ("ID " .. id); bestCount = c end
        end
    end
    if bestId == nil then return nil, "Tidak ada seed", 0 end
    SeedCache[cacheKey] = { id = bestId, name = bestName, count = bestCount }
    return bestId, bestName, bestCount
end

function Seed.resetCache(bot) SeedCache[removeColorSafe(bot.name):upper()] = nil end
function Seed.hasSeed(bot) local id, _, count = Seed.detect(bot); return id ~= nil and count > 0 end

local Inv = {}
function Inv.emptySlots(bot) local inv = Try(function() return bot:getInventory() end); return inv and inv.emptyslots or 0 end
function Inv.hasToxicWasteNearby(bot, range)
    range = range or 3; local bx, by = Pos()
    for dy = -range, range do
        for dx = -range, range do
            local x, y = bx + dx, by + dy
            if InBounds(x, y) then
                local fg = GetTile(x, y)
                for _, wasteId in ipairs(Config.ToxicWasteIds) do if fg == wasteId then return true, x, y end end
            end
        end
    end
    return false
end
function Inv.hasFireWorld(bot)
    if not Config.AvoidFireWorlds then return false end
    local world = Try(function() return bot:getWorld() end)
    if world == nil then return false end
    local fireSet = { [1158]=true, [1210]=true, [1720]=true }
    local ok, tiles = pcall(function() return world:getTilesSafe() end)
    if not ok or tiles == nil then return false end
    for _, tile in ipairs(tiles) do if fireSet[tile.fg] then return true end end
    return false
end

local Refill = {}
local function parseStorage(storageText)
    if storageText == nil or storageText == "" then return nil, nil end
    local name, door = storageText:match("^([^|:]+)[|:]?(.*)$")
    return name and name:upper(), door or ""
end

local function warpToWorld(bot, worldName, doorId)
    if worldName == nil or worldName == "" then return false end
    worldName = worldName:upper()
    for _ = 1, 3 do
        if not Conn.waitOnline(bot, 30) then return false end
        pcall(function() if doorId ~= nil and doorId ~= "" then bot:warp(worldName, doorId) else bot:warp(worldName) end end)
        sleep(5000, 6000)
        if CurrentWorld() == worldName then return true end
    end
    return false
end

local function takeSeedFromStorage(bot, storageText, targetCount)
    local worldName, doorId = parseStorage(storageText)
    if worldName == nil then return 0 end
    setBotActivity(bot, "Ke storage " .. worldName .. " ambil seed...")
    if not warpToWorld(bot, worldName, doorId) then return 0 end
    sleep(1000, 2000)
    local seedId = Config.AutoDetectSeed and nil or Config.SeedId
    if Config.AutoDetectSeed then
        local inv = Try(function() return bot:getInventory() end)
        if inv ~= nil then pcall(function() for _, item in ipairs(inv:getItems()) do if isSeedItem(item.id) then seedId = item.id; break end end end) end
        if seedId == nil then seedId = Config.SeedId end
    end
    if seedId == nil or seedId == 0 then return 0 end
    
    local beforeCount = Count(seedId)
    pcall(function() bot.auto_collect = true end)
    for _ = 1, 10 do if Count(seedId) >= (beforeCount + (targetCount or Config.SeedTakeAmount)) then break end; sleep(1500, 2000) end
    pcall(function() bot.auto_collect = false end)
    Seed.resetCache(bot)
    return Count(seedId) - beforeCount
end

function Refill.fillSeed(bot, targetCount)
    targetCount = targetCount or Config.SeedTakeAmount
    if not Config.SeedStorages or #Config.SeedStorages == 0 then return nil, nil, 0, false end
    StorageLock.acquire(bot)
    local totalTaken = 0
    for _, storageText in ipairs(Config.SeedStorages) do
        local taken = takeSeedFromStorage(bot, storageText, targetCount)
        totalTaken = totalTaken + taken
        if taken > 0 then
            local id, name, count = Seed.detect(bot)
            if count >= targetCount then break end
            targetCount = targetCount - count
        end
    end
    StorageLock.release(bot)
    local finalId, finalName, finalCount = Seed.detect(bot)
    return finalId, finalName, finalCount, totalTaken > 0
end

function Refill.returnLeftover(bot, worldNameToReturn)
    if not Config.ReturnLeftover then return true end
    local seedId, _, count = Seed.detect(bot)
    if seedId == nil or count <= 0 or not Config.SeedStorages then return true end
    StorageLock.acquire(bot)
    for _, storageText in ipairs(Config.SeedStorages) do
        local world, door = parseStorage(storageText)
        if world ~= nil and warpToWorld(bot, world, door) then
            sleep(1000, 1500); pcall(function() bot.auto_collect = false end); pcall(function() bot:drop(seedId, count) end); sleep(800, 1200)
            if Count(seedId) < count then break end
        end
    end
    StorageLock.release(bot)
    if worldNameToReturn and worldNameToReturn ~= "" then warpToWorld(bot, worldNameToReturn, "") end
    return true
end

function Refill.shouldReturnLeftover(bot) return Config.ReturnLeftover and Seed.hasSeed(bot) end

local Toxic = {}
function Toxic.cleanNearby(bot, range)
    if not Config.CleanToxicWaste then return end
    range = range or 3
    local hasWaste, wx, wy = Inv.hasToxicWasteNearby(bot, range)
    if not hasWaste then return end
    setBotActivity(bot, "Bersihkan toxic waste...")
    for _ = 1, 5 do
        local fg = GetTile(wx, wy)
        if fg == -1 then break end
        local isWaste = false
        for _, id in ipairs(Config.ToxicWasteIds) do if fg == id then isWaste = true; break end end
        if not isWaste then break end
        pcall(function() bot:hit(wx, wy) end); sleep(Config.HitDelayMs or 160)
    end
end

-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   ❌ BAGIAN 14: NAVIGATION                                               ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local Nav = {}
function Nav.findWhiteDoor(world)
    if world == nil then return 48, 23 end
    local ok, tiles = pcall(function() return world:getTilesSafe() end)
    if not ok or tiles == nil then return 48, 23 end
    for _, tile in ipairs(tiles) do if tile.fg == ITEM_WHITE_DOOR then return tile.x, tile.y end end
    return 48, 23
end

local function isSolidForeground(fgId)
    if fgId <= 0 then return false end
    if fgId == ITEM_PLATFORM or fgId == ITEM_WHITE_DOOR or fgId == ITEM_ENTRANCE or PASSABLE[fgId] then return false end
    local info = Try(function() return getInfo(fgId) end)
    return info ~= nil and info.collision_type == 1
end

function Nav.walkHorizontal(bot, targetX, rowY, expectedWorld)
    if bot:isInTile(targetX, rowY) then return true end
    local stepDelay, guard, maxGuard = Config.PlantDelayMs or 120, 0, 130
    while (bot.x ~= targetX or bot.y ~= rowY) and guard < maxGuard do
        if not isConnected(bot.status) and not Conn.waitOnline(bot, 30) then return false end
        if expectedWorld ~= nil and not bot:isInWorld(expectedWorld) then return false end
        if bot.y ~= rowY then pcall(function() bot:findPath(targetX, rowY) end); sleep(500); return bot:isInTile(targetX, rowY) end
        
        local nextX = (bot.x < targetX) and (bot.x + 1) or (bot.x - 1)
        local world = bot:getWorld()
        local nextTile = world and world:getTile(nextX, rowY)
        if nextTile ~= nil and isSolidForeground(nextTile.fg) then pcall(function() bot:findPath(targetX, rowY) end); sleep(500); return bot:isInTile(targetX, rowY) end
        pcall(function() bot:moveTile(nextX, rowY) end); sleep(stepDelay); guard = guard + 1
    end
    return bot:isInTile(targetX, rowY)
end

function Nav.walkStepByStep(bot, targetX, targetY, expectedWorld)
    if bot:isInTile(targetX, targetY) then return true end
    pcall(function() bot:findPath(targetX, targetY) end)
    local waited = 0
    while waited < 3000 and not bot:isInTile(targetX, targetY) do sleep(100); waited = waited + 100 end
    return bot:isInTile(targetX, targetY)
end

function Nav.warpTo(bot, worldName, doorId)
    if worldName == nil or worldName == "" then return false end
    worldName = worldName:upper()
    for _ = 1, 5 do
        if not Conn.waitOnline(bot, 30) then return false end
        pcall(function() if doorId ~= nil and doorId ~= "" then bot:warp(worldName, doorId) else bot:warp(worldName) end end)
        local waited = 0
        while waited < 4500 and not bot:isInWorld(worldName) do sleep(250); waited = waited + 250 end
        if bot:isInWorld(worldName) then sleep(300); return true end
    end
    return false
end

function Nav.respawnAtDoor(bot, worldName)
    local world = bot:getWorld()
    if world == nil then return false end
    local doorX, doorY = Nav.findWhiteDoor(world)
    pcall(function() bot:respawn() end)
    local waited = 0
    while waited < 5000 and not bot:isInTile(doorX, doorY) do sleep(100); waited = waited + 100 end
    sleep(800); return bot:isInTile(doorX, doorY)
end

function Nav.detectStuck(bot)
    local data = getOrInitBotData(bot)
    local bx, by = Pos()
    if data.stuckCheckX == bx and data.stuckCheckY == by then
        if data.stuckSince == nil then data.stuckSince = os.time()
        elseif (os.time() - data.stuckSince) >= (Config.MaxStuckSec or 15) then data.stuckSince = nil; return true end
    else data.stuckSince = nil; data.stuckCheckX = bx; data.stuckCheckY = by end
    return false
end

function Nav.reEnterIfStuck(bot, worldName)
    if not Config.ReEnterIfStuck or not Nav.detectStuck(bot) then return true end
    setBotActivity(bot, "Stuck! Re-enter world...", worldName)
    addHistory("Bot " .. removeColorSafe(bot.name) .. ": stuck, re-enter")
    if Nav.respawnAtDoor(bot, worldName) then return true end
    pcall(function() bot:leaveWorld() end); sleep(3000, 4000)
    return Nav.warpTo(bot, worldName, "")
end
-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   ❌ BAGIAN 15 & 16: TILE CHECK & PLANTING LOGIC                         ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local TileCheck = {}
local FIRE_SET = { [1158]=true, [1210]=true, [1720]=true }

function TileCheck.canPlant(bot, x, y)
    local world = bot:getWorld()
    if world == nil or not world:isValidTile(x, y) then return false, "out of bounds" end
    local tile = world:getTile(x, y)
    if tile == nil then return false, "no tile" end
    if tile.fg > 0 then return false, "occupied" end
    
    -- Cek Ground
    local below = world:getTile(x, y + 1)
    if below == nil or below.fg <= 0 then return false, "no ground" end
    -- Cek Fire
    if FIRE_SET[tile.fg] then return false, "fire" end
    -- Cek Access
    local ok, result = pcall(function() return world:hasAccess(x, y) end)
    if ok and type(result) == "boolean" and not result then return false, "no access" end
    
    return true, "ok"
end

local Plant = {}

local function placeSeedAt(bot, x, y, seedId)
    if Count(seedId) < 1 then return false end
    pcall(function() bot:place(x, y, seedId) end)
    sleep(Config.PlantDelayMs or 120)
    if GetTile(x, y) == seedId then
        local data = getOrInitBotData(bot)
        data.seedsPlanted = (data.seedsPlanted or 0) + 1
        data.lastPlantTime = os.time()
        return true
    end
    return false
end

local function autoCollectNearby(bot)
    if not Config.AutoCollect then return end
    local prevAuto = bot.auto_collect
    pcall(function() bot.auto_collect = true end)
    pcall(function() bot:collect(Config.CollectRange or 3, Config.CollectInterval or 60) end)
    sleep(Config.CollectInterval or 60)
    pcall(function() bot.auto_collect = prevAuto end)
end

local function findRowBounds(world, y)
    if world == nil then return nil, nil end
    local minX, maxX = nil, nil
    for x = 1, 98 do
        local tile = world:getTile(x, y)
        if tile ~= nil and tile.fg == 0 then
            local below = world:getTile(x, y + 1)
            if below ~= nil and below.fg > 0 then
                if minX == nil then minX = x end
                maxX = x
            end
        end
    end
    return minX, maxX
end

function Plant.doRow(bot, y, rightToLeft, seedId)
    local world = bot:getWorld()
    if world == nil then return {} end
    local minX, maxX = findRowBounds(world, y)
    if minX == nil then return {} end

    local first, last, step = minX, maxX, 1
    if rightToLeft then first, last, step = maxX, minX, -1 end
    setBotActivity(bot, "Tanam baris " .. y .. "...")

    local refused = {}
    for x = first, last, step do
        if not Seed.hasSeed(bot) then break end
        if not Nav.walkHorizontal(bot, x, y, CurrentWorld()) then
            table.insert(refused, { x = x, y = y })
        else
            local ok = true
            if Config.CheckTileBefore then
                local can, reason = TileCheck.canPlant(bot, x, y)
                if not can and reason ~= "occupied" then ok = false; table.insert(refused, { x = x, y = y }) end
            end
            if ok then
                if not placeSeedAt(bot, x, y, seedId) then table.insert(refused, { x = x, y = y }) end
                if Config.AutoCollect and (x - first) % 5 == 0 then autoCollectNearby(bot) end
            end
            if Nav.detectStuck(bot) then Nav.reEnterIfStuck(bot, CurrentWorld()) end
        end
    end
    return refused
end

function Plant.retryRefused(bot, refusedList, seedId)
    if not Config.RetryRefused or #refusedList == 0 then return 0 end
    local retried = 0
    for _, tile in ipairs(refusedList) do
        if not Seed.hasSeed(bot) or retried >= (Config.MaxRetryPerTile or 3) then break end
        if Nav.walkStepByStep(bot, tile.x, tile.y, CurrentWorld()) then
            if TileCheck.canPlant(bot, tile.x, tile.y) and placeSeedAt(bot, tile.x, tile.y, seedId) then
                retried = retried + 1
            end
        end
    end
    return retried
end

local function getWorldHeight(bot)
    local world = bot:getWorld()
    return (world and world.y and world.y > 0) and world.y or 60
end

local function worldHasEmptyPlantable(bot)
    local world = bot:getWorld()
    if world == nil then return false end
    local h = getWorldHeight(bot)
    for y = 0, h - 2 do
        for x = 1, 98 do
            local tile = world:getTile(x, y)
            if tile ~= nil and tile.fg == 0 then
                local below = world:getTile(x, y + 1)
                if below ~= nil and below.fg > 0 then return true end
            end
        end
    end
    return false
end

local function isPartnerAlive(bot, worldName)
    local me = WorldQueue.me(bot)
    local pending = WorldQueue.readPending()
    local now = os.time()
    for _, r in pairs(pending) do
        if r.world == worldName and r.bot ~= me and r.bot ~= "" then
            if not WorldQueue.botDown(r.bot) and (now - r.time) < (Config.PartnerTimeoutSec or 180) then return true, r.bot end
        end
    end
    return false, nil
end

function Plant.doWorld(bot, worldName, doorId)
    local data = getOrInitBotData(bot)
    data.worldStart = os.time(); data.seedsPlanted = 0

    if not Nav.warpTo(bot, worldName, doorId) then return { success = false, reason = "warp failed" } end
    if Inv.hasFireWorld(bot) then return { success = false, reason = "fire world" } end

    local seedId, seedName, seedCount = Seed.detect(bot)
    if seedId == nil or seedCount < 1 then
        seedId, seedName, seedCount = Refill.fillSeed(bot, Config.SeedTakeAmount)
        if seedId == nil or seedCount < 1 then return { success = false, reason = "no seed" } end
    end

    local pending = WorldQueue.readPending()
    local myDir = (pending[worldName] and pending[worldName].zona) or "top"
    local worldHeight = getWorldHeight(bot)
    local sweepCount, refillCount = 0, 0

    while sweepCount < (Config.MaxSweeps or 5) do
        sweepCount = sweepCount + 1
        local startY, endY, step = (myDir == "top") and 0 or worldHeight - 2, (myDir == "top") and worldHeight - 2 or 0, (myDir == "top") and 1 or -1
        local rtl = (myDir == "bottom")

        for y = startY, endY, step do
            if not WorldQueue.heartbeat(bot, worldName, "sweep" .. sweepCount .. "_y" .. y) then return { success = false, reason = "taken over" } end
            if not Seed.hasSeed(bot) then
                refillCount = refillCount + 1
                if refillCount > (Config.MaxRefillCount or 5) then break end
                seedId, _, _ = Refill.fillSeed(bot, Config.SeedTakeAmount)
                Nav.warpTo(bot, worldName, doorId)
            end
            Plant.doRow(bot, y, rtl, seedId)
            rtl = not rtl
            if Nav.detectStuck(bot) then Nav.reEnterIfStuck(bot, worldName) end
        end

        if not worldHasEmptyPlantable(bot) then
            return { success = true, seedsPlanted = data.seedsPlanted, duration = os.time() - data.worldStart }
        end

        if sweepCount == 1 then
            local alive, pName = isPartnerAlive(bot, worldName)
            if alive then
                setBotActivity(bot, "Menunggu partner " .. pName .. "...")
                local waited = 0
                while waited < (Config.PartnerTimeoutSec or 180) do
                    sleep(10000); waited = waited + 10
                    WorldQueue.heartbeat(bot, worldName, "waiting_partner")
                    if not worldHasEmptyPlantable(bot) then return { success = true, seedsPlanted = data.seedsPlanted, duration = os.time() - data.worldStart } end
                    if not isPartnerAlive(bot, worldName) then break end
                end
            end
        end
        sleep(3000)
    end
    return { success = false, reason = "incomplete after sweeps", seedsPlanted = data.seedsPlanted }
end


-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   ❌ BAGIAN 17 - 21: WEBHOOK (HTTP, PAYLOAD, DASHBOARD, ALERT, REPORT)   ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local Http = {}
local function isValidWebhook(url) return url and url ~= "" and url:find("^https://") and (url:find("discord") ~= nil) end
local function cleanWebhookBase(url) return (url:match("^([^%?]+)") or url):gsub("/+$", "") end

function Http.send(url, method, payload, timeoutSec)
    if not isValidWebhook(url) then return nil end
    local status = nil
    pcall(function()
        local client = HttpClient.new()
        client.url = url; client:setMethod(method)
        if client.headers == nil then client.headers = {} end
        client.headers["Content-Type"] = "application/json; charset=utf-8"
        client.content = payload; client.timeout = timeoutSec or 8
        local res = client:request()
        if res ~= nil and res.error == 0 then status = res.status end
    end)
    return status
end

local Payload = {}
local function profileName(kind, botName)
    local p = (Config.WebhookProfile or {})[kind] or {}
    local name = tostring(p.name or "Raps Plant"):gsub("{bot}", function() return (botName and botName ~= "") and removeColorSafe(botName) or "Raps Plant" end)
    return #name > 80 and name:sub(1, 80) or name, p.avatar
end

function Payload.build(username, avatarUrl, content, opts)
    opts = opts or {}
    local parts = {
        '"title":' .. jsonStr(clip(opts.title or "", 250)),
        '"description":' .. jsonStr(clip(opts.description or "", 4000)),
        '"color":' .. tostring(math.floor(tonumber(opts.color) or 3447003)),
        '"timestamp":' .. jsonStr(os.date("!%Y-%m-%dT%H:%M:%SZ")),
        '"footer":{"text":' .. jsonStr(clip(opts.footer or "Raps Plant", 200)) .. '}'
    }
    if opts.thumbnail and opts.thumbnail ~= "" then table.insert(parts, '"thumbnail":{"url":' .. jsonStr(opts.thumbnail) .. '}') end
    if opts.fields and #opts.fields > 0 then
        local fieldJson = {}
        for i, f in ipairs(opts.fields) do
            if i > 25 then break end
            table.insert(fieldJson, '{"name":' .. jsonStr(clip(f[1] or "-", 250)) .. ',"value":' .. jsonStr(clip(f[2] or "-", 1000)) .. ',"inline":' .. ((f[3] == false) and "false" or "true") .. '}')
        end
        table.insert(parts, '"fields":[' .. table.concat(fieldJson, ",") .. ']')
    end
    local allowed = (content and content:find("@everyone")) and '{"parse":["everyone"]}' or '{"parse":[]}'
    return '{"username":' .. jsonStr(username or "Raps Plant") .. ',"content":' .. jsonStr(content or "") .. ',"allowed_mentions":' .. allowed .. ',"embeds":[{ ' .. table.concat(parts, ",") .. '}]}'
end

local Dashboard = {}
function Dashboard.tick(bot, forceNow)
    if not isValidWebhook(Config.MainWebhook) then return end
    local data = getOrInitBotData(bot)
    local now = os.time()
    if not forceNow and (now - data.lastHookTime) < (Config.webhookRefreshSec or 10) then return end
    data.lastHookTime = now

    local isOnline = (bot.status == BotStatus.online)
    local _, seedName, seedCount = Seed.detect(bot)
    local cleanName = removeColorSafe(bot.name)
    local color = isOnline and 3066993 or 15158332

    local desc = (isOnline and emo("online") or emo("offline")) .. " **" .. tostring(bot.status) .. "**\n" ..
                 emo("ping") .. " Ping: `" .. tostring(bot:getPing() or 0) .. " ms`\n" ..
                 emo("work") .. " **Aktivitas:** " .. tostring(data.activity) .. "\n" ..
                 emo("world") .. " **World:** `" .. tostring(data.activeWorld) .. "`"

    local fields = {
        { emo("bot") .. " Bot", "Level `" .. tostring(bot.level or 0) .. "`\nRuntime `" .. formatDuration(now - (data.startTime or now)) .. "`" },
        { emo("seed") .. " Seed", "Jenis `" .. tostring(seedName or "-") .. "`\nDi tas `" .. tostring(seedCount) .. "`\nDitanam `" .. tostring(data.seedsPlanted or 0) .. "`" },
        { emo("world") .. " Progress", "World selesai `" .. tostring(data.worldsDone or 0) .. "`\nWorld gagal `" .. tostring(data.worldsFailed or 0) .. "`" }
    }

    local senderName, senderAvatar = profileName("monitor", bot.name)
    local payload = Payload.build(senderName, senderAvatar, "", {
        title = emo("bot") .. " " .. cleanName, description = desc, color = color,
        fields = fields, thumbnail = Config.Thumbnail and Config.Thumbnail.monitor,
        footer = "Raps Plant | Live Monitor | " .. localDate("%H:%M:%S")
    })

    local baseUrl = cleanWebhookBase(Config.MainWebhook)
    if data.msgId and data.msgId ~= "" then
        local status = Http.send(baseUrl .. "/messages/" .. data.msgId, Method.patch, payload, 8)
        if status == 200 or status == 204 then data.hookFails = 0; return end
        if status ~= 404 then data.hookFails = (data.hookFails or 0) + 1; if data.hookFails < 5 then return end end
        data.msgId = nil; data.hookFails = 0; setKeyValueInFile(Config.FileWebhookMsg, bot.name, "")
    end
    local status, body = Http.send(baseUrl .. "?wait=true", Method.post, payload, 8)
    if (status == 200 or status == 204) and body then
        local id = body:match('"id"%s*:%s*"(%d+)"')
        if id then data.msgId = id; setKeyValueInFile(Config.FileWebhookMsg, bot.name, id) end
    end
end
liveWebhookTick = function() if CurrentWorkerBot then pcall(function() Dashboard.tick(CurrentWorkerBot, false) end) end end

local Alert = {}
function Alert.send(bot, title, description, level, fields, tagEveryone)
    if not isValidWebhook(Config.NotifWebhook) then return end
    local colors = { info = 3447003, warn = 15105570, error = 15158332 }
    local senderName, senderAvatar = profileName("notif", bot and removeColorSafe(bot.name) or "-")
    local payload = Payload.build(senderName, senderAvatar, tagEveryone and "@everyone" or "", {
        title = title, description = description, color = colors[level or "info"],
        fields = fields, thumbnail = Config.Thumbnail and Config.Thumbnail.alert,
        footer = "Raps Plant | " .. localDate("%d/%m/%Y %H:%M:%S")
    })
    Http.send(cleanWebhookBase(Config.NotifWebhook) .. "?wait=true", Method.post, payload, 10)
end

function Alert.disconnected(bot) Alert.send(bot, emo("offline") .. " Bot Disconnected", "Bot terputus dari server.", "warn", {{ emo("bot") .. " Bot", "`" .. removeColorSafe(bot.name) .. "`" }}) end
function Alert.reconnected(bot) Alert.send(bot, emo("online") .. " Bot Reconnected", "Bot berhasil connect kembali.", "info", {{ emo("bot") .. " Bot", "`" .. removeColorSafe(bot.name) .. "`" }}) end
function Alert.banned(bot, statusText) Alert.send(bot, emo("alert") .. " BOT KENA BAN", "Status: `" .. tostring(statusText) .. "`", "error", {{ emo("bot") .. " Bot", "`" .. removeColorSafe(bot.name) .. "`" }}, true) end
function Alert.storageEmpty(bot) Alert.send(bot, emo("storage") .. " STORAGE KOSONG", "Storage tidak ada seed. Bot berhenti.", "error", {{ emo("bot") .. " Bot", "`" .. removeColorSafe(bot.name) .. "`" }}, true) end
function Alert.worldSkipped(bot, worldName, reason) Alert.send(bot, emo("warn") .. " World Dilewati", "World di-skip.", "warn", {{ emo("bot") .. " Bot", "`" .. removeColorSafe(bot.name) .. "`" }, { emo("world") .. " World", "`" .. worldName .. "`" }, { "Alasan", reason }}) end

local Report = {}
function Report.worldDone(bot, worldName, doorId, stats)
    if not isValidWebhook(Config.ResultWebhook) then return end
    local senderName, senderAvatar = profileName("result", removeColorSafe(bot.name))
    local desc = emo("done") .. " **World Selesai!**\n\n" .. emo("world") .. " World: `" .. worldName .. "`\n" .. emo("bot") .. " Bot: `" .. removeColorSafe(bot.name) .. "`\n" .. emo("time") .. " Waktu: `" .. formatDuration(stats.duration or 0) .. "`"
    local payload = Payload.build(senderName, senderAvatar, "", {
        title = emo("done") .. " World Done", description = desc, color = 3066993,
        fields = {{ emo("seed") .. " Seed Ditanam", "`" .. tostring(stats.seedsPlanted) .. "`" }},
        thumbnail = Config.Thumbnail and Config.Thumbnail.result, footer = "Raps Plant | " .. localDate("%H:%M:%S")
    })
    Http.send(cleanWebhookBase(Config.ResultWebhook) .. "?wait=true", Method.post, payload, 10)
end

function Report.worldFailed(bot, worldName, doorId, reason)
    if not isValidWebhook(Config.ResultWebhook) then return end
    local senderName, senderAvatar = profileName("result", removeColorSafe(bot.name))
    local desc = emo("warn") .. " **World Gagal**\n\n" .. emo("world") .. " World: `" .. worldName .. "`\nAlasan: " .. tostring(reason)
    local payload = Payload.build(senderName, senderAvatar, "", {
        title = emo("warn") .. " World Failed", description = desc, color = 15105570,
        thumbnail = Config.Thumbnail and Config.Thumbnail.alert, footer = "Raps Plant | " .. localDate("%H:%M:%S")
    })
    Http.send(cleanWebhookBase(Config.ResultWebhook) .. "?wait=true", Method.post, payload, 10)
end


-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║   ❌ BAGIAN 22 - 26: SAFETY, WORKER, STARTUP, MAIN                       ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

local Safety = {}
function Safety.check(bot)
    if bot == nil then return "stop" end
    local st = bot.status
    if isBanned(st) then
        if not getOrInitBotData(bot).banReported then
            getOrInitBotData(bot).banReported = true
            setBotActivity(bot, "BOT KENA BAN: " .. tostring(st)); Alert.banned(bot, st)
            if getOrInitBotData(bot).activeWorld ~= "-" then WorldQueue.finish(bot, getOrInitBotData(bot).activeWorld, "", "failed", "banned") end
        end
        return "stop"
    end
    if Proxy.shouldSwitch(st) and Proxy.trySwitch(bot) then sleep(3000); return "reconnect" end
    if not isConnected(st) then
        if not getOrInitBotData(bot).disconnectReported then
            getOrInitBotData(bot).disconnectReported = true; Alert.disconnected(bot); addHistory("Bot " .. removeColorSafe(bot.name) .. ": disconnect")
        end
        pcall(function() bot.auto_reconnect = true end)
        if st == BotStatus.offline or st == BotStatus.stopped then pcall(function() bot:connect() end) end
        if Conn.waitOnline(bot, Config.ReconnectWaitSec or 15) then
            getOrInitBotData(bot).disconnectReported = false; Alert.reconnected(bot); Conn.waitBackpack(bot, 30); return "reconnect"
        end
        return "stop"
    end
    getOrInitBotData(bot).disconnectReported = false; getOrInitBotData(bot).banReported = false
    return "ok"
end

local Worker = {}
function Worker.oneCycle(bot)
    if Safety.check(bot) == "stop" then return false end
    local worldName, doorId, source = WorldQueue.claim(bot)
    if worldName == nil then setBotActivity(bot, "Idle — menunggu world..."); return false end

    setBotActivity(bot, "Ambil world " .. worldName .. " (" .. tostring(source) .. ")", worldName)
    local stats = Plant.doWorld(bot, worldName, doorId)

    if stats.success then
        local finished = WorldQueue.finish(bot, worldName, doorId, "done", "seeds=" .. tostring(stats.seedsPlanted))
        local data = getOrInitBotData(bot); data.worldStart = nil
        if finished then
            Report.worldDone(bot, worldName, doorId, stats)
            data.worldsDone = (data.worldsDone or 0) + 1
            setBotActivity(bot, "World selesai: " .. worldName)
            if Refill.shouldReturnLeftover(bot) then Refill.returnLeftover(bot, nil) end
            Dashboard.tick(bot, true)
        else
            setBotActivity(bot, "World selesai (bot lain): " .. worldName)
        end
    else
        local reason = stats.reason or "unknown"
        if reason == "fire world" then WorldQueue.finish(bot, worldName, doorId, "nuked", reason); Alert.worldSkipped(bot, worldName, reason)
        elseif reason == "no seed" then WorldQueue.finish(bot, worldName, doorId, "failed", reason); Alert.storageEmpty(bot); sleep(30000)
        elseif reason == "taken over" then addHistory("Bot " .. removeColorSafe(bot.name) .. ": " .. worldName .. " taken over")
        else WorldQueue.finish(bot, worldName, doorId, "failed", reason); Report.worldFailed(bot, worldName, doorId, reason) end
        
        local data = getOrInitBotData(bot); data.worldsFailed = (data.worldsFailed or 0) + 1; data.worldStart = nil
        setBotActivity(bot, "Gagal: " .. worldName); Dashboard.tick(bot, true)
    end
    return true
end

function Worker.loop(bot)
    CurrentWorkerBot = bot
    local data = getOrInitBotData(bot); data.startTime = os.time()
    setBotActivity(bot, "Inisialisasi...")
    pcall(function() bot.anti_fire = true; bot.anti_toxic = true; bot.auto_trash = false end)
    if not Conn.waitOnline(bot, 60) then sleep(10000) end
    Conn.waitBackpack(bot, 30)
    sleep(1000 + getNextBotRandom(bot, 0, 3000))
    Dashboard.tick(bot, true)
    addHistory("Bot " .. removeColorSafe(bot.name) .. ": worker dimulai")

    local idleCount = 0
    while true do
        local ok, err = pcall(function()
            if Worker.oneCycle(bot) then idleCount = 0; sleep(500 + getNextBotRandom(bot, 0, 1000))
            else idleCount = idleCount + 1; setBotActivity(bot, "Idle... (" .. idleCount .. "/30)"); sleep(5000) end
        end)
        if not ok then addHistory("Bot " .. removeColorSafe(bot.name) .. ": ERROR " .. tostring(err)); devLog(bot, "worker_error", tostring(err)); sleep(3000) end
    end
end

local Startup = {}
function Startup.setupFiles() pcall(function() os.execute('mkdir "plant_data" 2>nul') end); pcall(function() os.execute('attrib +h "plant_data"') end) end
function Startup.cleanup()
    print("[CLEANUP] Releasing locks...")
    for _, b in pairs(getBots() or {}) do pcall(function() StorageLock.release(b) end); pcall(function() WorldQueue.unlock(b) end) end
end
function on_stop(error_message)
    if error_message ~= "" and error_message ~= nil then print("[STOP] Error: " .. tostring(error_message))
    else print("[STOP] Cleanly") end
    pcall(Startup.cleanup)
end

local Spawn = {}
local SpawnedBots = {}
function Spawn.one(bot)
    if bot == nil or SpawnedBots[removeColorSafe(bot.name):upper()] then return end
    SpawnedBots[removeColorSafe(bot.name):upper()] = true
    runThread(function() pcall(Worker.loop, bot) end)
end
function Spawn.all()
    local count = 0
    for _, bot in pairs(getBots() or {}) do
        if bot.status == BotStatus.online or bot.status == BotStatus.offline then Spawn.one(bot); count = count + 1 end
    end
    return count
end

local function Main()
    print("========================================")
    print("  RAPS AUTO PLANT - MULTIBOT (FINAL)")
    print("========================================")
    Startup.setupFiles()
    local botCount = Spawn.all()
    print("[INIT] " .. tostring(botCount) .. " bot terdeteksi.")
    while true do
        sleep(30000)
        Spawn.all() -- Cek bot baru
        for _, bot in pairs(getBots() or {}) do pcall(function() Dashboard.tick(bot, false) end) end
    end
end

while true do
    local ok, err = pcall(Main)
    if not ok then print("[FATAL] Main crash: " .. tostring(err)); addHistory("FATAL: " .. tostring(err)); pcall(Startup.cleanup) end
    sleep(15000)
end
