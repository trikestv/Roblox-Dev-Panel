'use strict';

// Processus principal : fenêtre, terminal Claude (node-pty), état des outils, actions, carte du code.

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

const rapportAutotest = { electron: process.versions.electron, ptyCharge: Boolean(pty), erreurPty, pty: null, arret: null, rendu: null, etat: null, carte: null, import: null };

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
  // 6. Rendu de l'interface.
  rapportAutotest.rendu = await rendu;
  const r = rapportAutotest.rendu || {};
  return Boolean(
    rapportAutotest.ptyCharge &&
    rapportAutotest.pty.ok &&
    rapportAutotest.arret.ok &&
    (!WIN || rapportAutotest.etat.processus.studio === false) &&
    rapportAutotest.carte.ok &&
    rapportAutotest.import.ok &&
    r.import &&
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
    fermerSurveillanceCarte();
    arreterTerminal(true);
  });
}
