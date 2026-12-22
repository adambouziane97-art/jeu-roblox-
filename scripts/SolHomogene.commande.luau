-- SolHomogene : prolonge le damier vert jusqu'à la ligne de lancer et donne
-- la même matière à toutes les dalles.
-- À coller dans la BARRE DE COMMANDE de Studio (View > Command Bar), jeu arrêté.
-- Ctrl+Z annule tout. Peut être relancé sans créer de doublons.
local Historique = game:GetService("ChangeHistoryService")

local NOM = "SolDamierDepart"
local PAS = 0.25 -- précision des mesures, en studs

local map = workspace:FindFirstChild("Map")
local ligne = workspace:FindFirstChild("LigneDepart")
local zone = ligne and ligne:FindFirstChild("Zone")
assert(map and zone, "Workspace.Map ou Workspace.LigneDepart.Zone introuvable : rien n'a été modifié.")

local function estVert(c)
	return c.G > c.R + 0.04 and c.G > c.B + 0.04
end

local function plusFrequent(compte)
	local meilleur, n = nil, 0
	for valeur, k in compte do
		if k > n then meilleur, n = valeur, k end
	end
	return meilleur
end

local function arrondi(v)
	return math.round(v * 10) / 10
end

-- 1) Retrouver les dalles du damier : fines, plates, vertes, avant la ligne.
--    On garde la taille de dalle la plus répandue.
local ancien = map:FindFirstChild(NOM, true)
local groupes = {}
for _, p in map:GetDescendants() do
	if p:IsA("BasePart") and p.Parent.Name ~= NOM and p.Transparency < 0.5 and estVert(p.Color)
		and p.Size.Y <= 0.5 and p.Size.X >= 5 and p.Size.X <= 40 and p.Size.Z >= 5 and p.Size.Z <= 40
		and p.CFrame.UpVector.Y > 0.999 and p.Position.Z < zone.Position.Z then
		local cle = arrondi(p.Size.X) .. "x" .. arrondi(p.Size.Z)
		groupes[cle] = groupes[cle] or {}
		table.insert(groupes[cle], p)
	end
end
local toutes = {}
for _, liste in groupes do
	if #liste > #toutes then toutes = liste end
end
assert(#toutes >= 10, "Dalles du damier introuvables : rien n'a été modifié.")

-- Le dossier qui contient toutes ces dalles
local parent = toutes[1].Parent
for _, p in toutes do
	while not p:IsDescendantOf(parent) do parent = parent.Parent end
end

-- Mesure du sol par rayons, en ignorant décor, flèches et zones invisibles
local estDalle, ignores = {}, {}
for _, p in toutes do estDalle[p] = true end
if ancien then table.insert(ignores, ancien) end
local parametres = RaycastParams.new()
parametres.FilterType = Enum.RaycastFilterType.Exclude
parametres.IgnoreWater = true
parametres.FilterDescendantsInstances = ignores
local hauteur = zone.Position.Y + 150

local function sol(x, z)
	while true do
		local touche = workspace:Raycast(Vector3.new(x, hauteur, z), Vector3.new(0, -300, 0), parametres)
		if not touche then return nil end
		local p = touche.Instance
		if not estDalle[p] and not p:IsA("Terrain") and (p.Transparency >= 0.5 or p.Size.X * p.Size.Z < 100) then
			table.insert(ignores, p)
			parametres.FilterDescendantsInstances = ignores
		else
			return touche, p:IsA("Terrain") or estVert(p.Color)
		end
	end
end

-- On ne garde que les dalles visibles (certaines peuvent être cachées sous l'estrade)
local dalles = {}
for _, p in toutes do
	local touche = sol(p.Position.X, p.Position.Z)
	if touche and touche.Instance == p then table.insert(dalles, p) end
end
assert(#dalles >= 10, "Dalles visibles introuvables : rien n'a été modifié.")

-- 2) Grille du damier et modèle de dalle pour chaque couleur (parité)
local tailles, profondeurs, matieres = {}, {}, {}
local xMin, xMax, zFin = math.huge, -math.huge, -math.huge
for _, p in dalles do
	local tx, tz = arrondi(p.Size.X), arrondi(p.Size.Z)
	tailles[tx] = (tailles[tx] or 0) + 1
	profondeurs[tz] = (profondeurs[tz] or 0) + 1
	matieres[p.Material] = (matieres[p.Material] or 0) + 1
	xMin = math.min(xMin, p.Position.X - p.Size.X / 2)
	xMax = math.max(xMax, p.Position.X + p.Size.X / 2)
	-- Fin du damier, mesurée devant la ligne de lancer
	if math.abs(p.Position.X - zone.Position.X) < zone.Size.X * 0.4 then
		zFin = math.max(zFin, p.Position.Z + p.Size.Z / 2)
	end
end
local tx, tz = plusFrequent(tailles), plusFrequent(profondeurs)
local colonnes = math.max(1, math.round((xMax - xMin) / tx))
tx = (xMax - xMin) / colonnes -- corrige les arrondis
local matiere = plusFrequent(matieres)

local function pariteDe(p)
	local c = math.floor((p.Position.X - xMin) / tx)
	local r = math.floor((zFin - p.Position.Z) / tz) -- 0 = dernière rangée
	return (c + r) % 2
end

local couleurs, exemples = { [0] = {}, [1] = {} }, {}
for _, p in dalles do
	local parite = pariteDe(p)
	local cle = p.Color:ToHex()
	couleurs[parite][cle] = (couleurs[parite][cle] or 0) + 1
	exemples[parite .. cle] = p
end
-- Une parité sans dalle laisse voir le sol : dans ce cas on n'en crée pas non plus
local modeles, teintes = {}, {}
for parite = 0, 1 do
	local cle = plusFrequent(couleurs[parite])
	modeles[parite] = cle and exemples[parite .. cle]
	teintes[parite] = modeles[parite] and modeles[parite].Color
end

local zStop = zone.Position.Z - zone.Size.Z / 2
assert(zStop - zFin > 0.5, "Le damier touche déjà la ligne de lancer : rien n'a été modifié.")

-- 3) Profil du sol sous une colonne, découpé en morceaux plans (plat, rampe...)
local function profil(x)
	local morceaux, courant = {}, nil
	for i = 0, math.floor((zStop - zFin) / PAS) - 1 do
		local z = zFin + (i + 0.5) * PAS
		local touche, vert = sol(x, z)
		if touche and vert and touche.Normal.Y > 0.5 and not estDalle[touche.Instance] then
			local pos, n = touche.Position, touche.Normal
			if not courant or n:Dot(courant.n) < 0.9999 or math.abs((pos - courant.p):Dot(courant.n)) > 0.05 then
				courant = { p = pos, n = n, z1 = z - PAS / 2 }
				table.insert(morceaux, courant)
			end
			courant.z2 = z + PAS / 2
		else
			courant = nil
		end
	end
	return morceaux
end

local function surLePlan(m, x, z)
	local touche, vert = sol(x, z)
	return touche ~= nil and vert and not estDalle[touche.Instance] and touche.Normal:Dot(m.n) > 0.999
		and math.abs((touche.Position - m.p):Dot(m.n)) < 0.3
end

-- Point du plan du morceau à la verticale de (x, z)
local function point(m, x, z)
	local y = m.p.Y - (m.n.X * (x - m.p.X) + m.n.Z * (z - m.p.Z)) / m.n.Y
	return Vector3.new(x, y, z)
end

-- 4) Préparer les nouvelles dalles
local dossier = Instance.new("Folder")
dossier.Name = NOM
local crees = 0

local function poser(m, colonne, rangee, z1, z2)
	local modele = modeles[(colonne + rangee) % 2]
	if not modele then return end
	-- Partie de la case réellement sur ce sol (coupe la dalle au bord des murs)
	local x0 = xMin + colonne * tx
	local n = math.floor(tx / 0.5)
	local pas = tx / n
	local debut, meilleurDebut, meilleurFin = nil, 0, 0
	for i = 0, n do
		local x = x0 + (i + 0.5) * pas
		local ok = i < n
		if ok then
			for _, f in { 0.1, 0.5, 0.9 } do
				ok = ok and surLePlan(m, x, z1 + (z2 - z1) * f)
			end
		end
		if ok then
			debut = debut or i
		elseif debut then
			if i - debut > meilleurFin - meilleurDebut then meilleurDebut, meilleurFin = debut, i end
			debut = nil
		end
	end
	if meilleurFin == meilleurDebut then return end

	local xg, xd = x0 + meilleurDebut * pas, x0 + meilleurFin * pas
	local xm = (xg + xd) / 2
	local a, b = point(m, xm, z1), point(m, xm, z2)
	local dalle = modele:Clone()
	dalle:ClearAllChildren()
	dalle.Size = Vector3.new(xd - xg, modele.Size.Y, (b - a).Magnitude)
	local avant = (b - a).Unit
	local droite = m.n:Cross(avant).Unit
	dalle.CFrame = CFrame.fromMatrix((a + b) / 2 + m.n * (0.05 - modele.Size.Y / 2), droite, m.n, avant)
	dalle.Anchored = true
	dalle.CanCollide = false
	dalle.CanTouch = false
	dalle.CanQuery = false
	dalle.CastShadow = false
	dalle.Material = matiere
	dalle.Parent = dossier
	crees += 1
end

for c = 0, colonnes - 1 do
	local parcouru, zPrecedent = 0, zFin -- distance au sol depuis la dernière rangée
	for _, m in profil(xMin + (c + 0.5) * tx) do
		local pente = (point(m, 0, m.z2) - point(m, 0, m.z1)).Magnitude / (m.z2 - m.z1)
		parcouru += m.z1 - zPrecedent
		local z = m.z1
		while m.z2 - z > 0.01 do
			local rangee = math.floor(parcouru / tz + 0.0001)
			local reste = (rangee + 1) * tz - parcouru
			local z2 = math.min(m.z2, z + reste / pente)
			poser(m, c, rangee + 1, z, z2)
			parcouru += (z2 - z) * pente
			z = z2
		end
		zPrecedent = m.z2
	end
end
assert(crees > 0, "Aucune dalle à ajouter : rien n'a été modifié.")

-- 5) Appliquer, en une seule étape annulable avec Ctrl+Z
local enregistrement = Historique:TryBeginRecording("SolHomogene", "Sol homogène")
if ancien then ancien:Destroy() end
for _, p in dalles do
	p.Material = matiere
	p.Color = teintes[pariteDe(p)] -- corrige aussi les rangées mal alternées
end
dossier.Parent = parent
if enregistrement then
	Historique:FinishRecording(enregistrement, Enum.FinishRecordingOperation.Commit)
end
print(("Sol homogène : %d dalles ajoutées, %d dalles uniformisées."):format(crees, #dalles))
