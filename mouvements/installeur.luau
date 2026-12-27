-- Fabrique Mouvements.rbxm (depuis la racine du dépôt) : lune run mouvements/installeur.luau
local fs, rb = require("@lune/fs"), require("@lune/roblox")
local s = rb.Instance.new("Script")
s.Name = "Mouvements"
s.RunContext = rb.Enum.RunContext.Client -- s'exécute chez chaque joueur, même rangé dans Workspace
s.Source = fs.readFile("mouvements/Mouvements.client.luau")
fs.writeFile("mouvements/Mouvements.rbxm", rb.serializeModel({ s }))
local r = rb.deserializeModel(fs.readFile("mouvements/Mouvements.rbxm"))[1]
print(r.ClassName, r.Name, r.RunContext, #r.Source)
