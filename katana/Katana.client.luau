-- KATANA DU DRAGON (chez chaque joueur) : le sabre, les poses et les effets.
-- Clic = coupe (ouvre une fissure) · R = croissant · F = faille du dragon. Sur téléphone : toucher l'écran et deux boutons.

-- ===== RÉGLAGES =====
local FISSURES_MAX = 6 -- fissures ouvertes en même temps par joueur
local DUREE_FISSURE = 5 -- secondes
local LONGUEUR_FAILLE = 150 -- studs
local LARGEUR_FAILLE = 27
local DISTANCE_FAILLE = 46 -- devant le joueur
local SECOUSSE = 1 -- secousses de caméra (0 = aucune)
local DISTANCE_MAX = 400 -- au-delà, les attaques des autres ne sont pas dessinées

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")

local joueur = Players.LocalPlayer
if joueur:GetAttribute("KatanaActif") then return end
joueur:SetAttribute("KatanaActif", true)
local event = ReplicatedStorage:WaitForChild("KatanaEvent")

local rad, sin, cos, pi, max, min, clamp = math.rad, math.sin, math.cos, math.pi, math.max, math.min, math.clamp
local V, C = Vector3.new, CFrame.new
local RGB = Color3.fromRGB
local NOIR, VIOLET, ROUGE, BRAISE, BLANC = RGB(13, 3, 18), RGB(84, 26, 190), RGB(225, 18, 38), RGB(255, 96, 62), RGB(255, 244, 236)

local function doux(a, b, x) -- 0 avant a, 1 après b, progressif entre les deux
	x = clamp((x - a) / (b - a), 0, 1)
	return x * x * (3 - 2 * x)
end

local dossier = Instance.new("Folder")
dossier.Name = "EffetsKatana"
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
	q.a.WorldCFrame, q.b.WorldCFrame = axe(p0, d0 or e), axe(p1, d1 or e)
	q.r.Width0, q.r.Width1 = w0, w1
	if d0 then q.r.CurveSize0, q.r.CurveSize1, q.r.Segments = l / 3, l / 3, 8 end
end
local function teinter(q, couleur, transparence)
	q.r.Color, q.r.Transparency = ColorSequence.new(couleur), NumberSequence.new(clamp(transparence, 0, 1))
end

-- ===== FISSURE : une amande noire au bord incandescent =====
-- n morceaux ; profil(s) = largeur de 0 à 1 le long de la fissure
local function creerFissure(centre, n, nbTraits, alea, profil, fin)
	fin = fin or 1
	local ancre = piece("Part", V(1, 1, 1), NOIR, Enum.Material.SmoothPlastic, dossier)
	ancre.Transparency, ancre.CFrame = 1, C(centre)
	local f = { ancre = ancre, n = n, couches = {}, traits = {}, profil = profil }
	for i, c in { { ROUGE, 0.4, 0.72, -0.3 }, { ROUGE, 0.6, 0.1, -0.2 }, { RGB(255, 190, 165), 1, 0, -0.1 }, { NOIR, 0, 0, 0 } } do
		f.couches[i] = {}
		for k = 1, n do f.couches[i][k] = ruban(ancre, c[1], c[2], c[3], c[4]) end
	end
	for k = 1, nbTraits do
		local clair = alea:NextNumber()
		local couleur = if clair < 0.36 then (fin < 1 and RGB(52, 14, 92) or VIOLET) elseif clair < 0.86 then (fin < 1 and RGB(112, 6, 30) or RGB(150, 10, 34)) else BRAISE
		f.traits[k] = {
			q = ruban(ancre, couleur, 0.15, 0.1, 0.1 + k * 0.01), s = alea:NextNumber(0.08, 0.92), h = alea:NextNumber(-0.75, 0.75),
			l = alea:NextNumber(0.05, 0.13) * fin, w = (if clair < 0.86 then alea:NextNumber(0.05, 0.16) else 0.025) * fin ^ 0.8, v = alea:NextNumber(-0.05, 0.05), c = alea:NextNumber(-0.5, 0.5),
		}
	end
	return f
end
local BORDS = { 1.5, 0.75, 0.3, 0 }
local function dessinerFissure(f, p0, p1, largeur, chaleur, bord, t, camera)
	local e = p1 - p0
	local L = e.Magnitude
	if L < 0.05 then return nil end
	local d = e / L
	local milieu = (p0 + p1) / 2
	local travers = d:Cross(camera - milieu)
	travers = if travers.Magnitude > 0.01 then travers.Unit else Vector3.yAxis
	local ouvert = clamp(largeur / 0.6, 0, 1)
	for i, couche in f.couches do
		local plus = BORDS[i] * bord
		if i < 4 then plus = plus * (0.25 + 0.75 * ouvert) end
		for k = 1, f.n do
			local s0, s1 = (k - 1) / f.n, k / f.n
			local g0, g1 = f.profil(s0), f.profil(s1)
			local bout0, bout1 = min(1, g0 * 5 + 0.05), min(1, g1 * 5 + 0.05)
			tendre(couche[k], p0 + e * s0, p0 + e * s1, largeur * g0 + plus * bout0, largeur * g1 + plus * bout1)
		end
	end
	-- le trait naît blanc puis rougit
	for k = 1, f.n do
		f.couches[3][k].r.Color = ColorSequence.new(BLANC:Lerp(RGB(255, 150, 125), chaleur))
		f.couches[2][k].r.Transparency = NumberSequence.new(1 - 0.9 * chaleur)
		f.couches[1][k].r.Transparency = NumberSequence.new(1 - 0.3 * chaleur)
	end
	for _, x in f.traits do
		local s = (x.s + x.v * t) % 1
		local demi = min(x.l, s, 1 - s)
		local g = min(f.profil(s - demi), f.profil(s + demi)) * largeur
		local place = g * 0.5 * x.h
		if g < 0.35 or demi < 0.01 then
			x.q.r.Width0, x.q.r.Width1 = 0, 0
		else
			local courbe = min(0.7, g / (demi * L) * 0.6)
			local a, b = p0 + e * (s - demi) + travers * place * 0.75, p0 + e * (s + demi) + travers * place * 0.75
			tendre(x.q, a, b, 0, min(x.w * largeur, g * 0.22), d + travers * x.c * courbe, d - travers * x.c * courbe)
		end
	end
	return d, travers
end
local function amande(s) return sin(pi * s) ^ 1.25 end
local function bande(s) return (1 - math.abs(2 * s - 1) ^ 5) end

-- ===== EFFETS EN COURS =====
local effets = {} -- chaque effet : function(t, dt, camera) -> true quand il est fini
local function lancer(maj, fin)
	table.insert(effets, { t = 0, maj = maj, fin = fin })
	return effets[#effets]
end
local tremble, teinte = 0, 0

local function fumee(parent, couleur, taille, rythme, vie, vitesse)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color, e.LightInfluence, e.LightEmission = ColorSequence.new(couleur), 0, 0
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, taille * 0.35), NumberSequenceKeypoint.new(1, taille) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.6, 0.35), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime, e.Speed, e.SpreadAngle = NumberRange.new(vie * 0.7, vie), NumberRange.new(vitesse * 0.4, vitesse), Vector2.new(180, 180)
	e.Rotation, e.RotSpeed, e.Rate, e.Enabled = NumberRange.new(0, 360), NumberRange.new(-25, 25), rythme, false
	e.Parent = parent
	return e
end
local function braises(parent)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color, e.LightInfluence, e.LightEmission = ColorSequence.new(RGB(255, 170, 80), RGB(255, 60, 30)), 0, 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0)
	e.Lifetime, e.Speed, e.SpreadAngle, e.Acceleration = NumberRange.new(0.6, 1.4), NumberRange.new(5, 24), Vector2.new(180, 180), V(0, -14, 0)
	e.Rate, e.Enabled = 0, false
	e.Parent = parent
	return e
end

-- ===== 1. COUPE =====
local fissures = {} -- par joueur
local PLACES = { { -9, 13 }, { 11, 11 }, { 23, 7 }, { -24, 8 }, { 3, 19 }, { -15, 20 }, { 17, 18 } } -- à droite, en hauteur
local numero = 0
local function coupe(j, cf, graine)
	local alea = Random.new(graine)
	local liste = fissures[j] or {}
	fissures[j] = liste
	if #liste >= FISSURES_MAX then liste[1].ferme = liste[1].ferme or liste[1].e.t end
	numero = numero % #PLACES + 1
	local place = PLACES[numero]
	local centre = cf * V(place[1] + alea:NextNumber(-2, 2), place[2] + alea:NextNumber(-1.5, 1.5), -alea:NextNumber(17, 28))
	local angle = rad(alea:NextNumber(22, 68)) * (numero % 2 == 0 and -1 or 1)
	local d = cf:VectorToWorldSpace(V(cos(angle), sin(angle), alea:NextNumber(-0.25, 0.25))).Unit
	local long, large = alea:NextNumber(14, 22), alea:NextNumber(2.8, 4)
	local f = creerFissure(centre, 9, 13, alea, amande)
	local moi = {}
	moi.e = lancer(function(t, _, camera)
		if t > DUREE_FISSURE then moi.ferme = moi.ferme or t end
		local ferme = moi.ferme and doux(0, 0.35, t - moi.ferme) or 0
		local trait = doux(0, 0.12, t)
		local ouvre = doux(0.28, 0.5, t) * (1 - ferme)
		local p0, p1 = centre - d * long / 2, centre + d * long / 2 * (trait * 2 - 1)
		if moi.vers and ferme > 0 then -- aspirée par le fourreau
			local cible = moi.vers()
			local k = doux(0.1, 0.5, t - moi.ferme)
			p0, p1 = p0:Lerp(cible, min(1, k * 1.35)), p1:Lerp(cible, k * k)
		end
		dessinerFissure(f, p0, p1, large * ouvre, doux(0.2, 0.45, t), 0.55, t, camera)
		return moi.ferme ~= nil and t - moi.ferme > (moi.vers and 0.5 or 0.36)
	end, function()
		f.ancre:Destroy()
		local i = table.find(liste, moi)
		if i then table.remove(liste, i) end
	end)
	table.insert(liste, moi)
	son("swordslash", f.ancre, alea:NextNumber(1.2, 1.5), 0.5)
end
local function absorber(j, vers)
	for i, x in fissures[j] or {} do
		if not x.ferme then x.vers, x.ferme = vers, x.e.t + (i - 1) * 0.03 end
	end
end

-- ===== 2. CROISSANT =====
local function croissant(cf, graine)
	local alea = Random.new(graine)
	local ancre = piece("Part", V(1, 1, 1), NOIR, Enum.Material.SmoothPlastic, dossier)
	ancre.Transparency = 1
	-- { couleur, lumière, transparence, z, largeur, décalage du rayon }
	local bandes = {}
	for i, c in {
		{ ROUGE, 0.5, 0.82, -0.4, 1.3, 0 }, { BRAISE, 1, 0.05, -0.3, 1.13, 0.01 }, { NOIR, 0, 0, 0, 1, 0 }, { VIOLET, 0.2, 0, 0.1, 0.13, 0.3 }, { RGB(110, 35, 230), 0.3, 0, 0.12, 0.05, 0.19 },
		{ ROUGE, 0.4, 0, 0.14, 0.1, -0.22 }, { RGB(255, 170, 145), 1, 0, 0.16, 0.04, -0.33 }, { RGB(150, 8, 28), 0.3, 0, 0.18, 0.06, -0.06 }, { ROUGE, 0.5, 0, 0.2, 0.025, 0.07 }, { BRAISE, 0.8, 0, 0.21, 0.025, -0.41 }, { ROUGE, 0.4, 0, 0.22, 0.03, -0.14 }, { VIOLET, 0.2, 0, 0.13, 0.05, 0.4 },
	} do
		bandes[i] = { c = c, m = {} }
		for k = 1, 8 do bandes[i].m[k] = ruban(ancre, c[1], c[2], c[3], c[4]) end
	end
	local eclats = {}
	for k = 1, 14 do
		eclats[k] = { a = ruban(ancre, BRAISE, 1, 0, 0.1), a2 = ruban(ancre, BRAISE, 1, 0, 0.1), b = ruban(ancre, NOIR, 0, 0, 0.2), b2 = ruban(ancre, NOIR, 0, 0, 0.2), u = alea:NextNumber(-0.85, 0.85), r = alea:NextNumber(0.5, 0.8), l = alea:NextNumber(0.6, 2.6), v = alea:NextNumber(0.72, 0.95) }
	end
	local plan = cf.Rotation * CFrame.Angles(0, 0, rad(-32))
	lancer(function(t)
		local pousse, fin = doux(0, 0.22, t), doux(1.15, 1.7, t)
		local R = 9 + 13 * pousse + 7 * t
		local centre = cf.Position + V(0, 5 + 2.5 * t, 0) + cf.LookVector * (62 * t - 10)
		ancre.CFrame = C(centre)
		local ep = 6.5 * pousse * (1 - fin)
		-- l'arc est bombé vers l'avant et vers le haut
		local function point(u, r)
			local a = u * rad(78)
			return centre + plan:VectorToWorldSpace(V(sin(a) * r, cos(a) * r * 0.5, -cos(a) * r * 0.6))
		end
		local function tangente(u, r) return point(u + 0.02, r) - point(u - 0.02, r) end
		for _, b in bandes do
			local c = b.c
			for k = 1, 8 do
				local u0, u1 = (k - 1) / 4 - 1, k / 4 - 1
				local g0, g1 = max(0, 1 - u0 * u0) ^ 0.8, max(0, 1 - u1 * u1) ^ 0.8
				local r0, r1 = R + c[6] * ep * g0, R + c[6] * ep * g1
				tendre(b.m[k], point(u0, r0), point(u1, r1), ep * c[5] * g0, ep * c[5] * g1, tangente(u0, r0), tangente(u1, r1))
			end
		end
		for _, x in eclats do
			local p = point(x.u, R * x.r) - cf.LookVector * 14 * t * (1 - x.v)
			local d = tangente(x.u, R).Unit * x.l * pousse * (1 - fin)
			local w = 0.2 * x.l * (1 - fin) + 0.1
			tendre(x.a, p - d, p, 0, w)
			tendre(x.a2, p, p + d, w, 0)
			tendre(x.b, p - d * 0.8, p, 0, w * 0.55)
			tendre(x.b2, p, p + d * 0.8, w * 0.55, 0)
		end
		return t > 1.7
	end, function() ancre:Destroy() end)
	tremble = max(tremble, 0.5)
end

-- ===== 3. FAILLE DU DRAGON =====
local ROCHE, ROCHE2, POINTE = RGB(50, 25, 80), RGB(34, 17, 52), RGB(134, 16, 28)
-- groupes de pièces : { p, cf locale, taille } le long de l'axe Y
local function pique(g, base, h, w, couleur, parent, petite)
	-- lames triangulaires croisées : fines au sommet, donc bien pointues
	local n = petite and 4 or 6
	for i = 0, n - 1 do
		local p = piece("WedgePart", V(w * (petite and 0.35 or 0.2), h, w / 2), couleur, Enum.Material.Slate, parent)
		table.insert(g, { p = p, cf = base * CFrame.Angles(0, i * 2 * pi / n, 0) * C(0, h / 2, -w / 4), s = p.Size })
	end
end
local function griffe(parent, longueur, epaisseur, courbure, n, braise)
	local g = {}
	local pos, ang = V(0, 0, 0), 0
	for i = 1, n do
		local l, e = longueur / n, epaisseur * (1 - 0.13 * (i - 1))
		local rot = C(pos) * CFrame.Angles(ang, 0, 0)
		local bloc = piece("Part", V(e, l * 1.18, e * 0.85), i % 2 == 0 and ROCHE2 or ROCHE, Enum.Material.Slate, parent)
		table.insert(g, { p = bloc, cf = rot * C(0, l / 2, 0), s = bloc.Size })
		-- veines de lave et écaille sur chaque phalange
		local veine = piece("Part", V(e * 1.03, l * 0.9, e * 0.07), braise, Enum.Material.Neon, parent)
		table.insert(g, { p = veine, cf = rot * C(0, l / 2, e * 0.12) * CFrame.Angles(rad(9), 0, 0), s = veine.Size })
		pique(g, rot * C(0, l * 0.75, -e * 0.3) * CFrame.Angles(rad(-55), 0, 0), e * 0.95, e * 0.6, ROCHE2, parent, true)
		pos = (rot * C(0, l, 0)).Position
		ang += courbure / n
	end
	pique(g, C(pos) * CFrame.Angles(ang, 0, 0), longueur * 0.42, epaisseur * 0.78, POINTE, parent)
	return g
end

local ETAPE = { rougit = 1.35, fente = 1.75, ouvre = 2.55, monstre = 3, ferme = 6.2, fin = 8 }
local function faille(cf, graine)
	local alea = Random.new(graine)
	local L, W = LONGUEUR_FAILLE, LARGEUR_FAILLE
	local d = cf:VectorToWorldSpace(V(cos(rad(31)), sin(rad(31)), 0))
	local haut = cf:VectorToWorldSpace(V(-sin(rad(31)), cos(rad(31)), 0))
	local face = -cf.LookVector -- vers le lanceur
	local centre = cf * V(-6, 17, -DISTANCE_FAILLE)
	local f = creerFissure(centre, 14, 64, alea, bande, 0.42)
	local boite = Instance.new("Folder")
	boite.Name = "Dragon"
	boite.Parent = f.ancre

	-- tourbillon au cœur de la faille
	local bras = {}
	for k = 1, 11 do
		bras[k] = {}
		for i = 1, 5 do bras[k][i] = ruban(f.ancre, i <= 2 and RGB(255, 62, 88) or (k % 4 == 0 and RGB(74, 20, 130) or (k % 2 == 0 and RGB(120, 6, 30) or RGB(205, 16, 52))), i <= 2 and 0.7 or 0.25, i <= 2 and 0 or 0.12, 0.8 + k * 0.02) end
	end
	local coeur = piece("Part", V(2, 2, 2), RGB(255, 80, 95), Enum.Material.Neon, boite)
	coeur.Shape = Enum.PartType.Ball
	local lampe = Instance.new("PointLight")
	lampe.Color, lampe.Range, lampe.Brightness = RGB(255, 40, 60), 60, 0
	lampe.Parent = coeur

	-- le dragon : g = pièces, cf = racine, quand = moment d'apparition
	local groupes = {}
	local function poser(g, a, b, n, y, z, quand)
		-- a : le long de la faille, b : bord (-1 bas, 1 haut), n : vers le lanceur, y et z : axes de la griffe
		local x = y:Cross(z)
		table.insert(groupes, { g = g, a = a, b = b, n = n, rot = CFrame.fromMatrix(V(0, 0, 0), x, y, z), quand = quand })
	end
	for i = 0, 3 do -- la patte qui agrippe le bord du bas
		local y = (face * 0.75 + haut * 0.62 + d * (i - 1.5) * 0.16).Unit
		local z = (-haut - y * (-haut):Dot(y)).Unit
		poser(griffe(boite, 17 - math.abs(i - 1.4) * 1.6, 3.1, rad(128), 4, ROUGE), -12 + i * 5.2, -0.78, 1, y, z, i * 0.13)
	end
	for i = 0, 1 do -- deux grandes cornes à gauche
		local y = (haut + d * (-0.25 + i * 0.3) + face * 0.35).Unit
		local z = (d * 0.9 - y * (d * 0.9):Dot(y)).Unit
		poser(griffe(boite, 21 - i * 6, 4 - i * 0.7, rad(48 + i * 14), 4, ROUGE), -34 + i * 8, -0.2 + i * 0.5, 2, y, z, 0.1 + i * 0.18)
	end
	for i = 0, 5 do -- crêtes en haut
		local g = {}
		pique(g, C(), 9 - math.abs(i - 2.5) * 0.9, 3, POINTE, boite)
		local y = (haut + d * (i - 3) * 0.13 + face * 0.2).Unit
		poser(g, -14 + i * 7.5, 0.95, 0.6, y, (face - y * face:Dot(y)).Unit, 0.3 + i * 0.1)
	end
	for i = 0, 8 do -- dents en bas
		local g = {}
		pique(g, C(), 4.6 + (i % 3), 2.1, i % 2 == 0 and ROCHE or POINTE, boite)
		local y = (-haut + d * (i - 4) * 0.05 + face * 0.25).Unit
		poser(g, 7 + i * 3.6, -0.95, 0.6, y, (face - y * face:Dot(y)).Unit, 0.35 + i * 0.07)
	end

	local nuages = {}
	for i, x in { { -40, 0.2, 0.9 }, { -20, 0.95, 1 }, { 0, 1.05, 1 }, { 18, 1.05, 0.9 }, { 34, 0.9, 0.8 }, { 8, -1.05, 1 }, { 24, -1, 1 }, { 38, -0.6, 0.8 }, { -28, -0.9, 0.9 } } do
		local p = piece("Part", V(7, 5, 5), NOIR, Enum.Material.SmoothPlastic, f.ancre)
		p.Transparency = 1
		nuages[i] = { p = p, a = x[1], b = x[2], noir = fumee(p, RGB(17, 7, 27), 11 * x[3], 9, 2.2, 3), rouge = fumee(p, RGB(92, 8, 20), 6 * x[3], 4, 1.4, 4), feu = braises(p) }
	end

	son("swordlunge", f.ancre, 0.7, 0.8)
	local brise = false
	lancer(function(t, dt, camera)
		local ferme = doux(ETAPE.ferme, ETAPE.ferme + 0.28, t)
		local trait = doux(0, 0.14, t)
		local vague = 0.5 + 0.5 * sin(t * 21)
		local largeur = (0.5 + 1.1 * vague) * doux(ETAPE.fente, ETAPE.fente + 0.1, t) + (W - 2) * (0.24 * doux(ETAPE.ouvre, ETAPE.ouvre + 0.5, t) + 0.76 * doux(ETAPE.monstre, ETAPE.ferme - 0.6, t) ^ 1.4)
		largeur *= 1 - ferme
		local p0 = centre - d * L / 2
		local efface = doux(ETAPE.fin - 1, ETAPE.fin - 0.2, t)
		local p1 = p0 + d * L * trait
		local bord = (0.35 + 0.75 * doux(ETAPE.fente, ETAPE.monstre, t)) * (1 - efface)
		local _, travers = dessinerFissure(f, p0, p1, largeur, doux(0.9, ETAPE.rougit + 0.2, t), bord, t, camera)
		travers = travers or haut
		if travers:Dot(haut) < 0 then travers = -travers end

		-- tourbillon
		local force = doux(ETAPE.monstre + 0.3, ETAPE.ferme - 1, t) * (1 - ferme)
		local rayon = largeur * 0.46 * force
		local versCam = (camera - centre).Unit
		for k, b in bras do
			local gros = 0.045 + 0.03 * (k % 3)
			for i, q in b do
				if rayon < 0.4 then
					q.r.Width0, q.r.Width1 = 0, 0
				else
					local function pt(s)
						local a = k / 11 * 2 * pi + s * (3.6 + 0.5 * (k % 3)) - t * 1.7
						return centre + (d * cos(a) * 1.25 + travers * sin(a)) * rayon * (0.05 + (0.8 + 0.15 * (k % 3)) * s ^ 1.35)
					end
					local s0, s1 = (i - 1) / 5, i / 5
					local g0, g1 = sin(pi * s0) ^ 0.7 + 0.06, sin(pi * min(s1, 0.999)) ^ 0.7
					tendre(q, pt(s0), pt(s1), rayon * gros * g0, rayon * gros * g1, pt(s0 + 0.02) - pt(max(s0 - 0.02, 0)), pt(s1 + 0.02) - pt(s1 - 0.02))
				end
			end
		end
		coeur.CFrame, coeur.Size = C(centre + versCam), Vector3.one * max(0.05, rayon * 0.12 * (0.9 + 0.1 * sin(t * 17)))
		lampe.Brightness = 5 * force

		-- griffes, cornes, dents
		if t < ETAPE.ferme then
			for k, x in groupes do
				local s = t - ETAPE.monstre - x.quand
				local e = if s <= 0 then 0 else 1 - math.exp(-6 * s) * cos(s * 11) -- jaillit puis se stabilise
				local grand = max(0.01, e * (0.72 + 0.28 * doux(3.5, 5.6, t)))
				local base = CFrame.new(centre + d * x.a + haut * x.b * largeur / 2 + face * x.n) * x.rot * CFrame.Angles(rad(2.5) * sin(t * 2.2 + k), 0, rad(1.5) * sin(t * 1.7 + k * 2))
				for _, m in x.g do
					m.p.Size = m.s * grand
					m.p.CFrame = base * C(m.cf.Position * grand) * m.cf.Rotation
				end
			end
		elseif not brise then
			brise = true
			tremble = max(tremble, 1.3)
			son("swordslash", f.ancre, 0.6, 1)
			for _, x in groupes do
				local v = (d * alea:NextNumber(-9, 9) + haut * alea:NextNumber(-3, 12) + face * alea:NextNumber(3, 16))
				for _, m in x.g do
					m.v = v + V(alea:NextNumber(-7, 7), alea:NextNumber(-5, 9), alea:NextNumber(-7, 7))
					m.r = CFrame.Angles(alea:NextNumber(-0.09, 0.09), alea:NextNumber(-0.09, 0.09), alea:NextNumber(-0.09, 0.09))
					m.q, m.t0 = m.p.Size, alea:NextNumber(0.6, 1.5)
					if alea:NextNumber() < 0.3 then m.p.Material, m.p.Color = Enum.Material.Neon, BRAISE end
				end
			end
			for _, x in nuages do
				x.noir.Enabled, x.rouge.Enabled = false, false
				x.feu:Emit(26)
			end
		else
			for _, x in groupes do
				for _, m in x.g do
					m.v -= V(0, 22 * dt, 0)
					m.p.CFrame = (m.p.CFrame + m.v * dt) * m.r
					local k = 1 - clamp((t - ETAPE.ferme) / m.t0, 0, 1)
					m.p.Size = m.q * max(k, 0.01)
					if k <= 0 then m.p.Transparency = 1 end
				end
			end
		end
		for _, x in nuages do
			x.p.CFrame = C(centre + d * x.a + haut * x.b * largeur / 2 + face * 1.5)
			if not brise and t > ETAPE.monstre + 0.35 then x.noir.Enabled, x.rouge.Enabled = true, true end
		end

		local pres = 1 - clamp(((camera - cf.Position).Magnitude - 90) / 90, 0, 1)
		teinte = max(teinte, doux(ETAPE.rougit, ETAPE.monstre + 1.5, t) * (1 - ferme) * pres)
		if t > ETAPE.ouvre and t < ETAPE.ferme then tremble = max(tremble, 0.28 * pres) end
		return t > ETAPE.fin
	end, function() f.ancre:Destroy() end)
end

-- ===== LE SABRE =====
-- axe -Z = vers la pointe ; origine = la garde (tsuba)
local COURBE = 0.055
local function creerSabre()
	local m = Instance.new("Folder")
	m.Name = "Sabre"
	local lame, etui = {}, {}
	local function aj(liste, taille, couleur, matiere, cf, reflet)
		local p = piece("Part", taille, couleur, matiere, m)
		p.Reflectance = reflet or 0
		table.insert(liste, { p = p, cf = cf })
		return p
	end
	local function arc(z) return C(0, COURBE * z * z * 0.5, -z) * CFrame.Angles(COURBE * z, 0, 0) end
	-- poignée tressée, garde et bout dorés
	aj(lame, V(0.17, 0.24, 1.15), RGB(17, 18, 24), Enum.Material.Fabric, C(0, 0, 0.62))
	for i = 0, 5 do
		aj(lame, V(0.2, 0.27, 0.08), RGB(38, 40, 50), Enum.Material.Fabric, C(0, 0, 0.18 + i * 0.18) * CFrame.Angles(rad(i % 2 == 0 and 14 or -14), 0, 0))
	end
	aj(lame, V(0.2, 0.28, 0.09), RGB(190, 150, 52), Enum.Material.Metal, C(0, 0, 1.22))
	local garde = aj(lame, V(0.07, 0.62, 0.62), RGB(168, 130, 38), Enum.Material.Metal, CFrame.Angles(0, pi / 2, 0))
	garde.Shape = Enum.PartType.Cylinder
	aj(lame, V(0.11, 0.24, 0.16), RGB(200, 160, 60), Enum.Material.Metal, C(0, 0, -0.1))
	for i = 1, 7 do
		local z = 0.15 + (i - 0.5) * 0.46
		aj(lame, V(0.055, 0.2, 0.48), RGB(205, 214, 224), Enum.Material.Metal, arc(z), 0.12)
		aj(lame, V(0.025, 0.06, 0.48), RGB(242, 247, 255), Enum.Material.Metal, arc(z) * C(0, -0.115, 0), 0.25)
	end
	local pointe = piece("WedgePart", V(0.05, 0.22, 0.34), RGB(225, 232, 242), Enum.Material.Metal, m)
	table.insert(lame, { p = pointe, cf = arc(3.53) })
	for i = 1, 7 do
		aj(etui, V(0.19, 0.31, 0.51), RGB(16, 20, 27), Enum.Material.SmoothPlastic, arc(0.12 + (i - 0.5) * 0.49), 0.06)
	end
	aj(etui, V(0.23, 0.35, 0.12), RGB(150, 116, 36), Enum.Material.Metal, arc(0.12))
	aj(etui, V(0.22, 0.34, 0.14), RGB(48, 52, 62), Enum.Material.Metal, arc(3.55))
	m.Parent = dossier
	return { m = m, lame = lame, etui = etui }
end
local function placer(liste, cf)
	for _, x in liste do x.p.CFrame = cf * x.cf end
end

-- ===== POSES =====
local R6 = { RootJoint = "racine", Neck = "cou", ["Right Shoulder"] = "brasD", ["Left Shoulder"] = "brasG", ["Right Hip"] = "jambeD", ["Left Hip"] = "jambeG" }
local R15 = {
	Root = "racine", Waist = "taille", Neck = "cou", RightShoulder = "brasD", LeftShoulder = "brasG", RightElbow = "coudeD", LeftElbow = "coudeG",
	RightHip = "jambeD", LeftHip = "jambeG", RightKnee = "genouD", LeftKnee = "genouG",
}
-- bras : direction (dans les axes du buste) ; av : épaule avancée ; tour/penche/bas : buste ; jD, jG : jambes (avant, écart) ; lame : direction de la pointe
local POSES = {
	garde = { bD = V(-0.72, -0.5, -0.62), avD = V(-0.45, -0.1, -0.35), bG = V(-0.28, -0.86, 0.12), avG = V(0, 0, 0), tour = -24, penche = 10, bas = 0.12, jD = { 20, 5 }, jG = { -18, 6 }, lame = V(-0.2, -0.4, 0.9) },
	leve = { bD = V(0.7, 0.66, -0.3), avD = V(0, 0, 0), bG = V(-0.6, -0.75, 0.1), avG = V(0, 0, 0), tour = 26, penche = 2, bas = 0.26, jD = { 14, 24 }, jG = { -16, 20 }, lame = V(0.62, 0.78, -0.1) },
	bas = { bD = V(0.88, -0.32, -0.25), avD = V(0, 0, 0), bG = V(-0.72, -0.62, 0.1), avG = V(0, 0, 0), tour = 14, penche = 8, bas = 0.34, jD = { 10, 32 }, jG = { -10, 24 }, lame = V(0.88, -0.42, -0.3) },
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
-- { moment, pose, sabre sorti (0 ou 1) }
local SCENES = {
	coupe = { duree = 1.3, { 0, "garde", 0 }, { 0.05, "garde", 0 }, { 0.12, "leve", 1 }, { 0.2, "garde", 0 }, { 1.3, "garde", 0 } },
	croissant = { duree = 1.4, { 0, "garde", 0 }, { 0.28, "garde", 0 }, { 0.38, "leve", 1 }, { 0.95, "leve", 1 }, { 1.2, "garde", 0 }, { 1.4, "garde", 0 } },
	faille = { duree = 7.2, { 0, "garde", 0 }, { 0.22, "garde", 0 }, { 0.32, "leve", 1 }, { 1.05, "leve", 1 }, { 1.2, "bas", 1 }, { 5.3, "bas", 1 }, { 5.55, "leve", 1 }, { 5.95, "garde", 0 }, { 7.2, "garde", 0 } },
}

local sabres = {} -- par personnage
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
	return { modele = modele, hum = hum, racine = racine, r6 = r6, torse = torse, main = main, j = j, e = racine.Size.Y / 2, sabre = creerSabre(), sorti = 0, poids = 0, pose = POSES.garde }
end
local function retirer(modele)
	local s = sabres[modele]
	if s then
		s.sabre.m:Destroy()
		sabres[modele] = nil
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
		actif = s.t < scene.duree and not (s.hum.PlatformStand or s.racine.Anchored) and (scene ~= SCENES.coupe or s.t < 0.3 or vit.Magnitude < 2)
		for i = 1, #scene - 1 do
			local a, b = scene[i], scene[i + 1]
			if s.t >= a[1] and s.t < b[1] then
				local k = doux(a[1], b[1], s.t)
				s.pose = entre(POSES[a[2]], POSES[b[2]], k)
				s.sorti = a[3] + (b[3] - a[3]) * k
			end
		end
		if not actif then s.scene, s.sorti = nil, 0 end
	end
	s.poids = s.poids + ((actif and 1 or 0) - s.poids) * (1 - math.exp(-(actif and 26 or 11) * dt))
	if actif ~= s.actif then
		s.actif = actif
		s.modele:SetAttribute("KatanaAction", actif or nil) -- le script Mouvements laisse alors la place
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
	mettre(s, "brasD", C(p.avD * s.e) * vers(p.bD), w)
	mettre(s, "brasG", C(p.avG * s.e) * vers(p.bG), w)
end
local function cfFourreau(s)
	-- à la hanche gauche, poignée vers l'avant, pointe vers l'arrière
	local t = s.torse
	local bas = if s.r6 then -t.Size.Y * 0.3 else t.Size.Y * 0.25
	local o = V(-t.Size.X * 0.5 - 0.12, bas, -0.55 * s.e)
	return t.CFrame * CFrame.lookAt(o, o + V(-0.22, -0.42, 0.9))
end
local function dessinerSabre(s)
	local etui = cfFourreau(s)
	placer(s.sabre.etui, etui)
	local cf = etui
	if s.sorti > 0.02 then
		local main = s.main.CFrame * V(0, s.r6 and -s.main.Size.Y * 0.42 or 0, 0)
		local dir = s.racine.CFrame:VectorToWorldSpace(s.pose.lame)
		local tenu = CFrame.lookAt(main, main + dir) * C(0, 0, -0.6)
		cf = etui:Lerp(tenu, clamp(s.sorti * 1.6, 0, 1))
	end
	placer(s.sabre.lame, cf)
end

-- ===== COMMANDES DU JOUEUR =====
local fige
local function liberer()
	if not fige then return end
	if fige.hum.Parent then
		fige.hum.WalkSpeed = fige.vitesse
		fige.hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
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
	outil.Activated:Connect(function() event:FireServer("coupe") end)
	outil.Equipped:Connect(function()
		for i, x in { { "KatanaCroissant", "Croissant", "croissant", Enum.KeyCode.R, Enum.KeyCode.ButtonX }, { "KatanaFaille", "Dragon", "faille", Enum.KeyCode.F, Enum.KeyCode.ButtonY } } do
			ContextActionService:BindAction(x[1], function(_, etat)
				if etat == Enum.UserInputState.Begin then event:FireServer(x[3]) end
			end, true, x[4], x[5])
			ContextActionService:SetTitle(x[1], x[2])
			ContextActionService:SetPosition(x[1], UDim2.new(1, -170 - 65 * i, 1, -80))
		end
	end)
	outil.Unequipped:Connect(function()
		ContextActionService:UnbindAction("KatanaCroissant")
		ContextActionService:UnbindAction("KatanaFaille")
	end)
end
local function surveiller(sac)
	local vus = {}
	local function voir(o)
		if o:IsA("Tool") and o.Name == "Katana" and not vus[o] then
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
	local s = j.Character and sabres[j.Character]
	if s then
		s.scene, s.t = SCENES[action], 0
		if j == joueur and action ~= "coupe" then figer(s, SCENES[action].duree) end
		son("unsheath", s.racine, action == "faille" and 0.8 or 1.2, 0.4)
	end
	if action == "coupe" then
		task.delay(0.08, coupe, j, cf, graine)
	else
		absorber(j, function() return s and s.racine.Parent and cfFourreau(s).Position or cf.Position end)
		task.delay(0.32, action == "croissant" and croissant or faille, cf, graine)
	end
end)

-- ===== BOUCLES =====
RunService.PreSimulation:Connect(function(dt)
	dt = min(dt, 1 / 20)
	for _, j in Players:GetPlayers() do
		local m = j.Character
		if m and m.Parent and m:FindFirstChild("Katana") and not sabres[m] then sabres[m] = preparer(m) end
	end
	for m, s in sabres do
		if not m.Parent or not s.main.Parent or s.hum.Health <= 0 or not m:FindFirstChild("Katana") then
			retirer(m)
		else
			poser(s, dt)
		end
	end
	if fige and (os.clock() > fige.fin or not sabres[joueur.Character]) then liberer() end
end)

local filtre = Instance.new("ColorCorrectionEffect")
filtre.Name, filtre.Enabled = "FiltreKatana", false
filtre.Parent = Lighting
RunService:BindToRenderStep("Katana", Enum.RenderPriority.Camera.Value + 2, function(dt)
	dt = min(dt, 1 / 15)
	local cam = workspace.CurrentCamera
	for _, s in sabres do
		if s.main.Parent then dessinerSabre(s) end
	end
	teinte = 0
	for i = #effets, 1, -1 do
		local e = effets[i]
		e.t += dt
		local ok, fini = pcall(e.maj, e.t, dt, cam.CFrame.Position)
		if not ok then warn("[Katana]", fini) end
		if not ok or fini then
			table.remove(effets, i)
			e.fin()
		end
	end
	filtre.Enabled = teinte > 0.01
	filtre.TintColor = Color3.new(1, 1, 1):Lerp(RGB(226, 178, 224), teinte)
	filtre.Brightness, filtre.Contrast = -0.05 * teinte, 0.08 * teinte
	if tremble > 0.01 then
		local a = tremble * SECOUSSE * 0.35
		cam.CFrame *= C((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0)
		tremble *= math.exp(-5 * dt)
	end
end)
