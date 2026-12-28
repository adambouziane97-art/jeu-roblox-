-- MOUVEMENTS : marche, trot, sprint, arrêt, toutes les directions et bond. Marche en R6 et en R15.
-- Installation : glisser Mouvements.rbxm dans Studio (il peut rester dans Workspace). Le supprimer rend les mouvements d'origine.
-- Maj gauche (ou bouton « Courir ») = sprint. Sauter en sprintant = bond.

-- ===== RÉGLAGES =====
-- La vitesse normale est celle déjà réglée dans le jeu (StarterPlayer > CharacterWalkSpeed). Le reste s'exprime par rapport à elle.
local MARCHE = 0.5 -- vitesse au démarrage
local SPRINT = 1.5 -- vitesse en sprint
local BOND = 1.9 -- vitesse pendant le bond
local ACCELERATION = 0.9 -- temps de montée : plus grand = accélère plus vite
local ZOOM_SPRINT = 8 -- élargit la vue en sprint (0 = désactivé)
local DISTANCE_MAX = 250 -- au-delà, les autres joueurs gardent l'animation d'origine

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")

local joueur = Players.LocalPlayer
local VITESSE_TROT = game:GetService("StarterPlayer").CharacterWalkSpeed
if VITESSE_TROT < 4 then VITESSE_TROT = 16 end
local VITESSE_MARCHE, VITESSE_SPRINT, VITESSE_BOND = VITESSE_TROT * MARCHE, VITESSE_TROT * SPRINT, VITESSE_TROT * BOND
local ECH = VITESSE_TROT / 16 -- les allures ci-dessous sont décrites pour une vitesse normale de 16
if joueur:GetAttribute("MouvementsActifs") then return end -- une seule copie à la fois
joueur:SetAttribute("MouvementsActifs", true)

local rad, sin, cos, max, min, abs, pi = math.rad, math.sin, math.cos, math.max, math.min, math.abs, math.pi
local ID, Y = CFrame.identity, Vector3.yAxis

local function vers(a, b, k, dt) -- lissage indépendant du nombre d'images par seconde
	return a + (b - a) * (1 - math.exp(-k * dt))
end

-- Allures : { vitesse, avant, arrière, bras avant, bras arrière, écart des bras, coude, buste penché, torsion, foulée, sol, rebond }
local ALLURES = {
	{ 0, 4, 6, 3, 3, 2, 4, 0, 1, 4.5, 1, 0 },
	{ 8, 26, 46, 34, 34, 5, 12, 5, 5, 6.8, 1, 0.05 },
	{ 16, 30, 76, 56, 58, 10, 32, 14, 10, 11, 0.75, 0.16 },
	{ 27, 48, 98, 116, 62, 20, 38, 38, 17, 16.5, 0.3, 0.3 },
}
local function allure(v)
	local a = ALLURES[1]
	for i = 2, #ALLURES do
		local b = ALLURES[i]
		if v < b[1] then
			local t, r = (v - a[1]) / (b[1] - a[1]), {}
			for j = 1, #a do r[j] = a[j] + (b[j] - a[j]) * t end
			return r
		end
		a = b
	end
	return a
end

-- Angle d'une jambe sur un cycle u (0 à 1) : pose devant, appui, poussée, traîne derrière, revient vite
local CLES = { { 0, 1, 0 }, { 0.25, 0, -0.08 }, { 0.5, 0, -0.62 }, { 0.72, 0, -1 }, { 0.88, 0.1, 0 }, { 1, 1, 0 } }
local function jambe(u, avant, arriere)
	u %= 1
	for i = 2, #CLES do
		local b = CLES[i]
		if u <= b[1] then
			local a = CLES[i - 1]
			local t = (u - a[1]) / (b[1] - a[1])
			t = t * t * (3 - 2 * t) * 0.6 + t * 0.4
			local va, vb = a[2] * avant + a[3] * arriere, b[2] * avant + b[3] * arriere
			return va + (vb - va) * t
		end
	end
	return avant
end

-- ===== ARTICULATIONS =====
local R6 = { RootJoint = "racine", Neck = "cou", ["Right Shoulder"] = "brasD", ["Left Shoulder"] = "brasG", ["Right Hip"] = "jambeD", ["Left Hip"] = "jambeG" }
local R15 = {
	Root = "racine", Waist = "taille", Neck = "cou", RightShoulder = "brasD", LeftShoulder = "brasG", RightElbow = "coudeD", LeftElbow = "coudeG",
	RightHip = "jambeD", LeftHip = "jambeG", RightKnee = "genouD", LeftKnee = "genouG", RightAnkle = "chevilleD", LeftAnkle = "chevilleG",
}

local persos = {}

local function preparer(modele)
	local hum = modele:FindFirstChildOfClass("Humanoid")
	local racine = modele:FindFirstChild("HumanoidRootPart")
	if not (hum and racine) then return nil end
	local r6 = hum.RigType == Enum.HumanoidRigType.R6
	local noms, j, n = r6 and R6 or R15, {}, 0
	for _, o in modele:GetDescendants() do
		local cle = noms[o.Name]
		if cle and not j[cle] then
			local c0, c1
			if o:IsA("Motor6D") then
				c0, c1 = o.C0, o.C1
			elseif o:IsA("AnimationConstraint") and o.Attachment0 and o.Attachment1 then
				c0, c1 = o.Attachment0.CFrame, o.Attachment1.CFrame
			end
			if c0 then
				j[cle] = { o = o, avant = c0.Rotation:Inverse(), apres = c1.Rotation }
				n += 1
			end
		end
	end
	if n < (r6 and 6 or 13) then return nil end
	-- longueur d'une jambe et hauteur de la hanche, mesurées sur le personnage
	local taille = racine.Size.Y / 2
	local L = r6 and 2 * taille or max(1, hum.HipHeight + racine.Size.Y / 2) * 0.86
	return {
		hum = hum, racine = racine, j = j, r6 = r6, e = taille, L = L,
		u = 0, v = 0, poids = 0, repos = 0, dir = Vector3.new(0, 0, -1), vitAvant = Vector3.zero,
		pencheX = 0, pencheXv = 0, pencheZ = 0, ecrase = 0, ecraseV = 0, air = 0, tAir = 0, bond = 0, chute = 0, cote = 1, lacet = 0, tourne = 0, brasDroit = 1,
	}
end

-- ===== POSE =====
local AU_SOL_NON = { [Enum.HumanoidStateType.Freefall] = true, [Enum.HumanoidStateType.Jumping] = true }
local SUSPENDU = {
	[Enum.HumanoidStateType.Climbing] = true, [Enum.HumanoidStateType.Swimming] = true, [Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Dead] = true, [Enum.HumanoidStateType.Physics] = true, [Enum.HumanoidStateType.PlatformStanding] = true,
	[Enum.HumanoidStateType.Ragdoll] = true, [Enum.HumanoidStateType.FallingDown] = true, [Enum.HumanoidStateType.GettingUp] = true,
}

-- rotation voulue (dans les axes du corps) -> valeur attendue par l'articulation, mélangée à l'animation d'origine
local function mettre(p, cle, cf, poids)
	local a = p.j[cle]
	if a and poids > 0.001 then
		local t = a.avant * cf * a.apres
		a.o.Transform = if poids > 0.999 then t else a.o.Transform:Lerp(t, poids)
	end
end

local function animer(p, dt)
	local hum, racine = p.hum, p.racine
	local etat = hum:GetState()
	local vit = racine.AssemblyLinearVelocity
	local loc = racine.CFrame:VectorToObjectSpace(vit) * Vector3.new(1, 0, 1)
	local brut = loc.Magnitude
	p.v = vers(p.v, min(brut / ECH, 45), 12, dt) -- vitesse ramenée à l'échelle des allures
	if brut > 1 then
		local d = p.dir:Lerp(loc / brut, 1 - math.exp(-12 * dt))
		if d.Magnitude > 0.05 then p.dir = d.Unit else p.dir = loc / brut end
	end

	if p.modele:GetAttribute("KatanaAction") then -- le katana pose le personnage : on s'efface tout de suite
		p.poids, p.vitAvant, p.repos = 0, vit, 1
		return
	end

	-- quand prendre la main sur l'animation d'origine
	local enAir = AU_SOL_NON[etat] == true
	p.repos = if brut > 0.6 or enAir then 0 else p.repos + dt
	local actif = not (SUSPENDU[etat] or hum.PlatformStand or hum.Sit or racine.Anchored) and p.repos < 0.7
	p.poids = vers(p.poids, actif and 1 or 0, actif and 14 or 9, dt)
	if p.poids < 0.002 then
		p.poids, p.vitAvant, p.pencheX, p.pencheXv = 0, vit, 0, 0
		return
	end

	-- inertie : le buste part en arrière quand on freine, en avant quand on démarre, et penche dans les virages
	local acc = racine.CFrame:VectorToObjectSpace((vit - p.vitAvant) / max(dt, 1 / 240)) / ECH
	p.vitAvant = vit
	local cibleX = if enAir then 0 else math.clamp(-acc.Z * 0.22, -22, 12)
	p.pencheXv += ((cibleX - p.pencheX) * 130 - p.pencheXv * 14) * dt
	p.pencheX += p.pencheXv * dt
	local regard = racine.CFrame.LookVector
	local lacet = math.atan2(-regard.X, -regard.Z)
	local ecart = (lacet - p.lacet + pi) % (2 * pi) - pi
	p.lacet = lacet
	p.tourne = vers(p.tourne, math.clamp(ecart / max(dt, 1 / 240), -7, 7), 8, dt)

	-- saut, bond, réception
	if enAir then
		if p.air < 0.02 and p.tAir == 0 then
			p.bond = math.clamp((p.v - 18) / 7, 0, 1)
			p.cote = if (p.u % 1) < 0.5 then 1 else -1 -- la jambe déjà devant mène le bond
		end
		p.tAir += dt
		p.chute = min(p.chute, vit.Y)
	elseif p.tAir > 0 then
		if p.tAir > 0.12 then p.ecraseV += math.clamp(-p.chute * 0.16, 1.5, 9) end
		p.tAir, p.chute = 0, 0
	end
	p.air = vers(p.air, enAir and 1 or 0, enAir and 16 or 13, dt)
	p.ecraseV += (-p.ecrase * 190 - p.ecraseV * 17) * dt
	p.ecrase = math.clamp(p.ecrase + p.ecraseV * dt, -0.1, 0.8)

	local a = allure(p.v)
	if not enAir then p.u = (p.u + p.v * ECH ^ 0.4 * dt / (a[10] * p.L / 2)) % 1 end

	-- directions : les jambes suivent le déplacement, le buste seulement un peu ; en marche arrière le cycle s'inverse
	local angle = math.atan2(-p.dir.X, -p.dir.Z)
	local recule = abs(angle) > rad(100)
	local oriente = if recule then angle - (angle > 0 and pi or -pi) else angle
	local sens = recule and -1 or 1
	local allant = cos(oriente)

	local avant, arriere = a[2], a[3] * (recule and 0.6 or 1)
	local uD, uG = p.u, p.u + 0.5
	if recule then uD, uG = -uD, -uG end
	local jD, jG = jambe(uD, avant, arriere), jambe(uG, avant, arriere)
	local s = cos(2 * pi * uD) -- +1 : jambe droite devant
	local bD = if s > 0 then -s * a[5] else -s * a[4]
	local bG = if s > 0 then s * a[4] else s * a[5]
	local eD, eG = a[6], a[6]
	local penche = a[8] * (recule and -0.25 or 1) * max(allant, 0.35)
	local torsion = s * a[9] * sens
	local hop = a[12] * (0.5 - 0.5 * cos(4 * pi * p.u))

	-- pose en l'air
	if p.air > 0.001 then
		local k, c = p.air, p.cote
		local monte = math.clamp(vit.Y / 40, -1, 1)
		local ouvre = math.clamp(1 - abs(monte - 0.45) * 0.9, 0.3, 1)
		-- bond : grand écart et buste penché ; saut simple : jambes souples, bras levés
		local b = p.bond
		local jA, jR = 14 + b * 46 * ouvre, -(18 + b * 62 * ouvre)
		local bA, bR = 35 + b * (55 + 35 * max(monte, 0)), if b > 0.3 then -70 * ouvre else 25
		local function m(x, y) return x + (y - x) * k end
		jD, jG = m(jD, c > 0 and jA or jR), m(jG, c > 0 and jR or jA)
		bD, bG = m(bD, c > 0 and bR or bA), m(bG, c > 0 and bA or bR)
		eD, eG = m(eD, 24 + b * 14), m(eG, 24 + b * 14)
		penche = m(penche, b * (22 - 14 * monte) + 4)
		torsion = m(torsion, c * 14 * b)
		hop *= 1 - k
	end

	penche += p.pencheX + p.ecrase * 38
	local roulis = math.clamp(p.tourne * p.v * 0.09, -14, 14) - p.dir.X * min(p.v, 16) * 0.5
	p.pencheZ = vers(p.pencheZ, roulis, 9, dt)
	local tourneBuste = oriente * 0.3 * min(p.v / 8, 1)

	-- hauteur : le pied le plus bas touche le sol, avec une phase en l'air qui grandit avec la vitesse
	local bas = max(cos(rad(jD)), cos(rad(jG)))
	local y = -(1 - bas) * p.L * a[11] * (1 - p.air) + hop * p.e - p.ecrase * p.e

	local W = p.poids
	local buste = CFrame.Angles(0, tourneBuste, 0) * CFrame.Angles(-rad(penche), 0, rad(p.pencheZ))
	local bassin = buste * CFrame.Angles(0, rad(torsion), 0)
	local recul = sin(rad(penche)) * p.e * 0.45 -- garde les hanches sous le corps quand il se penche
	local outil = p.modele:FindFirstChildOfClass("Tool")
	local tenu = outil ~= nil and outil.RequiresHandle
	p.brasDroit = vers(p.brasDroit, tenu and 0 or 1, 12, dt)

	local plie = bassin.Rotation:Inverse()
	local axe = CFrame.Angles(0, oriente * min(p.v / 4, 1) * (1 - p.air), 0)
	local plis = p.ecrase * 45

	if p.r6 then
		mettre(p, "racine", CFrame.new(0, y, -recul) * bassin, W)
		mettre(p, "cou", plie * CFrame.Angles(-rad(penche * 0.3), tourneBuste * 0.3, 0), W)
		for _, cote in { "D", "G" } do
			local ang = cote == "D" and jD or jG
			local u = (cote == "D" and uD or uG) % 1
			local leve = if u > 0.55 then sin((u - 0.55) / 0.45 * pi) * min(p.v / 16, 1) * 0.32 * (1 - p.air) else 0
			leve += p.ecrase * 0.75
			-- jambe rigide : elle remonte dans son axe au passage, comme si le genou pliait
			mettre(p, "jambe" .. cote, plie * axe * CFrame.Angles(rad(ang), 0, 0) * CFrame.new(0, leve * p.e, 0), W)
		end
		mettre(p, "brasD", CFrame.Angles(rad(bD), 0, rad(eD)), W * p.brasDroit)
		mettre(p, "brasG", CFrame.Angles(rad(bG), 0, -rad(eG)), W)
	else
		local tiers = CFrame.Angles(-rad(penche * 0.4), tourneBuste * 0.4, rad(p.pencheZ * 0.5)) * CFrame.Angles(0, -rad(torsion * 0.4), 0)
		mettre(p, "racine", CFrame.new(0, y, -recul * 0.5) * tiers, W)
		local haut = tiers:Inverse() * bassin
		mettre(p, "taille", haut, W)
		mettre(p, "cou", plie * CFrame.Angles(-rad(penche * 0.3), tourneBuste * 0.3, 0), W)
		local plieBas = tiers:Inverse()
		for _, cote in { "D", "G" } do
			local ang = cote == "D" and jD or jG
			local u = (cote == "D" and uD or uG) % 1
			-- le genou prend une partie du mouvement vers l'arrière
			local cuisse = if ang < 0 then ang * 0.74 else ang
			local genou = if ang < 0 then -ang * 0.36 else 0
			if u > 0.6 then genou += sin((u - 0.6) / 0.4 * pi) * 42 * min(p.v / 16, 1) * (1 - p.air) end
			genou += 6 + plis * 2
			cuisse += 3 + plis
			mettre(p, "jambe" .. cote, plieBas * axe * CFrame.Angles(rad(cuisse), 0, 0), W)
			mettre(p, "genou" .. cote, CFrame.Angles(-rad(genou), 0, 0), W)
			mettre(p, "cheville" .. cote, CFrame.Angles(rad(math.clamp((genou - cuisse) * 0.5, -20, 30)), 0, 0), W)
		end
		local coude = a[7] + p.air * p.bond * 10
		mettre(p, "brasD", CFrame.Angles(rad(bD * 0.88), 0, rad(eD * 0.7)), W * p.brasDroit)
		mettre(p, "brasG", CFrame.Angles(rad(bG * 0.88), 0, -rad(eG * 0.7)), W)
		mettre(p, "coudeD", CFrame.Angles(rad(coude), 0, 0), W * p.brasDroit)
		mettre(p, "coudeG", CFrame.Angles(rad(coude), 0, 0), W)
	end
end

-- ===== PERSONNAGES (chaque joueur voit les mouvements de tout le monde) =====
local function suivre(j)
	local function arrive(modele)
		task.spawn(function()
			modele:WaitForChild("HumanoidRootPart", 15)
			for _ = 1, 40 do -- l'avatar peut mettre un moment à charger
				if j.Character ~= modele then return end
				local ok, p = pcall(preparer, modele)
				if ok and p then
					p.modele = modele
					persos[j] = p
					return
				end
				task.wait(0.25)
			end
		end)
	end
	j.CharacterAdded:Connect(arrive)
	j.CharacterRemoving:Connect(function() persos[j] = nil end)
	-- changement d'apparence : les articulations sont recréées
	j.CharacterAppearanceLoaded:Connect(arrive)
	if j.Character then arrive(j.Character) end
end
Players.PlayerAdded:Connect(suivre)
Players.PlayerRemoving:Connect(function(j) persos[j] = nil end)
for _, j in Players:GetPlayers() do suivre(j) end

RunService.PreSimulation:Connect(function(dt)
	dt = min(dt, 1 / 20)
	local cam = workspace.CurrentCamera
	local ici = cam and cam.CFrame.Position or Vector3.zero
	for j, p in persos do
		if not p.racine.Parent or not p.j.racine.o.Parent then
			persos[j] = nil
			if j.Character then task.defer(function()
				local ok, neuf = pcall(preparer, j.Character)
				if ok and neuf then neuf.modele = j.Character persos[j] = neuf end
			end) end
		elseif j == joueur or (p.racine.Position - ici).Magnitude < DISTANCE_MAX then
			animer(p, dt)
		end
	end
end)

-- ===== VITESSE DU JOUEUR =====
local sprint, vitesse, posee, bondit, zoom = false, VITESSE_MARCHE, nil, false, 0
pcall(function() joueur.DevEnableMouseLock = false end) -- Maj gauche sert à sprinter

ContextActionService:BindAction("Sprinter", function(_, etat, input)
	if input.UserInputType == Enum.UserInputType.Touch then
		if etat == Enum.UserInputState.Begin then sprint = not sprint end -- au doigt : un appui active, un autre arrête
	else
		sprint = etat == Enum.UserInputState.Begin
	end
	return Enum.ContextActionResult.Pass
end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
ContextActionService:SetTitle("Sprinter", "Courir")
ContextActionService:SetPosition("Sprinter", UDim2.new(1, -170, 1, -110))

RunService.Heartbeat:Connect(function(dt)
	local p = persos[joueur]
	if not p then posee = nil return end
	local hum = p.hum
	-- un autre script a changé la vitesse (immobilisation, bonus) : on le laisse faire
	if posee and abs(hum.WalkSpeed - posee) > 0.05 then posee = nil end
	if not posee then
		if abs(hum.WalkSpeed - VITESSE_TROT) > 0.05 then return end
		posee = hum.WalkSpeed
	end

	local bouge = hum.MoveDirection.Magnitude > 0.1
	local enAir = AU_SOL_NON[hum:GetState()] == true
	if enAir then
		if not bondit and sprint and vitesse > VITESSE_TROT * 1.25 and p.racine.AssemblyLinearVelocity.Y > 10 then
			bondit = true
		end
	else
		bondit = false
		if bouge then
			local cible = sprint and VITESSE_SPRINT or VITESSE_TROT
			local pas = (cible < vitesse and 30 or ACCELERATION * 16) * ECH * dt
			vitesse += math.clamp(cible - vitesse, -pas, pas)
		else
			vitesse = VITESSE_MARCHE
		end
	end
	posee = bondit and VITESSE_BOND or vitesse
	hum.WalkSpeed = posee

	-- petit élargissement de la vue en sprint, sauf pendant les caméras spéciales (éclosion)
	local cam = workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Custom and ZOOM_SPRINT > 0 then
		local avant = zoom
		zoom = vers(zoom, (bouge and vitesse > VITESSE_TROT * 1.1) and ZOOM_SPRINT or 0, 6, dt)
		if zoom < 0.01 then zoom = 0 end
		if zoom ~= avant then cam.FieldOfView += zoom - avant end
	end
end)
