Upload = Upload or {}

-- U have to start the recording using /recordcam and the recording will be uploaded to any of the service below.

Upload.ServiceUsed = 'discord'   -- discord | fivemanage | fivemerr
Upload.Token = 'YOUR_TOKEN'      --  fivemanage or fivemerr | [*note - for discord webhook is to be changed below not here]
Upload.MaxVideoSizeMB = 25       -- Bigger uploads are rejected by the server. Discord's free limit is 10 MB.

-- FOR DISCORD LOGS
Upload.DiscordLogs = {
    Enabled = false,
    Username = 'Spy Bodycam Records',     -- Bot Username
    Title = 'Bodycam Records',            -- Message Title
}

-- Upload Hooks if Upload.ServiceUsed = discord
Upload.DefaultUploads = {   -- Default Upload of log if job not mentioned in Upload.JobUploads. 
    webhook = 'YOUR_WEBHOOK',
    author = {
        name = "Spy Bodycam",
        icon_url = "https://i.imgur.com/tMyAdkz.png"
    }
}

Upload.JobUploads = {  -- Job Speific Uploads
    ['police'] = {
        webhook = 'YOUR_WEBHOOK',
        author = {
            name = "Police Department",
            icon_url = "https://i.imgur.com/tMyAdkz.png"
        }
    }, -- Add more here
}
