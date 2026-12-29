-- PARASITE (chez chaque joueur) : tentacules, transformation et démon d'ombre.
-- Clic = fouet · R = emprise · F = éveil. Sur téléphone : toucher l'écran et deux boutons.

-- ===== RÉGLAGES =====
local CINEMATIQUE = true -- pendant l'éveil, la caméra du lanceur passe devant pour voir le démon
local SECOUSSE = 1 -- secousses de caméra (0 = aucune)
local DISTANCE_MAX = 400 -- au-delà, les attaques des autres ne sont pas dessinées

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")

local joueur = Players.LocalPlayer
if joueur:GetAttribute("ParasiteActif") then return end
joueur:SetAttribute("ParasiteActif", true)
local event = ReplicatedStorage:WaitForChild("ParasiteEvent")

local rad, sin, cos, pi, max, min, clamp = math.rad, math.sin, math.cos, math.pi, math.max, math.min, math.clamp
local V, C = Vector3.new, CFrame.new
local RGB = Color3.fromRGB
local NOIR, BLEU, MAUVE, BLANC = RGB(10, 4, 18), RGB(64, 48, 232), RGB(196, 128, 255), RGB(250, 240, 255)

local function doux(a, b, x) -- 0 avant a, 1 après b, progressif entre les deux
	x = clamp((x - a) / (b - a), 0, 1)
	return x * x * (3 - 2 * x)
end

local dossier = Instance.new("Folder")
dossier.Name = "EffetsParasite"
dossier.Parent = workspace

local function piece(classe, taille, couleur, matiere, parent)
	local p = Instance.new(classe)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Size, p.Color, p.Material = taille, couleur, matiere
	p.Parent = parent
	return p
end

local function son(nom, parent, vitesse, volume)
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/" .. nom .. ".wav"
	s.PlaybackSpeed, s.Volume, s.RollOffMaxDistance = vitesse, volume, 200
	s.Parent = parent
	s:Play()
	task.delay(4, function() s:Destroy() end)
end

-- ===== RUBANS (Beam face à la caméra) =====
local function ruban(ancre, couleur, lumiere, transparence, z)
	local a, b, r = Instance.new("Attachment"), Instance.new("Attachment"), Instance.new("Beam")
	a.Parent, b.Parent = ancre, ancre
	r.Attachment0, r.Attachment1 = a, b
	r.FaceCamera, r.LightInfluence, r.LightEmission = true, 0, lumiere
	r.Color, r.Transparency, r.ZOffset = ColorSequence.new(couleur), NumberSequence.new(transparence), z
	r.Segments, r.Width0, r.Width1 = 1, 0, 0
	r.Parent = ancre
	return { r = r, a = a, b = b }
end
local TOURNE = CFrame.Angles(0, pi / 2, 0)
local function axe(p, d) -- l'axe X d'un Attachment donne le départ de la courbe
	return CFrame.lookAt(p, p + d, if math.abs(d.Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis) * TOURNE
end
local function tendre(q, p0, p1, w0, w1, d0, d1)
	local e = p1 - p0
	local l = e.Magnitude
	if l < 0.01 then q.r.Width0, q.r.Width1 = 0, 0 return end
	if d0 and d0.Magnitude < 1e-4 then d0 = e end -- cible immobile : pas de direction
	if d1 and d1.Magnitude < 1e-4 then d1 = e end
	q.a.WorldCFrame, q.b.WorldCFrame = axe(p0, d0 or e), axe(p1, d1 or e)
	q.r.Width0, q.r.Width1 = w0, w1
	if d0 then q.r.CurveSize0, q.r.CurveSize1, q.r.Segments = l / 3, l / 3, 8 end
end
-- ===== EFFETS EN COURS =====
local effets = {}
local function lancer(maj, fin)
	table.insert(effets, { t = 0, maj = maj, fin = fin })
	return effets[#effets]
end
local tremble, nuit = 0, 0

local function nouvelleAncre(p)
	local a = piece("Part", V(1, 1, 1), NOIR, Enum.Material.SmoothPlastic, dossier)
	a.Transparency, a.CFrame = 1, C(p)
	return a
end
local function fumee(parent, couleur, taille, rythme, vie, vitesse)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color, e.LightInfluence, e.LightEmission = ColorSequence.new(couleur), 0, 0
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, taille * 0.7), NumberSequenceKeypoint.new(1, taille) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.3, 0.25), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime, e.Speed, e.SpreadAngle = NumberRange.new(vie * 0.7, vie), NumberRange.new(vitesse * 0.4, vitesse), Vector2.new(180, 180)
	e.Rotation, e.RotSpeed, e.Rate, e.Enabled = NumberRange.new(0, 360), NumberRange.new(-40, 40), rythme, false
	e.LockedToPart, e.ZOffset = true, -4 -- derrière le visage
	e.Parent = parent
	return e
end

-- ===== TENTACULE : trois brins tressés =====
local BRINS, MORCEAUX = 3, 8
local function creerTentacule(ancre)
	local x = { b = {}, l = {} }
	for i = 1, BRINS do
		x.b[i] = {}
		for k = 1, MORCEAUX do x.b[i][k] = ruban(ancre, i == 1 and RGB(66, 30, 128) or RGB(30, 14, 58), 0, 0, i * 0.03) end
	end
	for k = 1, MORCEAUX do x.l[k] = ruban(ancre, MAUVE, 0.6, 0.15, 0.2) end
	return x
end
-- g : le ventre de la courbe ; ep : épaisseur ; lueur : 0 à 1
local function dessinerTentacule(x, p0, p1, g, ep, t, lueur)
	local e = p1 - p0
	local L = e.Magnitude
	if L < 0.2 or ep < 0.01 then
		for i = 1, BRINS do for k = 1, MORCEAUX do x.b[i][k].r.Width0, x.b[i][k].r.Width1 = 0, 0 end end
		for k = 1, MORCEAUX do x.l[k].r.Width0, x.l[k].r.Width1 = 0, 0 end
		return
	end
	local d = e / L
	local u = d:Cross(math.abs(d.Y) > 0.95 and Vector3.xAxis or Vector3.yAxis).Unit
	local v = d:Cross(u)
	local function pt(s, i, r)
		local q = 1 - s
		local base = p0 * (q * q * q) + (p0 + e * 0.25 + g) * (3 * q * q * s) + (p0 + e * 0.75 + g * 0.7) * (3 * q * s * s) + p1 * (s * s * s)
		local a = i * 2 * pi / BRINS + s * L * 0.55 - t * 3
		local rr = r * ep * (0.55 + 0.45 * sin(pi * s)) + ep * 0.5 * sin(s * 9 - t * 8) * sin(pi * s)
		return base + u * cos(a) * rr + v * sin(a) * rr
	end
	local function epais(s) return ep * (1.05 - 0.55 * s) end
	for i = 1, BRINS do
		for k = 1, MORCEAUX do
			local s0, s1 = (k - 1) / MORCEAUX, k / MORCEAUX
			tendre(x.b[i][k], pt(s0, i, 0.55), pt(s1, i, 0.55), epais(s0), epais(s1), pt(s0 + 0.01, i, 0.55) - pt(s0 - 0.01, i, 0.55), pt(s1 + 0.01, i, 0.55) - pt(s1 - 0.01, i, 0.55))
			if i == 1 then tendre(x.l[k], pt(s0, 1, 0.75), pt(s1, 1, 0.75), epais(s0) * (0.16 + 0.35 * lueur), epais(s1) * (0.16 + 0.35 * lueur), pt(s0 + 0.01, 1, 0.75) - pt(s0 - 0.01, 1, 0.75), pt(s1 + 0.01, 1, 0.75) - pt(s1 - 0.01, 1, 0.75)) end
		end
	end
end

-- ===== ONDE DE CHOC : anneau bleu et mauve, u et v = son plan =====
local COUCHES = { { BLEU, 0.2, 0.1, 0, 1, 0 }, { RGB(120, 60, 230), 0.3, 0.05, 0.05, 0.5, 0.24 }, { MAUVE, 0.6, 0, 0.1, 0.22, 0.36 }, { BLANC, 0.9, 0, 0.15, 0.06, 0.46 }, { MAUVE, 0.7, 0, 0.16, 0.05, 0.1 }, { NOIR, 0, 0.1, 0.12, 0.05, -0.75 }, { NOIR, 0, 0.1, 0.12, 0.035, -1.3 } }
local function onde(centre, u, v, rayon, epaisseur, duree)
	local ancre = nouvelleAncre(centre)
	local q = {}
	for i, c in COUCHES do
		q[i] = {}
		for k = 1, 12 do q[i][k] = ruban(ancre, c[1], c[2], c[3], c[4]) end
	end
	lancer(function(t)
		local k0 = t / duree
		local grand = 1 - (1 - min(k0, 1)) ^ 3
		local ep = epaisseur * doux(0, 0.12, k0) * (1 - doux(0.35, 1, k0))
		for i, c in COUCHES do
			local r = max(0.2, rayon * (0.25 + 0.75 * grand) + c[6] * epaisseur)
			for k = 1, 12 do
				local a0, a1 = (k - 1) / 6 * pi + i, k / 6 * pi + i
				local function bord(a) return ep * c[5] * (i <= 3 and (0.75 + 0.25 * sin(a * 2 + i)) or max(0, 0.4 + sin(a * 2 + t * 9 + i))) end
				tendre(q[i][k], centre + (u * cos(a0) + v * sin(a0)) * r, centre + (u * cos(a1) + v * sin(a1)) * r, bord(a0), bord(a1), v * cos(a0) - u * sin(a0), v * cos(a1) - u * sin(a1))
			end
		end
		return k0 >= 1
	end, function() ancre:Destroy() end)
end

-- ===== ÉTOILE D'IMPACT ET CRISTAUX =====
local function etoile(centre, taille, alea, versHaut)
	local ancre = nouvelleAncre(centre)
	local q = {}
	for i = 1, 20 do
		local d = V(alea:NextNumber(-1, 1), alea:NextNumber(versHaut and 0.05 or -1, 1), alea:NextNumber(-1, 1)).Unit
		local couleur = if i % 3 == 0 then BLANC elseif i % 3 == 1 then RGB(48, 20, 92) else MAUVE
		q[i] = { a = ruban(ancre, couleur, i % 3 == 1 and 0 or 0.5, 0, i * 0.01), b = ruban(ancre, couleur, i % 3 == 1 and 0 or 0.5, 0, i * 0.01), d = d, l = taille * alea:NextNumber(0.5, 1), w = alea:NextNumber(0.1, 0.24) * taille / 5 }
	end
	lancer(function(t)
		local s, f = 1 - math.exp(-16 * t), doux(0.12, 0.45, t)
		for _, x in q do
			local a, b, c = centre + x.d * x.l * (0.1 + 0.75 * f), centre + x.d * x.l * (0.25 * s + 0.65 * f), centre + x.d * x.l * s * (1 + 0.1 * f)
			tendre(x.a, a, b, 0, x.w * (1 - f))
			tendre(x.b, b, c, x.w * (1 - f), 0)
		end
		return t > 0.45
	end, function() ancre:Destroy() end)
end
local function debris(centre, nombre, taille, force, couleurs, matiere, alea, duree)
	local ancre = nouvelleAncre(centre)
	local l = {}
	for i = 1, nombre do
		local s = taille * alea:NextNumber(0.35, 1)
		local p = piece(i % 3 == 0 and "WedgePart" or "Part", V(s, s * alea:NextNumber(0.4, 1), s * alea:NextNumber(0.5, 1.2)), couleurs[(i - 1) % #couleurs + 1], matiere, ancre)
		p.CFrame = C(centre + V(alea:NextNumber(-1, 1), alea:NextNumber(0, 1), alea:NextNumber(-1, 1)) * taille) * CFrame.Angles(alea:NextNumber(0, 6), alea:NextNumber(0, 6), 0)
		l[i] = { p = p, s = p.Size, v = V(alea:NextNumber(-1, 1) * force, alea:NextNumber(0.5, 1.5) * force, alea:NextNumber(-1, 1) * force), r = CFrame.Angles(alea:NextNumber(-0.2, 0.2), alea:NextNumber(-0.2, 0.2), 0) }
	end
	local sol = centre.Y - 1.2
	lancer(function(t, dt)
		for _, x in l do
			x.v -= V(0, 60 * dt, 0)
			local cf = x.p.CFrame
			if cf.Position.Y < sol and x.v.Y < 0 then x.v = V(x.v.X * 0.5, -x.v.Y * 0.25, x.v.Z * 0.5) end
			x.p.CFrame = (cf + x.v * dt) * x.r
			x.p.Size = x.s * max(0.01, 1 - doux(0.55, 1, t / duree))
		end
		return t > duree
	end, function() ancre:Destroy() end)
end
local function eclater(centre, alea) -- le mannequin se change en cristaux
	debris(centre, 42, 0.85, 17, { RGB(140, 80, 255), MAUVE, RGB(70, 36, 140) }, Enum.Material.Neon, alea, 1.5)
	etoile(centre, 10, alea)
end
local function flaque(p, alea, vie) -- traces d'énergie violette au sol
	local ancre = nouvelleAncre(p)
	local l = {}
	for i = 1, 7 do
		local s = alea:NextNumber(1, 3.6)
		local x = piece("Part", V(0.08, s, s), i % 3 == 0 and RGB(104, 58, 190) or RGB(58, 26, 112), Enum.Material.SmoothPlastic, ancre)
		x.Shape = Enum.PartType.Cylinder
		x.CFrame = C(p + V(alea:NextNumber(-3.4, 3.4), 0.02 + i * 0.012, alea:NextNumber(-3.4, 3.4))) * CFrame.Angles(0, 0, pi / 2)
		l[i] = { p = x, s = s }
	end
	lancer(function(t)
		local k = doux(0, 0.2, t) * (1 - doux(vie - 1, vie, t))
		for _, x in l do x.p.Size = V(0.08, max(0.05, x.s * k), max(0.05, x.s * k)) end
		return t > vie
	end, function() ancre:Destroy() end)
end
local function impact(p, alea, gros)
	debris(p, gros and 24 or 13, gros and 1.7 or 1.2, gros and 26 or 19, { RGB(52, 50, 62), RGB(76, 74, 90), RGB(58, 34, 96) }, Enum.Material.Slate, alea, 1.5)
	etoile(p, gros and 13 or 8, alea, true)
	flaque(p - V(0, 1.2, 0), alea, 5)
	tremble = max(tremble, gros and 1.5 or 0.8)
	local a = nouvelleAncre(p)
	son("collide", a, gros and 0.45 or 0.65, 1)
	task.delay(3, function() a:Destroy() end)
end

-- ===== LE MANNEQUIN (la cible) =====
local GRIS = RGB(176, 174, 186)
local function creerMannequin(parent)
	local m = {}
	local function aj(t, couleur, cf, mat)
		table.insert(m, { p = piece("Part", t, couleur, mat or Enum.Material.SmoothPlastic, parent), cf = cf, s = t })
	end
	aj(V(2, 2, 1), GRIS, C(0, 0, 0))
	aj(V(1.15, 1.15, 1.15), RGB(205, 203, 214), C(0, 1.6, 0))
	for _, x in { -1, 1 } do
		aj(V(0.95, 1.9, 0.95), GRIS, C(x * 1.75, 0.15, 0) * CFrame.Angles(0, 0, rad(x * 32)))
		aj(V(0.95, 1.9, 0.95), GRIS, C(x * 0.62, -1.85, 0) * CFrame.Angles(0, 0, rad(x * 12)))
		for _, k in { -0.35, 0.05 } do -- bandes violettes
			aj(V(1, 0.16, 1), RGB(66, 30, 128), C(x * 1.75, 0.15, 0) * CFrame.Angles(0, 0, rad(x * 32)) * C(0, k, 0))
			aj(V(1, 0.16, 1), RGB(66, 30, 128), C(x * 0.62, -1.85, 0) * CFrame.Angles(0, 0, rad(x * 12)) * C(0, k, 0))
		end
		for _, z in { -1, 1 } do aj(V(0.17, 0.3, 0.06), NOIR, C(x * 0.24, 1.68, z * 0.57)) end
	end
	for _, z in { -1, 1 } do aj(V(0.3, 0.22, 0.06), NOIR, C(0, 1.3, z * 0.57)) end
	return m
end
local function placerMannequin(m, cf, k)
	k = max(k, 0.01)
	for _, x in m do
		x.p.Size = x.s * k
		x.p.CFrame = cf * C(x.cf.Position * k) * x.cf.Rotation
		x.p.Transparency = k < 0.03 and 1 or 0
	end
end

-- traînée bleue derrière la cible
local function creerTrainee(ancre)
	local x = { q = {}, h = {} }
	for i, c in { { BLEU, 0.25, 0.05, 0, 1 }, { RGB(130, 70, 240), 0.3, 0, 0.1, 0.45 }, { BLANC, 0.8, 0.1, 0.2, 0.08 } } do
		x.q[i] = { w = c[5] }
		for k = 1, 9 do x.q[i][k] = ruban(ancre, c[1], c[2], c[3], c[4]) end
	end
	return x
end
local function dessinerTrainee(x, chemin, t, largeur) -- chemin(t) : position au moment t
	for _, q in x.q do
		for k = 1, 9 do
			local t0, t1 = t - (k - 1) * 0.022, t - k * 0.022
			tendre(q[k], chemin(t0), chemin(t1), largeur * q.w * (1 - (k - 1) / 9), largeur * q.w * (1 - k / 9), chemin(t0 - 0.004) - chemin(t0 + 0.004), chemin(t1 - 0.004) - chemin(t1 + 0.004))
		end
	end
end

-- ===== 1. FOUET (clic) =====
local function fouet(s, cf, graine)
	local alea = Random.new(graine)
	local ancre = nouvelleAncre(cf.Position)
	local x, y = creerTentacule(ancre), creerTentacule(ancre)
	local cote = graine % 2 == 0 and 1 or -1
	local touche = false
	local but = cf * V(cote * 1.5, 0.6, -17)
	lancer(function(t)
		local va, vient = doux(0, 0.14, t), doux(0.24, 0.5, t)
		local k = va * (1 - vient)
		local dos = s.dos()
		local bout = dos:Lerp(but, k)
		local g = cf:VectorToWorldSpace(V(cote * 7 * (1 - va) + cote * 1.5, 3 * (1 - va) + 1.2, 0)) * min(1, k * 2)
		dessinerTentacule(x, dos, bout, g, 0.42 * min(1, k * 4), t, 0.4 + va)
		dessinerTentacule(y, dos, bout + V(0, 0.4, 0), g * -0.6 + V(0, 2 * k, 0), 0.3 * min(1, k * 4), t + 1, 0.4)
		if not touche and t > 0.13 then
			touche = true
			etoile(but, 6, alea)
			onde(but, cf.RightVector, cf.UpVector, 5, 1.6, 0.45)
			tremble = max(tremble, 0.35)
		end
		return t > 0.5
	end, function() ancre:Destroy() end)
	son("swordlunge", ancre, alea:NextNumber(1.1, 1.4), 0.5)
end

-- ===== 2. EMPRISE (R) =====
-- { moment, angle, distance devant } : la cible passe d'un côté à l'autre au bout des tentacules
local CLES = { { 1.75, 0, 11, 5.2 }, { 2.05, -42, 8, 13 }, { 2.3, 90, 5, 12 }, { 2.42, 90, 5, 12 }, { 2.78, -90, 5, 12 }, { 2.9, -90, 5, 12 }, { 3.24, 90, 5, 12 }, { 3.36, 90, 5, 12 }, { 3.7, -90, 5, 12 }, { 3.85, -90, 5, 12 }, { 4.35, 0, 6, 17 }, { 4.6, 0, 13, 0 } }
local CHOCS = { 2.3, 2.78, 3.24, 3.7 }
local function emprise(s, cf, graine)
	local alea = Random.new(graine)
	local ancre = nouvelleAncre(cf.Position)
	local t4 = {}
	for i = 1, 4 do t4[i] = creerTentacule(ancre) end
	local m = creerMannequin(ancre)
	local trainee = creerTrainee(ancre)
	local prochain, fini, choc = 1, false, false
	local function chemin(t)
		if t <= CLES[1][1] then
			local h = 0.4 + 4.8 * doux(0.3, 0.9, t)
			local agite = doux(0.3, 0.6, t)
			return cf * V(0.25 * sin(t * 31) * agite, h + 0.2 * sin(t * 23) * agite, -11)
		end
		for i = 2, #CLES do
			local a, b = CLES[i - 1], CLES[i]
			if t < b[1] then
				local k = (t - a[1]) / (b[1] - a[1])
				k = k * k * (1.6 - 0.6 * k) -- accélère jusqu'au choc
				local ang = rad(a[2] + (b[2] - a[2]) * k)
				local r = a[4] + (b[4] - a[4]) * k
				return cf * V(sin(ang) * r, max(-1.4, cos(ang) * r - 1.4 * math.abs(sin(ang))), -(a[3] + (b[3] - a[3]) * k))
			end
		end
		return cf * V(0, -1.4, -13)
	end
	s.viser = function() return chemin(s.t - 0.25) end
	lancer(function(t)
		local p = chemin(t)
		local fin = CLES[#CLES][1]
		local prise = doux(0.02, 0.24, t)
		local lache = doux(fin + 0.05, fin + 0.4, t)
		-- la cible tourne avec le mouvement
		local vit = chemin(t + 0.02) - chemin(t - 0.02)
		local base = CFrame.fromMatrix(p, -cf.RightVector, Vector3.yAxis, cf.LookVector) -- face au lanceur
		if t > CLES[1][1] then
			local cote = cf:VectorToObjectSpace(p - cf.Position)
			base *= CFrame.Angles(0, 0, rad(clamp(cote.X * 6, -80, 80)))
		end
		placerMannequin(m, base, t < fin and doux(0, 0.16, t) or 0)
		local dos = s.dos()
		for i, x in t4 do
			local accroche = base * V((i % 2 == 0 and 1 or -1) * (i <= 2 and 1.7 or 0.7), i <= 2 and 0.2 or -1.8, 0)
			local bout = dos:Lerp(accroche, prise * (1 - lache))
			local ventre = cf:VectorToWorldSpace(V((i % 2 == 0 and 1 or -1) * 3.2, i <= 2 and 3.4 or -0.6, 0)) * (1 - 0.6 * doux(1, 1.3, t))
			dessinerTentacule(x, dos, bout, ventre * (1 - lache), 0.36 * (1 - lache) * min(1, prise * 3), t + i, doux(0.9, 1.3, t))
		end
		if t > 1.8 and t < fin + 0.2 and vit.Magnitude > 0.3 then
			dessinerTrainee(trainee, chemin, t, 3.4)
		else
			for _, q in trainee.q do for k = 1, 9 do q[k].r.Width0, q[k].r.Width1 = 0, 0 end end
		end
		if not choc and t > 1.1 then
			choc = true
			onde(p, cf.RightVector, cf.UpVector, 13, 5, 0.75)
			etoile(p, 9, alea)
			tremble = max(tremble, 0.7)
		end
		if CHOCS[prochain] and t >= CHOCS[prochain] then
			impact(chemin(CHOCS[prochain]), alea, false)
			prochain += 1
		end
		if not fini and t >= fin then
			fini = true
			local q = chemin(fin)
			impact(q, alea, true)
			eclater(q + V(0, 1, 0), alea)
			onde(q, cf.RightVector, cf.LookVector, 10.5, 3.6, 0.8)
		end
		return t > fin + 0.6
	end, function() ancre:Destroy() end)
	son("swordlunge", ancre, 0.7, 0.8)
end

-- ===== 3. ÉVEIL (F) =====
local function creerDemon(ancre)
	local d = { corps = {}, yeux = {}, dents = {}, fond = {}, levre = {}, doigts = {} }
	local sombre, vif = RGB(46, 28, 160), RGB(92, 66, 250)
	for _, x in {
		{ 0, 3.8, 8 }, { 0, -2, 8 }, { 0, -6, 7 }, { 0, -10, 5 }, { -4, -0.8, 7 }, { 4, -0.8, 7 }, { -8, 0.6, 6.4 }, { 8, 0.6, 6.4 }, { -11.5, 0.9, 5.6 }, { 11.5, 0.9, 5.6 },
		{ -14.6, -0.4, 5 }, { 14.6, -0.4, 5 }, { -17, -3, 4.2 }, { 17, -3, 4.2 }, { -18.3, -6, 3.4 }, { 18.3, -6, 3.4 },
	} do
		local p = piece("Part", V(2.4, 2.4, 1.4), NOIR, Enum.Material.SmoothPlastic, ancre)
		p.Transparency = 1
		table.insert(d.corps, { p = p, x = x[1], y = x[2], a = fumee(p, sombre, x[3] * 1.15, 13, 1, 0.8), b = fumee(p, vif, x[3] * 0.72, 9, 0.8, 1.1) })
	end
	for i = 1, 2 do d.yeux[i] = { ruban(ancre, RGB(170, 70, 255), 0.5, 0.45, 1.5), ruban(ancre, RGB(170, 70, 255), 0.5, 0.45, 1.5), ruban(ancre, RGB(255, 140, 255), 0.9, 0, 1.6), ruban(ancre, RGB(255, 140, 255), 0.9, 0, 1.6), ruban(ancre, BLANC, 1, 0, 1.7), ruban(ancre, BLANC, 1, 0, 1.7) } end
	for k = 1, 12 do
		d.fond[k] = ruban(ancre, RGB(6, 2, 14), 0, 0, 1.3)
		d.dents[k] = { ruban(ancre, RGB(236, 170, 255), 0.5, 0, 1.5), ruban(ancre, RGB(236, 170, 255), 0.5, 0, 1.5) }
		d.levre[k] = { ruban(ancre, RGB(200, 70, 255), 0.6, 0, 1.6), ruban(ancre, RGB(200, 70, 255), 0.6, 0, 1.6) }
	end
	for i = 1, 8 do d.doigts[i] = ruban(ancre, RGB(20, 10, 70), 0, 0, 0.8) end
	return d
end
-- f : repère du démon (X à droite, Y en haut) ; g : taille 0 à 1 ; o : ouverture de la bouche
local function dessinerDemon(d, f, g, o, t)
	local X, Y = f.RightVector * g, f.UpVector * g
	local function pt(x, y) return f.Position + X * x + Y * y end
	for _, c in d.corps do
		local loin = math.abs(c.x) / 18
		c.p.CFrame = f.Rotation - f.LookVector * -2.5 * g + pt(c.x * (1 + 0.04 * sin(t * 1.6)), c.y + loin * loin * 2.6 * sin(t * 1.9 + (c.x > 0 and 0.6 or 0)))
		local vivant = g > 0.25
		if c.a.Enabled ~= vivant then c.a.Enabled, c.b.Enabled = vivant, vivant end
	end
	local tete = 4.2 + 0.25 * sin(t * 2.3)
	for i, y in d.yeux do
		local c = i == 1 and -1 or 1
		local a, m, b = pt(c * 0.7, tete + 0.3), pt(c * 1.9, tete + 0.85), pt(c * 3.5, tete + 2)
		for k, w in { 2.6, 1.5, 0.6 } do
			tendre(y[k * 2 - 1], a, m, 0, w * g)
			tendre(y[k * 2], m, b, w * g, 0)
		end
	end
	local large = 3.9 + 0.3 * o
	local function haut(x) return tete - 1.5 + 1.2 * x * x + 0.3 * o end
	local function bas(x) return tete - 1.5 + 1.2 * x * x - (1 - x * x) * (1.5 + 3.6 * o) end
	for k = 1, 12 do
		local x0, x1 = (k - 1) / 6 - 1, k / 6 - 1
		local xm = (x0 + x1) / 2
		local h, b = haut(xm), bas(xm)
		tendre(d.fond[k], pt(xm * large, h), pt(xm * large, b), large / 6 * 1.04 * g, large / 6 * 1.04 * g)
		local dent = min((h - b) * 0.5, 0.75 + 0.5 * o)
		tendre(d.dents[k][1], pt(xm * large, h), pt(xm * large, h - dent), large / 6 * 0.86 * g, 0.03)
		tendre(d.dents[k][2], pt(xm * large, b), pt(xm * large, b + dent), large / 6 * 0.86 * g, 0.03)
		tendre(d.levre[k][1], pt(x0 * large, haut(x0)), pt(x1 * large, haut(x1)), 0.17 * g, 0.17 * g)
		tendre(d.levre[k][2], pt(x0 * large, bas(x0)), pt(x1 * large, bas(x1)), 0.17 * g, 0.17 * g)
	end
	for i, q in d.doigts do
		local c = i <= 4 and -1 or 1
		local k = (i - 1) % 4
		local my = -7 + 2.6 * sin(t * 1.9 + (c > 0 and 0.6 or 0))
		local p0, p1 = pt(c * (17.4 + k * 0.7), my), pt(c * (16.6 + k * 1.15), my - 3.2 + 0.4 * sin(t * 4 + k))
		tendre(q, p0, p1, 0.75 * g, 0, -Y + X * c * 0.7, -Y - X * c * 0.5)
	end
	return pt(0, tete - 2.6)
end

local E = { mue = 0.9, demon = 1.7, prise = 2.7, ouvre = 4.5, lance = 4.9, croque = 5.35, part = 7.2, fin = 8.2 }
local function eveil(s, cf, graine)
	local alea = Random.new(graine)
	local ancre = nouvelleAncre(cf.Position)
	local demon = creerDemon(ancre)
	local x, m = creerTentacule(ancre), creerMannequin(ancre)
	local spirale = {}
	for k = 1, 16 do spirale[k] = ruban(ancre, MAUVE, 0.5, 0, 0.2) end
	local mue, croque = false, false
	-- le démon se dresse derrière le lanceur et regarde dans la même direction (X inversé : on le voit de face)
	local rot = CFrame.fromMatrix(V(0, 0, 0), -cf.RightVector, Vector3.yAxis, cf.LookVector)
	lancer(function(t)
		nuit = max(nuit, doux(0.5, 1.6, t) * (1 - doux(E.part, E.fin, t)))
		-- spirale autour du corps pendant la mue
		local tour = doux(0.1, 0.5, t) * (1 - doux(1, 1.5, t))
		for k, q in spirale do
			local function pt(z)
				local a = z * 0.62 + t * 9
				return cf.Position + V(cos(a) * (4.6 - z * 0.17), z * 0.42 - 2.6, sin(a) * (4.6 - z * 0.17))
			end
			tendre(q, pt(k - 1), pt(k), 0.34 * tour * sin(pi * (k - 1) / 16), 0.34 * tour * sin(pi * k / 16), pt(k - 0.9) - pt(k - 1.1), pt(k + 0.1) - pt(k - 0.1))
		end
		if not mue and t > E.mue then
			mue = true
			s.mue = true
			onde(cf * V(0, -2.6, 0), cf.RightVector, cf.LookVector, 15, 4, 0.8)
			debris(cf * V(0, -1.6, 2), 14, 0.9, 20, { RGB(52, 50, 62), RGB(58, 34, 96) }, Enum.Material.Slate, alea, 1.3)
			flaque(cf * V(0, -2.8, 0), alea, 7)
			tremble = max(tremble, 1)
		end
		local g = doux(E.demon, E.demon + 0.9, t) * (1 - doux(E.part, E.fin - 0.2, t))
		local o = doux(E.ouvre, E.ouvre + 0.3, t) * (1 - doux(E.croque - 0.05, E.croque + 0.08, t)) + 0.55 * doux(6.1, 6.4, t) * (1 - doux(6.9, 7.1, t)) + 0.06 * sin(t * 13)
		local f = rot + (cf * V(0, 9.5 + 2 * g, 6))
		local bouche = dessinerDemon(demon, f, max(g, 0.01), max(o, 0), t)
		-- la cible : tenue au bout de la main, puis avalée
		local main = s.poing()
		local pend = main + V(0.2 * sin(t * 3), -2.3, 0) + cf.LookVector * 0.4
		local vol = doux(E.lance, E.croque, t)
		local cible = pend:Lerp(bouche + cf.LookVector * 0.8, vol) + V(0, 3 * sin(pi * vol), 0)
		local visible = doux(E.prise, E.prise + 0.25, t)
		placerMannequin(m, rot * CFrame.Angles(vol * 5, 0, 0) + cible, t < E.croque and 0.62 * visible * (1 - 0.25 * vol) or 0)
		local retour = doux(E.croque + 0.1, E.croque + 0.5, t)
		dessinerTentacule(x, main, main:Lerp(cible + V(0, 0.9 * (1 - vol), 0), max(0.05, visible * (1 - retour))), cf.RightVector * 1.5 * vol * (1 - retour), 0.24 * visible * (1 - retour), t, 0.5)
		if not croque and t > E.croque then
			croque = true
			eclater(bouche + cf.LookVector * 1.5, alea)
			onde(bouche, cf.RightVector, Vector3.yAxis, 14, 3.5, 0.7)
			tremble = max(tremble, 1.3)
			son("collide", ancre, 0.4, 1)
		end
		if t > E.part + 0.3 then s.mue = false end
		if t > E.demon and t < E.part then tremble = max(tremble, 0.12) end
		return t > E.fin + 0.4
	end, function()
		s.mue = false
		ancre:Destroy()
	end)
	son("swordlunge", ancre, 0.5, 0.9)
end

-- ===== TRANSFORMATION : cornes, yeux et veines =====
-- { morceaux possibles (R6, R15), x, y (en part de la taille), taille, angle, couleur }
local ROSE, TACHE = RGB(255, 110, 235), RGB(24, 10, 40)
local MARQUES = {
	{ { "Head" }, -0.2, 0.05, V(0.34, 0.13, 0.05), -20, ROSE }, { { "Head" }, 0.2, 0.05, V(0.34, 0.13, 0.05), 20, ROSE }, { { "Head" }, 0, -0.22, V(0.55, 0.12, 0.05), 0, RGB(245, 225, 255) },
	{ { "Torso", "UpperTorso" }, 0, 0.36, V(0.95, 0.34, 0.05), 4, TACHE },
	{ { "Torso", "UpperTorso" }, -0.2, 0.2, V(0.2, 0.5, 0.05), 0, TACHE },
	{ { "Torso", "UpperTorso" }, -0.04, 0.12, V(0.24, 0.75, 0.05), 0, TACHE },
	{ { "Torso", "UpperTorso" }, 0.12, 0.2, V(0.16, 0.45, 0.05), 0, TACHE },
	{ { "Torso", "UpperTorso" }, 0.24, 0.1, V(0.2, 0.3, 0.05), 0, TACHE },
	{ { "Torso", "UpperTorso" }, -0.3, -0.16, V(0.42, 0.2, 0.05), -6, TACHE },
	{ { "Torso", "UpperTorso" }, -0.34, -0.26, V(0.12, 0.3, 0.05), 0, TACHE },
	{ { "Torso", "UpperTorso" }, -0.25, -0.29, V(0.1, 0.42, 0.05), 0, TACHE },
	{ { "Torso", "UpperTorso" }, 0.26, -0.2, V(0.5, 0.22, 0.05), 8, TACHE },
	{ { "Torso", "UpperTorso" }, 0.2, -0.32, V(0.13, 0.36, 0.05), 0, TACHE },
	{ { "Torso", "UpperTorso" }, 0.31, -0.29, V(0.1, 0.24, 0.05), 0, TACHE },
	{ { "Torso", "UpperTorso" }, -0.36, 0.14, V(0.07, 0.6, 0.06), 28, ROSE }, { { "Torso", "UpperTorso" }, 0.36, -0.02, V(0.07, 0.5, 0.06), -35, ROSE }, { { "Torso", "UpperTorso" }, 0.02, -0.3, V(0.06, 0.45, 0.07), 15, ROSE },
	{ { "Right Arm", "RightUpperArm" }, 0.1, 0.15, V(0.08, 0.7, 0.06), 24, ROSE }, { { "Right Arm", "RightLowerArm" }, 0, -0.4, V(0.85, 0.24, 0.05), 0, TACHE }, { { "Left Arm", "LeftUpperArm" }, -0.1, 0.15, V(0.08, 0.7, 0.06), -24, ROSE }, { { "Left Arm", "LeftLowerArm" }, 0, -0.4, V(0.85, 0.24, 0.05), 0, TACHE },
}
local CORNES = { { -0.55, 0.3, -1.3, 1.5 }, { 0.55, 0.3, 1.3, 1.5 }, { -0.25, 0.55, -0.35, 1.7 }, { 0.05, 0.6, 0.15, 2.2 }, { 0.32, 0.55, 0.6, 1.6 } }
local function creerMue()
	local a = nouvelleAncre(V(0, 0, 0))
	local x = { a = a, m = {}, c = {} }
	for i, q in MARQUES do
		x.m[i] = piece("Part", q[4], q[6], q[6] == TACHE and Enum.Material.SmoothPlastic or Enum.Material.Neon, a)
		x.m[i].Transparency = 1
	end
	for i = 1, #CORNES do x.c[i] = { ruban(a, RGB(66, 44, 200), 0.15, 0, 0), ruban(a, RGB(190, 150, 255), 0.5, 0, 0.05) } end
	return x
end
local function dessinerMue(s, k, t)
	local x = s.effetMue
	for i, q in MARQUES do
		local membre = s.modele:FindFirstChild(q[1][1]) or (q[1][2] and s.modele:FindFirstChild(q[1][2]))
		local p = x.m[i]
		if membre and k > 0.05 then
			local ts = membre.Size
			p.Size = q[4] * (0.3 + 0.7 * k)
			p.CFrame = membre.CFrame * C(q[2] * ts.X, q[3] * ts.Y, -ts.Z / 2 - 0.03) * CFrame.Angles(0, 0, rad(q[5]))
			p.Transparency = 0
		else
			p.Transparency = 1
		end
	end
	local tete = s.modele:FindFirstChild("Head")
	for i, c in CORNES do
		if tete and k > 0.02 then
			local cf = tete.CFrame
			local p0 = cf * V(c[1], c[2], 0)
			local p1 = cf * V(c[1] + c[3] * 0.5 * k + 0.08 * sin(t * 7 + i), c[2] + c[4] * k, 0.1)
			local d0 = cf:VectorToWorldSpace(V(c[3], 0.5, 0))
			tendre(x.c[i][1], p0, p1, 0.36 * k, 0, d0, Vector3.yAxis)
			tendre(x.c[i][2], p0, p1, 0.09 * k, 0, d0, Vector3.yAxis)
		else
			x.c[i][1].r.Width0, x.c[i][2].r.Width0 = 0, 0
		end
	end
end

-- ===== POSES =====
local R6 = { RootJoint = "racine", Neck = "cou", ["Right Shoulder"] = "brasD", ["Left Shoulder"] = "brasG", ["Right Hip"] = "jambeD", ["Left Hip"] = "jambeG" }
local R15 = {
	Root = "racine", Waist = "taille", Neck = "cou", RightShoulder = "brasD", LeftShoulder = "brasG", RightElbow = "coudeD", LeftElbow = "coudeG",
	RightHip = "jambeD", LeftHip = "jambeG", RightKnee = "genouD", LeftKnee = "genouG",
}
-- bras : direction (dans les axes du buste) ; tour/penche/bas : buste ; jD, jG : jambes (avant, écart)
local POSES = {
	debout = { bD = V(0.15, -1, 0), bG = V(-0.15, -1, 0), tour = 0, penche = 0, bas = 0, jD = { 0, 3 }, jG = { 0, 3 } },
	fouet = { bD = V(0.25, 0.05, -1), bG = V(-0.6, -0.75, 0.3), tour = 22, penche = 12, bas = 0.16, jD = { -16, 6 }, jG = { 22, 6 } },
	tire = { bD = V(0.25, 0.1, -1), bG = V(-0.55, -0.6, 0.55), tour = 16, penche = -4, bas = 0.26, jD = { -20, 12 }, jG = { 24, 12 } },
	charge = { bD = V(0.35, -0.75, -0.55), bG = V(-0.35, -0.75, -0.55), tour = 0, penche = 32, bas = 0.4, jD = { 26, 16 }, jG = { 12, 18 } },
	eveil = { bD = V(0.8, 0.62, -0.25), bG = V(-0.98, 0.05, -0.15), tour = 0, penche = -7, bas = 0.1, jD = { 6, 16 }, jG = { -6, 16 } },
	jette = { bD = V(0.35, 1, 0.1), bG = V(-0.95, -0.2, 0.1), tour = -10, penche = -14, bas = 0.16, jD = { 10, 18 }, jG = { -10, 18 } },
}
local function vers(direction) -- rotation qui amène un bras pendant (-Y) vers une direction
	local d, bas = direction.Unit, V(0, -1, 0)
	local axeRot = bas:Cross(d)
	if axeRot.Magnitude < 1e-4 then return CFrame.identity end
	return CFrame.fromAxisAngle(axeRot.Unit, math.acos(clamp(bas:Dot(d), -1, 1)))
end
local function entre(a, b, k)
	local r = {}
	for n, x in a do
		local y = b[n]
		if type(x) == "table" then r[n] = { x[1] + (y[1] - x[1]) * k, x[2] + (y[2] - x[2]) * k } else r[n] = x + (y - x) * k end
	end
	return r
end
-- { moment, pose } ; vise : le bras droit suit la cible
local SCENES = {
	fouet = { duree = 0.75, { 0, "debout" }, { 0.1, "fouet" }, { 0.45, "fouet" }, { 0.75, "debout" } },
	emprise = { duree = 5.2, vise = true, { 0, "debout" }, { 0.2, "fouet" }, { 0.8, "tire" }, { 4.35, "tire" }, { 4.6, "fouet" }, { 5, "fouet" }, { 5.2, "debout" } },
	eveil = { duree = 8.2, { 0, "debout" }, { 0.35, "charge" }, { 0.95, "charge" }, { 1.25, "eveil" }, { 4.7, "eveil" }, { 5.2, "jette" }, { 5.7, "jette" }, { 6.1, "eveil" }, { 7.5, "eveil" }, { 8.2, "debout" } },
}

local porteurs = {} -- par personnage
local function preparer(modele)
	local hum, racine = modele:FindFirstChildOfClass("Humanoid"), modele:FindFirstChild("HumanoidRootPart")
	if not (hum and racine) then return nil end
	local r6 = hum.RigType == Enum.HumanoidRigType.R6
	local torse = modele:FindFirstChild(r6 and "Torso" or "LowerTorso")
	local main = modele:FindFirstChild(r6 and "Right Arm" or "RightHand") or modele:FindFirstChild("RightLowerArm")
	if not (torse and main) then return nil end
	local j = {}
	for _, o in modele:GetDescendants() do
		local cle = (r6 and R6 or R15)[o.Name]
		if cle and not j[cle] then
			if o:IsA("Motor6D") then
				j[cle] = { o = o, avant = o.C0.Rotation:Inverse(), apres = o.C1.Rotation }
			elseif o:IsA("AnimationConstraint") and o.Attachment0 and o.Attachment1 then
				j[cle] = { o = o, avant = o.Attachment0.CFrame.Rotation:Inverse(), apres = o.Attachment1.CFrame.Rotation }
			end
		end
	end
	local s = { modele = modele, hum = hum, racine = racine, r6 = r6, torse = torse, main = main, j = j, e = racine.Size.Y / 2, poids = 0, pose = POSES.debout, t = 0, k = 0 }
	s.ancre = nouvelleAncre(racine.CFrame.Position)
	s.repos = { creerTentacule(s.ancre), creerTentacule(s.ancre) }
	s.effetMue = creerMue()
	-- point du dos d'où sortent les tentacules, et poing droit
	s.dos = function() return racine.CFrame * V(0, 0.55 * s.e, 0.45 * s.e) end
	s.poing = function() return main.CFrame * V(0, r6 and -main.Size.Y * 0.45 or 0, 0) end
	return s
end
local function retirer(modele)
	local s = porteurs[modele]
	if s then
		s.ancre:Destroy()
		s.effetMue.a:Destroy()
		porteurs[modele] = nil
		modele:SetAttribute("KatanaAction", nil)
	end
end

local function mettre(s, cle, cf, poids)
	local a = s.j[cle]
	if a then a.o.Transform = a.o.Transform:Lerp(a.avant * cf * a.apres, poids) end
end
local function poser(s, dt)
	local actif = false
	if s.scene then
		s.t += dt
		local scene = s.scene
		local vit = s.racine.AssemblyLinearVelocity * V(1, 0, 1)
		actif = s.t < scene.duree and not (s.hum.PlatformStand or s.racine.Anchored) and (scene ~= SCENES.fouet or vit.Magnitude < 2)
		for i = 1, #scene - 1 do
			local a, b = scene[i], scene[i + 1]
			if s.t >= a[1] and s.t < b[1] then
				local k = doux(a[1], b[1], s.t)
				s.pose = entre(POSES[a[2]], POSES[b[2]], k)
			end
		end
		if scene.vise and s.viser and s.t > 0.9 and s.t < 4.5 then
			local d = s.racine.CFrame:PointToObjectSpace(s.viser())
			s.pose.bD = d.Unit
			s.pose.tour = clamp(-d.X * 4, -50, 50)
			-- la direction est donnée dans les axes du corps : on retire la torsion du buste
			s.pose.bD = CFrame.Angles(0, -rad(s.pose.tour), 0) * s.pose.bD
		end
		if not actif then s.scene, s.viser = nil, nil end
	end
	s.poids = s.poids + ((actif and 1 or 0) - s.poids) * (1 - math.exp(-(actif and 26 or 11) * dt))
	if actif ~= s.actif then
		s.actif = actif
		s.modele:SetAttribute("KatanaAction", actif or nil) -- même signal que le katana : le script Mouvements laisse la place
	end
	if s.poids < 0.004 then return end
	local p, w = s.pose, s.poids
	local buste = CFrame.Angles(0, rad(p.tour), 0) * CFrame.Angles(-rad(p.penche), 0, 0)
	local plie = buste:Inverse()
	local function jambe(x, c) return CFrame.Angles(rad(x[1]), 0, rad(x[2]) * c) end
	if s.r6 then
		mettre(s, "racine", C(0, -p.bas * s.e, 0) * buste, w)
		mettre(s, "jambeD", plie * jambe(p.jD, 1), w)
		mettre(s, "jambeG", plie * jambe(p.jG, -1), w)
	else
		mettre(s, "racine", C(0, -p.bas * s.e, 0), w)
		mettre(s, "taille", buste, w)
		mettre(s, "jambeD", jambe({ p.jD[1] + 14, p.jD[2] }, 1), w)
		mettre(s, "jambeG", jambe({ p.jG[1] + 14, p.jG[2] }, -1), w)
		mettre(s, "genouD", CFrame.Angles(rad(-24), 0, 0), w)
		mettre(s, "genouG", CFrame.Angles(rad(-24), 0, 0), w)
		mettre(s, "coudeD", CFrame.Angles(rad(8), 0, 0), w)
		mettre(s, "coudeG", CFrame.Angles(rad(12), 0, 0), w)
	end
	mettre(s, "cou", CFrame.Angles(0, -rad(p.tour) * 0.8, 0), w)
	mettre(s, "brasD", vers(p.bD), w)
	mettre(s, "brasG", vers(p.bG), w)
end
-- ===== COMMANDES DU JOUEUR =====
local fige
local function liberer()
	if not fige then return end
	if fige.hum.Parent then
		fige.hum.WalkSpeed = fige.vitesse
		fige.hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	end
	if fige.cam then
		local cam = workspace.CurrentCamera
		cam.CameraType, cam.CFrame = Enum.CameraType.Custom, fige.cam
	end
	fige = nil
end
local function figer(s, duree)
	liberer()
	-- avec le script Mouvements, la vitesse change sans cesse : on revient à la vitesse normale du jeu
	local vitesse = joueur:GetAttribute("MouvementsActifs") and game:GetService("StarterPlayer").CharacterWalkSpeed or s.hum.WalkSpeed
	fige = { hum = s.hum, vitesse = vitesse, fin = os.clock() + duree }
	s.hum.WalkSpeed = 0
	s.hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
end
local function brancher(outil)
	outil.Activated:Connect(function() event:FireServer("fouet") end)
	outil.Equipped:Connect(function()
		for i, x in { { "ParasiteEmprise", "Emprise", "emprise", Enum.KeyCode.R, Enum.KeyCode.ButtonX }, { "ParasiteEveil", "Éveil", "eveil", Enum.KeyCode.F, Enum.KeyCode.ButtonY } } do
			ContextActionService:BindAction(x[1], function(_, etat)
				if etat == Enum.UserInputState.Begin then event:FireServer(x[3]) end
			end, true, x[4], x[5])
			ContextActionService:SetTitle(x[1], x[2])
			ContextActionService:SetPosition(x[1], UDim2.new(1, -170 - 65 * i, 1, -80))
		end
	end)
	outil.Unequipped:Connect(function()
		ContextActionService:UnbindAction("ParasiteEmprise")
		ContextActionService:UnbindAction("ParasiteEveil")
	end)
end
local function surveiller(sac)
	local vus = {}
	local function voir(o)
		if o:IsA("Tool") and o.Name == "Parasite" and not vus[o] then
			vus[o] = true
			brancher(o)
		end
	end
	sac.ChildAdded:Connect(voir)
	for _, o in sac:GetChildren() do voir(o) end
end
joueur.ChildAdded:Connect(function(o) if o:IsA("Backpack") then surveiller(o) end end)
local sac = joueur:FindFirstChildOfClass("Backpack")
if sac then surveiller(sac) end

event.OnClientEvent:Connect(function(j, action, cf, graine)
	local cam = workspace.CurrentCamera
	if j ~= joueur and (cam.CFrame.Position - cf.Position).Magnitude > DISTANCE_MAX then return end
	local s = j.Character and porteurs[j.Character]
	if not s then return end
	s.scene, s.t = SCENES[action], 0
	if j == joueur and action ~= "fouet" then
		figer(s, SCENES[action].duree)
		if action == "eveil" and CINEMATIQUE and cam.CameraType == Enum.CameraType.Custom then
			fige.cam, fige.cf, fige.t = cam.CFrame, cf, 0
			cam.CameraType = Enum.CameraType.Scriptable
		end
	end
	local attaque = if action == "fouet" then fouet elseif action == "emprise" then emprise else eveil
	attaque(s, cf, graine)
end)

-- ===== BOUCLES =====
RunService.PreSimulation:Connect(function(dt)
	dt = min(dt, 1 / 20)
	for _, j in Players:GetPlayers() do
		local m = j.Character
		if m and m.Parent and m:FindFirstChild("Parasite") and not porteurs[m] then porteurs[m] = preparer(m) end
	end
	for m, s in porteurs do
		if not m.Parent or not s.main.Parent or s.hum.Health <= 0 or not m:FindFirstChild("Parasite") then
			retirer(m)
		else
			poser(s, dt)
		end
	end
	if fige and (os.clock() > fige.fin or not porteurs[joueur.Character]) then liberer() end
end)

local filtre = Instance.new("ColorCorrectionEffect")
filtre.Name, filtre.Enabled = "FiltreParasite", false
filtre.Parent = Lighting
RunService:BindToRenderStep("Parasite", Enum.RenderPriority.Camera.Value + 2, function(dt)
	dt = min(dt, 1 / 15)
	local cam = workspace.CurrentCamera
	for _, s in porteurs do
		if s.main.Parent then
			s.horloge = (s.horloge or 0) + dt
			local t = s.horloge
			local r = s.racine.CFrame
			for i, x in s.repos do -- deux petits tentacules toujours vivants dans le dos
				local c = i == 1 and -1 or 1
				local dos = s.dos()
				local bout = r * (V(c * (2.7 + 0.3 * sin(t * 2.1 + i)), 1.9 + 0.5 * sin(t * 1.7 + i * 2), 1.3 + 0.4 * cos(t * 2.3)) * s.e)
				dessinerTentacule(x, dos, bout, r:VectorToWorldSpace(V(c * 0.9, -0.7, 0.5)), 0.15, t + i, 0.3)
			end
			s.k += ((s.mue and 1 or 0) - s.k) * (1 - math.exp(-9 * dt))
			dessinerMue(s, s.k, t)
		end
	end
	nuit = 0
	for i = #effets, 1, -1 do
		local e = effets[i]
		e.t += dt
		local ok, fini = pcall(e.maj, e.t, dt, cam.CFrame.Position)
		if not ok then warn("[Parasite]", fini) end
		if not ok or fini then
			table.remove(effets, i)
			e.fin()
		end
	end
	filtre.Enabled = nuit > 0.01
	filtre.TintColor = Color3.new(1, 1, 1):Lerp(RGB(150, 128, 236), nuit)
	filtre.Brightness, filtre.Contrast = -0.16 * nuit, 0.22 * nuit
	if fige and fige.cam then
		fige.t += dt
		local t = fige.t
		local loin = doux(1.5, 2.6, t)
		local oeil = fige.cf * V(3.5 - 3 * loin, 1 + 0.5 * loin, -9 - 15 * loin)
		local but = fige.cf * V(0, 0.8 + 6 * loin, 0)
		cam.CFrame = CFrame.lookAt(oeil, but)
	end
	if tremble > 0.01 then
		local a = tremble * SECOUSSE * 0.35
		cam.CFrame *= C((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0)
		tremble *= math.exp(-5 * dt)
	end
end)
