fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bs_garages'
author 'BeyondSurvival'
description 'BeyondSurvival - personal car garages: store, take out, move between garages, upgrade per garage'
version '0.1.0'

shared_scripts {
    '@bs_core/shared/sh_bridge.lua',
    'config/config_garages.lua',
}

client_scripts { 'client/cl_main.lua' }
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/sv_main.lua',
}

dependencies { 'bs_core', 'bs_vehicles', 'bs_inventory', 'bs_interactions', 'bs_radial', 'oxmysql' }
