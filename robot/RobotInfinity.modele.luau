--[[ ROBOT DRAGON, RARETÉ INFINITY : installe le robot comme créature à obtenir dans les œufs
  1. File > Import > robot_roblox.fbx (sans fusionner les pièces). Inutile si le dernier RobotDragon est déjà dans la map.
  2. Glisse InstallerRobot.rbxm dans la vue 3D, puis lance cette ligne dans la barre de commandes (bouton Run) :
       require(workspace.InstallerRobot:Clone())()
  Ctrl+Z annule. Relancer met à jour les réglages ci-dessous sans rien créer en double.
  (Ce fichier peut aussi être lancé tel quel : RobloxStudioBeta.exe --task RunScript --runScriptFile ...) ]]
local NOM = "Robot Dragon"
local CHANCE_OEUF_NORMAL = 0.01 -- en %, prise sur la rareté la plus fréquente de l'œuf
local CHANCE_OEUF_GALAXIE = 0.5 -- en %
local PRIX_VENTE = 1000000
local ARGENT_PAR_SECONDE = 5000

local DONNEES = [==[
--@@DONNEES@@
]==]

local ANIMATION = [==[
-- Le bras se transforme en canon quand un joueur s'approche. Suit le modèle s'il bouge (éclosion, base).
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local modele = script.Parent
if not modele:IsDescendantOf(workspace) then return end
local D = require(modele:WaitForChild("Donnees"))
local repere = modele:WaitForChild("Repere")
local PRES, LOIN = 35, 50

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

local pieces, vu = {}, {}
for nom in D.pieces do
	pieces[nom] = modele:WaitForChild(nom)
	vu[nom] = pieces[nom].Transparency < 1
end

local function afficher(f)
	local ech = repere.Size.X -- studs par unité (suit la taille du modèle)
	local base = repere.CFrame * CFrame.new(0, -D.centre * ech, 0)
	local poses = {}
	for nom, cles in D.noeuds do
		local cf, s = pose(cles, f)
		poses[nom] = { cf, s }
	end
	for nom, p in D.pieces do
		local q, o = poses[p.n], pieces[nom]
		local s = q[2]
		local visible = math.max(s.X, s.Y, s.Z) > 0.03
		if visible ~= vu[nom] then
			vu[nom] = visible
			o.Transparency = if visible then 0 else 1
		end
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

local f, sens, dernier, bouge = 1, 0, repere.CFrame, 0
RunService.PreRender:Connect(function(dt)
	if not repere.Anchored then return end -- porté par un joueur : pose normale
	local perso = Players.LocalPlayer and Players.LocalPlayer.Character
	if perso then
		local d = (perso:GetPivot().Position - repere.Position).Magnitude
		if d < PRES then
			sens = 1
		elseif d > LOIN then
			sens = -1
		end
	end
	if repere.CFrame ~= dernier then
		dernier = repere.CFrame
		bouge = 0.5
	end
	bouge -= dt
	local nf = math.clamp(f + sens * dt * 30, 1, D.fin)
	if nf ~= f or (bouge > 0 and f > 1) then
		f = nf
		afficher(f)
	end
end)
]==]

local AJOUT_CONFIG = [==[
-- === ROBOT INFINITY (ajout automatique) ===
do
	local ID, NOM, CHANCE, CHANCE_GALAXIE, PRIX = "@ID", "@NOM", @CHANCE, @GALAXIE, @PRIX
	local rarete
	for _, r in ipairs(BrainrotConfig.Rarities) do
		if r.Id == ID then rarete = r end
	end
	if not rarete then
		-- la chance est prise sur la rareté la plus fréquente : le total reste à 100 %
		local max = BrainrotConfig.Rarities[1]
		for _, r in ipairs(BrainrotConfig.Rarities) do
			if r.Chance > max.Chance then max = r end
		end
		max.Chance -= CHANCE
		rarete = {Id = ID, Name = "Infinity", Chance = CHANCE, Color = Color3.fromRGB(98, 246, 236), SoundId = "rbxasset://sounds/victory.wav", SellPrice = PRIX}
		table.insert(BrainrotConfig.Rarities, rarete)
		local oeuf = BrainrotConfig.EggTypes and BrainrotConfig.EggTypes.Galaxie
		if oeuf then
			local gros
			for id, w in pairs(oeuf.Weights) do
				if not gros or w > oeuf.Weights[gros] then gros = id end
			end
			oeuf.Weights[gros] -= CHANCE_GALAXIE
			oeuf.Weights[ID] = CHANCE_GALAXIE
		end
	end
	table.insert(BrainrotConfig.Brainrots, {Name = NOM, Rarity = ID, Theme = "Robot", Color = Color3.fromRGB(240, 80, 36)})
end
-- === FIN ROBOT INFINITY ===
]==]

local Historique = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Editeur = game:GetService("ScriptEditorService")

-- un script ouvert dans un onglet peut être plus récent que .Source, et remettrait l'ancien texte
local function lire(s)
	local ok, texte = pcall(function() return Editeur:GetEditorSource(s) end)
	return if ok and type(texte) == "string" and texte ~= "" then texte else s.Source
end
local function fermerOnglet(s)
	pcall(function()
		local doc = Editeur:FindScriptDocument(s)
		if doc then doc:CloseAsync() end
	end)
end
local function ecrire(s, texte)
	s.Source = texte
	if s.Source ~= texte then
		Editeur:UpdateSourceAsync(s, function() return texte end)
	end
end

local function trouverScript(racine, nom)
	for _, o in racine:GetDescendants() do
		if o.Name == nom and o:IsA("LuaSourceContainer") then return o end
	end
	return nil
end
-- remplacement de texte simple (sans motif) ; renvoie nil si le texte n'existe pas
local function remplacer(source, avant, apres)
	local i, j = string.find(source, avant, 1, true)
	return if i then string.sub(source, 1, i - 1) .. apres .. string.sub(source, j + 1) else nil
end

-- ===== vérifications avant de toucher au jeu
local pack = ServerStorage:FindFirstChild("BrainrotPack")
assert(pack, "ServerStorage.BrainrotPack est introuvable.")
local config = trouverScript(game:GetService("ReplicatedStorage"), "BrainrotConfig")
assert(config, "Le module BrainrotConfig est introuvable.")
local baseServer = trouverScript(ServerScriptService, "BaseServer")
assert(baseServer, "Le script BaseServer est introuvable.")

-- charge une version d'essai de BrainrotConfig sans toucher à l'original
local function essayer(texte)
	local m = config:Clone()
	m.Source = texte
	local ok, r = pcall(require, m)
	if not ok then -- le module a peut-être besoin de ses voisins
		m = config:Clone()
		m.Source = texte
		m.Parent = config.Parent
		ok, r = pcall(require, m)
		m.Parent = nil
	end
	assert(ok, "BrainrotConfig ne se charge pas : " .. tostring(r))
	return r
end

local mod = Instance.new("ModuleScript")
mod.Name = "Donnees"
mod.Source = "local V = Vector3.new\nlocal D = {}\n" .. DONNEES .. "\nD.centre = 4.6\nreturn D\n"
local D = require(mod:Clone())

local ancien = pack:FindFirstChild("Robot") and pack.Robot:FindFirstChild(NOM)
local source, aImporte = nil, false
local function complet(parent)
	for nom in D.pieces do
		local o = parent:FindFirstChild(nom, true)
		if not (o and o:IsA("MeshPart")) then return false end
	end
	return true
end
for _, o in workspace:GetDescendants() do -- un import tout neuf passe avant le robot décoratif
	if o:IsA("MeshPart") and o.Name == "Corps_Peint" then
		local parent = o.Parent
		if not parent:GetAttribute("RobotAssemble") then
			while parent.Parent and parent.Parent ~= workspace and parent.Parent:IsA("Model") do
				parent = parent.Parent
			end
		end
		if complet(parent) then
			local neuf = not parent:GetAttribute("RobotAssemble")
			if not source or (neuf and not aImporte) then
				source, aImporte = parent, neuf
			end
		end
	end
end
source = source or ancien
if not source then
	error("Robot introuvable : importe d'abord robot_roblox.fbx (menu File > Import), sans fusionner les pièces, puis relance.", 0)
end
-- contrôle de l'import : chaque pièce doit avoir gardé ses proportions
local deformees = 0
if aImporte then
	for nom, p in D.pieces do
		local t, petit, grand = source:FindFirstChild(nom, true).Size, math.huge, 0
		for _, axe in { "X", "Y", "Z" } do
			if p.t[axe] > 0.05 then
				local k = t[axe] / p.t[axe]
				petit, grand = math.min(petit, k), math.max(grand, k)
			end
		end
		if grand > petit * 1.05 then deformees += 1 end
	end
end

-- ===== textes modifiés, préparés à l'avance
local src = lire(config)
local debut = string.find(src, "-- === ROBOT INFINITY (ajout automatique) ===", 1, true)
if debut then
	local _, fin = string.find(src, "-- === FIN ROBOT INFINITY ===\n", debut, true)
	assert(fin, "BrainrotConfig : la fin de l'ancien ajout est introuvable.")
	src = string.sub(src, 1, debut - 1) .. string.sub(src, fin + 1)
end
-- la rareté Infinity existe peut-être déjà dans le jeu : on la réutilise
local ID = "Infinity"
for _, r in essayer(src).Rarities do
	if string.find(string.lower(r.Id .. " " .. r.Name), "infini", 1, true) then ID = r.Id end
end
local pos
for p in string.gmatch(src, "()return BrainrotConfig") do pos = p end
assert(pos, "BrainrotConfig : ligne « return BrainrotConfig » introuvable.")
local ajout = AJOUT_CONFIG
for cle, v in { ["@ID"] = ID, ["@NOM"] = NOM, ["@CHANCE"] = CHANCE_OEUF_NORMAL, ["@GALAXIE"] = CHANCE_OEUF_GALAXIE, ["@PRIX"] = PRIX_VENTE } do
	ajout = string.gsub(ajout, cle, tostring(v))
end
local configSource = string.sub(src, 1, pos - 1) .. ajout .. string.sub(src, pos)
essayer(configSource) -- erreur ici = rien n'est modifié

local LIGNE = "\t" .. ID .. " = %d, -- Robot Infinity"
local baseSource = string.gsub(lire(baseServer), "\n\t" .. ID .. " = %d+, %-%- Robot Infinity", "")
if not string.find(baseSource, "%f[%w]" .. ID .. " = %d") then
	baseSource = remplacer(baseSource, "local INCOME = {", "local INCOME = {\n" .. string.format(LIGNE, ARGENT_PAR_SECONDE))
	assert(baseSource, "BaseServer : la table INCOME est introuvable.")
end

-- effets spéciaux : Infinity profite de ceux du Mythique (facultatif)
local effets = {}
for _, e in {
	{ ServerScriptService, "BrainrotServer", "if rarityIndex == 6 then", "if rarityIndex >= 6 then" },
	{ ServerScriptService, "BrainrotServer", 'if rarity.Id == "Legendaire" or rarity.Id == "Mythique" then', 'if rarity.Id == "Legendaire" or rarity.Id == "Mythique" or rarity.Id == "' .. ID .. '" then' },
	{ StarterPlayer, "BrainrotClient", "elseif rarityIndex == 6 then", "elseif rarityIndex >= 6 then" },
} do
	local s = trouverScript(e[1], e[2])
	local neuf = s and remplacer(effets[s] or lire(s), e[3], e[4])
	if neuf then effets[s] = neuf end
end

-- ===== installation
fermerOnglet(config)
fermerOnglet(baseServer)
for s in effets do fermerOnglet(s) end
local enreg = Historique:TryBeginRecording("Robot Infinity")
local ok, err = pcall(function()
	-- taille : un peu plus grand que les autres créatures
	local hauteurs = {}
	local dossier = pack:FindFirstChild("Normal")
	for _, m in if dossier then dossier:GetChildren() else {} do
		if m:IsA("Model") then
			local h = m:GetExtentsSize().Y
			if h > 0.5 then table.insert(hauteurs, h) end
		end
	end
	table.sort(hauteurs)
	local cible = math.clamp((hauteurs[math.ceil(#hauteurs / 2)] or 5) * 1.4, 4, 14)
	local T = cible / 9.2

	local modele = Instance.new("Model")
	modele.Name = NOM
	local rep = Instance.new("Part")
	rep.Name = "Repere"
	rep.Size = Vector3.new(T, T, T)
	rep.CFrame = CFrame.new(0, D.centre * T, 0)
	rep.Transparency = 1
	rep.Anchored = true
	rep.CanCollide = false
	rep.CanTouch = false
	rep.CanQuery = false
	rep.CastShadow = false
	rep.Parent = modele -- en premier : les effets et l'étiquette du jeu s'accrochent à lui

	for nom, p in D.pieces do
		local o = source:FindFirstChild(nom, true)
		if not aImporte then o = o:Clone() end
		local k = D.noeuds[p.n][1]
		local cf = CFrame.new(k[2], k[3], k[4], k[5], k[6], k[7], k[8])
		local s = Vector3.new(k[9], k[10], k[11])
		local t = p.t * s * T
		o.Size = Vector3.new(math.max(t.X, 0.01), math.max(t.Y, 0.01), math.max(t.Z, 0.01))
		o.CFrame = cf.Rotation + (cf * (p.c * s)) * T
		o.Transparency = if math.max(s.X, s.Y, s.Z) > 0.03 then 0 else 1
		o.Anchored = true
		o.CanCollide = false
		o.CanQuery = false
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
	-- pas de PrimaryPart (voulu par BaseServer) : l'avant du pivot est l'avant du robot
	modele.WorldPivot = rep.CFrame * CFrame.Angles(0, math.pi, 0)
	mod.Parent = modele
	local s = Instance.new("Script")
	s.Name = "Transformation"
	s.RunContext = Enum.RunContext.Client
	s.Source = ANIMATION
	s.Parent = modele

	local theme = pack:FindFirstChild("Robot")
	if not theme then
		theme = Instance.new("Folder")
		theme.Name = "Robot"
		theme.Parent = pack
	end
	if ancien then ancien.Parent = nil end
	modele.Parent = theme
	if aImporte and not source:FindFirstChildWhichIsA("BasePart", true) then
		source.Parent = nil -- coquille vide de l'import
	end

	ecrire(config, configSource)
	ecrire(baseServer, baseSource)
	for s_, texte in effets do ecrire(s_, texte) end

	local installeur = workspace:FindFirstChild("InstallerRobot", true)
	if installeur then installeur.Parent = nil end
	game:GetService("Selection"):Set({ modele }) -- montre le robot dans l'Explorateur

	print(string.format("✅ %s installé dans ServerStorage > BrainrotPack > Robot : rareté Infinity, %.1f studs de haut, +%d $/s en base.", NOM, 9.2 * T, ARGENT_PAR_SECONDE))
	if deformees > 0 then
		warn(string.format("⚠ %d pièces sur 78 n'ont pas les bonnes proportions : le robot risque d'être déformé.", deformees))
	end
	print("Teste avec Play, puis enregistre le jeu (Ctrl+S). Ctrl+Z annule tout.")
end)
if enreg then
	Historique:FinishRecording(enreg, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
end
if not ok then
	error(err, 0)
end
