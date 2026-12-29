-- Fabrique Parasite.rbxm (depuis la racine du dépôt) : lune run parasite/installeur.luau
local fs, rb = require("@lune/fs"), require("@lune/roblox")
local s = rb.Instance.new("Script")
s.Name = "ParasitePouvoir"
s.RunContext = rb.Enum.RunContext.Server
s.Source = fs.readFile("parasite/Parasite.server.luau")
local c = rb.Instance.new("Script")
c.Name = "ParasiteEffets"
c.RunContext = rb.Enum.RunContext.Client
c.Source = fs.readFile("parasite/Parasite.client.luau")
c.Parent = s
local t = rb.Instance.new("Tool")
t.Name = "Parasite"
t.ToolTip = "Clic : fouet  |  R : emprise  |  F : éveil"
t.RequiresHandle = false
t.CanBeDropped = false
t.Parent = s
fs.writeFile("parasite/Parasite.rbxm", rb.serializeModel({ s }))
for _, x in rb.deserializeModel(fs.readFile("parasite/Parasite.rbxm")) do
	print(x.ClassName, x.Name, x.RunContext)
	for _, y in x:GetChildren() do print("  ", y.ClassName, y.Name) end
end
