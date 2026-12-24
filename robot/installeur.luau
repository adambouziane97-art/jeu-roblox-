-- Fabrique InstallerRobot.rbxm à partir de RobotInfinity.commande.luau : lune run robot/installeur.luau
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local dossier = (...) or "robot"

local source = "return function()\n" .. fs.readFile(dossier .. "/RobotInfinity.commande.luau") .. "\nend\n"
luau.compile(source) -- erreur de syntaxe = pas de fichier
assert(#source < 199000, "trop long pour un script Roblox")
local m = roblox.Instance.new("ModuleScript")
m.Name = "InstallerRobot"
m.Source = source
fs.writeFile(dossier .. "/InstallerRobot.rbxm", roblox.serializeModel({ m }))
local relu = roblox.deserializeModel(fs.readFile(dossier .. "/InstallerRobot.rbxm"))
assert(#relu == 1 and relu[1].ClassName == "ModuleScript" and relu[1].Name == "InstallerRobot" and relu[1].Source == source, "relecture différente")
print("InstallerRobot.rbxm : " .. #source .. " caractères, relu à l'identique")
