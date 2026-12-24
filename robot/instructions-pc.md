# Installer le Robot Dragon (rareté Infinity) dans le jeu Roblox

L'utilisateur parle français, ne programme pas et veut que tu fasses tout à sa place sur son ordinateur. Explique simplement, sans jargon.

## Les fichiers de ce dossier
- `robot_roblox.fbx` : le robot, en 78 pièces.
- `InstallerRobot.rbxm` : l'installateur, à glisser dans Studio.
- `RobotInfinity.commande.luau` : le même installateur en texte (réglages en haut : chances, prix, argent par seconde).

## À faire
1. Roblox Studio doit être ouvert sur son jeu « lancer un oeuf », dans sa version la plus récente. Sinon, demande-lui quel jeu ouvrir.
2. Avant toute modification, enregistre une copie du jeu dans un fichier `.rbxl` de ce dossier.
3. Menu File > Import : choisis `robot_roblox.fbx`, garde les réglages par défaut (Merge Meshes désactivé, Add to Workspace activé), puis Import. Les pièces arrivent en tas, c'est normal. Étape inutile si `workspace.RobotDragon` existe déjà.
4. Glisse `InstallerRobot.rbxm` dans la vue 3D (ou clic droit sur Workspace > Insert from File). Dans la barre de commandes (Ctrl+9), lance avec le bouton Run ou Ctrl+Entrée :
   `require(workspace.InstallerRobot:Clone())()`
   - Si le serveur MCP de Roblox Studio est connecté, `execute_luau` peut lancer cette même ligne en mode Edit.
   - Sans cliquer : `RobloxStudioBeta.exe --task RunScript --placeId <id> --universeId <id> --runScriptFile <chemin complet de RobotInfinity.commande.luau> --outputFile <journal.txt>`
5. Lis la fenêtre Output. « ✅ Robot Dragon installé » : c'est bon. Message rouge : rien n'a été modifié, le message dit ce qui manque. « ⚠ … proportions » : fais Ctrl+Z et préviens l'utilisateur.
6. Teste avec Play : le filtre Infinity doit apparaître dans l'inventaire, sans nouvelle erreur rouge. Pour voir le robot sans attendre un œuf, pendant Play et côté serveur :
   `local j=game.Players:GetPlayers()[1] local m=game.ServerStorage.BrainrotPack.Robot["Robot Dragon"]:Clone() m:PivotTo(j.Character:GetPivot()*CFrame.new(0,0.5,-14)*CFrame.Angles(0,math.pi,0)) m.Parent=workspace`
   Son bras doit se transformer en canon. Puis Stop : ce robot de test disparaît.
7. Enregistre le jeu (Ctrl+S), puis dis à l'utilisateur ce qui est fait et ce que tu as vérifié.

## Limites
- Ne publie pas le jeu sans son accord explicite. Aucun achat, aucun Robux.
- Ne supprime rien et ne modifie rien d'autre que ce que fait l'installateur.
- L'installateur a été testé dans un simulateur, pas encore dans le vrai Studio : vérifie le résultat à l'écran.
