# Faits vérifiés dans Studio 0.745 le 2026-11-01 (ils priment sur l'audit)

- `Enum.Font.GothamBold` et `Enum.Font.FredokaOne` existent et s'affichent, accents é à ç compris, après un court chargement. L'affirmation de la carte des kits (« GothamBold n'existe pas ») est FAUSSE. `Enum.Font.Montserrat` a pour nom d'item `Gotham`.
- `MarketplaceService.UserOwnsGamePassAsync`, `BindReceiptHandler`, `GetProductInfoAsync` existent ; `UserOwnsGamePassId` n'existe pas.
- `StudioTestService.ExecuteMultiplayerTestAsync` et `AssetService.CreateAssetAsync` existent (non essayés : le second crée un asset, il faut l'accord de l'utilisateur).
- `Lighting.Technology` n'est pas lisible, même en contexte plugin. `Lighting.LightingStyle` (actuel Soft) et `PrioritizeLightingQuality` (actuel true) sont lisibles, et LightingStyle s'écrit en Edit par execute_luau.
- `Workspace.StreamingEnabled` vaut true par défaut dans cette place.
- `RunService:IsEdit()` est refusé aux scripts de jeu ; `IsRunning()` passe.
- `execute_luau` n'a pas le niveau de permission d'un script de jeu : seul un vrai playtest prouve qu'une API passe.
- `screen_capture` en Play exige camera_position et look_at_position, sinon écran sombre.
- Studio est connecté par le MCP officiel, la place `OrbitAbyssTD.rbxlx` est enregistrée, Script Sync est lié sur ServerScriptService, ReplicatedStorage et StarterPlayerScripts. StarterCharacterScripts n'est pas lié.
