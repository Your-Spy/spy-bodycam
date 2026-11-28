fx_version 'cerulean'

game "gta5"

author "Spy-Script"
version '2.5.6'

lua54 'yes'

ui_page 'web/index.html'

shared_script {
  "config.lua",
  '@ox_lib/init.lua',
}

server_script {
  '@oxmysql/lib/MySQL.lua',
  'server/upload_config.lua',
  'server/upload.js',
  'server/server.lua',
}

client_script {
  'client/**',
}

files {
  'web/**',
  "node_modules/fivem-game-view/**/*",
}
