// Panneau « Roblox Dev Panel » à côté de la conversation : jeux du dossier jeux/,
// état des MCP Studio et Blender, outils Luau, et boutons qui lancent Studio ou
// Blender sur le PC, ou qui demandent le travail à Claude.
import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { EtatPanel, Liaison, Outil, Plateforme } from '../types'

const PANNEAU = 'roblox-dev-panel'
const TITRE = 'Roblox Dev Panel'
const SERVEUR_STUDIO = 'Roblox_Studio'
const SERVEUR_BLENDER = 'blender'
const BLENDER_STEAM = 'steam://rungameid/365670'

const VIDE: EtatPanel = {
  plateforme: 'autre',
  racine: '',
  jeux: [],
  studio: { etat: 'inconnu', detail: 'pas encore vérifié' },
  blender: { etat: 'inconnu', detail: 'pas encore vérifié' },
  outils: [],
  verifieA: '',
}

// Changer le tag quand la forme change : il refuse ce qu'une version plus ancienne a stocké.
const etat = atom({ plugin: 'roblox-dev-panel', key: 'etat' } as const, VIDE, { shape: 'etat-1' })
const jeuChoisi = atom({ plugin: 'roblox-dev-panel', key: 'jeu' } as const, '', { shape: 'jeu-1' })

function joindre(p: Plateforme, ...parties: string[]): string {
  const sep = p === 'windows' ? '\\' : '/'
  return parties
    .filter(partie => partie !== '')
    .map((partie, i) => (i === 0 ? partie.replace(/[\\/]+$/, '') : partie.replace(/^[\\/]+|[\\/]+$/g, '')))
    .join(sep)
}

function texteMcp(blocs: readonly { type: string; text?: string }[]): string {
  return blocs
    .map(bloc => (bloc.type === 'text' ? (bloc.text ?? '') : ''))
    .join('\n')
    .trim()
}

function abreger(texte: string, max = 90): string {
  const ligne = texte.replace(/\s+/g, ' ').trim()
  return ligne.length > max ? `${ligne.slice(0, max - 1)}…` : ligne
}

async function detecterPlateforme($: EngineInterface): Promise<Plateforme> {
  if ((await $.env.get('OS')) === 'Windows_NT') return 'windows'
  try {
    const { stdout } = await $.process.run(['uname', '-s'], { timeoutMs: 5000 })
    if (stdout.trim() === 'Darwin') return 'mac'
  } catch {
    // uname absent : ni Windows ni macOS reconnu
  }
  return 'autre'
}

async function listerJeux($: EngineInterface, p: Plateforme, racine: string): Promise<string[]> {
  try {
    const entrees = await $.fs.list(joindre(p, racine, 'jeux'))
    return entrees
      .filter(entree => entree.kind === 'dir' && !entree.name.startsWith('.'))
      .map(entree => entree.name)
      .sort()
  } catch {
    return []
  }
}

async function verifierMcp($: EngineInterface, serveur: string, outil: string): Promise<Liaison> {
  try {
    const resultat = await $.mcp.call(serveur, outil, {})
    const texte = texteMcp(resultat.content)
    if (resultat.isError) return { etat: 'absent', detail: abreger(texte || `${outil} a échoué`) }
    return { etat: 'connecte', detail: abreger(texte || 'connecté') }
  } catch (erreur) {
    const message = erreur instanceof Error ? erreur.message : String(erreur)
    return { etat: 'absent', detail: abreger(message || `serveur ${serveur} non connecté`) }
  }
}

async function versionOutil($: EngineInterface, p: Plateforme, nom: string, binaire: string): Promise<Outil> {
  const maison = (p === 'windows' ? await $.env.get('USERPROFILE') : await $.env.get('HOME')) ?? ''
  const exe = p === 'windows' ? `${binaire}.exe` : binaire
  // Le dossier de Rokit d'abord : il n'est dans le PATH qu'après un redémarrage.
  const candidats = maison === '' ? [binaire] : [joindre(p, maison, '.rokit', 'bin', exe), binaire]
  for (const candidat of candidats) {
    try {
      const { exitCode, stdout } = await $.process.run([candidat, '--version'], { timeoutMs: 10000 })
      if (exitCode === 0) return { nom, version: stdout.trim().split(/\s+/).pop() ?? 'ok' }
    } catch {
      // candidat suivant
    }
  }
  return { nom, version: null }
}

async function actualiser($: EngineInterface): Promise<void> {
  const avant = await read($, etat)
  const p = await detecterPlateforme($)
  const racine = avant.racine
  const [jeux, studio, blender, rokit, stylua, selene] = await Promise.all([
    listerJeux($, p, racine),
    verifierMcp($, SERVEUR_STUDIO, 'list_roblox_studios'),
    // Nom d'outil venu de guides tiers : un échec peut venir d'un autre nom (voir /mcp).
    verifierMcp($, SERVEUR_BLENDER, 'get_objects_summary'),
    versionOutil($, p, 'Rokit', 'rokit'),
    versionOutil($, p, 'StyLua', 'stylua'),
    versionOutil($, p, 'Selene', 'selene'),
  ])
  const maintenant = new Date()
  const heure = `${String(maintenant.getHours()).padStart(2, '0')}:${String(maintenant.getMinutes()).padStart(2, '0')}`
  await update($, etat, () => ({
    plateforme: p,
    racine,
    jeux,
    studio,
    blender,
    outils: [rokit, stylua, selene],
    verifieA: heure,
  }))
  const choisi = await read($, jeuChoisi)
  if (!jeux.includes(choisi)) await update($, jeuChoisi, () => jeux[0] ?? '')
}

// Ouvre un fichier, un exécutable ou une URL avec l'application par défaut, sans attendre sa fermeture.
async function ouvrir($: EngineInterface, p: Plateforme, cible: string, appMac?: string): Promise<boolean> {
  const argv =
    p === 'windows'
      ? ['explorer.exe', cible]
      : p === 'mac'
        ? appMac === undefined
          ? ['open', cible]
          : ['open', '-a', appMac]
        : null
  if (argv === null) {
    $.ui.toast('Ouverture impossible ici : lance Claude Code sur ton PC (Windows ou macOS).')
    return false
  }
  try {
    // explorer.exe renvoie souvent 1 même quand l'ouverture réussit : on ne lit pas le code.
    await $.process.run(argv, { timeoutMs: 15000 })
    return true
  } catch (erreur) {
    $.ui.toast(`Échec de l'ouverture : ${abreger(erreur instanceof Error ? erreur.message : String(erreur))}`)
    return false
  }
}

async function cheminStudioWindows($: EngineInterface): Promise<string | null> {
  const local = await $.env.get('LOCALAPPDATA')
  if (local === undefined) return null
  const dossier = joindre('windows', local, 'Roblox', 'Versions')
  try {
    let meilleur: { chemin: string; date: number } | null = null
    for (const version of await $.fs.list(dossier)) {
      if (version.kind !== 'dir') continue
      const exe = joindre('windows', dossier, version.name, 'RobloxStudioBeta.exe')
      if ((await $.fs.exists(exe)) && (meilleur === null || version.mtimeMs > meilleur.date)) {
        meilleur = { chemin: exe, date: version.mtimeMs }
      }
    }
    return meilleur?.chemin ?? null
  } catch {
    return null
  }
}

async function ouvrirStudio($: EngineInterface): Promise<void> {
  const { plateforme: p, racine } = await read($, etat)
  const jeu = await read($, jeuChoisi)
  if (jeu !== '') {
    const place = joindre(p, racine, 'jeux', jeu, `${jeu}.rbxlx`)
    if (await $.fs.exists(place)) {
      if (await ouvrir($, p, place)) $.ui.toast(`Studio s'ouvre sur ${jeu}.rbxlx`)
      return
    }
  }
  if (p === 'mac') {
    if (await ouvrir($, p, '', 'RobloxStudio')) $.ui.toast('Studio s\'ouvre')
    return
  }
  if (p === 'windows') {
    const exe = await cheminStudioWindows($)
    if (exe === null) {
      $.ui.toast('Roblox Studio introuvable dans %LOCALAPPDATA%\\Roblox\\Versions')
      return
    }
    if (await ouvrir($, p, exe)) {
      $.ui.toast(jeu === '' ? 'Studio s\'ouvre' : `Studio s'ouvre (pas encore de ${jeu}.rbxlx : File > Save to File)`)
    }
    return
  }
  await ouvrir($, p, '')
}

function demander($: EngineInterface, texte: string): void {
  void $.prompt.submit({ text: texte })
}

function preparer($: EngineInterface, texte: string): void {
  void $.prompt.fill({ text: texte })
}

// Une commande « /nom args » passe par $.command.run : $.prompt.submit refuse un texte qui commence par /.
function lancer($: EngineInterface, commande: string, args = ''): void {
  void $.command.run({ command: commande, args })
}

const POINT: Record<Liaison['etat'], { signe: string; couleur: string }> = {
  connecte: { signe: '●', couleur: 'green' },
  absent: { signe: '○', couleur: 'red' },
  inconnu: { signe: '○', couleur: 'yellow' },
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    const demarre = await next(e)
    await update($, etat, avant => ({ ...avant, racine: e.cwd }))
    await $.command.register({ name: 'panel', description: 'Ouvre le panneau Roblox Dev Panel' })
    void $.ui.open({ id: PANNEAU, title: TITRE })
    void actualiser($)
    return demarre
  })

  on('command.run', { command: 'panel' }, async $ => {
    await $.ui.open({ id: PANNEAU, title: TITRE })
    void actualiser($)
    return { text: 'Panneau Roblox Dev Panel ouvert.' }
  })

  // Claude a pu créer un jeu ou connecter un outil pendant le tour : on relit l'état.
  on('turn.complete', async ($, e, next) => {
    const fini = await next(e)
    void actualiser($)
    return fini
  })

  on('ui.render', { component: 'Pane', requestId: PANNEAU }, async ($, e) => {
    const elements = $.ui.resolve(e)
    const { Box, Text, Button } = elements
    // Le mobile n'a ni Select ni Input : on les cherche dans la table de la surface.
    const Select = 'Select' in elements ? elements.Select : undefined
    const Input = 'Input' in elements ? elements.Input : undefined
    const s = await read($, etat)
    const jeu = await read($, jeuChoisi)
    const local = s.plateforme !== 'autre'
    const dansJeu = jeu === '' ? '' : `Dans le jeu ${jeu}, `

    const ligneLiaison = (nom: string, liaison: Liaison) => (
      <Box flexDirection="column">
        <Text>
          <Text color={POINT[liaison.etat].couleur}>{POINT[liaison.etat].signe}</Text> <Text bold>{nom}</Text>
          {liaison.etat === 'connecte' ? ' connecté' : liaison.etat === 'absent' ? ' non connecté' : ' à vérifier'}
        </Text>
        <Text dimColor wrap="truncate-end">
          {liaison.detail}
        </Text>
      </Box>
    )

    return (
      <Box flexDirection="column" gap={1}>
        {!local && (
          <Text color="yellow" wrap="wrap">
            Session cloud : Studio et Blender ne peuvent pas s'ouvrir ici. Ouvre ce dossier dans Claude Code sur ton PC.
          </Text>
        )}

        <Box flexDirection="column">
          <Text bold>Jeu</Text>
          {s.jeux.length === 0 ? (
            <Text dimColor>Aucun jeu dans jeux/ : crée-en un ci-dessous.</Text>
          ) : Select !== undefined ? (
            <Select
              key="jeu"
              options={s.jeux.map(nom => ({ value: nom, label: nom }))}
              value={jeu}
              onSelect={valeur => void update($, jeuChoisi, () => valeur)}
            />
          ) : (
            <Text>{jeu}</Text>
          )}
        </Box>

        <Box flexDirection="column">
          {ligneLiaison('Studio', s.studio)}
          <Box flexDirection="row" flexWrap="wrap" gap={1}>
            {local && <Button key="ouvrir-studio" label="Ouvrir Studio" onPress={() => void ouvrirStudio($)} />}
            <Button
              key="playtest"
              label="Playtest"
              onPress={() =>
                demander(
                  $,
                  `${dansJeu}lance un playtest dans Studio via le MCP, lis la console et fais une capture. Résume ce qui marche et les erreurs.`,
                )
              }
            />
            <Button
              key="capture"
              label="Capture"
              onPress={() => demander($, 'Fais une capture de la vue Studio (screen_capture) et décris ce qu\'on voit.')}
            />
            <Button
              key="console"
              label="Console"
              onPress={() =>
                demander($, 'Lis la console Studio (get_console_output) et explique les erreurs et warnings.')
              }
            />
          </Box>
        </Box>

        <Box flexDirection="column">
          {ligneLiaison('Blender', s.blender)}
          <Box flexDirection="row" flexWrap="wrap" gap={1}>
            {local && (
              <Button key="ouvrir-blender" label="Ouvrir Blender" onPress={() => void ouvrir($, s.plateforme, BLENDER_STEAM)} />
            )}
            <Button
              key="verifier-blender"
              label="Vérifier Blender"
              onPress={() =>
                demander($, 'Vérifie la connexion au MCP Blender (/mcp, puis un appel en lecture) et donne les vrais noms des outils.')
              }
            />
          </Box>
        </Box>

        <Box flexDirection="column">
          <Text bold>Créer</Text>
          <Box flexDirection="row" flexWrap="wrap" gap={1}>
            <Button key="creer-ui" label="UI" onPress={() => preparer($, `${dansJeu}crée une interface : `)} />
            <Button key="creer-vfx" label="VFX" onPress={() => preparer($, `${dansJeu}crée un effet visuel : `)} />
            <Button key="creer-anim" label="Animation" onPress={() => preparer($, `${dansJeu}crée une animation : `)} />
            <Button key="creer-3d" label="Modèle 3D" onPress={() => preparer($, `${dansJeu}crée un modèle 3D : `)} />
            <Button key="creer-code" label="Système" onPress={() => preparer($, `${dansJeu}code un système : `)} />
          </Box>
        </Box>

        <Box flexDirection="column">
          <Text bold>Projet</Text>
          {Input !== undefined && (
            <Input
              key="nouveau-jeu"
              label="Nouveau jeu"
              placeholder="NomDuJeu"
              submitLabel="Créer"
              onSubmit={nom => {
                const propre = nom.trim().replace(/[^A-Za-z0-9_-]/g, '')
                if (propre === '') $.ui.toast('Nom invalide : lettres, chiffres, - et _ seulement.')
                else lancer($, 'nouveau-jeu', propre)
              }}
            />
          )}
          <Box flexDirection="row" flexWrap="wrap" gap={1}>
            <Button
              key="journal"
              label="Journal du projet"
              onPress={() => (jeu === '' ? preparer($, '/journal-projet ') : lancer($, 'journal-projet', jeu))}
            />
            <Button key="verifier-setup" label="Vérifier le setup" onPress={() => lancer($, 'verifier-setup')} />
            <Button key="actualiser" label="Actualiser" onPress={() => void actualiser($)} />
          </Box>
        </Box>

        <Box flexDirection="column">
          <Text bold>Outils</Text>
          <Text>
            {s.outils.length === 0
              ? 'vérification…'
              : s.outils.map(o => `${o.nom} ${o.version === null ? '✗' : `${o.version} ✓`}`).join('   ')}
          </Text>
          {s.verifieA !== '' && <Text dimColor>vérifié à {s.verifieA}</Text>}
        </Box>
      </Box>
    )
  })
}
