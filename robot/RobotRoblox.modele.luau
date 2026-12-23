--[[ ROBOT DRAGON : assemblage + animation de transformation
  1. Dans Studio : Importer 3D (3D Import) > robot_roblox.fbx > Importer.
     Les pièces arrivent toutes empilées au même endroit : c'est normal.
  2. Affichage > Barre de commandes : colle TOUT ce fichier, puis Entrée.
  Le robot s'assemble devant ta caméra. En jeu, son bras se transforme en canon
  quand un joueur s'approche, et redevient normal quand il s'éloigne. Ctrl+Z annule. ]]
local TAILLE = 2 -- studs par unité (2 = robot d'environ 20 studs de haut)

local DONNEES = [==[
--@@DONNEES@@
]==]

local ANIMATION = [==[
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local modele = script.Parent
local D = require(modele:WaitForChild("Donnees"))
local PRES, LOIN = 45, 60 -- distances (studs) pour déclencher et annuler

local function pose(cles, f)
	local a = cles[1]
	for i = 2, #cles do
		local b = cles[i]
		if f < b[1] then
			local t = math.max(0, (f - a[1]) / (b[1] - a[1]))
			local ca = CFrame.new(a[2], a[3], a[4], a[5], a[6], a[7], a[8])
			local cb = CFrame.new(b[2], b[3], b[4], b[5], b[6], b[7], b[8])
			return ca:Lerp(cb, t), Vector3.new(a[9], a[10], a[11]):Lerp(Vector3.new(b[9], b[10], b[11]), t)
		end
		a = b
	end
	return CFrame.new(a[2], a[3], a[4], a[5], a[6], a[7], a[8]), Vector3.new(a[9], a[10], a[11])
end

local pieces = {}
for nom in D.pieces do
	pieces[nom] = modele:WaitForChild(nom)
end
local ech = D.taille * modele:GetScale()
local corps = D.pieces.Corps_Peint
local c0 = pose(D.noeuds.Corps, 1)
local base = pieces.Corps_Peint.CFrame * (c0.Rotation + (c0 * corps.c) * ech):Inverse()

local function afficher(f)
	local poses = {}
	for nom, cles in D.noeuds do
		local cf, s = pose(cles, f)
		poses[nom] = { cf, s, #cles > 1 }
	end
	for nom, p in D.pieces do
		local q, o = poses[p.n], pieces[nom]
		if q[3] then
			local s = q[2]
			local visible = math.max(s.X, s.Y, s.Z) > 0.03
			o.Transparency = if visible then 0 else 1
			if visible then
				o.CFrame = base * (q[1].Rotation + (q[1] * (p.c * s)) * ech)
				local t = p.t * s * ech
				t = Vector3.new(math.max(t.X, 0.01), math.max(t.Y, 0.01), math.max(t.Z, 0.01))
				if (o.Size - t).Magnitude > 0.002 then
					o.Size = t
				end
			end
		end
	end
end

local f, sens = 1, 0
afficher(1)
RunService.Heartbeat:Connect(function(dt)
	local perso = Players.LocalPlayer and Players.LocalPlayer.Character
	if perso then
		local d = (perso:GetPivot().Position - base.Position).Magnitude
		if d < PRES then
			sens = 1
		elseif d > LOIN then
			sens = -1
		end
	end
	local nf = math.clamp(f + sens * dt * 30, 1, D.fin)
	if nf ~= f then
		f = nf
		afficher(f)
	end
end)
]==]

local Selection = game:GetService("Selection")
local Historique = game:GetService("ChangeHistoryService")

-- cherche le modèle importé (sélection d'abord)
local source
local function chercher(racine)
	for _, o in racine:GetDescendants() do
		if not source and o:IsA("MeshPart") and o.Name == "Corps_Peint" and not o.Parent:GetAttribute("RobotAssemble") then
			source = o.Parent
			while source.Parent and source.Parent ~= workspace and source.Parent:IsA("Model") do
				source = source.Parent
			end
		end
	end
end
for _, o in Selection:Get() do
	chercher(o)
end
if not source then
	chercher(workspace)
end
if not source then
	error("Robot introuvable : importe d'abord robot_roblox.fbx avec Importer 3D (sans fusionner les pièces).")
end

local trouve = {}
for _, o in source:GetDescendants() do
	if o:IsA("MeshPart") then
		trouve[o.Name] = o
	end
end

local enreg = Historique:TryBeginRecording("Robot dragon")
local ok, err = pcall(function()
	local modele = Instance.new("Model")
	modele.Name = "RobotDragon"
	modele:SetAttribute("RobotAssemble", true)
	local mod = Instance.new("ModuleScript")
	mod.Name = "Donnees"
	mod.Source = "local V = Vector3.new\nlocal D = {taille = " .. TAILLE .. "}\n" .. DONNEES .. "\nreturn D\n"
	local D = require(mod:Clone())

	local manque = {}
	for nom in D.pieces do
		if not trouve[nom] then
			table.insert(manque, nom)
		end
	end
	if #manque > 0 then
		error("Pièces manquantes : " .. table.concat(manque, ", ") .. ". Réimporte le fichier sans fusionner les pièces.")
	end

	-- position : au sol, à 45 studs devant la caméra, tourné vers elle
	local cam = workspace.CurrentCamera.CFrame
	local dir = Vector3.new(cam.LookVector.X, 0, cam.LookVector.Z)
	dir = if dir.Magnitude > 0.01 then dir.Unit else Vector3.new(0, 0, -1)
	local but = cam.Position + dir * 45
	local rp = RaycastParams.new()
	rp.FilterDescendantsInstances = { source }
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local sol = workspace:Raycast(but + Vector3.new(0, 20, 0), Vector3.new(0, -1000, 0), rp)
	local pied = if sol then sol.Position else but
	pied -= Vector3.new(0, D.bas * TAILLE, 0)
	local base = CFrame.fromMatrix(pied, Vector3.new(-dir.Z, 0, dir.X), Vector3.new(0, 1, 0), -dir) -- l'avant du robot (+Z) regarde la caméra

	local bizarre = 0
	for nom, p in D.pieces do
		local o = trouve[nom]
		local k = D.noeuds[p.n][1]
		local cf = CFrame.new(k[2], k[3], k[4], k[5], k[6], k[7], k[8])
		local s = Vector3.new(k[9], k[10], k[11])
		local m, t = o.Size, p.t -- proportions attendues ?
		local r = m.Magnitude / t.Magnitude
		if (m - t * r).Magnitude > 0.05 * m.Magnitude then
			bizarre += 1
		end
		local taille = t * s * TAILLE
		o.Size = Vector3.new(math.max(taille.X, 0.01), math.max(taille.Y, 0.01), math.max(taille.Z, 0.01))
		o.CFrame = base * (cf.Rotation + (cf * (p.c * s)) * TAILLE)
		o.Transparency = if math.max(s.X, s.Y, s.Z) > 0.03 then 0 else 1
		o.Anchored = true
		o.CanCollide = nom == "Corps_Peint"
		o.CanQuery = o.CanCollide
		o.CanTouch = false
		o.Material = Enum.Material.SmoothPlastic
		if p.g == "Contour" then
			o.Color = Color3.fromRGB(14, 12, 22)
			o.CastShadow = false
		elseif p.g == "Lumiere" then
			o.Color = Color3.fromRGB(98, 246, 236)
			o.Material = Enum.Material.Neon
			o.CastShadow = false
		end
		o.Parent = modele
	end
	modele.PrimaryPart = trouve.Corps_Peint
	modele.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	mod.Parent = modele
	local s = Instance.new("Script")
	s.Name = "Transformation"
	s.RunContext = Enum.RunContext.Client
	s.Source = ANIMATION
	s.Parent = modele
	modele.Parent = workspace
	if source ~= workspace and not source:FindFirstChildWhichIsA("BasePart", true) then
		source.Parent = nil -- coquille vide de l'import
	end
	Selection:Set({ modele })
	if bizarre > 0 then
		warn(bizarre .. " pièces n'ont pas les proportions prévues : si le robot est déformé, envoie-moi une capture.")
	end
	print("Robot dragon assemblé. Appuie sur Play et approche-toi !")
end)
if enreg then
	Historique:FinishRecording(enreg, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
end
if not ok then
	error(err)
end
