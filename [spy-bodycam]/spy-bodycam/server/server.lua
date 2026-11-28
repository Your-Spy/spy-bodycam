PlayerOnBodycam = {}
GlobalState.PlayerOnBodycam = PlayerOnBodycam
CarsOnBodycam = {}
GlobalState.CarsOnBodycam = CarsOnBodycam

local resourceName = GetCurrentResourceName()
local watchLocSlack = 5.0
local uploadGraceSeconds = 120
local maxVideoLength = math.floor(Upload.MaxVideoSizeMB * 1024 * 1024 * 4 / 3)

local pendingRecordings = {}
local watchOrigins = {}
local activeDecoys = {}

local function getPlayerInfo(src)
    if Config.Framework == 'qb' then
        local player = QBCore.Functions.GetPlayer(src)
        if not player then return end
        local data = player.PlayerData
        return {
            name = data.charinfo.firstname .. ' ' .. data.charinfo.lastname,
            jobKey = data.job.name,
            job = data.job.label,
            rank = data.job.grade.name,
            isBoss = data.job.isboss,
        }
    end

    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return end
    local job = xPlayer.getJob()
    return {
        name = xPlayer.getName(),
        jobKey = job.name,
        job = job.label,
        rank = job.grade_label,
        isBoss = job.grade_name == 'boss',
    }
end

local function hasItem(src, item)
    local inventory = Config.Dependency.UseInventory
    if inventory == 'ox' then
        return exports.ox_inventory:GetItemCount(src, item) > 0
    elseif inventory == 'qb' then
        local player = QBCore.Functions.GetPlayer(src)
        return player and player.Functions.GetItemByName(item) ~= nil
    end
    local xPlayer = ESX.GetPlayerFromId(src)
    local invItem = xPlayer and xPlayer.getInventoryItem(item)
    return invItem ~= nil and invItem.count > 0
end

local function isAllowed(list, value)
    if not list then return true end
    for i = 1, #list do
        if list[i] == value then return true end
    end
    return false
end

local function sanitize(text, maxLength)
    if type(text) ~= 'string' then return 'Unknown' end
    return text:gsub('[<>"&]', ''):sub(1, maxLength)
end

local function isAtWatchLoc(src, info)
    local coords = GetEntityCoords(GetPlayerPed(src))
    for _, loc in ipairs(Config.WatchLoc) do
        if #(coords - loc.coords) <= loc.rad + watchLocSlack and isAllowed(loc.targetAuth, info.jobKey) then
            return true
        end
    end
    return false
end

local function canWatch(src)
    local info = getPlayerInfo(src)
    if not info or not isAtWatchLoc(src, info) then return false end

    local ped = GetPlayerPed(src)
    local coords = GetEntityCoords(ped)
    watchOrigins[src] = vector4(coords.x, coords.y, coords.z - 1.0, GetEntityHeading(ped))
    return true
end

local function syncBodycamList()
    GlobalState.PlayerOnBodycam = PlayerOnBodycam
    SetTimeout(1000, function()
        TriggerClientEvent('spy-bodycam:updatelisteffect', -1)
    end)
end

local function syncCarList()
    GlobalState.CarsOnBodycam = CarsOnBodycam
    SetTimeout(1000, function()
        TriggerClientEvent('spy-bodycam:updatelisteffectcar', -1)
    end)
end

local function fetchRecords(jobKey)
    return MySQL.query.await('SELECT * FROM spy_bodycam WHERE job = ? ORDER BY id DESC', { jobKey })
end

local function getJobUpload(jobKey)
    return Upload.JobUploads[jobKey] or Upload.DefaultUploads
end

lib.callback.register('spy-bodycam:servercb:getPedCoords', function(source, targetId)
    targetId = tonumber(targetId)
    if not PlayerOnBodycam[targetId] or not canWatch(source) then return false end

    local targetPed = GetPlayerPed(targetId)
    if targetPed == 0 then return false end
    return GetEntityCoords(targetPed)
end)

lib.callback.register('spy-bodycam:servercb:getCarCoords', function(source, netId)
    if not CarsOnBodycam[netId] or not canWatch(source) then return false end

    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(vehicle) then
        CarsOnBodycam[netId] = nil
        syncCarList()
        return false
    end
    return GetEntityCoords(vehicle)
end)

lib.callback.register('spy-bodycam:servercb:getNamESX', function(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    return xPlayer and xPlayer.getName()
end)

RegisterNetEvent('spy-bodycam:server:toggleList', function(state)
    local src = source
    if not state then
        if not PlayerOnBodycam[src] then return end
        PlayerOnBodycam[src] = nil
        syncBodycamList()
        return
    end

    local info = getPlayerInfo(src)
    if not info or not isAllowed(Config.AllowedJobs, info.jobKey) or not hasItem(src, 'bodycam') then return end

    PlayerOnBodycam[src] = {
        name = info.name,
        jobkey = info.jobKey,
        job = info.job,
        rank = info.rank,
    }
    syncBodycamList()
end)

RegisterNetEvent('spy-bodycam:server:toggleListCars', function(state, netId, carName, carClass)
    local src = source
    netId = tonumber(netId)
    if not netId then return end

    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(vehicle) then
        if CarsOnBodycam[netId] then
            CarsOnBodycam[netId] = nil
            syncCarList()
        end
        return
    end

    if GetPedInVehicleSeat(vehicle, -1) ~= GetPlayerPed(src) then return end

    local info = getPlayerInfo(src)
    if not info or not isAllowed(Config.AllowedJobs, info.jobKey) then return end

    if state then
        if not hasItem(src, 'dashcam') then return end
        CarsOnBodycam[netId] = {
            plate = GetVehicleNumberPlateText(vehicle),
            carname = sanitize(carName, 32),
            name = info.name,
            jobkey = info.jobKey,
            carclass = tonumber(carClass),
        }
    else
        CarsOnBodycam[netId] = nil
    end
    syncCarList()
end)

local function getPlayerSkin(src)
    local appearance = Config.Dependency.UseAppearance
    if Config.Framework == 'qb' then
        local player = QBCore.Functions.GetPlayer(src)
        if not player then return end
        local row = MySQL.single.await('SELECT model, skin FROM playerskins WHERE citizenid = ? AND active = 1', { player.PlayerData.citizenid })
        if not row then return end
        local skin = json.decode(row.skin)
        if appearance == 'qb' then return tonumber(row.model), skin end
        if appearance == 'illenium' then return joaat(skin.model), skin end
        return
    end

    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer or appearance ~= 'illenium' then return end
    local row = MySQL.single.await('SELECT skin FROM users WHERE identifier = ?', { xPlayer.identifier })
    if not row then return end
    local skin = json.decode(row.skin)
    return joaat(skin.model), skin
end

RegisterNetEvent('spy-bodycam:server:ReqDecoyPed', function()
    if not Config.Dependency.UseAppearance then return end
    local src = source
    local origin = watchOrigins[src]
    if not origin or activeDecoys[src] then return end
    watchOrigins[src] = nil

    local model, skin = getPlayerSkin(src)
    if not model then return end

    activeDecoys[src] = true
    for _, player in ipairs(lib.getNearbyPlayers(origin.xyz, 150)) do
        TriggerClientEvent('spy-bodycam:client:createDecoyPed', player.id, model, skin, origin, src)
    end
end)

RegisterNetEvent('spy-bodycam:server:ReqDeleteDecoyPed', function()
    local src = source
    if not activeDecoys[src] then return end
    activeDecoys[src] = nil
    TriggerClientEvent('spy-bodycam:client:deleteDecoyPed', -1, src)
end)

CreateThread(function()
    if Config.Dependency.UseInventory == 'qb' then
        QBCore.Functions.CreateUseableItem('bodycam', function(source)
            TriggerClientEvent('spy-bodycam:bodycamstatus', source)
        end)
        QBCore.Functions.CreateUseableItem('dashcam', function(source)
            TriggerClientEvent('spy-bodycam:toggleCarCam', source)
        end)
    elseif Config.Dependency.UseInventory == 'esx' then
        ESX.RegisterUsableItem('bodycam', function(playerId)
            TriggerClientEvent('spy-bodycam:bodycamstatus', playerId)
        end)
        ESX.RegisterUsableItem('dashcam', function(playerId)
            TriggerClientEvent('spy-bodycam:toggleCarCam', playerId)
        end)
    end
end)

local function sendDiscordLog(info)
    if not Upload.DiscordLogs.Enabled then return end
    local jobUpload = getJobUpload(info.jobKey)
    local embed = {
        title = Upload.DiscordLogs.Title,
        color = 16761035,
        fields = {
            { name = 'Name:', value = info.name, inline = false },
            { name = 'Job:', value = info.job, inline = false },
            { name = 'Job Rank:', value = info.rank, inline = false },
        },
        footer = {
            text = 'Date: ' .. os.date('!%Y-%m-%d %H:%M:%S'),
            icon_url = 'https://i.imgur.com/CuSyeZT.png',
        },
        author = jobUpload.author,
    }
    PerformHttpRequest(jobUpload.webhook, function() end, 'POST', json.encode({ username = Upload.DiscordLogs.Username, embeds = { embed } }), { ['Content-Type'] = 'application/json' })
end

RegisterNetEvent('spy-bodycam:server:uploadVideo', function(videoData, streetName)
    local src = source
    local expiresAt = pendingRecordings[src]
    if not expiresAt then return end
    pendingRecordings[src] = nil

    if os.time() > expiresAt or type(videoData) ~= 'string' or #videoData > maxVideoLength then return end

    local info = getPlayerInfo(src)
    if not info then return end

    local street = sanitize(streetName, 64)
    local target = Upload.ServiceUsed == 'discord' and getJobUpload(info.jobKey).webhook or Upload.Token

    exports[resourceName]:uploadVideo(Upload.ServiceUsed, target, videoData, function(videoUrl, err)
        if not videoUrl then
            print(('^1[spy-bodycam] Video upload failed (player %s): %s^0'):format(src, err))
            return
        end
        MySQL.insert('INSERT INTO spy_bodycam (job, videolink, street, date, playername) VALUES (?, ?, ?, ?, ?)', {
            info.jobKey, videoUrl, street, os.date('%Y-%m-%d'), info.name
        })
        sendDiscordLog(info)
    end)
end)

RegisterNetEvent('spy-bodycam:server:deleteVideoDB', function(videoUrl)
    local src = source
    if type(videoUrl) ~= 'string' or videoUrl == '' then return end

    local info = getPlayerInfo(src)
    if not info or not info.isBoss or not isAtWatchLoc(src, info) then return end

    local deleted = MySQL.update.await('DELETE FROM spy_bodycam WHERE videolink = ? AND job = ?', { videoUrl, info.jobKey })
    if deleted > 0 then
        TriggerClientEvent('spy-bodycam:client:refreshRecords', src, fetchRecords(info.jobKey), true)
    end
end)

RegisterNetEvent('spy-bodycam:server:showrecordingUI', function()
    local src = source
    local info = getPlayerInfo(src)
    if not info or not isAtWatchLoc(src, info) then return end

    TriggerClientEvent('spy-bodycam:client:openRecords', src, fetchRecords(info.jobKey), info.job, info.isBoss)
end)

lib.addCommand('recordcam', {
    help = 'Record bodycam footage.',
    restricted = false
}, function(source)
    if not PlayerOnBodycam[source] then
        return NotifyPlayerSv('Bodycam not turned on!', 'error', 3000, source)
    end
    pendingRecordings[source] = os.time() + Config.RecordTime + uploadGraceSeconds
    TriggerClientEvent('spy-bodycam:client:startRec', source)
end)

function NotifyPlayerSv(msg, type, time, src)
    if Config.Dependency.UseNotify == 'ox' then
        TriggerClientEvent('ox_lib:notify', src, { type = type or 'success', title = '', description = msg, duration = time })
    elseif Config.Dependency.UseNotify == 'qb' then
        TriggerClientEvent('QBCore:Notify', src, msg, type, time)
    elseif Config.Dependency.UseNotify == 'esx' then
        TriggerClientEvent('esx:showNotification', src, msg, type)
    end
end

AddEventHandler('playerDropped', function()
    local src = source
    pendingRecordings[src] = nil
    watchOrigins[src] = nil

    if activeDecoys[src] then
        activeDecoys[src] = nil
        TriggerClientEvent('spy-bodycam:client:deleteDecoyPed', -1, src)
    end

    if PlayerOnBodycam[src] then
        PlayerOnBodycam[src] = nil
        syncBodycamList()
    end
end)

CreateThread(function()
    while true do
        Wait(60000)
        local removed = false
        for netId in pairs(CarsOnBodycam) do
            if not DoesEntityExist(NetworkGetEntityFromNetworkId(netId)) then
                CarsOnBodycam[netId] = nil
                removed = true
            end
        end
        if removed then
            GlobalState.CarsOnBodycam = CarsOnBodycam
        end
    end
end)

local localVersion = GetResourceMetadata(resourceName, 'version')
local fxManifestUrl = "https://raw.githubusercontent.com/Your-Spy/spy-bodycam/main/%5Bspy-bodycam%5D/spy-bodycam/fxmanifest.lua"

local function extractVersion(fxManifestContent)
    for line in string.gmatch(fxManifestContent, "[^\r\n]+") do
        local version = line:match("^version%s+'(.-)'$")
        if version then return version end
    end
end

local function checkForUpdates()
    PerformHttpRequest(fxManifestUrl, function(statusCode, response)
        print([[^4
╔───────────────────────────────────────────────────────────────────────╗
  ____  ______   __          ____   ___  ______   ______    _    __  __
 / ___||  _ \ \ / /         | __ ) / _ \|  _ \ \ / / ___|  / \  |  \/  |
 \___ \| |_) \ V /   _____  |  _ \| | | | | | \ V / |     / _ \ | |\/| |
  ___) |  __/ | |   |_____| | |_) | |_| | |_| || || |___ / ___ \| |  | |
 |____/|_|    |_|           |____/ \___/|____/ |_| \____/_/   \_\_|  |_|

╚───────────────────────────────────────────────────────────────────────╝
                        ]])
        if statusCode == 200 then
            local remoteVersion = extractVersion(response)
            if remoteVersion and remoteVersion ~= localVersion then
                print("^2NEW UPDATE: ^2" .. remoteVersion .. "^3 | ^1CURRENT: " .. localVersion .. " ^9>> Download new version from github")
            else
                print("^2You are on latest version: ^2" .. localVersion)
            end
        else
            print("^1Failed to check for updates. Status code: " .. statusCode)
        end
    end, "GET", "", { ["Content-Type"] = "text/plain" })
end

AddEventHandler('onResourceStart', function(name)
    if name == resourceName then
        checkForUpdates()
    end
end)
