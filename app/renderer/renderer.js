'use strict';

// Interface du panel : terminal xterm.js, carte du code (Graphify), jeux, état des outils, actions.

const P = window.panel;
const $ = (id) => document.getElementById(id);

// Erreurs et refus CSP, remontés par l'autotest de la CI.
const erreursPage = [];
window.addEventListener('error', (e) => erreursPage.push(`erreur : ${e.message}`));
window.addEventListener('unhandledrejection', (e) => erreursPage.push(`promesse : ${e.reason && e.reason.message ? e.reason.message : String(e.reason)}`));
document.addEventListener('securitypolicyviolation', (e) => erreursPage.push(`CSP : ${e.violatedDirective} ${e.blockedURI}`));

const etatUi = {
  jeu: '',
  jeux: [],
  dossier: '',
  terminalActif: false,
  config: null,
};

let ongletActif = 'terminal';

document.body.classList.add(P.plateforme);

// ---------- Toasts ----------

function toast(message, type = 'info') {
  if (!message) return;
  const el = document.createElement('div');
  el.className = `toast ${type === 'ok' ? 'ok' : type === 'erreur' ? 'erreur-toast' : ''}`;
  el.textContent = message;
  $('toasts').appendChild(el);
  const duree = type === 'erreur' ? 7000 : 3800;
  setTimeout(() => {
    el.classList.add('sortie');
    setTimeout(() => el.remove(), 250);
  }, duree);
  // Pas plus de 4 toasts à l'écran.
  const tous = $('toasts').children;
  while (tous.length > 4) tous[0].remove();
}

function resultat(r, silencieuxSiOk = false) {
  if (!r) {
    toast('Pas de réponse du panel.', 'erreur');
    return false;
  }
  if (r.ok) {
    if (!silencieuxSiOk && r.message) toast(r.message, 'ok');
  } else if (r.message && !r.annule) {
    toast(r.message, 'erreur');
  }
  return Boolean(r.ok);
}

// ---------- Terminal ----------

const THEME = {
  background: '#070a12',
  foreground: '#dbe4f3',
  cursor: '#5aa9ff',
  cursorAccent: '#070a12',
  selectionBackground: 'rgba(47, 140, 255, 0.35)',
  selectionInactiveBackground: 'rgba(47, 140, 255, 0.18)',
  scrollbarSliderBackground: 'rgba(120, 140, 180, 0.22)',
  scrollbarSliderHoverBackground: 'rgba(120, 140, 180, 0.38)',
  scrollbarSliderActiveBackground: 'rgba(120, 140, 180, 0.5)',
  black: '#1b2232',
  red: '#ff5d6c',
  green: '#33d17a',
  yellow: '#ffcf40',
  blue: '#4aa3ff',
  magenta: '#c38bff',
  cyan: '#3fd0e0',
  white: '#c7d2e5',
  brightBlack: '#56637d',
  brightRed: '#ff8a95',
  brightGreen: '#6ee7a4',
  brightYellow: '#ffe07a',
  brightBlue: '#7dbcff',
  brightMagenta: '#d9b0ff',
  brightCyan: '#7fe6f0',
  brightWhite: '#ffffff',
};

let term = null;
let fit = null;

function creerTerminal(config) {
  if (typeof window.Terminal !== 'function') {
    $('terminal').textContent = 'xterm.js est introuvable : réinstalle l\'application.';
    return;
  }
  const options = {
    fontFamily: "'Cascadia Mono', 'Cascadia Code', Consolas, 'Courier New', monospace",
    fontSize: 13,
    lineHeight: 1.15,
    cursorBlink: true,
    cursorStyle: 'bar',
    scrollback: 5000,
    allowProposedApi: false,
    theme: THEME,
  };
  if (P.plateforme === 'win32' && config && config.buildWindows > 0) {
    // node-pty utilise ConPTY à partir du build 18309, winpty avant (Windows 10 1809).
    options.windowsPty = { backend: config.buildWindows >= 18309 ? 'conpty' : 'winpty', buildNumber: config.buildWindows };
  }
  term = new window.Terminal(options);
  if (window.FitAddon && window.FitAddon.FitAddon) {
    fit = new window.FitAddon.FitAddon();
    term.loadAddon(fit);
  }
  if (window.WebLinksAddon && window.WebLinksAddon.WebLinksAddon) {
    term.loadAddon(new window.WebLinksAddon.WebLinksAddon((_e, uri) => P.ouvrirLien(uri)));
  }
  term.open($('terminal'));

  term.onData((d) => {
    if (etatUi.terminalActif) P.ecrireTerminal(d);
  });

  term.attachCustomKeyEventHandler((e) => {
    if (e.type !== 'keydown') return true;
    // AltGr (Ctrl+Alt sous Windows) sert à taper @ # { [ | sur AZERTY : ne pas l'intercepter.
    if (e.altKey) return true;
    const ctrl = e.ctrlKey || e.metaKey;
    const touche = e.key.toLowerCase();
    if (ctrl && e.shiftKey && touche === 'r') {
      e.preventDefault();
      redemarrerTerminal();
      return false;
    }
    // Ctrl+C copie s'il y a une sélection, sinon interrompt (comportement normal).
    if (ctrl && touche === 'c' && (e.shiftKey || term.hasSelection())) {
      e.preventDefault();
      copierSelection();
      return false;
    }
    if (ctrl && touche === 'v') {
      e.preventDefault();
      coller();
      return false;
    }
    return true;
  });

  // Clic droit : copie la sélection, sinon colle (comme Windows Terminal).
  $('terminal').addEventListener('contextmenu', (e) => {
    e.preventDefault();
    if (term.hasSelection()) copierSelection();
    else coller();
  });

  const observateur = new ResizeObserver(() => planifierAjustement());
  observateur.observe($('terminal'));
  ajuster();
}

function copierSelection() {
  const texte = term.getSelection();
  if (!texte) return;
  P.ecrirePressePapiers(texte);
  term.clearSelection();
  toast('Copié.', 'ok');
}

async function coller() {
  const r = await P.lirePressePapiers();
  if (r && r.ok && r.texte) term.paste(r.texte);
  term.focus();
}

let attenteAjustement = null;
function planifierAjustement() {
  if (attenteAjustement) clearTimeout(attenteAjustement);
  attenteAjustement = setTimeout(ajuster, 40);
}

function ajuster() {
  attenteAjustement = null;
  if (!term || !fit) return;
  const zone = $('terminal');
  if (zone.clientWidth < 50 || zone.clientHeight < 30) return;
  const avant = `${term.cols}x${term.rows}`;
  try {
    fit.fit();
  } catch {
    return;
  }
  if (`${term.cols}x${term.rows}` !== avant) P.redimensionnerTerminal(term.cols, term.rows);
}

function majPastilleTerminal(actif) {
  etatUi.terminalActif = actif;
  const p = $('etat-terminal');
  p.innerHTML = '';
  const pt = document.createElement('span');
  pt.className = `point ${actif ? 'vert' : 'gris'}`;
  const tx = document.createElement('span');
  tx.textContent = actif ? 'actif' : 'arrêté';
  p.append(pt, tx);
}

async function demarrerTerminal() {
  if (!term) return;
  ajuster();
  const r = await P.demarrerTerminal(term.cols, term.rows);
  majPastilleTerminal(Boolean(r && r.ok));
  if (!r || !r.ok) {
    term.writeln(`\x1b[33m${(r && r.message) || 'Le terminal n\'a pas démarré.'}\x1b[0m`);
    resultat(r);
  }
  term.focus();
}

async function redemarrerTerminal() {
  if (!term) return;
  if (ongletActif !== 'terminal') afficherOnglet('terminal');
  term.reset();
  await demarrerTerminal();
  if (etatUi.terminalActif) toast('Terminal redémarré.', 'ok');
}

P.surDonneesTerminal((d) => {
  if (term) term.write(d);
});

P.surSortieTerminal((info) => {
  majPastilleTerminal(false);
  if (term) {
    const code = info && typeof info.code === 'number' ? ` (code ${info.code})` : '';
    term.writeln('');
    term.writeln(`\x1b[90m— Le terminal s'est fermé${code}. Redémarrer ou Ctrl+Maj+R pour relancer Claude Code. —\x1b[0m`);
  }
});

// ---------- Demandes à Claude ----------

function prefixeJeu(phrase) {
  if (etatUi.jeu) return `Dans le jeu ${etatUi.jeu}, ${phrase}`;
  return phrase.charAt(0).toUpperCase() + phrase.slice(1);
}

const DEMANDES = {
  playtest: () => prefixeJeu('lance un playtest dans Studio via le MCP, lis la console et fais une capture. Résume ce qui marche et les erreurs.'),
  capture: () => 'Fais une capture de la vue Studio (screen_capture) et décris ce qu\'on voit.',
  console: () => 'Lis la console Studio (get_console_output) et explique les erreurs et warnings.',
  'verifier-blender': () => 'Vérifie la connexion au MCP Blender (/mcp, puis un appel en lecture) et donne les vrais noms des outils.',
  'verifier-setup': () => '/verifier-setup',
};

const CREER = {
  ui: 'crée une interface : ',
  vfx: 'crée un effet visuel : ',
  animation: 'crée une animation : ',
  modele: 'crée un modèle 3D : ',
  systeme: 'code un système : ',
};

async function envoyerAClaude(texte) {
  if (!etatUi.terminalActif) {
    toast('Le terminal n\'est pas démarré : clique sur Redémarrer.', 'erreur');
    return false;
  }
  const ok = resultat(await P.envoyerAClaude(texte));
  // Claude répond (et demande parfois une permission) dans le terminal.
  if (ok) afficherOnglet('terminal');
  else if (term && ongletActif === 'terminal') term.focus();
  return ok;
}

// ---------- Onglets : Terminal | Carte du code ----------

function afficherOnglet(nom, focusTerminal = true) {
  const carte = nom === 'carte';
  ongletActif = carte ? 'carte' : 'terminal';
  // Le terminal reste démarré quand il est caché : seul l'affichage change.
  $('vue-terminal').hidden = carte;
  $('vue-carte').hidden = !carte;
  $('actions-terminal').hidden = carte;
  for (const [id, actif] of [
    ['onglet-terminal', !carte],
    ['onglet-carte', carte],
  ]) {
    $(id).classList.toggle('actif', actif);
    $(id).setAttribute('aria-selected', String(actif));
    $(id).tabIndex = actif ? 0 : -1;
  }
  if (carte) {
    rafraichirCarte(false);
  } else {
    // Réajuste xterm à la zone redevenue visible.
    requestAnimationFrame(() => {
      ajuster();
      if (term && focusTerminal) term.focus();
    });
  }
}

$('onglet-terminal').addEventListener('click', () => afficherOnglet('terminal'));
$('onglet-carte').addEventListener('click', () => afficherOnglet('carte'));
$('onglet-terminal').closest('[role="tablist"]').addEventListener('keydown', (e) => {
  if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
  e.preventDefault();
  afficherOnglet(ongletActif === 'carte' ? 'terminal' : 'carte', false);
  $(ongletActif === 'carte' ? 'onglet-carte' : 'onglet-terminal').focus();
});

// ---------- Carte du code (Graphify) ----------

const carteUi = {
  etat: null,
  jeuSuivi: null, // jeu transmis au processus principal (null : pas encore)
  urlChargee: '',
  rapportOuvert: false,
};

// Demande à Claude : la sortie de /graphify finit dans jeux/<Jeu>/graphify-out (ou graphify-out/ du panel).
function demandeGraphify(maj) {
  const jeu = etatUi.jeu;
  const option = maj ? ' --update' : '';
  if (!jeu) return `Lance /graphify .${option} à la racine du panel : la sortie reste dans ./graphify-out.`;
  const mettreDeCote = 'si ./graphify-out existe déjà à la racine du panel (carte du panel), renomme-le en graphify-out.panel';
  if (maj) {
    return (
      `Lance /graphify jeux/${jeu} --update depuis la racine du panel. Avant, ${mettreDeCote}, puis déplace jeux/${jeu}/graphify-out ` +
      `vers ./graphify-out (il contient le manifeste de --update). À la fin, remets ./graphify-out dans jeux/${jeu}/graphify-out, ` +
      'puis graphify-out.panel en ./graphify-out s\'il existe.'
    );
  }
  return (
    `Lance /graphify jeux/${jeu} depuis la racine du panel. Avant, ${mettreDeCote}. À la fin, déplace le dossier graphify-out produit ` +
    `vers jeux/${jeu}/graphify-out (remplace l'ancien), puis remets graphify-out.panel en ./graphify-out s'il existe.`
  );
}

async function rafraichirCarte(recharger) {
  let e = null;
  try {
    e = await P.etatCarte(etatUi.jeu);
  } catch (err) {
    erreursPage.push(`carte : ${err.message}`);
  }
  carteUi.jeuSuivi = etatUi.jeu;
  rendreCarte(e, recharger);
}

// Prévient le processus principal quand le jeu choisi change (il surveille alors ce jeu).
function suivreJeuCarte() {
  if (carteUi.jeuSuivi === etatUi.jeu) return;
  rafraichirCarte(false);
}

function libelleSource(e) {
  const zone = $('carte-source');
  zone.textContent = '';
  const fort = document.createElement('strong');
  let suite = '';
  if (!e || !e.panel) {
    fort.textContent = 'Aucun dossier panel';
  } else if (e.source === 'jeu') {
    fort.textContent = `Carte de ${e.jeu}`;
    suite = ` · jeux/${e.jeu}/graphify-out`;
  } else if (e.source === 'panel') {
    fort.textContent = 'Carte du panel';
    suite = e.jeu ? ` · ${e.jeu} n'a pas encore de carte` : ' · graphify-out/';
  } else {
    fort.textContent = e.jeu ? `${e.jeu} : pas encore de carte` : 'Pas encore de carte';
  }
  zone.append(fort, document.createTextNode(suite));
  if (e && e.maj) {
    const h = new Date(e.maj).toLocaleString('fr-FR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
    zone.append(document.createTextNode(` · ${h}`));
  }
  zone.title = zone.textContent;
}

function rendreCarte(e, recharger) {
  const a = e && e.ok ? e : null;
  carteUi.etat = a;
  libelleSource(a);
  const cible = etatUi.jeu ? 'jeu' : 'panel';
  $('btn-carte-generer').disabled = !(a && a.panel);
  $('btn-carte-vide-generer').disabled = !(a && a.panel);
  $('btn-carte-maj').disabled = !(a && a.source === cible && a.json);
  $('btn-carte-rapport').disabled = !(a && a.rapport);
  $('btn-carte-ouvrir').disabled = !(a && a.html);
  $('btn-carte-recharger').disabled = !(a && a.panel);
  $('btn-carte-generer').title = etatUi.jeu ? `Demande à Claude : /graphify jeux/${etatUi.jeu}` : 'Demande à Claude : /graphify sur tout le panel';

  const cadre = $('carte-cadre');
  const avecGraphe = Boolean(a && a.html && a.url);
  cadre.hidden = !avecGraphe;
  $('carte-vide').hidden = avecGraphe;
  if (avecGraphe) {
    // Chargé seulement onglet visible ; ?v= force le rechargement après une réécriture.
    const url = `${a.url}?v=${Math.round(a.maj)}`;
    if (ongletActif === 'carte' && (recharger || url !== carteUi.urlChargee)) {
      cadre.src = url;
      carteUi.urlChargee = url;
    }
  } else {
    if (carteUi.urlChargee) {
      cadre.src = 'about:blank';
      carteUi.urlChargee = '';
    }
    rendreCarteVide(a);
  }

  if (!(a && a.rapport)) fermerRapport();
  else if (carteUi.rapportOuvert) chargerRapport();
}

function rendreCarteVide(a) {
  const jeu = etatUi.jeu;
  let titre = jeu ? `Pas encore de carte pour ${jeu}` : 'Pas encore de carte du panel';
  let detail = jeu
    ? `Générer demande à Claude de lancer /graphify sur jeux/${jeu} ; la carte arrive dans jeux/${jeu}/graphify-out/.`
    : 'Aucun jeu choisi : Générer lance /graphify sur tout le dossier du panel (sortie dans graphify-out/). Choisis un jeu à gauche pour sa carte à lui.';
  if (!a || !a.panel) {
    titre = 'Choisis d\'abord le dossier Roblox-Dev-Panel';
    detail = 'Roue dentée en haut à droite.';
  } else if (a.source && !a.html) {
    titre = 'Pas de graph.html';
    detail = 'Graphify a écrit le rapport sans la page interactive (graphe de plus de 5000 nœuds, ou --no-viz) : ouvre le Rapport.';
  }
  $('carte-vide-titre').textContent = titre;
  $('carte-vide-detail').textContent = detail;
}

// Markdown minimal (titres, puces, blocs de code) : uniquement textContent, jamais innerHTML.
function rendreRapport(texte) {
  const zone = $('rapport-texte');
  zone.textContent = '';
  const nettoyer = (t) => t.replace(/\*\*(.+?)\*\*/g, '$1').replace(/`([^`]+)`/g, '$1');
  let liste = null;
  let bloc = null;
  for (const brute of String(texte).split(/\r?\n/)) {
    if (/^\s*```/.test(brute)) {
      liste = null;
      if (bloc) {
        bloc = null;
      } else {
        bloc = document.createElement('pre');
        zone.appendChild(bloc);
      }
      continue;
    }
    if (bloc) {
      bloc.textContent += `${brute}\n`;
      continue;
    }
    const ligne = brute.trimEnd();
    if (ligne.trim() === '' || /^\s*\|?\s*:?-{3,}/.test(ligne)) {
      liste = null;
      continue;
    }
    const titre = /^(#{1,6})\s+(.*)$/.exec(ligne);
    if (titre) {
      liste = null;
      const h = document.createElement(`h${Math.min(titre[1].length + 2, 6)}`);
      h.textContent = nettoyer(titre[2]);
      zone.appendChild(h);
      continue;
    }
    const puce = /^\s*(?:[-*+]|\d+[.)])\s+(.*)$/.exec(ligne);
    if (puce) {
      if (!liste) {
        liste = document.createElement('ul');
        zone.appendChild(liste);
      }
      const li = document.createElement('li');
      li.textContent = nettoyer(puce[1]);
      liste.appendChild(li);
      continue;
    }
    liste = null;
    const p = document.createElement('p');
    p.textContent = nettoyer(ligne.trim());
    zone.appendChild(p);
  }
}

async function chargerRapport() {
  const r = await P.rapportCarte();
  if (!r || !r.ok) {
    fermerRapport();
    resultat(r);
    return;
  }
  rendreRapport(r.texte || '');
}

function fermerRapport() {
  carteUi.rapportOuvert = false;
  $('carte-rapport').hidden = true;
  $('btn-carte-rapport').setAttribute('aria-pressed', 'false');
}

async function genererCarte(maj) {
  if (!carteUi.etat || !carteUi.etat.panel) {
    toast('Choisis d\'abord le dossier Roblox-Dev-Panel.', 'erreur');
    return;
  }
  if (await envoyerAClaude(demandeGraphify(maj))) toast('La carte se rechargera toute seule quand Graphify aura fini.', 'info');
}

$('btn-carte-generer').addEventListener('click', () => genererCarte(false));
$('btn-carte-vide-generer').addEventListener('click', () => genererCarte(false));
$('btn-carte-maj').addEventListener('click', () => genererCarte(true));
$('btn-carte-recharger').addEventListener('click', () => rafraichirCarte(true));
$('btn-carte-ouvrir').addEventListener('click', async () => resultat(await P.ouvrirCarte()));
$('btn-carte-rapport').addEventListener('click', () => {
  if (carteUi.rapportOuvert) {
    fermerRapport();
    return;
  }
  carteUi.rapportOuvert = true;
  $('carte-rapport').hidden = false;
  $('btn-carte-rapport').setAttribute('aria-pressed', 'true');
  chargerRapport();
});

// Graphify a réécrit la carte (surveillance du processus principal) : recharge l'iframe et le rapport.
// Onglet caché : seul l'état est noté, l'iframe se recharge à l'affichage.
P.surCarte((e) => rendreCarte(e, true));

async function preremplir(texte) {
  if (!etatUi.terminalActif) {
    toast('Le terminal n\'est pas démarré : clique sur Redémarrer.', 'erreur');
    return;
  }
  if (resultat(await P.preremplir(texte))) afficherOnglet('terminal');
  else if (term && ongletActif === 'terminal') term.focus();
}

// ---------- Jeux ----------

function choisirJeu(nom) {
  etatUi.jeu = nom;
  P.memoriserJeu(nom);
  rendreJeux();
}

function rendreJeux() {
  const liste = $('liste-jeux');
  liste.innerHTML = '';
  for (const j of etatUi.jeux) {
    const li = document.createElement('li');
    li.setAttribute('role', 'option');
    li.tabIndex = 0;
    if (j.nom === etatUi.jeu) {
      li.classList.add('choisi');
      li.setAttribute('aria-selected', 'true');
    }
    li.innerHTML = '<svg><use href="#i-jeu" /></svg>';
    const titre = document.createElement('span');
    titre.className = 'titre-jeu';
    titre.textContent = j.nom;
    const place = document.createElement('span');
    place.className = `etiquette-place ${j.place ? 'ok' : ''}`;
    place.textContent = j.place ? '.rbxlx' : 'sans place';
    place.title = j.place ? 'La place existe : Ouvrir Studio l\'ouvre directement.' : 'Pas encore de place : File > Save to File dans le dossier du jeu.';
    li.append(titre, place);
    li.addEventListener('click', () => choisirJeu(j.nom === etatUi.jeu ? '' : j.nom));
    li.addEventListener('keydown', (e) => {
      if (e.key === 'Enter' || e.key === ' ') {
        e.preventDefault();
        choisirJeu(j.nom);
      }
    });
    liste.appendChild(li);
  }
  $('nb-jeux').textContent = String(etatUi.jeux.length);
  $('jeux-vide').hidden = etatUi.jeux.length > 0;

  const jeu = etatUi.jeu;
  $('terminal-jeu').textContent = jeu ? `Jeu : ${jeu}` : 'Aucun jeu choisi';
  $('creer-jeu').textContent = jeu ? `pour ${jeu}` : 'aucun jeu choisi';
  $('btn-ouvrir-jeu').disabled = !jeu;
  const info = etatUi.jeux.find((j) => j.nom === jeu);
  $('btn-studio').title = info && info.place ? `Ouvre jeux/${jeu}/${jeu}.rbxlx dans Studio` : 'Lance Roblox Studio';
  suivreJeuCarte();
}

$('form-nouveau').addEventListener('submit', (e) => {
  e.preventDefault();
  const champ = $('nom-jeu');
  const nom = champ.value.trim();
  // Règle du skill /nouveau-jeu : lettres sans accent, chiffres, _ ; une lettre d'abord ; 50 max.
  if (!/^[A-Za-z][A-Za-z0-9_]{0,49}$/.test(nom)) {
    toast('Nom invalide : commence par une lettre, puis lettres sans accent, chiffres ou _ (50 max, sans espace). Ex. ChasseAuTresor', 'erreur');
    champ.focus();
    return;
  }
  if (etatUi.jeux.some((j) => j.nom.toLowerCase() === nom.toLowerCase())) {
    toast(`Le jeu ${nom} existe déjà.`, 'erreur');
    return;
  }
  champ.value = '';
  envoyerAClaude(`/nouveau-jeu ${nom}`);
});

// ---------- Importer un jeu existant (/importer-jeu) ----------

// Le processus principal revalide tout ; ici, seulement des messages rapides.
const NOM_JEU = /^[A-Za-z][A-Za-z0-9_]{0,49}$/;
const importUi = { source: 'fichier', chemin: '', enCours: false, retour: null };

function erreurImport(texte) {
  $('import-erreur').hidden = !texte;
  $('import-erreur').textContent = texte || '';
}

function choisirSourceImport(source) {
  importUi.source = source === 'publie' ? 'publie' : 'fichier';
  for (const b of document.querySelectorAll('#import-choix [data-source]')) {
    const actif = b.dataset.source === importUi.source;
    b.classList.toggle('actif', actif);
    b.setAttribute('aria-checked', String(actif));
    b.tabIndex = actif ? 0 : -1;
  }
  $('import-fichier').hidden = importUi.source !== 'fichier';
  $('import-publie').hidden = importUi.source !== 'publie';
  erreurImport('');
}

function ouvrirImport() {
  if (!etatUi.dossier) {
    toast('Choisis d\'abord le dossier Roblox-Dev-Panel.', 'erreur');
    return;
  }
  importUi.retour = document.activeElement;
  importUi.chemin = '';
  const f = $('import-fichier-nom');
  f.textContent = 'Aucun fichier choisi';
  f.title = '';
  f.classList.remove('ok');
  for (const id of ['import-place', 'import-univers', 'import-nom']) $(id).value = '';
  choisirSourceImport('fichier');
  $('import').hidden = false;
  $('btn-import-choisir').focus();
}

function fermerImport() {
  if (importUi.enCours) return;
  $('import').hidden = true;
  const retour = importUi.retour;
  importUi.retour = null;
  if (retour && typeof retour.focus === 'function' && document.contains(retour)) retour.focus();
  else if (term && ongletActif === 'terminal') term.focus();
}

$('btn-importer').addEventListener('click', ouvrirImport);
$('btn-import-annuler').addEventListener('click', fermerImport);
$('import').addEventListener('mousedown', (e) => {
  if (e.target === $('import')) fermerImport();
});
$('import').addEventListener('keydown', (e) => {
  if (e.key === 'Escape') {
    e.preventDefault();
    fermerImport();
  }
});

for (const b of document.querySelectorAll('#import-choix [data-source]')) {
  b.addEventListener('click', () => {
    choisirSourceImport(b.dataset.source);
    $(importUi.source === 'publie' ? 'import-place' : 'btn-import-choisir').focus();
  });
}
// Flèches : passer d'une source à l'autre (groupe radio).
$('import-choix').addEventListener('keydown', (e) => {
  if (!['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown'].includes(e.key)) return;
  e.preventDefault();
  choisirSourceImport(importUi.source === 'fichier' ? 'publie' : 'fichier');
  document.querySelector(`#import-choix [data-source="${importUi.source}"]`).focus();
});

$('btn-import-choisir').addEventListener('click', async () => {
  const r = await P.choisirPlace();
  if (!r || !r.ok) {
    if (!r || !r.annule) erreurImport((r && r.message) || 'Pas de réponse du panel.');
    return;
  }
  importUi.chemin = r.chemin;
  const f = $('import-fichier-nom');
  f.textContent = r.fichier;
  f.title = r.chemin;
  f.classList.add('ok');
  $('import-nom').value = r.nom || '';
  erreurImport('');
  $('import-nom').focus();
  $('import-nom').select();
});

// IDs : chiffres seulement.
for (const id of ['import-place', 'import-univers']) {
  $(id).addEventListener('input', (e) => {
    const v = e.target.value.replace(/\D+/g, '');
    if (v !== e.target.value) e.target.value = v;
  });
}

$('form-import').addEventListener('submit', async (e) => {
  e.preventDefault();
  if (importUi.enCours) return;
  const nom = $('import-nom').value.trim();
  const demande = {
    source: importUi.source,
    nom,
    chemin: importUi.source === 'fichier' ? importUi.chemin : '',
    placeId: $('import-place').value.trim(),
    universeId: $('import-univers').value.trim(),
  };
  let erreur = '';
  let champ = 'import-nom';
  if (demande.source === 'fichier' && !demande.chemin) {
    erreur = 'Choisis d\'abord le fichier de place (.rbxl ou .rbxlx).';
    champ = 'btn-import-choisir';
  } else if (demande.source === 'publie' && !/^[1-9]\d{0,19}$/.test(demande.placeId)) {
    erreur = 'Place ID : un nombre entier (ex. 74265016723074).';
    champ = 'import-place';
  } else if (demande.source === 'publie' && !/^[1-9]\d{0,19}$/.test(demande.universeId)) {
    erreur = 'Universe ID : un nombre entier (ex. 7127583708).';
    champ = 'import-univers';
  } else if (!NOM_JEU.test(nom)) {
    erreur = 'Nom invalide : commence par une lettre, puis lettres sans accent, chiffres ou _ (50 max, sans espace). Ex. MonObby';
  } else if (etatUi.jeux.some((j) => j.nom.toLowerCase() === nom.toLowerCase())) {
    erreur = `Le jeu ${nom} existe déjà : choisis un autre nom.`;
  }
  if (erreur) {
    erreurImport(erreur);
    $(champ).focus();
    return;
  }
  erreurImport('');
  importUi.enCours = true;
  $('btn-import-valider').disabled = true;
  let r = null;
  try {
    r = await P.importerJeu(demande);
  } catch (err) {
    r = { ok: false, message: `Import impossible : ${err.message}` };
  } finally {
    importUi.enCours = false;
    $('btn-import-valider').disabled = false;
  }
  if (!r || !r.ok) {
    const message = (r && r.message) || 'Pas de réponse du panel.';
    erreurImport(message);
    toast(message, 'erreur');
    return;
  }
  importUi.retour = null;
  fermerImport();
  if (Array.isArray(r.jeux)) etatUi.jeux = r.jeux;
  choisirJeu(r.nom);
  toast(r.message, 'ok');
  if (r.avertissement) toast(r.avertissement, 'erreur');
  afficherOnglet('terminal');
});

// ---------- État ----------

const CLASSES_MCP = { ok: 'vert', echec: 'rouge', indisponible: 'rouge', absent: 'rouge', attente: 'orange', desactive: 'gris', inconnu: 'gris' };

function poserPoint(id, classe, attente) {
  const el = $(id);
  el.className = `point ${classe}${attente ? ' attente' : ''}`;
}

function rendreMcp(prefixe, info, verif) {
  const i = info || { etat: 'inconnu', texte: 'inconnu' };
  const enAttente = verif && (i.etat === 'inconnu' || !i.etat);
  poserPoint(`pt-${prefixe}-mcp`, CLASSES_MCP[i.etat] || 'gris', verif);
  $(`tx-${prefixe}-mcp`).textContent = enAttente ? 'vérification…' : i.texte;
  $(`tx-${prefixe}-mcp`).title = i.texte;
}

function rendreProcessus(prefixe, ouvert) {
  poserPoint(`pt-${prefixe}-ouvert`, ouvert === true ? 'vert' : 'gris', false);
  $(`tx-${prefixe}-ouvert`).textContent = ouvert === true ? 'ouvert' : ouvert === false ? 'fermé' : 'inconnu';
}

function rendreOutils(outils) {
  const zone = $('outils');
  zone.innerHTML = '';
  const noms = { rokit: 'Rokit', stylua: 'StyLua', selene: 'Selene' };
  const liste = outils && outils.length ? outils : ['rokit', 'stylua', 'selene'].map((nom) => ({ nom, ok: null, version: '…' }));
  for (const o of liste) {
    const ligne = document.createElement('div');
    ligne.className = 'ligne-etat';
    const signe = document.createElement('span');
    signe.className = o.ok === true ? 'outil-ok' : o.ok === false ? 'outil-ko' : '';
    signe.textContent = o.ok === true ? '✓' : o.ok === false ? '✗' : '·';
    const nom = document.createElement('span');
    nom.className = 'etiquette';
    nom.textContent = noms[o.nom] || o.nom;
    const v = document.createElement('span');
    v.className = 'valeur';
    v.textContent = o.version;
    v.title = o.version;
    ligne.append(signe, nom, v);
    zone.appendChild(ligne);
  }
}

function rendreEtat(e) {
  if (!e) return;
  if (Array.isArray(e.jeux)) {
    etatUi.jeux = e.jeux;
    if (etatUi.jeu && !e.jeux.some((j) => j.nom === etatUi.jeu) && e.panel) {
      etatUi.jeu = '';
    }
    rendreJeux();
  }
  const mcp = e.mcp || {};
  rendreMcp('studio', mcp.studio, e.verificationMcp);
  rendreMcp('blender', mcp.blender, e.verificationMcp);
  const proc = e.processus || {};
  rendreProcessus('studio', proc.studio);
  rendreProcessus('blender', proc.blender);
  rendreOutils(e.outils);
  if (e.maj) {
    const h = new Date(e.maj).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
    $('maj').textContent = e.verificationMcp ? 'vérification MCP…' : `à jour ${h}`;
  }
}

P.surEtat(rendreEtat);

// ---------- Dossier du panel ----------

function majDossier(dossier) {
  etatUi.dossier = dossier || '';
  $('chemin-panel').textContent = dossier || 'Aucun dossier';
  $('btn-dossier-panel').title = dossier ? `${dossier}\nOuvrir dans l'Explorateur` : 'Aucun dossier choisi';
}

function afficherAccueil(config) {
  const zone = $('suggestions');
  zone.innerHTML = '';
  const sugg = (config && config.suggestions) || { defaut: '', trouves: [] };
  for (const chemin of sugg.trouves || []) {
    const b = document.createElement('button');
    b.className = 'btn';
    b.innerHTML = '<svg><use href="#i-dossier" /></svg>';
    const t = document.createElement('span');
    t.textContent = `Utiliser ${chemin}`;
    b.appendChild(t);
    b.addEventListener('click', () => appliquerDossier(P.utiliserDossier(chemin)));
    zone.appendChild(b);
  }
  const err = config && config.erreurDossier;
  $('accueil-erreur').hidden = !err;
  $('accueil-erreur').textContent = err ? `Dossier enregistré inutilisable : ${err}` : '';
  $('accueil-defaut').textContent = sugg.defaut ? `Emplacement conseillé : ${sugg.defaut}` : '';
  $('accueil').hidden = false;
}

async function appliquerDossier(promesse) {
  const r = await promesse;
  if (!r || !r.ok) {
    if (r && !r.annule) {
      $('accueil-erreur').hidden = $('accueil').hidden;
      $('accueil-erreur').textContent = r.message;
    }
    resultat(r);
    return;
  }
  majDossier(r.dossier);
  $('accueil').hidden = true;
  toast(r.message, 'ok');
  // Le processus principal a arrêté l'ancien terminal : on le relance dans le nouveau dossier.
  if (term && etatUi.config && etatUi.config.terminalDisponible) {
    term.reset();
    await demarrerTerminal();
  }
}

// ---------- Boutons ----------

$('btn-choisir').addEventListener('click', () => appliquerDossier(P.choisirDossier()));
$('btn-reglages').addEventListener('click', () => appliquerDossier(P.choisirDossier()));
$('btn-dossier-panel').addEventListener('click', async () => resultat(await P.ouvrirDossier(''), true));
$('btn-ouvrir-panel').addEventListener('click', async () => resultat(await P.ouvrirDossier(''), true));
$('btn-ouvrir-jeu').addEventListener('click', async () => resultat(await P.ouvrirDossier(etatUi.jeu), true));
$('btn-studio').addEventListener('click', async () => resultat(await P.ouvrirStudio(etatUi.jeu)));
$('btn-blender').addEventListener('click', async () => resultat(await P.ouvrirBlender()));
$('btn-redemarrer').addEventListener('click', () => redemarrerTerminal());
$('btn-effacer').addEventListener('click', () => {
  if (term) {
    term.clear();
    term.focus();
  }
});
$('btn-actualiser').addEventListener('click', async () => {
  const b = $('btn-actualiser');
  b.disabled = true;
  try {
    const r = await P.actualiser(true);
    rendreEtat(r);
    resultat(r);
  } finally {
    b.disabled = false;
  }
});

if (P.plateforme === 'win32') {
  $('btn-arranger').addEventListener('click', async () => resultat(await P.arrangerFenetres()));
} else {
  $('btn-arranger').hidden = true;
}

for (const b of document.querySelectorAll('[data-demande]')) {
  b.addEventListener('click', () => {
    const f = DEMANDES[b.dataset.demande];
    if (f) envoyerAClaude(f());
  });
}
for (const b of document.querySelectorAll('[data-creer]')) {
  b.addEventListener('click', () => {
    const phrase = CREER[b.dataset.creer];
    if (phrase) preremplir(prefixeJeu(phrase));
  });
}

// Ctrl+Maj+R hors du terminal.
document.addEventListener(
  'keydown',
  (e) => {
    if ((e.ctrlKey || e.metaKey) && e.shiftKey && !e.altKey && e.key.toLowerCase() === 'r') {
      e.preventDefault();
      e.stopPropagation();
      redemarrerTerminal();
    }
  },
  true,
);

// ---------- Autotest (CI) ----------

async function autotest() {
  const r = {
    xterm: typeof window.Terminal === 'function',
    fit: Boolean(fit),
    liens: Boolean(window.WebLinksAddon && window.WebLinksAddon.WebLinksAddon),
    css: false,
    styles: false,
    ecriture: false,
    colonnes: 0,
    lignes: 0,
    carte: false,
    import: false,
    erreurs: erreursPage,
  };
  try {
    const ta = document.querySelector('#terminal .xterm-helper-textarea');
    r.css = Boolean(ta) && getComputedStyle(ta).position === 'absolute';
    r.styles = getComputedStyle($('barre')).display === 'flex';
    r.carte = $('carte-cadre').getAttribute('sandbox') === 'allow-scripts' && $('vue-carte').hidden;
    // Fenêtre d'import présente, fermée au démarrage, avec ses deux sources.
    r.import = Boolean($('btn-importer')) && $('import').hidden && document.querySelectorAll('#import-choix [data-source]').length === 2;
    if (term) {
      ajuster();
      await new Promise((ok) => term.write('autotest-xterm é\r\n', ok));
      const tampon = term.buffer.active;
      for (let i = 0; i < tampon.length && !r.ecriture; i++) {
        const ligne = tampon.getLine(i);
        r.ecriture = Boolean(ligne) && ligne.translateToString(true).includes('autotest-xterm é');
      }
      r.colonnes = term.cols;
      r.lignes = term.rows;
    }
  } catch (e) {
    erreursPage.push(`autotest : ${e.message}`);
  }
  P.rapportAutotest(r);
}

// ---------- Démarrage ----------

async function demarrer() {
  let config;
  try {
    config = await P.config();
  } catch (e) {
    toast(`Configuration illisible : ${e.message}`, 'erreur');
    config = null;
  }
  etatUi.config = config;
  if (config && config.version) $('version').textContent = `v${config.version}`;
  majDossier(config && config.dossier);
  etatUi.jeu = (config && config.jeu) || '';

  creerTerminal(config);
  majPastilleTerminal(false);
  rendreOutils([]);
  rafraichirCarte(false);

  try {
    rendreEtat(await P.etat());
  } catch {
    // l'état arrivera par l'événement
  }

  if (config && !config.terminalDisponible && term) {
    term.writeln(`\x1b[33mLe terminal intégré n'a pas pu se charger : ${config.erreurTerminal}\x1b[0m`);
    term.writeln('\x1b[90mLes autres fonctions du panel restent disponibles.\x1b[0m');
  }

  if (config && config.autotest) autotest();

  if (!config || !config.dossier) {
    afficherAccueil(config);
    return;
  }
  // Laisse la mise en page se stabiliser avant de mesurer le terminal.
  requestAnimationFrame(() => {
    setTimeout(() => {
      if (config.terminalDisponible) demarrerTerminal();
    }, 60);
  });
}

demarrer();
