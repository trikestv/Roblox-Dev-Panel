'use strict';

// Processus principal : fenêtre, terminal Claude (node-pty), état des outils, actions, carte du code, roadmap.

const { app, BrowserWindow, ipcMain, dialog, shell, clipboard, screen, Menu, protocol, net } = require('electron');
const path = require('path');
const fs = require('fs');
const os = require('os');
const { execFile, spawn, spawnSync } = require('child_process');

const WIN = process.platform === 'win32';
const MAC = process.platform === 'darwin';
// Autotest (CI) : RDP_AUTOTEST = chemin du rapport JSON à écrire avant de quitter.
const AUTOTEST = process.env.RDP_AUTOTEST || '';

// node-pty est natif : s'il ne charge pas, l'app reste utilisable sans terminal.
let pty = null;
let erreurPty = '';
try {
  pty = require('node-pty');
} catch (e) {
  erreurPty = e && e.message ? e.message : String(e);
}

const COULEURS = {
  fond: '#0a0e17',
  barre: '#0d1220',
  symboles: '#c7d2e5',
};

const STEAM_BLENDER = 'steam://rungameid/365670';
const INTERVALLE_ETAT = 15000; // processus, jeux, outils
const INTERVALLE_MCP = 60000; // `claude mcp list` démarre les serveurs MCP : plus espacé
const INTERVALLE_VERSIONS = 300000; // versions de Rokit, StyLua, Selene

// Schéma carte:// de la carte du code (Graphify) : à déclarer avant « ready ».
const SCHEMA_CARTE = 'carte';
protocol.registerSchemesAsPrivileged([
  { scheme: SCHEMA_CARTE, privileges: { standard: true, secure: true, supportFetchAPI: true, corsEnabled: true } },
]);

let fenetre = null;
let terminal = null;
let tailleTerminal = { cols: 100, rows: 30 };
let tamponSortie = '';
let minuterieSortie = null;
let minuterieEtat = null;

// ---------- Configuration ----------

const fichierConfig = () => path.join(app.getPath('userData'), 'config.json');

function lireConfig() {
  try {
    const brut = JSON.parse(fs.readFileSync(fichierConfig(), 'utf8'));
    return brut && typeof brut === 'object' ? brut : {};
  } catch {
    return {};
  }
}

function ecrireConfig(modif) {
  const conf = Object.assign(lireConfig(), modif);
  try {
    fs.mkdirSync(path.dirname(fichierConfig()), { recursive: true });
    fs.writeFileSync(fichierConfig(), JSON.stringify(conf, null, 2), 'utf8');
  } catch (e) {
    console.error('Config non écrite :', e);
  }
  return conf;
}

function estDossier(p) {
  try {
    return fs.statSync(p).isDirectory();
  } catch {
    return false;
  }
}

function estFichier(p) {
  try {
    return fs.statSync(p).isFile();
  } catch {
    return false;
  }
}

// Un dossier panel contient CLAUDE.md et jeux/ ou kit/.
function verifierDossierPanel(p) {
  if (typeof p !== 'string' || p === '') return 'Aucun dossier choisi.';
  if (!estDossier(p)) return `Le dossier « ${p} » n'existe pas.`;
  if (!estFichier(path.join(p, 'CLAUDE.md'))) return 'Ce dossier ne contient pas CLAUDE.md : ce n\'est pas le dossier Roblox-Dev-Panel.';
  if (!estDossier(path.join(p, 'jeux')) && !estDossier(path.join(p, 'kit'))) {
    return 'Ce dossier ne contient ni jeux/ ni kit/ : ce n\'est pas le dossier Roblox-Dev-Panel.';
  }
  return '';
}

function dossierPanel() {
  const p = lireConfig().dossier;
  return verifierDossierPanel(p) === '' ? p : '';
}

function suggestionsDossier() {
  const maison = os.homedir();
  const docs = (() => {
    try {
      return app.getPath('documents');
    } catch {
      return path.join(maison, 'Documents');
    }
  })();
  const candidats = [
    path.join(docs, 'Roblox-Dev-Panel'),
    path.join(maison, 'Roblox-Dev-Panel'),
    path.join(maison, 'Desktop', 'Roblox-Dev-Panel'),
    path.join(maison, 'source', 'repos', 'Roblox-Dev-Panel'),
    path.join(maison, 'Documents', 'GitHub', 'Roblox-Dev-Panel'),
  ];
  return {
    defaut: candidats[0],
    trouves: [...new Set(candidats)].filter((c) => verifierDossierPanel(c) === ''),
  };
}

// ---------- Environnement et exécution de commandes ----------

function clePath(env) {
  return Object.keys(env).find((k) => k.toUpperCase() === 'PATH') || 'PATH';
}

// Dossiers où Claude Code, Rokit et npm installent leurs binaires.
function dossiersOutils() {
  const maison = os.homedir();
  const liste = [path.join(maison, '.local', 'bin'), path.join(maison, '.rokit', 'bin')];
  if (WIN) {
    if (process.env.APPDATA) liste.push(path.join(process.env.APPDATA, 'npm'));
    if (process.env.LOCALAPPDATA) {
      liste.push(path.join(process.env.LOCALAPPDATA, 'Microsoft', 'WinGet', 'Links'));
      liste.push(path.join(process.env.LOCALAPPDATA, 'Programs', 'claude'));
    }
  } else {
    liste.push('/opt/homebrew/bin', '/usr/local/bin', path.join(maison, '.npm-global', 'bin'));
  }
  return liste.filter(estDossier);
}

let envCache = null;
function environnement() {
  if (envCache) return envCache;
  const env = Object.assign({}, process.env);
  const cle = clePath(env);
  const actuel = (env[cle] || '').split(path.delimiter).filter(Boolean);
  const ajouts = dossiersOutils().filter((d) => !actuel.some((a) => a.toLowerCase() === d.toLowerCase()));
  env[cle] = [...ajouts, ...actuel].join(path.delimiter);
  env.COLORTERM = 'truecolor';
  env.TERM_PROGRAM = 'RobloxDevPanel';
  delete env.ELECTRON_RUN_AS_NODE;
  envCache = env;
  return env;
}

function powershellExe() {
  const ps = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
  return estFichier(ps) ? ps : 'powershell.exe';
}

// Script PowerShell en base64 UTF-16LE : ni guillemets ni accents à échapper.
function encoderPowershell(script) {
  return Buffer.from(script, 'utf16le').toString('base64');
}

// Tue un processus et ses enfants (Windows) : un .cmd ou claude laisse sinon des orphelins.
function tuerArbre(pid) {
  if (!pid) return;
  if (WIN) {
    try {
      spawnSync('taskkill', ['/PID', String(pid), '/T', '/F'], { windowsHide: true, timeout: 5000 });
    } catch {
      // déjà terminé
    }
    return;
  }
  try {
    process.kill(pid, 'SIGTERM');
  } catch {
    // déjà terminé
  }
}

// Cherche un exécutable dans un dossier prioritaire puis dans le PATH.
function trouverExecutable(nom, prioritaires = []) {
  const exts = WIN ? ['.exe', '.cmd', '.bat'] : [''];
  const env = environnement();
  const dossiers = [...prioritaires, ...(env[clePath(env)] || '').split(path.delimiter)].filter(Boolean);
  for (const d of dossiers) {
    for (const ext of exts) {
      const p = path.join(d, nom + ext);
      if (estFichier(p)) return p;
    }
  }
  return '';
}

// execFile avec délai ; ne rejette jamais : renvoie { ok, code, sortie, erreur }.
function executer(fichier, args, options = {}) {
  return new Promise((resolve) => {
    let cmd = fichier;
    let argv = args;
    const delaiMax = options.timeout || 10000;
    const opts = {
      cwd: options.cwd || os.homedir(),
      env: environnement(),
      windowsHide: true,
      maxBuffer: 4 * 1024 * 1024,
    };
    // Node refuse de lancer un .cmd/.bat sans shell : on passe par cmd.exe.
    if (WIN && /\.(cmd|bat)$/i.test(fichier)) {
      cmd = process.env.ComSpec || 'cmd.exe';
      argv = ['/d', '/s', '/c', `"${[`"${fichier}"`, ...args].join(' ')}"`];
      opts.windowsVerbatimArguments = true;
    }
    let depasse = false;
    let minuterie = null;
    let enfant = null;
    try {
      enfant = execFile(cmd, argv, opts, (err, stdout, stderr) => {
        if (minuterie) clearTimeout(minuterie);
        const sortie = `${stdout || ''}${stderr ? `\n${stderr}` : ''}`;
        if (err || depasse) {
          resolve({
            ok: false,
            code: err && typeof err.code === 'number' ? err.code : -1,
            sortie,
            erreur: depasse ? 'délai dépassé' : err.code === 'ENOENT' ? 'introuvable' : err.message,
          });
        } else {
          resolve({ ok: true, code: 0, sortie, erreur: '' });
        }
      });
    } catch (e) {
      resolve({ ok: false, code: -1, sortie: '', erreur: e.message });
      return;
    }
    // Délai géré ici pour tuer tout l'arbre (cmd.exe → node → serveurs MCP).
    minuterie = setTimeout(() => {
      depasse = true;
      tuerArbre(enfant && enfant.pid);
      try {
        enfant.kill();
      } catch {
        // déjà terminé
      }
    }, delaiMax);
  });
}

// ---------- État : jeux, MCP, processus, outils ----------

function listerJeux(panel) {
  const dossier = path.join(panel, 'jeux');
  try {
    return fs
      .readdirSync(dossier, { withFileTypes: true })
      .filter((e) => e.isDirectory() && !e.name.startsWith('.') && !e.name.startsWith('_'))
      .map((e) => {
        const place = placeDuJeu(panel, e.name);
        return { nom: e.name, place: place !== '' };
      })
      .sort((a, b) => a.nom.localeCompare(b.nom, 'fr'));
  } catch {
    return [];
  }
}

// Un nom de jeu venu de l'interface : un seul segment, dossier existant dans jeux/.
function jeuValide(panel, jeu) {
  return (
    typeof jeu === 'string' &&
    /^[^\\/:*?"<>|]+$/.test(jeu) &&
    jeu !== '.' &&
    jeu !== '..' &&
    estDossier(path.join(panel, 'jeux', jeu))
  );
}

function placeDuJeu(panel, jeu) {
  for (const ext of ['.rbxlx', '.rbxl']) {
    const p = path.join(panel, 'jeux', jeu, jeu + ext);
    if (estFichier(p)) return p;
  }
  return '';
}

// Interprète une ligne de `claude mcp list` (ex. « Roblox_Studio: cmd.exe /c … - ✔ Connected »).
function statutLigneMcp(ligne) {
  // Le statut suit le dernier « - » ; la commande avant peut contenir n'importe quoi.
  const i = ligne.lastIndexOf(' - ');
  const l = (i >= 0 ? ligne.slice(i + 3) : ligne).toLowerCase();
  if (l.includes('pending') || l.includes('⏸')) return { etat: 'attente', texte: 'à approuver (lance claude)' };
  if (l.includes('disabled') || l.includes('⊘')) return { etat: 'desactive', texte: 'désactivé' };
  if (l.includes('fail') || l.includes('✘') || l.includes('✗') || l.includes('×') || l.includes('error')) return { etat: 'echec', texte: 'échec de connexion' };
  if (l.includes('not configured')) return { etat: 'absent', texte: 'non configuré' };
  if (l.includes('auth')) return { etat: 'attente', texte: 'authentification requise' };
  if (l.includes('not connected')) return { etat: 'echec', texte: 'non connecté' };
  if (/\bconnected\b/.test(l) || l.includes('✔') || l.includes('✓')) return { etat: 'ok', texte: 'connecté' };
  return { etat: 'inconnu', texte: 'état inconnu' };
}

function analyserMcp(sortie) {
  // Retire les codes couleur ANSI éventuels.
  const propre = sortie.replace(/\x1b\[[0-9;?]*[A-Za-z]/g, '');
  const lignes = propre.split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
  const chercher = (motif) => {
    const ligne = lignes.find((l) => motif.test(l));
    return ligne ? statutLigneMcp(ligne) : { etat: 'absent', texte: 'non configuré' };
  };
  return {
    studio: chercher(/^(plugin:[^:]+:)?roblox[ _-]?studio\b[^:]*:/i),
    blender: chercher(/^(plugin:[^:]+:)?blender\b[^:]*:/i),
  };
}

let cheminClaude = '';
async function verifierMcp(panel) {
  cheminClaude = trouverExecutable('claude', [path.join(os.homedir(), '.local', 'bin')]);
  if (!cheminClaude) {
    const absent = { etat: 'indisponible', texte: 'Claude Code introuvable' };
    return { studio: absent, blender: absent, claude: false };
  }
  const r = await executer(cheminClaude, ['mcp', 'list'], { cwd: panel, timeout: 60000 });
  if (!r.ok && r.sortie.trim() === '') {
    const echec = { etat: 'inconnu', texte: `vérification impossible (${r.erreur})` };
    return { studio: echec, blender: echec, claude: true };
  }
  return Object.assign(analyserMcp(r.sortie), { claude: true });
}

async function processusActifs() {
  if (WIN) {
    const r = await executer('tasklist', ['/FO', 'CSV', '/NH'], { timeout: 10000 });
    if (!r.ok) return null;
    const noms = new Set();
    for (const ligne of r.sortie.split(/\r?\n/)) {
      const m = /^"([^"]+)"/.exec(ligne.trim());
      if (m) noms.add(m[1].toLowerCase());
    }
    return { studio: noms.has('robloxstudiobeta.exe'), blender: noms.has('blender.exe') };
  }
  const existe = async (nom) => (await executer('pgrep', ['-x', nom], { timeout: 5000 })).ok;
  const [studio, blender, blenderMac] = await Promise.all([existe('RobloxStudio'), existe('blender'), existe('Blender')]);
  return { studio, blender: blender || blenderMac };
}

async function versionOutil(nom, panel) {
  const chemin = trouverExecutable(nom, [path.join(os.homedir(), '.rokit', 'bin')]);
  if (!chemin) return { nom, ok: false, version: 'non installé' };
  const r = await executer(chemin, ['--version'], { cwd: panel || os.homedir(), timeout: 15000 });
  const m = /(\d+\.\d+\.\d+[\w.-]*)/.exec(r.sortie);
  if (r.ok && m) return { nom, ok: true, version: m[1] };
  return { nom, ok: false, version: r.erreur || 'erreur' };
}

let etat = {
  panel: '',
  jeux: [],
  mcp: { studio: { etat: 'inconnu', texte: 'pas encore vérifié' }, blender: { etat: 'inconnu', texte: 'pas encore vérifié' }, claude: null },
  processus: { studio: null, blender: null },
  outils: [],
  verificationMcp: false,
  maj: 0,
};
let dernierMcp = 0;
let dernieresVersions = 0;
let legerEnCours = null;
let mcpEnCours = null;
let dernierProcessus = null;

function envoyer(canal, donnees) {
  if (fenetre && !fenetre.isDestroyed()) fenetre.webContents.send(canal, donnees);
}

// Jeux, processus et (de temps en temps) versions des outils.
function rafraichirLeger(forcer) {
  if (legerEnCours) return legerEnCours;
  legerEnCours = (async () => {
    const panel = dossierPanel();
    etat.panel = panel;
    etat.jeux = panel ? listerJeux(panel) : [];
    const versions = forcer || etat.outils.length === 0 || Date.now() - dernieresVersions > INTERVALLE_VERSIONS;
    const [proc, outils] = await Promise.all([
      processusActifs().catch(() => null),
      versions
        ? Promise.all(['rokit', 'stylua', 'selene'].map((o) => versionOutil(o, panel).catch(() => ({ nom: o, ok: false, version: 'erreur' }))))
        : Promise.resolve(null),
    ]);
    if (proc) etat.processus = proc;
    if (outils) {
      etat.outils = outils;
      dernieresVersions = Date.now();
    }
    // Studio ou Blender ouvert/fermé depuis la dernière fois : le MCP a sûrement changé.
    const change = Boolean(proc && dernierProcessus && (proc.studio !== dernierProcessus.studio || proc.blender !== dernierProcessus.blender));
    if (proc) dernierProcessus = proc;
    etat.maj = Date.now();
    envoyer('etat', etat);
    return change;
  })().finally(() => {
    legerEnCours = null;
  });
  return legerEnCours;
}

function rafraichirMcp() {
  if (mcpEnCours) return mcpEnCours;
  const panel = dossierPanel();
  if (!panel) return Promise.resolve();
  mcpEnCours = (async () => {
    etat.verificationMcp = true;
    envoyer('etat', etat);
    etat.mcp = await verifierMcp(panel).catch((e) => ({
      studio: { etat: 'inconnu', texte: e.message },
      blender: { etat: 'inconnu', texte: e.message },
      claude: null,
    }));
    dernierMcp = Date.now();
    etat.verificationMcp = false;
    etat.maj = Date.now();
    envoyer('etat', etat);
  })().finally(() => {
    mcpEnCours = null;
  });
  return mcpEnCours;
}

// forcer : versions et MCP revérifiés tout de suite (bouton Actualiser).
async function rafraichir(forcer = false) {
  const change = await rafraichirLeger(forcer).catch(() => false);
  if (forcer || change || Date.now() - dernierMcp > INTERVALLE_MCP) {
    const mcp = rafraichirMcp().catch(() => {});
    if (forcer) await mcp;
  }
  return etat;
}

function demarrerSurveillance() {
  if (minuterieEtat) clearInterval(minuterieEtat);
  minuterieEtat = setInterval(() => {
    rafraichir(false).catch(() => {});
    verifierCarte(false); // filet de sécurité si fs.watch a manqué un événement
    verifierRoadmap(false); // idem, et marqueurs de tour devenus périmés
  }, INTERVALLE_ETAT);
}

// ---------- Terminal (node-pty) ----------

function commandeShell() {
  if (WIN) {
    const script = [
      '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8',
      'if (Get-Command claude -ErrorAction SilentlyContinue) { claude } ' +
        "else { Write-Host 'Claude Code est introuvable. Installe-le (voir docs/INSTALLATION.md), puis clique sur Redémarrer.' -ForegroundColor Yellow }",
    ].join('\n');
    return {
      fichier: powershellExe(),
      args: ['-NoLogo', '-NoExit', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encoderPowershell(script)],
    };
  }
  const sh = process.env.SHELL || '/bin/bash';
  return {
    fichier: sh,
    args: ['-lc', `if command -v claude >/dev/null 2>&1; then claude; else echo "Claude Code est introuvable : installe-le puis clique sur Redémarrer."; fi; exec '${sh.replace(/'/g, "'\\''")}' -l`],
  };
}

function vider() {
  minuterieSortie = null;
  if (tamponSortie) {
    envoyer('terminal:donnees', tamponSortie);
    tamponSortie = '';
  }
}

// arbre : tue aussi Claude Code et ses serveurs MCP tout de suite (fermeture de l'app).
function arreterTerminal(arbre = false) {
  const t = terminal;
  terminal = null;
  if (minuterieSortie) clearTimeout(minuterieSortie);
  minuterieSortie = null;
  tamponSortie = '';
  if (t) {
    if (arbre) tuerArbre(t.pid);
    try {
      t.kill();
    } catch {
      // déjà terminé
    }
  }
}

function demarrerTerminal() {
  arreterTerminal();
  envCache = null; // relit le PATH (Claude Code installé entre-temps)
  const panel = dossierPanel();
  if (!pty) {
    return { ok: false, message: `Le terminal intégré n'a pas pu se charger (node-pty) : ${erreurPty}` };
  }
  if (!panel) return { ok: false, message: 'Choisis d\'abord le dossier Roblox-Dev-Panel.' };
  const { fichier, args } = commandeShell();
  let t;
  try {
    t = pty.spawn(fichier, args, {
      name: 'xterm-256color',
      cols: Math.max(20, tailleTerminal.cols | 0),
      rows: Math.max(5, tailleTerminal.rows | 0),
      cwd: panel,
      env: environnement(),
    });
  } catch (e) {
    return { ok: false, message: `Impossible de lancer le terminal : ${e.message}` };
  }
  terminal = t;
  t.onData((d) => {
    if (terminal !== t) return;
    tamponSortie += d;
    if (!minuterieSortie) minuterieSortie = setTimeout(vider, 8);
  });
  t.onExit(({ exitCode }) => {
    if (terminal !== t) return;
    vider();
    terminal = null;
    envoyer('terminal:sortie', { code: exitCode });
  });
  return { ok: true, message: 'Terminal démarré.' };
}

// Écrit du texte pour Claude ; « envoyer » valide avec Entrée après un court délai
// (un bloc texte + Entrée d'un coup peut être vu comme un collage).
function ecrireVersClaude(texte, valider) {
  if (!terminal) return { ok: false, message: 'Le terminal n\'est pas démarré : clique sur Redémarrer.' };
  if (typeof texte !== 'string' || texte.length === 0) return { ok: false, message: 'Texte vide.' };
  // Une seule ligne, sans caractère de contrôle (Échap, Ctrl+C…) qui piloterait le terminal.
  const propre = texte.replace(/[\x00-\x1f\x7f]+/g, ' ');
  const t = terminal;
  try {
    t.write(propre);
    if (valider) {
      setTimeout(() => {
        try {
          if (terminal === t) t.write('\r');
        } catch {
          // terminal fermé entre-temps
        }
      }, 150);
    }
  } catch (e) {
    return { ok: false, message: `Écriture impossible : ${e.message}` };
  }
  return { ok: true, message: valider ? 'Demande envoyée à Claude.' : 'Demande préremplie : complète-la dans le terminal.' };
}

// ---------- Actions ----------

function studioLePlusRecent() {
  const racines = [];
  if (process.env.LOCALAPPDATA) racines.push(path.join(process.env.LOCALAPPDATA, 'Roblox', 'Versions'));
  if (process.env['ProgramFiles(x86)']) racines.push(path.join(process.env['ProgramFiles(x86)'], 'Roblox', 'Versions'));
  let meilleur = '';
  let date = 0;
  for (const r of racines) {
    let entrees = [];
    try {
      entrees = fs.readdirSync(r, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const e of entrees) {
      if (!e.isDirectory()) continue;
      const exe = path.join(r, e.name, 'RobloxStudioBeta.exe');
      try {
        const s = fs.statSync(exe);
        if (s.mtimeMs > date) {
          date = s.mtimeMs;
          meilleur = exe;
        }
      } catch {
        // pas de Studio dans ce dossier
      }
    }
  }
  return meilleur;
}

async function ouvrirStudio(jeu) {
  const panel = dossierPanel();
  const jeuOk = Boolean(panel) && jeuValide(panel, jeu);
  const place = jeuOk ? placeDuJeu(panel, jeu) : '';
  let echecPlace = '';
  if (place) {
    const err = await shell.openPath(place);
    if (err === '') return { ok: true, message: `Studio s'ouvre sur ${path.basename(place)}.` };
    echecPlace = err;
  }
  if (!WIN) {
    const err = MAC ? await shell.openPath('/Applications/RobloxStudio.app') : 'Roblox Studio n\'existe que sous Windows et macOS.';
    return err === '' ? { ok: true, message: 'Studio s\'ouvre.' } : { ok: false, message: `Studio introuvable : ${err}` };
  }
  const exe = studioLePlusRecent();
  if (!exe) {
    return { ok: false, message: 'Roblox Studio est introuvable (%LOCALAPPDATA%\\Roblox\\Versions). Installe-le depuis create.roblox.com.' };
  }
  try {
    const p = spawn(exe, [], { detached: true, stdio: 'ignore', windowsHide: false });
    p.on('error', () => {});
    p.unref();
  } catch (e) {
    return { ok: false, message: `Lancement de Studio impossible : ${e.message}` };
  }
  let suite = '';
  if (echecPlace) suite = ` (la place n'a pas pu s'ouvrir directement : ${echecPlace} ; dans Studio, File > Open from File > jeux\\${jeu}\\${path.basename(place)})`;
  else if (jeuOk && !place) suite = ` (pas encore de ${jeu}.rbxlx : fais File > Save to File dans jeux\\${jeu}\\)`;
  return { ok: true, message: `Studio se lance${suite}.` };
}

async function ouvrirBlender() {
  try {
    await shell.openExternal(STEAM_BLENDER);
    return { ok: true, message: 'Blender se lance via Steam.' };
  } catch (e) {
    return { ok: false, message: `Steam n'a pas pu lancer Blender : ${e.message}` };
  }
}

async function ouvrirDossier(jeu) {
  const panel = dossierPanel();
  if (!panel) return { ok: false, message: 'Aucun dossier panel configuré.' };
  let cible = panel;
  if (typeof jeu === 'string' && jeu !== '') {
    if (!jeuValide(panel, jeu)) return { ok: false, message: `Le dossier du jeu ${jeu} n'existe pas.` };
    cible = path.join(panel, 'jeux', jeu);
  }
  const err = await shell.openPath(cible);
  return err === '' ? { ok: true, message: 'Dossier ouvert.' } : { ok: false, message: `Ouverture impossible : ${err}` };
}

// Panel à gauche, fenêtre principale de Studio à droite (Windows).
async function arrangerFenetres() {
  if (!WIN) return { ok: false, message: 'Disponible seulement sous Windows.' };
  if (!fenetre) return { ok: false, message: 'Fenêtre absente.' };
  const zone = screen.getPrimaryDisplay().workArea;
  const moitie = Math.floor(zone.width / 2);
  const droite = { x: zone.x + moitie, y: zone.y, width: zone.width - moitie, height: zone.height };
  const px = screen.dipToScreenRect(null, droite);
  const script = `
$ErrorActionPreference = 'Stop'
Add-Type -Namespace RDP -Name Fen -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
'@
[RDP.Fen]::SetProcessDPIAware() | Out-Null
$p = Get-Process -Name RobloxStudioBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
if (-not $p) { Write-Output 'ABSENT'; exit 0 }
[RDP.Fen]::ShowWindow($p.MainWindowHandle, 9) | Out-Null
[RDP.Fen]::SetWindowPos($p.MainWindowHandle, [IntPtr]::Zero, ${px.x}, ${px.y}, ${px.width}, ${px.height}, 0x0044) | Out-Null
Write-Output 'OK'
`;
  const r = await executer(powershellExe(), ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encoderPowershell(script)], {
    timeout: 20000,
  });
  if (fenetre.isMaximized()) fenetre.unmaximize();
  fenetre.setBounds({ x: zone.x, y: zone.y, width: moitie, height: zone.height });
  if (r.sortie.includes('ABSENT')) return { ok: true, message: 'Panel placé à gauche. Studio n\'est pas ouvert.' };
  if (!r.ok || !r.sortie.includes('OK')) return { ok: false, message: `Studio n'a pas pu être déplacé (${r.erreur || 'erreur PowerShell'}).` };
  return { ok: true, message: 'Panel à gauche, Studio à droite.' };
}

async function choisirDossier() {
  const sugg = suggestionsDossier();
  const res = await dialog.showOpenDialog(fenetre, {
    title: 'Choisis le dossier Roblox-Dev-Panel',
    defaultPath: sugg.trouves[0] || (estDossier(sugg.defaut) ? sugg.defaut : app.getPath('documents')),
    properties: ['openDirectory'],
    buttonLabel: 'Utiliser ce dossier',
  });
  if (res.canceled || !res.filePaths || res.filePaths.length === 0) return { ok: false, message: 'Aucun dossier choisi.', annule: true };
  return utiliserDossier(res.filePaths[0]);
}

function utiliserDossier(p) {
  const err = verifierDossierPanel(p);
  if (err) return { ok: false, message: err };
  ecrireConfig({ dossier: p });
  envCache = null;
  dernierMcp = 0;
  // L'interface relance le terminal (après avoir vidé l'affichage, à la bonne taille).
  arreterTerminal();
  rafraichir(true).catch(() => {});
  choisirJeuCarte(jeuCarte);
  verifierCarte(true);
  choisirJeuRoadmap(jeuRoadmap);
  verifierRoadmap(true);
  return { ok: true, message: `Dossier : ${p}`, dossier: p };
}

// ---------- Import d'un jeu existant (/importer-jeu) ----------

const NOM_JEU = /^[A-Za-z][A-Za-z0-9_]{0,49}$/; // règle de /nouveau-jeu
const NOM_RESERVE = /^(con|prn|aux|nul|com[1-9]|lpt[1-9])$/i; // noms de périphériques Windows
const ID_ROBLOX = /^[1-9][0-9]{0,19}$/; // Place ID, Universe ID (gardés en texte : trop grands pour un double)
const EXTS_PLACE = ['.rbxl', '.rbxlx'];
const DOSSIERS_IMPORT = ['ServerScriptService', 'ReplicatedStorage', 'StarterPlayerScripts', 'StarterCharacterScripts', 'assets'];
// Ligne lue par le skill : dossier préparé par le panel, pas un jeu existant.
const MARQUE_IMPORT = 'Import : en cours';

let placeChoisie = ''; // seul fichier accepté à l'import : le dernier choisi par le dialogue

function nomJeuValide(nom) {
  return typeof nom === 'string' && NOM_JEU.test(nom) && !NOM_RESERVE.test(nom);
}

// Existe déjà, casse ignorée (Windows ne distingue pas Jeu et jeu).
function jeuExiste(panel, nom) {
  const dossier = path.join(panel, 'jeux');
  if (fs.existsSync(path.join(dossier, nom))) return true;
  try {
    return fs.readdirSync(dossier).some((n) => n.toLowerCase() === nom.toLowerCase());
  } catch {
    return false;
  }
}

// « Mon jeu (v2).rbxl » → « MonJeuV2 », sans doublon dans jeux/ si panel est donné.
function nomDepuisFichier(fichier, panel) {
  const base = path.basename(fichier, path.extname(fichier)).normalize('NFD').replace(/[̀-ͯ]/g, '');
  let nom = base
    .split(/[^A-Za-z0-9]+/)
    .filter(Boolean)
    .map((m) => m.charAt(0).toUpperCase() + m.slice(1))
    .join('');
  if (!/^[A-Za-z]/.test(nom)) nom = `Jeu${nom}`;
  nom = nom.slice(0, 50);
  if (NOM_RESERVE.test(nom)) nom = `${nom}Jeu`;
  if (!panel) return nom;
  let candidat = nom;
  for (let i = 2; i < 100 && jeuExiste(panel, candidat); i++) candidat = nom.slice(0, 50 - String(i).length) + i;
  return candidat;
}

async function choisirPlace() {
  const res = await dialog.showOpenDialog(fenetre, {
    title: 'Choisis la place Roblox à importer',
    defaultPath: app.getPath('documents'),
    properties: ['openFile'],
    filters: [{ name: 'Places Roblox (.rbxl, .rbxlx)', extensions: ['rbxl', 'rbxlx'] }],
    buttonLabel: 'Importer cette place',
  });
  if (res.canceled || !res.filePaths || res.filePaths.length === 0) return { ok: false, message: 'Aucun fichier choisi.', annule: true };
  const chemin = res.filePaths[0];
  if (!EXTS_PLACE.includes(path.extname(chemin).toLowerCase()) || !estFichier(chemin)) {
    return { ok: false, message: 'Choisis un fichier de place .rbxl ou .rbxlx.' };
  }
  placeChoisie = chemin;
  return { ok: true, message: '', chemin, fichier: path.basename(chemin), nom: nomDepuisFichier(chemin, dossierPanel()) };
}

// Lance Studio détaché avec des arguments de sa ligne de commande (doc studio/cli.md) : '' si lancé, sinon la raison.
function lancerStudioAvec(args) {
  let exe = '';
  if (WIN) exe = studioLePlusRecent();
  else if (MAC && estFichier('/Applications/RobloxStudio.app/Contents/MacOS/RobloxStudio')) exe = '/Applications/RobloxStudio.app/Contents/MacOS/RobloxStudio';
  if (!exe) return WIN ? 'Roblox Studio introuvable dans %LOCALAPPDATA%\\Roblox\\Versions' : 'Roblox Studio introuvable';
  try {
    const p = spawn(exe, args, { detached: true, stdio: 'ignore', windowsHide: false });
    p.on('error', () => {});
    p.unref();
  } catch (e) {
    return e.message;
  }
  return '';
}

function notesImport(nom, origine) {
  const jour = new Date().toISOString().slice(0, 10);
  return `# ${nom}\n\n${MARQUE_IMPORT} : dossier créé par Roblox Dev Panel le ${jour}. Claude remplace ce fichier à la fin de /importer-jeu.\n\n- ${origine}\n`;
}

// Tout vient de l'interface : chaque champ est revalidé ici.
async function importerJeu(demande) {
  const panel = dossierPanel();
  if (!panel) return { ok: false, message: 'Choisis d\'abord le dossier Roblox-Dev-Panel.' };
  const d = demande && typeof demande === 'object' ? demande : {};
  const source = d.source === 'fichier' || d.source === 'publie' ? d.source : '';
  const nom = typeof d.nom === 'string' ? d.nom.trim() : '';
  if (!source) return { ok: false, message: 'Source d\'import inconnue.' };
  if (!nomJeuValide(nom)) {
    return { ok: false, message: 'Nom invalide : une lettre d\'abord, puis lettres sans accent, chiffres ou _ (50 max), pas CON, NUL, COM1… Ex. MonObby' };
  }
  if (jeuExiste(panel, nom)) return { ok: false, message: `Le jeu ${nom} existe déjà dans jeux/ : rien n'a été modifié. Choisis un autre nom.` };

  let chemin = '';
  let ext = '';
  let placeId = '';
  let universeId = '';
  if (source === 'fichier') {
    chemin = typeof d.chemin === 'string' ? d.chemin : '';
    if (!chemin || chemin !== placeChoisie) return { ok: false, message: 'Choisis le fichier de place avec le bouton « Choisir… ».' };
    ext = path.extname(chemin).toLowerCase();
    if (!EXTS_PLACE.includes(ext) || !estFichier(chemin)) return { ok: false, message: 'Le fichier de place n\'existe plus ou n\'est pas un .rbxl / .rbxlx.' };
  } else {
    placeId = typeof d.placeId === 'string' ? d.placeId.trim() : '';
    universeId = typeof d.universeId === 'string' ? d.universeId.trim() : '';
    if (!ID_ROBLOX.test(placeId) || !ID_ROBLOX.test(universeId)) {
      return { ok: false, message: 'Place ID et Universe ID : des nombres entiers (ex. 74265016723074 et 7127583708).' };
    }
  }

  const jeux = path.join(panel, 'jeux');
  const racine = path.join(jeux, nom);
  try {
    fs.mkdirSync(jeux, { recursive: true });
    fs.mkdirSync(racine); // sans recursive : échoue si le dossier est apparu entre-temps
  } catch (e) {
    return { ok: false, message: e.code === 'EEXIST' ? `Le jeu ${nom} existe déjà dans jeux/ : rien n'a été modifié.` : `Création de jeux/${nom} impossible : ${e.message}` };
  }
  const destination = source === 'fichier' ? path.join(racine, nom + ext) : '';
  const origine =
    source === 'fichier'
      ? `Source : fichier de place « ${path.basename(chemin)} », copié en ${nom}${ext}.`
      : `Source : jeu publié, placeId ${placeId}, universeId ${universeId}.`;
  try {
    for (const s of DOSSIERS_IMPORT) {
      fs.mkdirSync(path.join(racine, s));
      fs.writeFileSync(path.join(racine, s, '.gitkeep'), '', { flag: 'wx' });
    }
    if (destination) await fs.promises.copyFile(chemin, destination, fs.constants.COPYFILE_EXCL);
    fs.writeFileSync(path.join(racine, 'NOTES.md'), notesImport(nom, origine), { encoding: 'utf8', flag: 'wx' });
  } catch (e) {
    // Dossier créé par cet appel (mkdir non récursif) : on le retire pour pouvoir recommencer.
    let retire = true;
    try {
      fs.rmSync(racine, { recursive: true, force: true });
    } catch {
      retire = false;
    }
    return { ok: false, message: `Import interrompu (${e.message}) : ${retire ? `jeux/${nom} retiré` : `supprime jeux/${nom} à la main`}, puis réessaie.` };
  }

  // Studio : la copie (jamais l'original), ou la place publiée.
  let studioOk = true;
  let avertissement = '';
  if (destination) {
    const err = lancerStudioAvec(['--task', 'EditFile', '--localPlaceFile', destination]);
    if (err) {
      const err2 = await shell.openPath(destination);
      if (err2) {
        studioOk = false;
        avertissement = `Studio n'a pas pu s'ouvrir (${err} ; ${err2}) : dans Studio, File > Open from File > jeux\\${nom}\\${nom}${ext}.`;
      }
    }
  } else {
    const err = lancerStudioAvec(['--task', 'EditPlace', '--placeId', placeId, '--universeId', universeId]);
    if (err) {
      studioOk = false;
      avertissement = `Studio n'a pas pu s'ouvrir (${err}) : ouvre le jeu depuis la page d'accueil de Studio.`;
    }
  }

  const ouverture = studioOk ? (destination ? 'Studio ouvre la copie' : 'Studio ouvre la place publiée (EditPlace)') : 'Studio ne s\'est pas ouvert';
  const fichierCourt = path.basename(chemin).slice(0, 120);
  const contexte =
    source === 'fichier'
      ? `Source : fichier de place « ${fichierCourt} », copié par le panel dans jeux/${nom}/${nom}${ext} ; ${ouverture}.`
      : `Source : jeu publié, placeId ${placeId}, universeId ${universeId} ; dossier jeux/${nom}/ créé par le panel ; ${ouverture}.`;
  const envoi = ecrireVersClaude(`/importer-jeu ${nom} ${contexte}`, true);
  if (!envoi.ok) avertissement = `${avertissement ? `${avertissement} ` : ''}Terminal arrêté : tape /importer-jeu ${nom} dans Claude.`.trim();

  etat.jeux = listerJeux(panel);
  envoyer('etat', etat);
  return {
    ok: true,
    message: `${nom} importé dans jeux/${nom}/ : Claude lance l'audit.`,
    avertissement,
    nom,
    jeux: etat.jeux,
    claude: envoi.ok,
    studio: studioOk,
  };
}

// ---------- Carte du code (Graphify) ----------
// carte://jeu/<Jeu>/… → jeux/<Jeu>/graphify-out/ (jeu choisi), carte://panel/… → graphify-out/ du panel,
// carte://lib/… → bibliothèques de node_modules (graph.html les chargerait sinon depuis un CDN).

const FICHIERS_CARTE = ['graph.html', 'graph_report.md', 'graph.json'];
const TYPES_CARTE = {
  '.html': 'text/html; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.md': 'text/plain; charset=utf-8',
  '.txt': 'text/plain; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
};
const LIBS_CARTE = {
  'vis-network/standalone/umd/vis-network.min.js': ['vis-network', 'standalone', 'umd', 'vis-network.min.js'],
};
const URL_VIS_LOCAL = 'carte://lib/vis-network/standalone/umd/vis-network.min.js';
// La balise <script> de vis-network écrite par graphify.export.to_html (unpkg, version épinglée).
const CDN_VIS = /<script\b[^>]*?\bsrc\s*=\s*["']https?:\/\/(?:unpkg\.com|cdn\.jsdelivr\.net\/npm)\/vis-network@[^/"']+\/[^"']*vis-network(?:\.min)?\.js["'][^>]*>/gi;
// graph.html : scripts et styles en ligne + vis-network local ; rien vers Internet.
const CSP_CARTE =
  "default-src 'none'; script-src 'unsafe-inline' carte:; style-src 'unsafe-inline'; img-src data: blob:; font-src data:; " +
  "connect-src 'none'; frame-src 'none'; worker-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'";
const CSP_FICHIER = "default-src 'none'; style-src 'unsafe-inline'; img-src data:; sandbox";
const TAILLE_MAX_CARTE = 64 * 1024 * 1024;
const TAILLE_MAX_RAPPORT = 2 * 1024 * 1024;
const DELAI_CARTE = 800; // regroupe les écritures successives de Graphify

let jeuCarte = '';
let surveillantsCarte = [];
let cleCarte = '';
let minuterieCarte = null;
let signatureCarte = '';

// Un segment de chemin d'URL : ni vide, ni caché, ni séparateur, ni caractère ou nom de périphérique interdit sous Windows.
function segmentSur(s) {
  return (
    typeof s === 'string' &&
    s !== '' &&
    !s.startsWith('.') &&
    !/[\\/:*?"<>|\x00-\x1f]/.test(s) &&
    !/^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$/i.test(s)
  );
}

// cible est strictement dans base (après normalisation).
function contient(base, cible) {
  const rel = path.relative(base, cible);
  return rel !== '' && !rel.startsWith('..') && !path.isAbsolute(rel);
}

// URL carte:// → { chemin, lib } d'un fichier autorisé, ou null.
function fichierCarte(url) {
  let u;
  try {
    u = new URL(url);
  } catch {
    return null;
  }
  if (u.protocol !== `${SCHEMA_CARTE}:` || u.username || u.password || u.port) return null;
  let segs;
  try {
    segs = u.pathname.split('/').filter(Boolean).map(decodeURIComponent);
  } catch {
    return null;
  }
  const hote = u.hostname.toLowerCase();
  if (hote === 'lib') {
    const cle = segs.join('/');
    if (!Object.prototype.hasOwnProperty.call(LIBS_CARTE, cle)) return null;
    const chemin = path.join(__dirname, 'node_modules', ...LIBS_CARTE[cle]);
    return estFichier(chemin) ? { chemin, lib: true } : null;
  }
  const panel = dossierPanel();
  if (!panel) return null;
  let base;
  if (hote === 'panel') {
    base = path.join(panel, 'graphify-out');
  } else if (hote === 'jeu') {
    const jeu = segs.shift();
    if (!jeu || jeu !== jeuCarte || !segmentSur(jeu) || !jeuValide(panel, jeu)) return null;
    base = path.join(panel, 'jeux', jeu, 'graphify-out');
  } else {
    return null;
  }
  if (segs.length === 0 || !segs.every(segmentSur)) return null;
  const ext = path.extname(segs[segs.length - 1]).toLowerCase();
  if (!Object.prototype.hasOwnProperty.call(TYPES_CARTE, ext)) return null;
  const cible = path.resolve(base, ...segs);
  if (!contient(base, cible)) return null;
  // Liens symboliques et jonctions : le chemin réel doit rester dans le dossier.
  try {
    const reel = fs.realpathSync(cible);
    if (!contient(fs.realpathSync(base), reel) || !estFichier(reel)) return null;
    return { chemin: reel, lib: false };
  } catch {
    return null;
  }
}

// vis-network servi par l'app au lieu d'unpkg, et CSP aussi en <meta> (doublée par l'en-tête).
function adapterGraphe(html) {
  return html
    .replace(CDN_VIS, `<script src="${URL_VIS_LOCAL}">`)
    .replace(/<head(\s[^>]*)?>/i, (m) => `${m}\n<meta http-equiv="Content-Security-Policy" content="${CSP_CARTE}">`);
}

async function reponseCarte(url, methode = 'GET') {
  const base = { 'X-Content-Type-Options': 'nosniff', 'Cache-Control': 'no-store' };
  const refus = (status, texte) => new Response(texte, { status, headers: Object.assign({ 'Content-Type': 'text/plain; charset=utf-8' }, base) });
  if (methode !== 'GET' && methode !== 'HEAD') return refus(405, 'Méthode refusée.');
  const f = fichierCarte(url);
  if (!f) return refus(404, 'Introuvable.');
  let corps;
  try {
    const s = await fs.promises.stat(f.chemin);
    if (!s.isFile() || s.size > TAILLE_MAX_CARTE) return refus(404, 'Introuvable.');
    corps = await fs.promises.readFile(f.chemin);
  } catch {
    return refus(404, 'Introuvable.');
  }
  const entetes = Object.assign({}, base);
  if (f.lib) {
    entetes['Content-Type'] = 'text/javascript; charset=utf-8';
  } else {
    const ext = path.extname(f.chemin).toLowerCase();
    entetes['Content-Type'] = TYPES_CARTE[ext];
    entetes['Content-Security-Policy'] = ext === '.html' ? CSP_CARTE : CSP_FICHIER;
    if (ext === '.html') corps = Buffer.from(adapterGraphe(corps.toString('utf8')), 'utf8');
  }
  return new Response(methode === 'HEAD' ? null : corps, { status: 200, headers: entetes });
}

function dateFichier(p) {
  try {
    const s = fs.statSync(p);
    return s.isFile() ? s.mtimeMs : 0;
  } catch {
    return 0;
  }
}

// Carte affichée : celle du jeu choisi, sinon celle du panel.
function etatCarte() {
  const panel = dossierPanel();
  const r = { ok: true, panel: Boolean(panel), jeu: jeuCarte, source: '', base: '', url: '', html: false, rapport: false, json: false, maj: 0, signature: '' };
  if (!panel) return r;
  const candidats = [];
  if (jeuCarte) candidats.push({ source: 'jeu', dossier: path.join(panel, 'jeux', jeuCarte, 'graphify-out'), base: `${SCHEMA_CARTE}://jeu/${encodeURIComponent(jeuCarte)}/` });
  candidats.push({ source: 'panel', dossier: path.join(panel, 'graphify-out'), base: `${SCHEMA_CARTE}://panel/` });
  for (const c of candidats) {
    const html = dateFichier(path.join(c.dossier, 'graph.html'));
    const rapport = dateFichier(path.join(c.dossier, 'GRAPH_REPORT.md'));
    const json = dateFichier(path.join(c.dossier, 'graph.json'));
    if (!html && !rapport && !json) continue;
    Object.assign(r, {
      source: c.source,
      base: c.base,
      url: html ? `${c.base}graph.html` : '',
      html: Boolean(html),
      rapport: Boolean(rapport),
      json: Boolean(json),
      maj: Math.max(html, rapport, json),
      signature: `${c.source}|${html}|${rapport}|${json}`,
    });
    break;
  }
  return r;
}

function fermerSurveillanceCarte() {
  for (const w of surveillantsCarte) {
    try {
      w.close();
    } catch {
      // déjà fermé
    }
  }
  surveillantsCarte = [];
  cleCarte = '';
}

// Surveille graphify-out/ (jeu et panel) et leurs parents, pour voir le dossier apparaître ou être déplacé.
function armerCarte() {
  const panel = dossierPanel();
  const cibles = [];
  if (panel) {
    cibles.push({ dossier: panel, noms: ['graphify-out'] });
    cibles.push({ dossier: path.join(panel, 'graphify-out'), noms: FICHIERS_CARTE });
    if (jeuCarte) {
      const dj = path.join(panel, 'jeux', jeuCarte);
      cibles.push({ dossier: dj, noms: ['graphify-out'] });
      cibles.push({ dossier: path.join(dj, 'graphify-out'), noms: FICHIERS_CARTE });
    }
  }
  const presentes = cibles.filter((c) => estDossier(c.dossier));
  const cle = presentes.map((c) => c.dossier).join('|');
  if (cle === cleCarte && surveillantsCarte.length === presentes.length) return;
  fermerSurveillanceCarte();
  cleCarte = cle;
  for (const c of presentes) {
    try {
      const w = fs.watch(c.dossier, { persistent: false }, (_type, nom) => {
        if (!nom || c.noms.includes(String(nom).toLowerCase())) planifierCarte();
      });
      w.on('error', () => {
        // Dossier supprimé ou déplacé (EPERM sous Windows) : on réarme.
        cleCarte = '';
        planifierCarte();
      });
      surveillantsCarte.push(w);
    } catch {
      // dossier disparu entre-temps : réessayé au prochain passage
    }
  }
}

function planifierCarte() {
  if (minuterieCarte) clearTimeout(minuterieCarte);
  minuterieCarte = setTimeout(() => {
    minuterieCarte = null;
    verifierCarte(false);
  }, DELAI_CARTE);
}

// Réarme la surveillance et prévient l'interface si la carte a changé.
function verifierCarte(forcerEnvoi) {
  armerCarte();
  const e = etatCarte();
  if (forcerEnvoi || e.signature !== signatureCarte) {
    signatureCarte = e.signature;
    envoyer('carte:maj', e);
  }
  return e;
}

function choisirJeuCarte(jeu) {
  const panel = dossierPanel();
  jeuCarte = panel && segmentSur(jeu) && jeuValide(panel, jeu) ? jeu : '';
  armerCarte();
  const e = etatCarte();
  signatureCarte = e.signature;
  return e;
}

async function lireRapportCarte() {
  const e = etatCarte();
  const f = e.rapport ? fichierCarte(`${e.base}GRAPH_REPORT.md`) : null;
  if (!f) return { ok: false, message: 'Pas encore de GRAPH_REPORT.md : clique sur Générer.' };
  const brut = await fs.promises.readFile(f.chemin);
  const tronque = brut.length > TAILLE_MAX_RAPPORT;
  const texte = brut.subarray(0, TAILLE_MAX_RAPPORT).toString('utf8');
  return { ok: true, message: '', source: e.source, texte: tronque ? `${texte}\n\n… (rapport tronqué)` : texte };
}

async function ouvrirCarteNavigateur() {
  const e = etatCarte();
  const f = e.html ? fichierCarte(`${e.base}graph.html`) : null;
  if (!f) return { ok: false, message: 'Pas encore de graph.html : clique sur Générer.' };
  const err = await shell.openPath(f.chemin);
  return err === ''
    ? { ok: true, message: 'Carte ouverte dans le navigateur (vis-network y vient d\'Internet).' }
    : { ok: false, message: `Ouverture impossible : ${err}` };
}

// ---------- Roadmap ----------
// jeux/<Jeu>/ROADMAP.json (versionné avec le jeu) ; .claude/roadmap-actif.json (étape active du panel) et
// .claude/roadmap-tours/<session>.json (tour de Claude en cours), écrits par scripts/roadmap.py et ses hooks.
// Tout le calcul (pourcentage, totaux, calibration) est fait ici : l'interface ne fait qu'afficher.

const FICHIER_ROADMAP = 'ROADMAP.json';
const STATUTS_ROADMAP = ['a_faire', 'en_cours', 'terminee', 'bloquee'];
const ID_ETAPE = /^e\d{2,3}$/;
// 16 Mo : une session « tour » au format complet (tokens, détail, outils) pèse ~400 octets écrite par la CLI ;
// la limite laisse de la marge (~40 000 sessions) pour un gros jeu, que la CLI lit sans limite.
const TAILLE_MAX_ROADMAP = 16 * 1024 * 1024;
// Marqueur de tour périmé (session coupée), comme scripts/roadmap.py : plus de 6 h de TRAVAIL (attentes de
// l'utilisateur retirées) ou plus de 48 h écoulées depuis son début.
const TOUR_MAX_MS = 6 * 3600 * 1000;
const MARQUEUR_MAX_MS = 48 * 3600 * 1000;
const DELAI_ROADMAP = 500;

let jeuRoadmap = '';
let surveillantsRoadmap = [];
let cleRoadmap = '';
let minuterieRoadmap = null;
let signatureRoadmap = '';

// { absent } | { ok, donnees } | { ok: false, erreur } ; BOM toléré.
function lireJson(p, tailleMax) {
  let s;
  try {
    s = fs.statSync(p);
  } catch (e) {
    if (e.code === 'ENOENT' || e.code === 'ENOTDIR') return { ok: false, absent: true, erreur: '' };
    return { ok: false, absent: false, erreur: e.message };
  }
  if (!s.isFile()) return { ok: false, absent: false, erreur: 'ce n\'est pas un fichier' };
  if (s.size > tailleMax) return { ok: false, absent: false, erreur: `fichier trop gros (${Math.round(s.size / 1024)} Ko)` };
  try {
    const texte = fs.readFileSync(p, 'utf8').replace(/^\uFEFF/, '');
    return { ok: true, absent: false, donnees: JSON.parse(texte), mtime: s.mtimeMs };
  } catch (e) {
    return { ok: false, absent: false, erreur: e instanceof SyntaxError ? `JSON invalide (${e.message})` : e.message };
  }
}

const texteRm = (v, max = 4000) => (typeof v === 'string' ? v.slice(0, max) : '');
const nombreRm = (v) => (typeof v === 'number' && Number.isFinite(v) ? v : null);
const textesRm = (v, max = 100) => (Array.isArray(v) ? v.filter((x) => typeof x === 'string').slice(0, max).map((x) => x.slice(0, 600)) : []);
function dateRm(v) {
  if (typeof v !== 'string') return null;
  const t = Date.parse(v);
  return Number.isFinite(t) ? t : null;
}

// Réel mesuré d'une étape terminée : reel_s non nul et > 0 (null = fini avant le suivi du temps).
function etapeMesuree(e) {
  return e.statut === 'terminee' && e.reelS !== null && e.reelS > 0;
}

// ---- Sessions de travail (etape.sessions) : temps, tokens, outils, workflows ----
// source : tour (hooks de Claude Code), workflow ou agent (tâche Agent en arrière-plan, ajoutée par
// `roadmap.py ajouter-temps`). tokens = entrée + cache écrit + sortie (≈ le chiffre de Claude Code) ; le cache
// lu n'est qu'un détail (tokens_detail, tours seulement). Champ absent = non mesuré, jamais compté comme 0.
const SOURCES_WORKFLOW = ['workflow', 'agent'];
const SESSIONS_MAX = 50000; // par étape, garde-fou ; au-delà, ignorées (inatteignable sous TAILLE_MAX_ROADMAP au format de la CLI)
const WORKFLOWS_AFFICHES = 60; // les plus récents, dans le détail d'une étape
const ENTIER_MAX = 1e12; // garde-fou des compteurs (tokens, outils, agents), comme la CLI
const entierRm = (v) => (typeof v === 'number' && Number.isInteger(v) && v >= 0 && v <= ENTIER_MAX ? v : null);

function detailTokensRm(v) {
  if (!v || typeof v !== 'object' || Array.isArray(v)) return null;
  const d = { entree: entierRm(v.entree), cacheEcrit: entierRm(v.cache_ecrit), cacheLu: entierRm(v.cache_lu), sortie: entierRm(v.sortie) };
  return Object.values(d).every((x) => x !== null) ? d : null;
}

// Session brute → session typée, ou null si ce n'est pas un objet. Mêmes règles que la CLI : durée = duree_s si
// c'est un nombre > 0, sinon 0 ; source tour, workflow ou agent ; une source inconnue (fichier invalide) ne compte
// ni dans les tours ni dans les workflows, mais ses tokens comptent (ou son absence de tokens rend le total partiel).
function normaliserSession(s) {
  if (!s || typeof s !== 'object' || Array.isArray(s)) return null;
  const d = nombreRm(s.duree_s);
  const duree = d !== null && d > 0 ? d : 0;
  const source = SOURCES_WORKFLOW.includes(s.source) || s.source === 'tour' ? s.source : 'autre';
  const attente = nombreRm(s.attente_s);
  return {
    source,
    debut: dateRm(s.debut),
    fin: dateRm(s.fin),
    dureeS: duree,
    attenteS: attente !== null && attente > 0 ? attente : 0,
    tokens: entierRm(s.tokens),
    detail: source === 'tour' ? detailTokensRm(s.tokens_detail) : null,
    outils: entierRm(s.outils),
    agents: entierRm(s.agents),
    nom: texteRm(s.nom, 120),
    ref: texteRm(s.ref, 80),
  };
}

// Mesure d'une étape à partir de ses sessions : totaux tours / workflows, tokens connus, sessions sans tokens,
// base du débit de tokens (sessions avec tokens et durée > 0), résumé des tours, liste des workflows et agents.
function mesureSessions(brutes) {
  const m = {
    nbTours: 0,
    nbWorkflows: 0,
    reelToursS: 0,
    reelWorkflowsS: 0,
    tokens: 0,
    tokensMesures: 0, // sessions avec tokens
    sansTokens: 0, // sessions sans tokens
    baseTokens: 0, // débit : tokens des sessions avec tokens et durée > 0…
    baseS: 0, // …et leur durée
    tours: { n: 0, dureeS: 0, attenteS: 0, tokens: 0, sansTokens: 0, detail: { entree: 0, cacheEcrit: 0, cacheLu: 0, sortie: 0 }, avecDetail: 0, outils: 0, avecOutils: 0, agents: 0 },
    workflows: [],
    workflowsMasques: 0,
  };
  const liste = Array.isArray(brutes) ? brutes.slice(0, SESSIONS_MAX) : [];
  for (const brute of liste) {
    const s = normaliserSession(brute);
    if (!s) continue;
    if (s.tokens === null) m.sansTokens += 1;
    else {
      m.tokens += s.tokens;
      m.tokensMesures += 1;
      if (s.dureeS > 0) {
        m.baseTokens += s.tokens;
        m.baseS += s.dureeS;
      }
    }
    if (s.source === 'tour') {
      m.nbTours += 1;
      m.reelToursS += s.dureeS;
      const t = m.tours;
      t.n += 1;
      t.dureeS += s.dureeS;
      t.attenteS += s.attenteS;
      if (s.tokens === null) t.sansTokens += 1;
      else t.tokens += s.tokens;
      if (s.detail) {
        t.avecDetail += 1;
        for (const k of Object.keys(t.detail)) t.detail[k] += s.detail[k];
      }
      if (s.outils !== null) {
        t.outils += s.outils;
        t.avecOutils += 1;
      }
      if (s.agents !== null) t.agents += s.agents;
    } else if (s.source !== 'autre') {
      m.nbWorkflows += 1;
      m.reelWorkflowsS += s.dureeS;
      m.workflows.push({ source: s.source, nom: s.nom, ref: s.ref, debut: s.debut, fin: s.fin, dureeS: s.dureeS, tokens: s.tokens, agents: s.agents, outils: s.outils });
    }
  }
  if (m.workflows.length > WORKFLOWS_AFFICHES) {
    m.workflowsMasques = m.workflows.length - WORKFLOWS_AFFICHES;
    m.workflows = m.workflows.slice(-WORKFLOWS_AFFICHES);
  }
  return m;
}

// Agrégats d'un groupe d'étapes (une phase, ou toute la roadmap), mêmes règles que `roadmap.py etat` :
// pourcentage pondéré par les estimations ; reelS = somme des reel_s ; tokens = somme des tokens connus ;
// tokensPartiel si une session n'a pas de tokens ou si une étape terminée est non mesurée (reel_s null ou 0,
// la règle de etapeMesuree, donc de « non mesurée » à l'affichage) ;
// ecartS = réel − estimé sur les étapes terminées mesurées avec une estimation (reel_s > 0 et estimation > 0, la
// règle de la calibration) ; ecartEtapes = leur nombre (0 : écart inconnu, null dans la CLI).
function agregatEtapes(etapes) {
  const a = {
    etapes: etapes.length,
    terminees: 0,
    estimeMin: 0,
    termineMin: 0,
    pourcentage: 0,
    reelS: 0,
    reelToursS: 0,
    reelWorkflowsS: 0,
    tokens: 0,
    tokensMesures: 0,
    tokensPartiel: false,
    nbTours: 0,
    nbWorkflows: 0,
    ecartS: 0,
    ecartEtapes: 0,
  };
  for (const e of etapes) {
    a.estimeMin += e.estimationMin;
    if (e.reelS !== null) a.reelS += e.reelS;
    const m = e.mesure;
    a.reelToursS += m.reelToursS;
    a.reelWorkflowsS += m.reelWorkflowsS;
    a.tokens += m.tokens;
    a.tokensMesures += m.tokensMesures;
    a.nbTours += m.nbTours;
    a.nbWorkflows += m.nbWorkflows;
    if (m.sansTokens > 0) a.tokensPartiel = true;
    if (e.statut !== 'terminee') continue;
    a.terminees += 1;
    a.termineMin += e.estimationMin;
    if (!etapeMesuree(e)) a.tokensPartiel = true;
    if (etapeMesuree(e) && e.estimationMin > 0) {
      a.ecartS += e.reelS - e.estimationMin * 60;
      a.ecartEtapes += 1;
    }
  }
  a.pourcentage = a.estimeMin > 0 ? Math.round((100 * a.termineMin) / a.estimeMin) : 0;
  return a;
}

// Débit de tokens par heure de travail réelle de Claude (toutes roadmaps confondues) : somme des tokens / somme
// des heures, sur les sessions qui ont des tokens et une durée > 0 ; null sans mesure.
function tokensParHeure(listes) {
  let tokens = 0;
  let secondes = 0;
  for (const etapes of listes) {
    for (const e of etapes) {
      tokens += e.mesure.baseTokens;
      secondes += e.mesure.baseS;
    }
  }
  return secondes > 0 ? tokens / (secondes / 3600) : null;
}

// Objet brut du fichier → données sûres pour l'interface (champs typés, tailles bornées) + avertissements.
function normaliserRoadmap(brut, jeuAttendu = '') {
  if (!brut || typeof brut !== 'object' || Array.isArray(brut)) return { erreur: 'la racine du fichier n\'est pas un objet JSON' };
  const avertissements = [];
  if (brut.format !== 1) avertissements.push(`format ${JSON.stringify(brut.format)} inattendu (attendu : 1)`);
  if (jeuAttendu && typeof brut.jeu === 'string' && brut.jeu !== jeuAttendu) avertissements.push(`« jeu » vaut ${brut.jeu}, pas ${jeuAttendu}`);
  const phases = [];
  const idsPhases = new Set();
  for (const p of Array.isArray(brut.phases) ? brut.phases.slice(0, 50) : []) {
    if (!p || typeof p !== 'object' || typeof p.id !== 'string' || p.id === '') {
      avertissements.push('phase sans id ignorée');
      continue;
    }
    if (idsPhases.has(p.id)) {
      avertissements.push(`phase ${p.id} en double`);
      continue;
    }
    idsPhases.add(p.id);
    phases.push({ id: texteRm(p.id, 40), titre: texteRm(p.titre, 200) || p.id, description: texteRm(p.description, 2000) });
  }
  const etapes = [];
  const idsEtapes = new Set();
  for (const e of Array.isArray(brut.etapes) ? brut.etapes.slice(0, 500) : []) {
    if (!e || typeof e !== 'object' || typeof e.id !== 'string' || !ID_ETAPE.test(e.id)) {
      avertissements.push(`étape ignorée : id ${JSON.stringify(e && e.id)} invalide (attendu e01, e02…)`);
      continue;
    }
    if (idsEtapes.has(e.id)) {
      avertissements.push(`étape ${e.id} en double : seule la première est gardée`);
      continue;
    }
    idsEtapes.add(e.id);
    let statut = e.statut;
    if (!STATUTS_ROADMAP.includes(statut)) {
      avertissements.push(`${e.id} : statut ${JSON.stringify(statut)} inconnu, compté « à faire »`);
      statut = 'a_faire';
    }
    const estimation = nombreRm(e.estimation_min);
    if (estimation === null || estimation <= 0) avertissements.push(`${e.id} : estimation_min manquante ou nulle`);
    const reel = nombreRm(e.reel_s);
    const phase = typeof e.phase === 'string' ? e.phase : '';
    if (!idsPhases.has(phase)) avertissements.push(`${e.id} : phase ${JSON.stringify(e.phase)} inconnue`);
    etapes.push({
      id: e.id,
      phase: idsPhases.has(phase) ? phase : '',
      titre: texteRm(e.titre, 300) || e.id,
      description: texteRm(e.description),
      criteres: textesRm(e.criteres),
      skills: textesRm(e.skills, 20).map((s) => s.slice(0, 80)),
      dependances: textesRm(e.dependances, 50).map((s) => s.slice(0, 10)),
      statut,
      bloqueeRaison: statut === 'bloquee' ? texteRm(e.bloquee_raison, 2000) : '',
      estimationMin: estimation !== null && estimation > 0 ? estimation : 0,
      reelS: reel !== null && reel >= 0 ? reel : null,
      sessions: Array.isArray(e.sessions) ? e.sessions.length : 0,
      mesure: mesureSessions(e.sessions),
      debutLe: dateRm(e.debut_le),
      finLe: dateRm(e.fin_le),
      notes: texteRm(e.notes),
    });
  }
  // Dépendances : inconnues, et prêtes (toutes terminées).
  const parId = new Map(etapes.map((e) => [e.id, e]));
  for (const e of etapes) {
    for (const d of e.dependances) {
      if (d === e.id) avertissements.push(`${e.id} dépend d'elle-même`);
      else if (!parId.has(d)) avertissements.push(`${e.id} : dépendance ${d} inconnue`);
    }
    e.pret = e.statut === 'a_faire' && e.dependances.every((d) => parId.has(d) && parId.get(d).statut === 'terminee');
  }
  // Cycles (parcours en profondeur, 3 couleurs).
  const couleur = new Map();
  let cycle = '';
  const visiter = (id, chemin) => {
    if (cycle) return;
    couleur.set(id, 1);
    for (const d of parId.get(id).dependances) {
      if (!parId.has(d) || d === id) continue;
      if (couleur.get(d) === 1) {
        cycle = [...chemin, d].join(' → ');
        return;
      }
      if (!couleur.get(d)) visiter(d, [...chemin, d]);
    }
    couleur.set(id, 2);
  };
  for (const e of etapes) if (!couleur.get(e.id)) visiter(e.id, [e.id]);
  if (cycle) avertissements.push(`dépendances en boucle : ${cycle}`);
  return {
    erreur: '',
    jeu: texteRm(brut.jeu, 60),
    objectif: texteRm(brut.objectif, 1000),
    creeeLe: texteRm(brut.creee_le, 40),
    majLe: dateRm(brut.maj_le),
    phases,
    etapes,
    avertissements: avertissements.slice(0, 30),
  };
}

// Ratio réel / estimé sur les étapes terminées mesurées (toutes roadmaps confondues) ; null sans mesure.
function ratioCalibration(listes) {
  let reelMin = 0;
  let estime = 0;
  for (const etapes of listes) {
    for (const e of etapes) {
      if (!etapeMesuree(e) || e.estimationMin <= 0) continue;
      reelMin += e.reelS / 60;
      estime += e.estimationMin;
    }
  }
  return estime > 0 ? reelMin / estime : null;
}

// Pourcentage (pondéré par les estimations), comptes, totaux et reste ajusté par le ratio.
// Réel mesuré = tout le temps de Claude enregistré dans la roadmap, étapes en cours comprises (comme
// `python scripts/roadmap.py etat`) ; nonMesurees = étapes terminées sans temps mesuré (reel_s null ou 0).
// total = agrégats de toute la roadmap, paliers = agrégats par phase (dans l'ordre du fichier, puis « Sans
// phase » s'il y a des étapes orphelines) ; tokensParHeure (tous les jeux) donne resteTokens = reste ajusté × débit.
function resumeRoadmap(etapes, ratio, phases = [], debitTokens = null) {
  const compte = { a_faire: 0, en_cours: 0, terminee: 0, bloquee: 0 };
  let estimeTotal = 0;
  let estimeTermine = 0;
  let reelMesureS = 0;
  let nonMesurees = 0;
  for (const e of etapes) {
    compte[e.statut] += 1;
    estimeTotal += e.estimationMin;
    if (e.reelS !== null) reelMesureS += e.reelS;
    if (e.statut !== 'terminee') continue;
    estimeTermine += e.estimationMin;
    if (!etapeMesuree(e)) nonMesurees += 1;
  }
  const resteMin = estimeTotal - estimeTermine;
  const resteAjusteMin = ratio === null ? resteMin : resteMin * ratio;
  const paliers = phases.map((p) => Object.assign({ id: p.id, titre: p.titre }, agregatEtapes(etapes.filter((e) => e.phase === p.id))));
  const orphelines = etapes.filter((e) => e.phase === '');
  if (orphelines.length) paliers.push(Object.assign({ id: '', titre: 'Sans phase' }, agregatEtapes(orphelines)));
  return {
    total: etapes.length,
    compte,
    pourcentage: estimeTotal > 0 ? Math.round((100 * estimeTermine) / estimeTotal) : 0,
    estimeTotalMin: estimeTotal,
    estimeTermineMin: estimeTermine,
    reelMesureS,
    nonMesurees,
    resteMin,
    ratio,
    resteAjusteMin,
    totaux: agregatEtapes(etapes),
    paliers,
    tokensParHeure: debitTokens,
    resteTokens: debitTokens === null ? null : (resteAjusteMin / 60) * debitTokens,
  };
}

function fichierRoadmap(panel, jeu) {
  return path.join(panel, 'jeux', jeu, FICHIER_ROADMAP);
}

// Ratio et débit de tokens sur tous les jeux du panel (fichiers illisibles ignorés). Seuls les dossiers au nom
// valide (NOM_JEU, la règle RE_JEU de la CLI) comptent, comme `roadmap.py etat` et `calibration`.
function calibrationPanel(panel) {
  const listes = [];
  for (const j of listerJeux(panel)) {
    if (!NOM_JEU.test(j.nom)) continue;
    const lu = lireJson(fichierRoadmap(panel, j.nom), TAILLE_MAX_ROADMAP);
    if (!lu.ok) continue;
    const n = normaliserRoadmap(lu.donnees);
    if (!n.erreur) listes.push(n.etapes);
  }
  return { ratio: ratioCalibration(listes), jeux: listes.length, tokensParHeure: tokensParHeure(listes) };
}

// Pointeur d'étape active (au plus un pour tout le panel).
function lireActif(panel) {
  const lu = lireJson(path.join(panel, '.claude', 'roadmap-actif.json'), 64 * 1024);
  const d = lu.ok ? lu.donnees : null;
  if (!d || typeof d !== 'object' || typeof d.jeu !== 'string' || typeof d.etape !== 'string' || !ID_ETAPE.test(d.etape)) return null;
  return { jeu: d.jeu.slice(0, 60), etape: d.etape, depuis: dateRm(d.depuis) };
}

// Temps de travail net (ms) de Claude sur [debut, fin] : la durée moins le chevauchement avec les attentes de
// l'utilisateur (paires [début, fin] en ms ; attente en cours = [attenteDepuis, fin], 0 si aucune). Les attentes
// qui se chevauchent sont fusionnées avant la mesure (jamais comptées deux fois). Même règle que le crédit de
// scripts/roadmap.py ; jumelle de travailNetMs dans renderer/renderer.js (les deux sont vérifiées par l'autotest).
function travailNetMs(debut, fin, attentes, attenteDepuis) {
  if (!Number.isFinite(debut) || !Number.isFinite(fin) || fin <= debut) return 0;
  const morceaux = [];
  for (const a of Array.isArray(attentes) ? attentes : []) {
    if (!Array.isArray(a) || !Number.isFinite(a[0]) || !Number.isFinite(a[1])) continue;
    const d = Math.max(a[0], debut);
    const f = Math.min(a[1], fin);
    if (f > d) morceaux.push([d, f]);
  }
  if (Number.isFinite(attenteDepuis) && attenteDepuis > 0 && attenteDepuis < fin) morceaux.push([Math.max(attenteDepuis, debut), fin]);
  morceaux.sort((x, y) => x[0] - y[0]);
  let attente = 0;
  let courant = null;
  for (const m of morceaux) {
    if (courant && m[0] <= courant[1]) courant[1] = Math.max(courant[1], m[1]);
    else {
      if (courant) attente += courant[1] - courant[0];
      courant = [m[0], m[1]];
    }
  }
  if (courant) attente += courant[1] - courant[0];
  return Math.max(0, fin - debut - attente);
}

const ATTENTES_MAX = 500; // comme scripts/roadmap.py : au-delà, les attentes suivantes sont ignorées

// Attentes fermées d'un marqueur de tour → paires [début, fin] en ms valides (fin ≥ début), au plus 500.
function attentesMarqueur(d) {
  const r = [];
  for (const a of Array.isArray(d.attentes) ? d.attentes.slice(0, ATTENTES_MAX) : []) {
    if (!a || typeof a !== 'object') continue;
    const debut = dateRm(a.debut);
    const fin = dateRm(a.fin);
    if (debut !== null && fin !== null && fin >= debut) r.push([debut, fin]);
  }
  return r;
}

// « Claude travaille » : un marqueur de tour non périmé (moins de 6 h de travail, moins de 48 h écoulées). tour = le
// tour au début le plus récent (le choix de la CLI sans session connue), qui sert aux compteurs en direct.
// enAttente / attenteDepuis : CE tour attend l'utilisateur (permission, question, plan, dialogue MCP) ; l'attente
// d'une autre session n'est pas affichée, puisque les compteurs continuent avec le tour suivi.
function travailClaude(panel) {
  const dossier = path.join(panel, '.claude', 'roadmap-tours');
  const r = { actif: false, depuis: 0, sessions: 0, enAttente: false, attenteDepuis: 0, tour: null };
  let noms = [];
  try {
    noms = fs.readdirSync(dossier).filter((n) => n.toLowerCase().endsWith('.json')).slice(0, 50);
  } catch {
    return r;
  }
  const maintenant = Date.now();
  for (const n of noms) {
    const p = path.join(dossier, n);
    const lu = lireJson(p, 256 * 1024);
    const d = lu.ok && lu.donnees && typeof lu.donnees === 'object' && !Array.isArray(lu.donnees) ? lu.donnees : {};
    let debut = dateRm(d.debut);
    if (debut === null) debut = dateFichier(p) || null;
    if (debut === null) continue;
    const age = maintenant - debut;
    if (age < -60000 || age > MARQUEUR_MAX_MS) continue; // horloge décalée ou marqueur périmé
    let attenteDepuis = dateRm(d.attente_depuis);
    if (attenteDepuis !== null && (attenteDepuis < debut || attenteDepuis > maintenant + 60000)) attenteDepuis = null;
    const attentes = attentesMarqueur(d);
    if (travailNetMs(debut, maintenant, attentes, attenteDepuis || 0) > TOUR_MAX_MS) continue; // plus de 6 h de travail
    r.actif = true;
    r.sessions += 1;
    r.depuis = r.depuis ? Math.min(r.depuis, debut) : debut;
    if (!r.tour || debut > r.tour.debut) r.tour = { debut, attentes, attenteDepuis: attenteDepuis || 0 };
  }
  if (r.tour && r.tour.attenteDepuis) {
    r.enAttente = true;
    r.attenteDepuis = r.tour.attenteDepuis;
  }
  return r;
}

function etatRoadmap() {
  const panel = dossierPanel();
  const r = {
    ok: true,
    panel: Boolean(panel),
    jeu: jeuRoadmap,
    existe: false,
    erreur: '',
    maj: 0,
    roadmap: null,
    resume: null,
    calibration: { ratio: null, jeux: 0, tokensParHeure: null },
    actif: null,
    travail: { actif: false, depuis: 0, sessions: 0, enAttente: false, attenteDepuis: 0, tour: null },
  };
  if (!panel) return r;
  r.travail = travailClaude(panel);
  r.actif = lireActif(panel);
  r.calibration = calibrationPanel(panel);
  if (!jeuRoadmap) return r;
  const lu = lireJson(fichierRoadmap(panel, jeuRoadmap), TAILLE_MAX_ROADMAP);
  if (lu.absent) return r;
  r.existe = true;
  if (!lu.ok) {
    r.erreur = lu.erreur;
    return r;
  }
  r.maj = lu.mtime;
  const n = normaliserRoadmap(lu.donnees, jeuRoadmap);
  if (n.erreur) {
    r.erreur = n.erreur;
    return r;
  }
  r.roadmap = n;
  r.resume = resumeRoadmap(n.etapes, r.calibration.ratio, n.phases, r.calibration.tokensParHeure);
  if (r.actif && r.actif.jeu === jeuRoadmap && !n.etapes.some((e) => e.id === r.actif.etape)) {
    n.avertissements.push(`l'étape active ${r.actif.etape} n'existe pas dans la roadmap`);
  }
  return r;
}

function fermerSurveillanceRoadmap() {
  for (const w of surveillantsRoadmap) {
    try {
      w.close();
    } catch {
      // déjà fermé
    }
  }
  surveillantsRoadmap = [];
  cleRoadmap = '';
}

// Surveille le dossier du jeu (ROADMAP.json, écrit par remplacement atomique), .claude/ et .claude/roadmap-tours/.
function armerRoadmap() {
  const panel = dossierPanel();
  const cibles = [];
  if (panel) {
    const claude = path.join(panel, '.claude');
    cibles.push({ dossier: claude, filtre: (n) => n.startsWith('roadmap') });
    cibles.push({ dossier: path.join(claude, 'roadmap-tours'), filtre: () => true });
    if (jeuRoadmap) cibles.push({ dossier: path.join(panel, 'jeux', jeuRoadmap), filtre: (n) => n.startsWith('roadmap') });
  }
  const presentes = cibles.filter((c) => estDossier(c.dossier));
  const cle = presentes.map((c) => c.dossier).join('|');
  if (cle === cleRoadmap && surveillantsRoadmap.length === presentes.length) return;
  fermerSurveillanceRoadmap();
  cleRoadmap = cle;
  for (const c of presentes) {
    try {
      const w = fs.watch(c.dossier, { persistent: false }, (_type, nom) => {
        if (!nom || c.filtre(String(nom).toLowerCase())) planifierRoadmap();
      });
      w.on('error', () => {
        cleRoadmap = '';
        planifierRoadmap();
      });
      surveillantsRoadmap.push(w);
    } catch {
      // dossier disparu entre-temps : réessayé au prochain passage
    }
  }
}

function planifierRoadmap() {
  if (minuterieRoadmap) clearTimeout(minuterieRoadmap);
  minuterieRoadmap = setTimeout(() => {
    minuterieRoadmap = null;
    verifierRoadmap(false);
  }, DELAI_ROADMAP);
}

// Réarme la surveillance et prévient l'interface si la roadmap (ou l'étape active, ou le travail de Claude) a changé.
function verifierRoadmap(forcerEnvoi) {
  armerRoadmap();
  const e = etatRoadmap();
  const signature = JSON.stringify(e);
  if (forcerEnvoi || signature !== signatureRoadmap) {
    signatureRoadmap = signature;
    envoyer('roadmap:maj', e);
  }
  return e;
}

function choisirJeuRoadmap(jeu) {
  const panel = dossierPanel();
  jeuRoadmap = panel && segmentSur(jeu) && jeuValide(panel, jeu) ? jeu : '';
  armerRoadmap();
  const e = etatRoadmap();
  signatureRoadmap = JSON.stringify(e);
  return e;
}

async function ouvrirRoadmap() {
  const panel = dossierPanel();
  if (!panel || !jeuRoadmap) return { ok: false, message: 'Choisis d\'abord un jeu.' };
  const f = fichierRoadmap(panel, jeuRoadmap);
  if (!estFichier(f)) return { ok: false, message: `Pas encore de ROADMAP.json pour ${jeuRoadmap} : clique sur Générer.` };
  const err = await shell.openPath(f);
  return err === '' ? { ok: true, message: 'ROADMAP.json ouvert.' } : { ok: false, message: `Ouverture impossible : ${err}` };
}

// Demandes envoyées à Claude (skill /roadmap) : texte construit ici, à partir du fichier, jamais de l'interface.
function demandeRoadmap(demande) {
  const d = demande && typeof demande === 'object' ? demande : {};
  const panel = dossierPanel();
  if (!panel) return { ok: false, message: 'Choisis d\'abord le dossier Roblox-Dev-Panel.' };
  if (!jeuRoadmap || d.jeu !== jeuRoadmap) return { ok: false, message: 'Choisis d\'abord un jeu.' };
  const jeu = jeuRoadmap;
  const e = etatRoadmap();
  if (d.type === 'generer') {
    if (e.existe) return { ok: false, message: `${jeu} a déjà une roadmap : utilise Mettre à jour.` };
    return ecrireVersClaude(`/roadmap ${jeu} : crée la roadmap du jeu`, true);
  }
  if (d.type === 'maj') {
    if (!e.existe) return { ok: false, message: `Pas encore de roadmap pour ${jeu} : clique sur Générer.` };
    return ecrireVersClaude(`/roadmap ${jeu} : mets à jour la roadmap (statuts, nouvelles étapes, estimations)`, true);
  }
  if (d.type === 'commencer' || d.type === 'reprendre') {
    if (typeof d.etape !== 'string' || !ID_ETAPE.test(d.etape)) return { ok: false, message: 'Étape invalide.' };
    const etape = e.roadmap ? e.roadmap.etapes.find((x) => x.id === d.etape) : null;
    if (!etape) return { ok: false, message: `L'étape ${d.etape} n'existe pas dans la roadmap de ${jeu}.` };
    const titre = etape.titre.replace(/[\x00-\x1f\x7f«»]+/g, ' ').trim().slice(0, 140);
    if (d.type === 'commencer') {
      if (etape.statut !== 'a_faire') return { ok: false, message: `L'étape ${etape.id} n'est pas « à faire ».` };
      if (!etape.pret) return { ok: false, message: `L'étape ${etape.id} attend encore ses dépendances (${etape.dependances.join(', ')}).` };
      return ecrireVersClaude(`/roadmap ${jeu} : commence l'étape ${etape.id} « ${titre} »`, true);
    }
    if (etape.statut !== 'en_cours') return { ok: false, message: `L'étape ${etape.id} n'est pas en cours.` };
    return ecrireVersClaude(`/roadmap ${jeu} : reprends l'étape ${etape.id} « ${titre} »`, true);
  }
  return { ok: false, message: 'Demande inconnue.' };
}

// ---------- IPC ----------

function depuisFenetre(e) {
  return fenetre && !fenetre.isDestroyed() && e.sender === fenetre.webContents;
}

function gerer(canal, fn) {
  ipcMain.handle(canal, async (e, ...args) => {
    if (!depuisFenetre(e)) return { ok: false, message: 'Origine refusée.' };
    try {
      return await fn(...args);
    } catch (err) {
      return { ok: false, message: `Erreur : ${err && err.message ? err.message : String(err)}` };
    }
  });
}

function enregistrerIpc() {
  gerer('config:lire', async () => {
    const conf = lireConfig();
    const sugg = suggestionsDossier();
    return {
      ok: true,
      dossier: dossierPanel(),
      dossierConfigure: typeof conf.dossier === 'string' ? conf.dossier : '',
      erreurDossier: conf.dossier ? verifierDossierPanel(conf.dossier) : '',
      jeu: typeof conf.jeu === 'string' ? conf.jeu : '',
      suggestions: sugg,
      version: app.getVersion(),
      plateforme: process.platform,
      buildWindows: WIN ? Number(os.release().split('.')[2]) || 0 : 0,
      terminalDisponible: Boolean(pty),
      erreurTerminal: erreurPty,
      autotest: Boolean(AUTOTEST),
    };
  });
  gerer('config:jeu', async (jeu) => {
    ecrireConfig({ jeu: typeof jeu === 'string' ? jeu : '' });
    return { ok: true, message: '' };
  });
  gerer('dossier:choisir', () => choisirDossier());
  gerer('dossier:utiliser', async (p) => utiliserDossier(p));
  gerer('etat:lire', async () => Object.assign({ ok: true }, etat));
  gerer('etat:actualiser', async (forcer) => {
    await rafraichir(Boolean(forcer));
    return Object.assign({ ok: true, message: 'État actualisé.' }, etat);
  });
  gerer('terminal:demarrer', async (taille) => {
    if (taille && taille.cols > 0 && taille.rows > 0) tailleTerminal = { cols: taille.cols | 0, rows: taille.rows | 0 };
    return demarrerTerminal();
  });
  gerer('claude:envoyer', async (texte) => ecrireVersClaude(texte, true));
  gerer('claude:preremplir', async (texte) => ecrireVersClaude(texte, false));
  gerer('studio:ouvrir', (jeu) => ouvrirStudio(jeu));
  gerer('blender:ouvrir', () => ouvrirBlender());
  gerer('dossier:ouvrir', (jeu) => ouvrirDossier(jeu));
  gerer('fenetres:arranger', () => arrangerFenetres());
  gerer('import:choisir', () => choisirPlace());
  gerer('import:jeu', (demande) => importerJeu(demande));
  gerer('presse-papiers:lire', async () => ({ ok: true, texte: clipboard.readText() }));
  gerer('presse-papiers:ecrire', async (texte) => {
    if (typeof texte === 'string') clipboard.writeText(texte);
    return { ok: true, message: '' };
  });
  gerer('carte:etat', async (jeu) => choisirJeuCarte(typeof jeu === 'string' ? jeu : ''));
  gerer('carte:rapport', () => lireRapportCarte());
  gerer('carte:ouvrir', () => ouvrirCarteNavigateur());
  gerer('roadmap:etat', async (jeu) => choisirJeuRoadmap(typeof jeu === 'string' ? jeu : ''));
  gerer('roadmap:ouvrir', () => ouvrirRoadmap());
  gerer('roadmap:demande', async (demande) => demandeRoadmap(demande));
  gerer('lien:ouvrir', async (url) => {
    if (typeof url !== 'string' || !/^https?:\/\//i.test(url)) return { ok: false, message: 'Lien refusé.' };
    await shell.openExternal(url);
    return { ok: true, message: '' };
  });

  // Flux du terminal : sans réponse, pour la réactivité.
  ipcMain.on('terminal:ecrire', (e, donnees) => {
    if (!depuisFenetre(e) || !terminal || typeof donnees !== 'string') return;
    try {
      terminal.write(donnees);
    } catch {
      // terminal fermé
    }
  });
  ipcMain.on('terminal:redimensionner', (e, taille) => {
    if (!depuisFenetre(e) || !taille) return;
    const cols = Math.max(20, taille.cols | 0);
    const rows = Math.max(5, taille.rows | 0);
    tailleTerminal = { cols, rows };
    if (terminal) {
      try {
        terminal.resize(cols, rows);
      } catch {
        // terminal fermé
      }
    }
  });
}

// ---------- Autotest (CI) ----------
// Lance l'app empaquetée, vérifie node-pty dans Electron et le rendu xterm, écrit un rapport, quitte.

const rapportAutotest = { electron: process.versions.electron, ptyCharge: Boolean(pty), erreurPty, pty: null, arret: null, rendu: null, etat: null, carte: null, import: null, roadmap: null, paliers: null, attentes: null };

// Schéma carte:// : vis-network local servi, chemins hors des dossiers refusés.
async function essaiCarte() {
  const r = { lib: 0, taille: 0, fetch: '', refus: [] };
  const lib = await reponseCarte(URL_VIS_LOCAL);
  r.lib = lib.status;
  r.taille = lib.status === 200 ? (await lib.arrayBuffer()).byteLength : 0;
  // Par le vrai schéma enregistré (informatif, borné à 10 s).
  try {
    const delai = new Promise((_ok, ko) => setTimeout(() => ko(new Error('délai dépassé')), 10000));
    const f = await Promise.race([net.fetch(URL_VIS_LOCAL), delai]);
    r.fetch = `${f.status} ${f.headers.get('content-type') || ''}`;
  } catch (e) {
    r.fetch = `erreur : ${e.message}`;
  }
  for (const u of ['carte://lib/vis-network/package.json', 'carte://panel/%2e%2e/CLAUDE.md', 'carte://panel/..%5cCLAUDE.md', 'carte://jeu/%2e%2e/CLAUDE.md', 'carte://autre/graph.html']) {
    r.refus.push({ url: u, status: (await reponseCarte(u)).status });
  }
  r.ok = r.lib === 200 && r.taille > 100000 && r.refus.every((x) => x.status === 404);
  return r;
}

function sansAnsi(t) {
  return t.replace(/\x1b\[[0-9;?]*[ -\/]*[@-~]/g, '').replace(/\x1b\][^\x07\x1b]*(\x07|\x1b\\)/g, '');
}

// Import : noms tirés des fichiers et validation des champs (fonctions pures, sans disque).
function essaiImport() {
  const noms = ['/x/Mon jeu (v2).rbxl', '/x/2048 Été!.rbxlx', '/x/con.rbxl', '/x/___.rbxl'].map((f) => nomDepuisFichier(f, ''));
  const refus = ['CON', 'nul', 'Com1', '1Jeu', '_Jeu', 'a/b', '..', 'Jeu é', 'x'.repeat(51), ''].map(nomJeuValide);
  const ids = ['74265016723074', '0', '12a', ' 1', ''].map((id) => ID_ROBLOX.test(id));
  const ok =
    JSON.stringify(noms) === JSON.stringify(['MonJeuV2', 'Jeu2048Ete', 'ConJeu', 'Jeu']) &&
    nomJeuValide('MonObby_2') &&
    refus.every((v) => v === false) &&
    JSON.stringify(ids) === JSON.stringify([true, false, false, false, false]);
  return { ok, noms, refus, ids };
}

// Roadmap : résumé d'un exemple en mémoire (pourcentage pondéré, ratio de calibration sur deux jeux, reste ajusté).
function essaiRoadmap() {
  const etape = (id, statut, estimation, reel, deps = []) => ({ id, phase: 'p1', titre: id, statut, estimation_min: estimation, reel_s: reel, dependances: deps });
  const a = normaliserRoadmap(
    {
      format: 1,
      jeu: 'A',
      phases: [{ id: 'p1', titre: 'Prototype' }],
      etapes: [
        etape('e01', 'terminee', 30, 2700), // 45 min réelles
        etape('e02', 'terminee', 60, null), // terminée avant le suivi : non mesurée
        etape('e03', 'en_cours', 90, 600, ['e01']),
        etape('e04', 'a_faire', 20, 0, ['e03']),
        etape('e05', 'a_faire', 0.5, 0, ['e01', 'e02']),
      ],
    },
    'A',
  );
  const b = normaliserRoadmap({ format: 1, jeu: 'B', phases: [{ id: 'p1', titre: 'P' }], etapes: [etape('e01', 'terminee', 60, 1800)] }, 'B');
  const vide = normaliserRoadmap({ format: 1, jeu: 'C', phases: [], etapes: [] }, 'C');
  const cyclique = normaliserRoadmap({ format: 1, jeu: 'D', phases: [{ id: 'p1' }], etapes: [etape('e01', 'a_faire', 5, 0, ['e02']), etape('e02', 'a_faire', 5, 0, ['e01'])] }, 'D');
  const ratioA = ratioCalibration([a.etapes]);
  const ratio = ratioCalibration([a.etapes, b.etapes]);
  const res = resumeRoadmap(a.etapes, ratio);
  const resVide = resumeRoadmap(vide.etapes, ratioCalibration([vide.etapes]));
  const proche = (x, y) => typeof x === 'number' && Math.abs(x - y) < 1e-9;
  const pret = Object.fromEntries(a.etapes.map((e) => [e.id, e.pret]));
  const ok =
    !a.erreur &&
    a.avertissements.length === 0 &&
    proche(ratioA, 1.5) && // 45 / 30
    proche(ratio, 75 / 90) && // (45 + 30) / (30 + 60)
    res.pourcentage === 45 && // 90 / 200.5
    res.total === 5 &&
    res.compte.terminee === 2 &&
    res.compte.en_cours === 1 &&
    res.compte.a_faire === 2 &&
    res.reelMesureS === 3300 && // 2700 (e01) + 600 (e03 en cours)
    res.nonMesurees === 1 &&
    proche(res.resteMin, 110.5) &&
    proche(res.resteAjusteMin, (110.5 * 75) / 90) &&
    pret.e04 === false &&
    pret.e05 === true &&
    resVide.pourcentage === 0 &&
    resVide.ratio === null &&
    proche(resVide.resteAjusteMin, 0) &&
    cyclique.avertissements.some((t) => t.includes('boucle'));
  return { ok, pourcentage: res.pourcentage, ratioA, ratio, resteAjusteMin: res.resteAjusteMin, pret, avertissementsCycle: cyclique.avertissements };
}

// Roadmap : agrégats par palier et totaux (temps tours / workflows, tokens, partiel, écart, débit de tokens) sur un
// exemple en mémoire ; tous les nombres attendus sont calculés à la main dans les commentaires.
function essaiPaliers() {
  const tour = (duree, tokens, extra = {}) => Object.assign({ debut: '2026-11-01T10:00:00Z', fin: '2026-11-01T11:00:00Z', duree_s: duree, source: 'tour' }, tokens === null ? {} : { tokens }, extra);
  const wf = (source, duree, tokens, extra = {}) => Object.assign({ debut: '2026-11-02T10:00:00Z', fin: '2026-11-02T10:30:00Z', duree_s: duree, source }, tokens === null ? {} : { tokens }, extra);
  const etape = (id, phase, statut, estimation, reel, sessions) => ({ id, phase, titre: id, statut, estimation_min: estimation, reel_s: reel, dependances: [], sessions });
  const n = normaliserRoadmap(
    {
      format: 1,
      jeu: 'T',
      phases: [{ id: 'p1', titre: 'Fondations' }, { id: 'p2', titre: 'Contenu' }],
      etapes: [
        // e01 : terminée, 60 min estimées, 3000 s réelles (tour 1800 + workflow 1200) → écart −600 s.
        etape('e01', 'p1', 'terminee', 60, 3000, [
          tour(1800, 100000, { attente_s: 120, outils: 12, agents: 1, tokens_detail: { entree: 1000, cache_ecrit: 59000, cache_lu: 900000, sortie: 40000 } }),
          wf('workflow', 1200, 300000, { nom: 'Audit', ref: 'wf_1', agents: 4, outils: 50 }),
        ]),
        etape('e02', 'p1', 'terminee', 30, null, []), // finie avant le suivi : non mesurée → p1 partiel
        // e03 : en cours, tour mesuré (600 s, 50 k) + vieux tour sans tokens (300 s) → partiel ; outils négatifs ignorés,
        // 'déchet' ignoré, session sans source ni durée valide : ni tour ni workflow, mais sans tokens (comme la CLI).
        etape('e03', 'p1', 'en_cours', 45, 900, [tour(600, 50000, { outils: -3, nom: 'x'.repeat(300) }), tour(300, null), 'déchet', { duree_s: 'x' }]),
        // e04 : terminée, 20 min estimées, 2400 s (tour 2100 + agent 300) → écart +1200 s.
        etape('e04', 'p2', 'terminee', 20, 2400, [tour(2100, 200000), wf('agent', 300, 100000, { nom: 'Recherche' })]),
        etape('e05', 'p2', 'a_faire', 25, 0, []),
      ],
    },
    'T',
  );
  const ratio = ratioCalibration([n.etapes]); // (50 + 40) / (60 + 20) = 1,125
  const debit = tokensParHeure([n.etapes]); // 750 000 tokens / (6000 s / 3600) = 450 000 par heure
  const r = resumeRoadmap(n.etapes, ratio, n.phases, debit);
  const [p1, p2] = r.paliers;
  const t = r.totaux;
  const proche = (x, y) => typeof x === 'number' && Math.abs(x - y) < 1e-6;
  const e01 = n.etapes[0].mesure;
  const e03 = n.etapes[2].mesure;
  const verifs = {
    paliers: r.paliers.length === 2 && p1.titre === 'Fondations' && p2.titre === 'Contenu',
    // p1 : 135 min estimées, 90 terminées → 67 % ; réel 3900 = tours 2700 + workflows 1200 ; 450 k tokens, partiel.
    p1:
      p1.etapes === 3 && p1.terminees === 2 && p1.estimeMin === 135 && p1.termineMin === 90 && p1.pourcentage === 67 &&
      p1.reelS === 3900 && p1.reelToursS === 2700 && p1.reelWorkflowsS === 1200 && p1.tokens === 450000 && p1.tokensPartiel === true &&
      p1.nbTours === 3 && p1.nbWorkflows === 1 && p1.ecartS === -600 && p1.ecartEtapes === 1,
    // p2 : 45 min estimées, 20 terminées → 44 % ; réel 2400 = 2100 + 300 ; 300 k tokens, complet ; écart +1200.
    p2:
      p2.etapes === 2 && p2.terminees === 1 && p2.estimeMin === 45 && p2.termineMin === 20 && p2.pourcentage === 44 &&
      p2.reelS === 2400 && p2.reelToursS === 2100 && p2.reelWorkflowsS === 300 && p2.tokens === 300000 && p2.tokensPartiel === false &&
      p2.nbTours === 1 && p2.nbWorkflows === 1 && p2.ecartS === 1200 && p2.ecartEtapes === 1,
    // Total : 180 min, 110 terminées → 61 % ; réel 6300 = 4800 + 1500 ; 750 k tokens, partiel ; écart +600.
    total:
      t.etapes === 5 && t.estimeMin === 180 && t.termineMin === 110 && t.pourcentage === 61 && r.pourcentage === 61 &&
      t.reelS === 6300 && r.reelMesureS === 6300 && t.reelToursS === 4800 && t.reelWorkflowsS === 1500 && t.tokens === 750000 &&
      t.tokensPartiel === true && t.nbTours === 4 && t.nbWorkflows === 2 && t.ecartS === 600 && t.ecartEtapes === 2,
    // Débit et reste : reste 70 min × 1,125 = 78,75 min → 78,75 / 60 × 450 000 = 590 625 tokens.
    debit: proche(ratio, 1.125) && proche(debit, 450000) && proche(r.tokensParHeure, 450000) && proche(r.resteAjusteMin, 78.75) && proche(r.resteTokens, 590625),
    // Détail des tours de e01 et liste des workflows ; e03 : sessions invalides ignorées, outils négatifs ignorés, nom borné.
    detail:
      e01.tours.n === 1 && e01.tours.attenteS === 120 && e01.tours.outils === 12 && e01.tours.agents === 1 && e01.tours.avecDetail === 1 &&
      e01.tours.detail.entree === 1000 && e01.tours.detail.cacheEcrit === 59000 && e01.tours.detail.cacheLu === 900000 && e01.tours.detail.sortie === 40000 &&
      e01.workflows.length === 1 && e01.workflows[0].nom === 'Audit' && e01.workflows[0].ref === 'wf_1' && e01.workflows[0].agents === 4 && e01.workflows[0].tokens === 300000 &&
      e03.nbTours === 2 && e03.nbWorkflows === 0 && e03.sansTokens === 2 && e03.tours.sansTokens === 1 && e03.tours.tokens === 50000 && e03.tours.avecOutils === 0,
    // Étape terminée avec reel_s 0 et sans session : « non mesurée » (nonMesurees, comme `terminer`), donc tokens
    // du palier et du total partiels, comme agreger() de la CLI (test_etat_agregats_par_palier, cas e05).
    reelZero: (() => {
      const z = normaliserRoadmap({ format: 1, jeu: 'Z', phases: [{ id: 'p1' }], etapes: [
        etape('e01', 'p1', 'terminee', 30, 1800, [tour(1800, 100000)]),
        etape('e02', 'p1', 'terminee', 30, 0, []),
      ] }, 'Z');
      const rz = resumeRoadmap(z.etapes, null, z.phases, null);
      return rz.nonMesurees === 1 && rz.paliers[0].tokensPartiel === true && rz.totaux.tokensPartiel === true && rz.totaux.tokens === 100000;
    })(),
    // Gros fichier écrit comme la CLI (indentation 2, sessions complètes) : 6 500 sessions (> 2 Mo) restent lisibles.
    grosFichier: (() => {
      const dossier = fs.mkdtempSync(path.join(os.tmpdir(), 'rdp-paliers-'));
      try {
        const complete = () => tour(60, 1000, { tokens_detail: { entree: 10, cache_ecrit: 490, cache_lu: 20000, sortie: 500 }, outils: 3, attente_s: 5 });
        const sessions = (k) => Array.from({ length: k }, complete);
        const brut = { format: 1, jeu: 'G', phases: [{ id: 'p1' }], etapes: [etape('e01', 'p1', 'terminee', 60, 195000, sessions(3250)), etape('e02', 'p1', 'en_cours', 60, 195000, sessions(3250))] };
        const f = path.join(dossier, FICHIER_ROADMAP);
        fs.writeFileSync(f, JSON.stringify(brut, null, 2));
        const lu = lireJson(f, TAILLE_MAX_ROADMAP);
        if (!lu.ok || fs.statSync(f).size <= 2 * 1024 * 1024) return false;
        const g = normaliserRoadmap(lu.donnees, 'G');
        const rg = resumeRoadmap(g.etapes, null, g.phases, null);
        return rg.totaux.nbTours === 6500 && rg.totaux.tokens === 6500000 && rg.totaux.tokensPartiel === false;
      } finally {
        fs.rmSync(dossier, { recursive: true, force: true });
      }
    })(),
    // Calibration et débit du panel : dossier au nom invalide pour la CLI (« Mon-Jeu ») ignoré, comme RE_JEU.
    nomsDeJeux: (() => {
      const panel = fs.mkdtempSync(path.join(os.tmpdir(), 'rdp-panel-'));
      try {
        const ecrire = (jeu, tokens) => {
          fs.mkdirSync(path.join(panel, 'jeux', jeu), { recursive: true });
          fs.writeFileSync(fichierRoadmap(panel, jeu), JSON.stringify({ format: 1, jeu, phases: [{ id: 'p1' }], etapes: [etape('e01', 'p1', 'terminee', 60, 3600, [tour(3600, tokens)])] }));
        };
        ecrire('Bon_Jeu', 100000);
        ecrire('Mon-Jeu', 9000000);
        const c = calibrationPanel(panel);
        return c.jeux === 1 && proche(c.tokensParHeure, 100000) && proche(c.ratio, 1);
      } finally {
        fs.rmSync(panel, { recursive: true, force: true });
      }
    })(),
    // Sans aucune session : rien de partiel, débit inconnu → reste en tokens inconnu.
    vide: (() => {
      const v = normaliserRoadmap({ format: 1, jeu: 'V', phases: [{ id: 'p1' }], etapes: [etape('e01', 'p1', 'a_faire', 10, 0, [])] }, 'V');
      const rv = resumeRoadmap(v.etapes, null, v.phases, tokensParHeure([v.etapes]));
      return rv.totaux.tokens === 0 && rv.totaux.tokensPartiel === false && rv.tokensParHeure === null && rv.resteTokens === null && rv.paliers.length === 1;
    })(),
  };
  return { ok: Object.values(verifs).every(Boolean), verifs, totaux: t, paliers: r.paliers, tokensParHeure: r.tokensParHeure, resteTokens: r.resteTokens };
}

// Cas de référence du temps net (attentes de l'utilisateur exclues), en secondes depuis T : segment [0, 600].
// Mêmes cas et mêmes résultats (calculés à la main) que CAS_ATTENTES dans renderer/renderer.js.
const CAS_ATTENTES = [
  { nom: 'sans attente', attentes: [], enCours: 0, attendu: 600 },
  { nom: 'une attente dedans', attentes: [[100, 160]], enCours: 0, attendu: 540 }, // 600 − 60
  { nom: 'attente avant le segment', attentes: [[-200, -50]], enCours: 0, attendu: 600 },
  { nom: 'chevauche le début', attentes: [[-100, 50]], enCours: 0, attendu: 550 }, // seul [0, 50] compte
  { nom: 'chevauche la fin', attentes: [[550, 700]], enCours: 0, attendu: 550 }, // seul [550, 600] compte
  { nom: 'deux attentes qui se chevauchent', attentes: [[100, 200], [150, 300]], enCours: 0, attendu: 400 }, // [100, 300]
  { nom: 'attente en cours', attentes: [], enCours: 500, attendu: 500 }, // [500, 600]
  { nom: 'en cours + fermée qui la chevauche', attentes: [[450, 520]], enCours: 500, attendu: 450 }, // [450, 600]
  { nom: 'tout le segment en attente', attentes: [[-10, 610]], enCours: 0, attendu: 0 },
  { nom: 'paires invalides ignorées', attentes: [[null, 5], 'x', [300, Number.NaN]], enCours: 0, attendu: 600 },
];

// Roadmap : temps net du travail de Claude (cas de référence) et lecture des marqueurs de tour par travailClaude
// (dossier temporaire : tour récent avec attentes, tour plus ancien, marqueur périmé, fichier illisible ancien).
function essaiAttentes() {
  const T = Date.UTC(2026, 0, 1, 12, 0, 0);
  const s = (x) => (Number.isFinite(x) ? T + x * 1000 : x);
  const cas = CAS_ATTENTES.map((c) => {
    const obtenu = travailNetMs(T, T + 600000, c.attentes.map((a) => (Array.isArray(a) ? a.map(s) : a)), c.enCours ? s(c.enCours) : 0) / 1000;
    return { nom: c.nom, attendu: c.attendu, obtenu, ok: obtenu === c.attendu };
  });
  const bornes = travailNetMs(T, T, [], 0) === 0 && travailNetMs(T, T - 1000, [], 0) === 0;

  const racine = fs.mkdtempSync(path.join(os.tmpdir(), 'rdp-tours-'));
  let lecture = { ok: false };
  try {
    const tours = path.join(racine, '.claude', 'roadmap-tours');
    fs.mkdirSync(tours, { recursive: true });
    const ref = Math.floor(Date.now() / 1000) * 1000;
    const il = (sec) => new Date(ref - sec * 1000).toISOString();
    const ecrire = (nom, contenu) => fs.writeFileSync(path.join(tours, nom), typeof contenu === 'string' ? contenu : JSON.stringify(contenu), 'utf8');
    ecrire('recent.json', {
      debut: il(600),
      attentes: [{ debut: il(500), fin: il(440) }, { debut: 'x' }, 'n\'importe quoi', { debut: il(300), fin: il(310) }],
      attente_depuis: il(100),
    });
    ecrire('ancien.json', { debut: il(1200), attente_depuis: il(1150) }); // attend aussi, mais n'est pas le tour suivi
    ecrire('perime.json', { debut: il(7 * 3600) }); // 7 h de travail
    ecrire('nuit.json', { debut: il(7 * 3600), attentes: [{ debut: il(7 * 3600 - 60), fin: il(1800) }] }); // 6 h 29 d'attente : frais
    ecrire('trop-vieux.json', { debut: il(49 * 3600), attente_depuis: il(49 * 3600 - 60) }); // plus de 48 h
    ecrire('illisible.json', '{oups');
    const vieux = (ref - 8 * 3600 * 1000) / 1000;
    fs.utimesSync(path.join(tours, 'illisible.json'), vieux, vieux);
    const t = travailClaude(racine);
    const tour = t.tour || { debut: 0, attentes: [], attenteDepuis: 0 };
    const net = travailNetMs(tour.debut, ref, tour.attentes, tour.attenteDepuis) / 1000;
    lecture = {
      ok:
        t.actif === true &&
        t.sessions === 3 &&
        t.depuis === ref - 7 * 3600 * 1000 &&
        t.enAttente === true &&
        t.attenteDepuis === ref - 100000 &&
        tour.debut === ref - 600000 &&
        tour.attentes.length === 1 && // la paire à l'envers (fin avant début) et les déchets sont ignorés
        net === 440, // 600 − 60 (attente fermée) − 100 (attente en cours)
      sessions: t.sessions,
      enAttente: t.enAttente,
      attentes: tour.attentes.length,
      net,
    };
  } finally {
    fs.rmSync(racine, { recursive: true, force: true });
  }
  return { ok: cas.every((c) => c.ok) && bornes && lecture.ok, cas: cas.filter((c) => !c.ok), bornes, lecture };
}

// Lance une commande dans un pty ; resout à la sortie ou après le délai.
function essaiPty(fichier, args, delai, arreterApres) {
  return new Promise((resolve) => {
    if (!pty) {
      resolve({ ok: false, detail: erreurPty, sortie: '' });
      return;
    }
    let sortie = '';
    let t;
    let fini = false;
    const fin = (ok, detail) => {
      if (fini) return;
      fini = true;
      clearTimeout(m);
      resolve({ ok, detail, sortie: sansAnsi(sortie).slice(-600) });
    };
    const m = setTimeout(() => {
      try {
        t.kill();
      } catch {
        // déjà terminé
      }
      fin(false, 'délai dépassé');
    }, delai);
    try {
      t = pty.spawn(fichier, args, { name: 'xterm-256color', cols: 80, rows: 24, cwd: os.homedir(), env: environnement() });
    } catch (e) {
      fin(false, e.message);
      return;
    }
    t.onData((d) => {
      sortie += d;
      if (arreterApres && sansAnsi(sortie).includes(arreterApres)) {
        arreterApres = '';
        setTimeout(() => {
          try {
            t.kill();
          } catch (e) {
            fin(false, `kill : ${e.message}`);
          }
        }, 300);
      }
    });
    t.onExit(({ exitCode }) => fin(true, `code ${exitCode}`));
  });
}

async function lancerAutotest() {
  const finir = (code) => {
    try {
      fs.writeFileSync(AUTOTEST, JSON.stringify(rapportAutotest, null, 2), 'utf8');
    } catch (e) {
      console.error('Rapport non écrit :', e);
    }
    app.exit(code);
  };
  const garde = setTimeout(() => finir(2), 120000);
  let code = 3;
  try {
    code = (await etapesAutotest()) ? 0 : 1;
  } catch (e) {
    rapportAutotest.exception = e && e.stack ? e.stack : String(e);
  }
  clearTimeout(garde);
  finir(code);
}

async function etapesAutotest() {
  const rendu = new Promise((resolve) => {
    ipcMain.on('autotest:rapport', (e, r) => {
      if (depuisFenetre(e)) resolve(r);
    });
  });
  // 1. Sortie d'un shell, accents compris (UTF-8).
  const [fichier, args] = WIN
    ? [powershellExe(), ['-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encoderPowershell("[Console]::OutputEncoding = [System.Text.Encoding]::UTF8\nWrite-Host 'pty-ok Redémarrer'")]]
    : ['/bin/sh', ['-c', "echo 'pty-ok Redémarrer'"]];
  const r1 = await essaiPty(fichier, args, 45000, '');
  r1.ok = r1.ok && r1.sortie.includes('pty-ok');
  r1.accents = r1.sortie.includes('Redémarrer');
  rapportAutotest.pty = r1;
  // 2. Arrêt d'un shell qui ne se termine pas seul (chemin kill de ConPTY).
  rapportAutotest.arret = await essaiPty(WIN ? process.env.ComSpec || 'cmd.exe' : '/bin/sh', WIN ? ['/k', 'echo arret-pret'] : ['-c', 'echo arret-pret; sleep 60'], 30000, 'arret-pret');
  // 3. État (tasklist, recherche des outils).
  await rafraichir(true).catch(() => {});
  rapportAutotest.etat = { processus: etat.processus, outils: etat.outils, mcp: etat.mcp };
  // 4. Carte du code : schéma carte://.
  rapportAutotest.carte = await essaiCarte().catch((e) => ({ ok: false, erreur: e.message }));
  // 5. Import d'un jeu : validation des noms et des IDs.
  try {
    rapportAutotest.import = essaiImport();
  } catch (e) {
    rapportAutotest.import = { ok: false, erreur: e.message };
  }
  // 6. Roadmap : calcul du résumé, agrégats par palier (temps, tokens), temps net de Claude (attentes exclues).
  try {
    rapportAutotest.roadmap = essaiRoadmap();
  } catch (e) {
    rapportAutotest.roadmap = { ok: false, erreur: e.message };
  }
  try {
    rapportAutotest.paliers = essaiPaliers();
  } catch (e) {
    rapportAutotest.paliers = { ok: false, erreur: e.message };
  }
  try {
    rapportAutotest.attentes = essaiAttentes();
  } catch (e) {
    rapportAutotest.attentes = { ok: false, erreur: e.message };
  }
  // 7. Rendu de l'interface.
  rapportAutotest.rendu = await rendu;
  const r = rapportAutotest.rendu || {};
  return Boolean(
    rapportAutotest.ptyCharge &&
    rapportAutotest.pty.ok &&
    rapportAutotest.arret.ok &&
    (!WIN || rapportAutotest.etat.processus.studio === false) &&
    rapportAutotest.carte.ok &&
    rapportAutotest.import.ok &&
    rapportAutotest.roadmap.ok &&
    rapportAutotest.paliers.ok &&
    rapportAutotest.attentes.ok &&
    r.import &&
    r.roadmap &&
    r.paliers &&
    r.attentes &&
    r.xterm && r.fit && r.liens && r.css && r.ecriture && r.styles &&
    Array.isArray(r.erreurs) && r.erreurs.length === 0,
  );
}

// ---------- Fenêtre ----------

function creerFenetre() {
  const options = {
    width: 1400,
    height: 900,
    minWidth: 1000,
    minHeight: 650,
    show: false,
    title: 'Roblox Dev Panel',
    backgroundColor: COULEURS.fond,
    autoHideMenuBar: true,
    titleBarStyle: 'hidden',
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      spellcheck: false,
    },
  };
  if (!MAC) options.titleBarOverlay = { color: COULEURS.barre, symbolColor: COULEURS.symboles, height: 44 };
  fenetre = new BrowserWindow(options);

  fenetre.once('ready-to-show', () => fenetre.show());
  fenetre.webContents.setWindowOpenHandler(({ url }) => {
    if (/^https?:\/\//i.test(url)) shell.openExternal(url).catch(() => {});
    return { action: 'deny' };
  });
  fenetre.webContents.on('will-navigate', (e) => e.preventDefault());
  // Le cadre de la carte reste sur carte:// (ou about:blank quand il est vidé).
  fenetre.webContents.on('will-frame-navigate', (e) => {
    if (!e.isMainFrame && !/^(carte:|about:blank$)/i.test(e.url || '')) e.preventDefault();
  });
  // Ctrl+Maj+I : outils de développement (dépannage).
  fenetre.webContents.on('before-input-event', (e, input) => {
    if (input.type === 'keyDown' && input.control && input.shift && input.code === 'KeyI') {
      fenetre.webContents.toggleDevTools();
      e.preventDefault();
    }
  });
  fenetre.on('closed', () => {
    fenetre = null;
  });
  fenetre.loadFile(path.join(__dirname, 'renderer', 'index.html'));
}

if (AUTOTEST) app.disableHardwareAcceleration();

if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on('second-instance', () => {
    if (!fenetre) return;
    if (fenetre.isMinimized()) fenetre.restore();
    fenetre.show();
    fenetre.focus();
  });

  app.whenReady().then(() => {
    Menu.setApplicationMenu(null);
    protocol.handle(SCHEMA_CARTE, (req) => reponseCarte(req.url, req.method));
    enregistrerIpc();
    creerFenetre();
    if (AUTOTEST) {
      lancerAutotest();
      return;
    }
    rafraichir(true).catch(() => {});
    demarrerSurveillance();
  });

  app.on('window-all-closed', () => {
    app.quit();
  });

  app.on('before-quit', () => {
    if (minuterieEtat) clearInterval(minuterieEtat);
    if (minuterieCarte) clearTimeout(minuterieCarte);
    if (minuterieRoadmap) clearTimeout(minuterieRoadmap);
    fermerSurveillanceCarte();
    fermerSurveillanceRoadmap();
    arreterTerminal(true);
  });
}
