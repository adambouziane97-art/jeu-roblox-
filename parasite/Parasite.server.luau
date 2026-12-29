-- PARASITE (serveur) : donne le pouvoir à chaque joueur et valide ses attaques.
-- Les effets sont seulement visuels : aucun dégât, rien n'est modifié dans la partie.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- ===== RÉGLAGES =====
local DONNER_A_TOUS = true -- false : personne ne le reçoit (le modèle à distribuer soi-même est « Parasite », sous ce script)
local ATTENTE = { fouet = 0.45, emprise = 7, eveil = 14 } -- secondes entre deux attaques

if ReplicatedStorage:FindFirstChild("ParasiteEvent") then return end -- une seule copie à la fois
local event = Instance.new("RemoteEvent")
event.Name = "ParasiteEvent"
event.Parent = ReplicatedStorage

local modele = script:WaitForChild("Parasite")
local dernier = {}

local function donner(joueur)
	if not DONNER_A_TOUS then return end
	local sac = joueur:FindFirstChildOfClass("Backpack") or joueur:WaitForChild("Backpack", 10)
	if sac and not sac:FindFirstChild("Parasite") then modele:Clone().Parent = sac end
end
local function suivre(joueur)
	dernier[joueur] = {}
	joueur.CharacterAdded:Connect(function() donner(joueur) end)
	if joueur.Character then donner(joueur) end
end
Players.PlayerAdded:Connect(suivre)
Players.PlayerRemoving:Connect(function(joueur) dernier[joueur] = nil end)
for _, joueur in Players:GetPlayers() do task.spawn(suivre, joueur) end

event.OnServerEvent:Connect(function(joueur, action)
	local attente = type(action) == "string" and ATTENTE[action]
	local temps = dernier[joueur]
	local perso = joueur.Character
	if not (attente and temps and perso) then return end
	local hum, racine = perso:FindFirstChildOfClass("Humanoid"), perso:FindFirstChild("HumanoidRootPart")
	if not (hum and racine and hum.Health > 0 and perso:FindFirstChild("Parasite")) then return end
	if hum.PlatformStand or hum.Sit or racine.Anchored then return end -- barre de traction, siège
	local t = os.clock()
	if t < (temps.occupe or 0) or t - (temps[action] or -100) < attente then return end
	temps[action] = t
	if action ~= "fouet" then temps.occupe = t + (action == "eveil" and 8.4 or 5.4) end
	event:FireAllClients(joueur, action, racine.CFrame, math.random(1, 1e6))
end)
