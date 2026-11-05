# Constats de relecture — étape 3

Trois relectures du 2026-11-02 (moteur, Roblox, sécurité), workflow `wf_92ce6dfe-711`, récupérées de leurs transcriptions le 2026-11-05. **0 bloquant, 0 majeur, 11 mineurs.** Le critère de l'étape 3 tient (partie sans tour sur Station, empreinte Lune = Studio). Aucun n'était corrigé au 2026-11-05.

Ordre conseillé : RNG-1 en premier (il change toutes les empreintes), puis le groupe « fin de partie », puis le reste. Après RNG-1 : `lune run jeux/OrbitAbyssTD/tools/tests/serveur/rejeu.luau`, `DebugPartie:Invoke("rejouer", graine)` en Studio, et remplacer les empreintes de NOTES.md (« Faits vérifiés en playtest », ligne Empreinte).

## Noyau et config (revue moteur)

**RNG-1** — `ReplicatedStorage/Noyau/Rng.luau:29`
Les flux par vague ne sont pas séparés au premier tirage (LAC-09, ARCHITECTURE §4.5) : la première sortie de xoshiro128** ne lit que s1 (h2), et v n'entre qu'à h3. Le premier tirage est donc le même à toutes les vagues ; chaque vague d'une tranche s'ouvre par le même mob. `tools/tests/noyau/rng.luau` compare 8 tirages concaténés et ne le voit pas.
Correction : `local h2 = mix((h1 + a + b) % DEUX32)` ; ajouter à `rng.luau` un contrôle du premier tirage entre deux vagues. Toutes les empreintes changent (voir plus haut).

**K-1** — `ReplicatedStorage/Noyau/Ennemis.luau:85`
k est lu à l'apparition (`etat.k`), pas figé pour la vague de l'ennemi (ARCHITECTURE §4.9). Au déclenchement « minuteur » (ECO-17, étape 6b), les corps encore en file reçoivent le k de la vague suivante. Sans effet à Station (finDeVague).
Correction : `etat.kParVague[v] = etat.k` dans `debutVague` ; lire `etat.kParVague[v] or etat.k` dans `Ennemis.apparaitre`. Test au minuteur dans `tools/tests/noyau/vagues.luau`. L'empreinte ne change pas hors minuteur.

**S0-1** — `ReplicatedStorage/Config/Validation.luau:36`
La liste BOUCHONS oublie `IdsPublies` (bouchon dans Config/init) : A6 reste inactif sans alerte S0 (SCHEMA_CONFIGS §1). Elle garde `Recompenses`, qui n'est plus un bouchon.
Correction : ajouter `{ "IdsPublies", "A6" }`, retirer `Recompenses`, corriger le compte d'alertes dans NOTES.md. `tools/tests/config/banc.luau` ligne 23 doit accepter aussi `S0 IdsPublies`.

**NOTES-1** — `NOTES.md`, table Systèmes
Aucune ligne pour Partie, Vagues, Ennemis, Degats, Mouvement, Chemin, Rng, Journal ; ligne Stats périmée.
Correction : ajouter une ligne Noyau (état, phases restantes 4, 5, 6a) et corriger Stats.

## Fin de partie (revues Roblox et sécurité, même défaut vu sous trois angles)

**RES-01** — `ReplicatedStorage/Noyau/Partie.luau:257` (`recalculerVitesse`, l. 44)
Partie finie, `joueurPart` recalcule encore la vitesse ; `Diffusion.envoyerLot` envoie une HORLOGE `gel = false`, que `Miroir.appliquerLot` applique : l'arrêt posé par FIN est annulé chez les clients.
Correction : en tête de `recalculerVitesse`, `if etat.phase == "finie" then return end` (la vitesse n'entre pas dans l'empreinte). Correction du noyau : à noter dans NOTES.md.

**RBX-1** — `ServerScriptService/Systemes/Diffusion.luau:53`, `ReplicatedStorage/Noyau/Partie.luau:418`
HORLOGE et `instantane` recopient `etat.gel`, faux en phase `finie`. Scénario : coop, A à ×2, B à ×1, défaite avec ennemis vivants ; B quitte après FIN → les ennemis repartent à ×2 chez A, puis RESYNC les ramène chaque seconde.
Correction : `gel = etat.gel or etat.phase == "finie"` dans `horloge` et dans `Noyau.Partie.instantane`.

**RES-02** — `ServerScriptService/Systemes/Diffusion.luau:128` (`Arrivee`)
Un client arrivé après la fin ne reçoit jamais le résultat : `Instantane` ne porte pas `resultat`, et FIN est déjà parti.
Correction : `local suite: { Types.MessageFiable } = { horloge(etat) }` ; `if etat.resultat then table.insert(suite, { op = "FIN", resultat = etat.resultat }) end` ; `envoyerFiable(joueur, Protocole.encoderLot(etat.n, suite))`.
Test commun à RES-01, RBX-1, RES-02 : cas à deux joueurs dans `tools/tests/client/miroir.luau` (départ du plus lent après FIN, arrivée après FIN).

## Client

**RBX-2** — `ReplicatedStorage/Client/Systeme/ModePartie.luau:81`
`assetsRecus` passe avant `Intentions.Brancher` (l. 93) : sur un délai d'assets, `echec` appelle `Intentions.Envoyer("RetourHub")`, qui ne fait rien. Le retour au hub exigé par §8.1 ne part pas ; le joueur reste sur « La partie n'a pas pu démarrer. ».
Correction : récupérer `Remotes` et `Intention` et appeler `Intentions.Brancher` avant `assetsRecus`. Dans `tools/tests/client/coquille.luau:862`, ajouter `c.envoyes[1] == "RetourHub"` (le cas « config invalide » reste à `#c.envoyes == 0`).

**RES-03** — `StarterPlayerScripts/Main.local.luau:10`
L'attente de l'attribut `Mode` n'a ni limite ni message : si `demarrer` lève avant `Mode.Determiner`, le client reste sans écran.
Correction : borner à 30 s comme `ModePartie` ; ensuite ouvrir `Client/UI/Ecrans/Chargement` avec le message d'échec et un `warn`. Cas `configQuiLeve` dans `client/coquille.luau`.

## Réseau

**RES-04** — `ReplicatedStorage/Protocole.luau:813` — à faire avant l'étape 4
Le snapshot ne reconstitue pas ce que les messages d'état ne répètent pas : `TourReseau` sans `cible`, `Instantane.unites` sans `bloques`, `Miroir.creer` met `corps` à 0. Rien de visible à l'étape 3.
Correction : `cible: number?` dans `TourReseau`, `bloques` dans les unités de l'instantané (encodage, décodage, `Noyau/Partie.instantane`) ; dans `Miroir.creer`, `corps = corpsBase + corpsParVague × vague` si `vague > 0`.

**RES-05** — `ServerScriptService/Systemes/Diffusion.luau:94`
`Partie`, `PartieRapide` et `Meta` (S→C) n'ont aucun handler serveur : un `FireServer` y échappe aux seaux et aux compteurs `ignores`.
Correction : dans `Intentions.Initialiser` (seul à connecter `OnServerEvent`), brancher sur ces 3 remotes un handler qui compte `sensInterdit` et jette le message. Vérifier en playtest par un `FireServer` en rafale.
