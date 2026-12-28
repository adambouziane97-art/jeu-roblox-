-- Fabrique Katana.rbxm (depuis la racine du dépôt) : lune run katana/installeur.luau
local fs, rb = require("@lune/fs"), require("@lune/roblox")
local s = rb.Instance.new("Script")
s.Name = "KatanaDragon"
s.RunContext = rb.Enum.RunContext.Server
s.Source = fs.readFile("katana/Katana.server.luau")
local c = rb.Instance.new("Script")
c.Name = "KatanaEffets"
c.RunContext = rb.Enum.RunContext.Client
c.Source = fs.readFile("katana/Katana.client.luau")
c.Parent = s
local t = rb.Instance.new("Tool")
t.Name = "Katana"
t.ToolTip = "Clic : coupe  |  R : croissant  |  F : dragon"
t.RequiresHandle = false
t.CanBeDropped = false
t.Parent = s
fs.writeFile("katana/Katana.rbxm", rb.serializeModel({ s }))
for _, x in rb.deserializeModel(fs.readFile("katana/Katana.rbxm")) do
	print(x.ClassName, x.Name, x.RunContext)
	for _, y in x:GetChildren() do print("  ", y.ClassName, y.Name) end
end
