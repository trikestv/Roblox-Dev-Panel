--!strict
-- IDs publiés des animations du jeu : nom (celui passé à Lecteur:Charger/Jouer) → "rbxassetid://<nombre>".
-- Renseigné après publication (skill animation-roblox, étape « Publier ») dans la copie du jeu :
-- jeux/<Jeu>/ReplicatedStorage/Kit/Animation/Ids.luau. Garder ce fichier lors d'une recopie du kit.
-- Jamais d'ID temporaire ici (ils ne marchent que dans la session Studio qui les a créés).
-- "" = pas encore publié : Lecteur:Charger(nom) sans source lève une erreur explicite.

local Ids: { [string]: string } = {
	Salut = "",
	Attaque = "",
	IdleRespiration = "",
	SautDeJoie = "",
}

return Ids
