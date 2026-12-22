-- BienvenueStyle : embellit le panneau d'accueil (« Bienvenue ! ») déjà présent dans le jeu.
-- À placer dans un LocalScript : StarterPlayer > StarterPlayerScripts.
-- Ce script ne change que l'apparence : les textes, les étapes et le bouton
-- « Passer » restent gérés par le script d'origine. Pour annuler, supprimez-le.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TEXTE_BOUTON = "Passer" -- sert à retrouver le panneau

local rgb = Color3.fromRGB
local BLANC = Color3.new(1, 1, 1)
local CONTOUR_TEXTE = rgb(38, 16, 92)

-- Dégradé vertical { position, couleur, position, couleur, ... }
local function degrade(objet, points, rotation)
	local g = objet:FindFirstChildOfClass("UIGradient") or Instance.new("UIGradient")
	local cles = {}
	for i = 1, #points, 2 do
		table.insert(cles, ColorSequenceKeypoint.new(points[i], points[i + 1]))
	end
	g.Color = ColorSequence.new(cles)
	g.Rotation = rotation or 90
	g.Parent = objet
	return g
end

local function arrondi(objet, rayon)
	local c = objet:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	c.CornerRadius = rayon
	c.Parent = objet
end

local function contour(objet, couleur, epaisseur, mode)
	local s = objet:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	s.Color = couleur
	s.Thickness = epaisseur
	s.Transparency = 0
	s.ApplyStrokeMode = mode or Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = objet
	return s
end

local function dans(objet, conteneur)
	return conteneur ~= nil and (objet == conteneur or objet:IsDescendantOf(conteneur))
end

-- Remonte du bouton jusqu'au cadre qui contient aussi le titre et la description
local function trouverPanneau(bouton)
	local cadre = bouton.Parent
	while cadre and cadre:IsA("GuiObject") do
		local textes = 0
		for _, d in cadre:GetDescendants() do
			if d:IsA("TextLabel") and not dans(d, bouton) then textes += 1 end
		end
		if textes >= 2 and cadre.BackgroundTransparency < 1 then return cadre end
		cadre = cadre.Parent
	end
	return nil
end

-- La pastille : grand élément carré et coloré (celui qui contient l'œuf)
local function trouverPastille(panneau, bouton)
	local meilleure, taille = nil, 0
	for _, d in panneau:GetDescendants() do
		if d:IsA("GuiObject") and not dans(d, bouton) and d.BackgroundTransparency < 1 then
			local a = d.AbsoluteSize
			if a.X > taille and a.X >= panneau.AbsoluteSize.Y * 0.4 and math.abs(a.X - a.Y) <= 3 then
				meilleure, taille = d, a.X
			end
		end
	end
	return meilleure
end

local function animer(panneau, bouton, pastille, refletBordure)
	-- Le bouton grossit légèrement au survol
	if not bouton:FindFirstChildOfClass("UIScale") then
		local echelle = Instance.new("UIScale")
		echelle.Parent = bouton
		local function vers(valeur)
			TweenService:Create(echelle, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = valeur }):Play()
		end
		bouton.MouseEnter:Connect(function() vers(1.07) end)
		bouton.MouseLeave:Connect(function() vers(1) end)
	end

	local contenu = {}
	if pastille then
		for _, d in pastille:GetChildren() do
			if d:IsA("GuiObject") then table.insert(contenu, { objet = d, angle = d.Rotation }) end
		end
	end

	-- Le reflet tourne autour de la bordure, et l'œuf se balance
	local connexion
	connexion = RunService.RenderStepped:Connect(function()
		if not panneau:IsDescendantOf(game) then
			connexion:Disconnect()
			return
		end
		local t = os.clock()
		refletBordure.Rotation = (t * 60) % 360
		for _, c in contenu do
			c.objet.Rotation = c.angle + 7 * math.sin(t * 3)
		end
	end)
end

local function embellir(bouton)
	local panneau = trouverPanneau(bouton)
	if not panneau or panneau:GetAttribute("StyleBienvenue") then return end
	panneau:SetAttribute("StyleBienvenue", true)
	-- Les tailles réelles ne sont connues qu'une fois le panneau affiché
	while panneau.AbsoluteSize.Y < 1 do
		task.wait(0.2)
		if not panneau.Parent then return end
	end

	-- Fond violet brillant, bordure dorée
	panneau.BackgroundColor3 = BLANC
	panneau.BackgroundTransparency = 0
	degrade(panneau, { 0, rgb(142, 92, 255), 0.47, rgb(112, 64, 232), 0.5, rgb(94, 48, 210), 1, rgb(66, 30, 160) })
	arrondi(panneau, UDim.new(0, 26))
	local bordure = contour(panneau, BLANC, 5)
	local reflet = degrade(bordure, { 0, rgb(255, 176, 0), 0.42, rgb(255, 205, 50), 0.5, rgb(255, 250, 205), 0.58, rgb(255, 205, 50), 1, rgb(255, 150, 0) }, 0)

	-- Pastille de l'œuf
	local pastille = trouverPastille(panneau, bouton)
	if pastille then
		pastille.BackgroundColor3 = BLANC
		degrade(pastille, { 0, rgb(255, 240, 130), 0.5, rgb(255, 208, 50), 1, rgb(255, 150, 20) })
		contour(pastille, BLANC, 4)
	end

	-- Titre (texte le plus haut) et description
	local textes = {}
	for _, d in panneau:GetDescendants() do
		if d:IsA("TextLabel") and not dans(d, bouton) and not dans(d, pastille) then
			table.insert(textes, d)
		end
	end
	table.sort(textes, function(a, b) return a.AbsolutePosition.Y < b.AbsolutePosition.Y end)
	for i, l in textes do
		l.Font = Enum.Font.FredokaOne
		l.TextColor3 = BLANC
		contour(l, CONTOUR_TEXTE, i == 1 and 3 or 1.5, Enum.ApplyStrokeMode.Contextual)
		if i == 1 then
			degrade(l, { 0, rgb(255, 246, 150), 1, rgb(255, 190, 30) })
		end
	end

	-- Barres de progression : le dégradé garde les couleurs choisies par le jeu
	for _, d in panneau:GetDescendants() do
		if d:IsA("Frame") and not dans(d, bouton) and not dans(d, pastille) and d.BackgroundTransparency < 1 then
			local a = d.AbsoluteSize
			if a.Y >= 3 and a.Y <= 18 and (a.X == 0 or a.X > a.Y * 3) then
				degrade(d, { 0, BLANC, 0.5, rgb(255, 240, 215), 1, rgb(225, 180, 140) })
				arrondi(d, UDim.new(1, 0))
			end
		end
	end

	-- Bouton « Passer » avec un bord inférieur en relief
	bouton.BackgroundColor3 = BLANC
	bouton.BackgroundTransparency = 0
	degrade(bouton, { 0, rgb(255, 255, 255), 0.82, rgb(226, 212, 255), 0.84, rgb(170, 140, 235), 1, rgb(170, 140, 235) })
	arrondi(bouton, UDim.new(0, 16))
	contour(bouton, CONTOUR_TEXTE, 2.5)
	local ecrits = bouton:GetDescendants()
	table.insert(ecrits, bouton)
	for _, d in ecrits do
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			d.Font = Enum.Font.FredokaOne
			d.TextColor3 = rgb(84, 40, 190)
		end
	end

	animer(panneau, bouton, pastille, reflet)
end

local function examiner(objet)
	if not (objet:IsA("TextLabel") or objet:IsA("TextButton")) then return end
	if objet.Text ~= TEXTE_BOUTON then return end
	local bouton = objet:IsA("GuiButton") and objet or objet:FindFirstAncestorWhichIsA("GuiButton")
	if bouton then embellir(bouton) end
end

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
playerGui.DescendantAdded:Connect(function(objet)
	if objet:IsA("TextLabel") or objet:IsA("TextButton") then
		task.delay(0.3, examiner, objet) -- laisse le script d'origine finir de créer le panneau
	end
end)
task.wait(0.3)
for _, objet in playerGui:GetDescendants() do
	task.spawn(examiner, objet)
end
