'use strict';

// Interface du panel : terminal xterm.js, carte du code (Graphify), roadmap, jeux, état des outils, actions.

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

// ---------- Onglets : Terminal | Carte du code | Roadmap ----------

const ONGLETS = ['terminal', 'carte', 'roadmap'];

function afficherOnglet(nom, focusTerminal = true) {
  ongletActif = ONGLETS.includes(nom) ? nom : 'terminal';
  // Le terminal reste démarré quand il est caché : seul l'affichage change.
  for (const o of ONGLETS) {
    const actif = o === ongletActif;
    $(`vue-${o}`).hidden = !actif;
    $(`onglet-${o}`).classList.toggle('actif', actif);
    $(`onglet-${o}`).setAttribute('aria-selected', String(actif));
    $(`onglet-${o}`).tabIndex = actif ? 0 : -1;
  }
  $('actions-terminal').hidden = ongletActif !== 'terminal';
  if (ongletActif === 'carte') {
    rafraichirCarte(false);
  } else if (ongletActif === 'roadmap') {
    rafraichirRoadmap();
  } else {
    // Réajuste xterm à la zone redevenue visible.
    requestAnimationFrame(() => {
      ajuster();
      if (term && focusTerminal) term.focus();
    });
  }
  majChronos();
}

for (const o of ONGLETS) $(`onglet-${o}`).addEventListener('click', () => afficherOnglet(o));
$('onglet-terminal').closest('[role="tablist"]').addEventListener('keydown', (e) => {
  const i = ONGLETS.indexOf(ongletActif);
  let cible = '';
  if (e.key === 'ArrowLeft') cible = ONGLETS[(i + ONGLETS.length - 1) % ONGLETS.length];
  else if (e.key === 'ArrowRight') cible = ONGLETS[(i + 1) % ONGLETS.length];
  else if (e.key === 'Home') cible = ONGLETS[0];
  else if (e.key === 'End') cible = ONGLETS[ONGLETS.length - 1];
  if (!cible) return;
  e.preventDefault();
  afficherOnglet(cible, false);
  $(`onglet-${cible}`).focus();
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

// ---------- Roadmap ----------
// Tout est calculé par le processus principal ; ici, uniquement de l'affichage (textContent, jamais innerHTML).

const roadmapUi = {
  etat: null,
  jeuSuivi: null, // jeu transmis au processus principal (null : pas encore)
  ouvertes: new Set(), // étapes dépliées (gardées entre deux rendus)
  minuterie: null,
};

const STATUTS = {
  a_faire: { texte: 'À faire', classe: 'a-faire' },
  en_cours: { texte: 'En cours', classe: 'en-cours' },
  terminee: { texte: 'Terminée', classe: 'terminee' },
  bloquee: { texte: 'Bloquée', classe: 'bloquee' },
};

// Secondes → « 45 min », « 1 h 15 », « 2 h » (« 20 s » sous la minute).
function duree(secondes) {
  if (typeof secondes !== 'number' || !Number.isFinite(secondes)) return '—';
  const s = Math.max(0, Math.round(secondes));
  if (s < 60) return `${s} s`;
  const min = Math.round(s / 60);
  if (min < 60) return `${min} min`;
  const h = Math.floor(min / 60);
  const m = min % 60;
  return m ? `${h} h ${String(m).padStart(2, '0')}` : `${h} h`;
}
const dureeMin = (min) => duree(min * 60);

// Millisecondes → chronomètre « 4:07 » ou « 1:02:03 ».
function chrono(ms) {
  const t = Math.max(0, Math.floor(ms / 1000));
  const h = Math.floor(t / 3600);
  const m = Math.floor((t % 3600) / 60);
  const s = String(t % 60).padStart(2, '0');
  return h ? `${h}:${String(m).padStart(2, '0')}:${s}` : `${m}:${s}`;
}

const ratioTexte = (r) => `×${Number(r.toFixed(2)).toLocaleString('fr-FR')}`;

// Nombre de tokens compact, à la française : « 950 », « 8,2 k », « 820 k », « 1,2 M », « 15 M », « 1 235 M ».
// Arrondi au plus proche, moitié vers le haut, calculé en entiers (pas de toFixed, qui dépend de l'écriture
// binaire), espace fine insécable entre les milliers : exactement tokens_compacts() de scripts/roadmap.py.
function tokensCompact(n) {
  if (typeof n !== 'number' || !Number.isFinite(n)) return '—';
  const v = Math.max(0, Math.round(n));
  const dixiemes = (d) => (d % 10 ? `${Math.floor(d / 10)},${d % 10}` : String(d / 10));
  if (v < 1000) return String(v);
  if (v < 9950) return `${dixiemes(Math.floor((v + 50) / 100))} k`;
  if (v < 999500) return `${Math.floor((v + 500) / 1000)} k`;
  if (v < 9950000) return `${dixiemes(Math.floor((v + 50000) / 100000))} M`;
  return `${String(Math.floor((v + 500000) / 1e6)).replace(/\B(?=(\d{3})+(?!\d))/g, '\u202f')} M`;
}
const pluriel = (n, mot, motPluriel = `${mot}s`) => `${n} ${n > 1 ? motPluriel : mot}`;
// Écart réel − estimé (s) : « +25 min », « −10 min », « ≈ » sous la minute.
function ecartTexte(s) {
  if (Math.abs(s) < 60) return '≈';
  return `${s < 0 ? '−' : '+'}${duree(Math.abs(s))}`;
}
// Tokens d'un agrégat : « 1,2 M », « non mesuré » (rien de mesuré alors qu'il y a du travail) ou « — » (rien).
function tokensAgregat(a) {
  if (a.tokensMesures > 0) return tokensCompact(a.tokens);
  return a.tokensPartiel ? 'non mesuré' : '—';
}
const dateCourte = (ms) => new Date(ms).toLocaleString('fr-FR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });

// Petit constructeur DOM : el('span', 'classe', 'texte', enfants…).
function el(balise, classe, texte, ...enfants) {
  const n = document.createElement(balise);
  if (classe) n.className = classe;
  if (texte !== undefined && texte !== null && texte !== '') n.textContent = String(texte);
  for (const c of enfants) if (c) n.appendChild(c);
  return n;
}

function icone(id) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  const use = document.createElementNS('http://www.w3.org/2000/svg', 'use');
  use.setAttribute('href', `#${id}`);
  svg.appendChild(use);
  svg.setAttribute('aria-hidden', 'true');
  return svg;
}

function barre(pourcentage, classe, libelle) {
  const b = el('div', `rm-barre ${classe || ''}`);
  b.setAttribute('role', 'progressbar');
  b.setAttribute('aria-valuemin', '0');
  b.setAttribute('aria-valuemax', '100');
  b.setAttribute('aria-valuenow', String(pourcentage));
  if (libelle) b.setAttribute('aria-label', libelle);
  const r = el('span');
  r.style.width = `${Math.max(0, Math.min(100, pourcentage))}%`;
  b.appendChild(r);
  return b;
}

function pilule(statut) {
  const s = STATUTS[statut] || STATUTS.a_faire;
  return el('span', `rm-pill ${s.classe}`, s.texte);
}

async function rafraichirRoadmap() {
  let e = null;
  try {
    e = await P.etatRoadmap(etatUi.jeu);
  } catch (err) {
    erreursPage.push(`roadmap : ${err.message}`);
  }
  roadmapUi.jeuSuivi = etatUi.jeu;
  rendreRoadmap(e);
}

// Prévient le processus principal quand le jeu choisi change (il surveille alors sa roadmap).
function suivreJeuRoadmap() {
  if (roadmapUi.jeuSuivi === etatUi.jeu) return;
  roadmapUi.ouvertes.clear();
  rafraichirRoadmap();
}

// Étape active de ce jeu, sinon première étape en cours (en pause), sinon prochaine étape prête.
function etapeAMettreEnAvant(e) {
  const etapes = e.roadmap.etapes;
  const actif = e.actif && e.actif.jeu === e.jeu ? etapes.find((x) => x.id === e.actif.etape) : null;
  if (actif) return { etape: actif, mode: 'active' };
  const enCours = etapes.find((x) => x.statut === 'en_cours');
  if (enCours) return { etape: enCours, mode: 'pause' };
  const prochaine = etapes.find((x) => x.pret);
  if (prochaine) return { etape: prochaine, mode: 'prochaine' };
  return null;
}

// Temps de travail net (ms) de Claude sur [debut, fin] : la durée moins le chevauchement avec les attentes de
// l'utilisateur (paires [début, fin] en ms ; attente en cours = [attenteDepuis, fin], 0 si aucune), attentes
// fusionnées avant la mesure. Fonction pure (pas de DOM) : même règle que le crédit de scripts/roadmap.py,
// jumelle de travailNetMs dans main.js ; vérifiée par l'autotest (CAS_ATTENTES).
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

// Réel « en direct » d'une étape : mesuré + tour de Claude en cours si elle est active, compté comme le hook
// de fin de tour (scripts/roadmap.py) : depuis max(début du tour, activation de l'étape), moins les attentes de
// l'utilisateur (permission, question, plan) ; pendant une attente, les compteurs s'arrêtent.
function estActive(e, etape) {
  return Boolean(e.actif && e.actif.jeu === e.jeu && e.actif.etape === etape.id);
}
function tourEnCours(e) {
  const t = e.travail && e.travail.actif ? e.travail.tour : null;
  return t && Number.isFinite(t.debut) && t.debut > 0 ? t : null;
}
// Temps net du tour en cours depuis `debut` (ms) jusqu'à maintenant.
function netDuTour(e, debut) {
  const t = tourEnCours(e);
  return t ? travailNetMs(debut, Date.now(), t.attentes, t.attenteDepuis) : 0;
}
function reelEnDirect(e, etape) {
  const base = etape.reelS || 0;
  const t = tourEnCours(e);
  if (!t || !estActive(e, etape)) return base;
  return base + netDuTour(e, Math.max(t.debut, (e.actif && e.actif.depuis) || 0)) / 1000;
}
const travailDuTour = (e) => {
  const t = tourEnCours(e);
  return t ? netDuTour(e, t.debut) : 0;
};

// Zones mises à jour chaque seconde (chronomètres) sans tout reconstruire : data-direct = reel (étape active),
// travail (chrono du tour, attentes exclues) ou attente (durée de l'attente en cours).
function marquerDirect(n, e, etape) {
  if (estActive(e, etape) && tourEnCours(e)) {
    n.dataset.direct = 'reel';
    n.dataset.etape = etape.id;
  }
  return n;
}
function chronoDirect(e) {
  const attente = e.travail.enAttente && e.travail.attenteDepuis > 0;
  const c = el('span', 'rm-chrono', chrono(attente ? Date.now() - e.travail.attenteDepuis : travailDuTour(e)));
  c.dataset.direct = attente ? 'attente' : 'travail';
  return c;
}
// « Claude travaille » (point vert) ou « Claude attend ta réponse » (point orange, durée de l'attente).
function etatClaude(e) {
  const attente = e.travail.enAttente && e.travail.attenteDepuis > 0;
  const point = el('span', `point ${attente ? 'orange' : 'vert'} attente`);
  const texte = el('span', attente ? 'rm-attend' : '', attente ? 'Claude attend ta réponse' : 'Claude travaille');
  if (attente) texte.title = 'Permission, question ou plan à valider : ce temps n\'est pas compté.';
  return [point, texte, chronoDirect(e)];
}

function majChronos() {
  const e = roadmapUi.etat;
  const vivant = ongletActif === 'roadmap' && e && e.travail && e.travail.actif;
  if (vivant && !roadmapUi.minuterie) roadmapUi.minuterie = setInterval(majChronos, 1000);
  if (!vivant && roadmapUi.minuterie) {
    clearInterval(roadmapUi.minuterie);
    roadmapUi.minuterie = null;
  }
  if (!vivant) return;
  const etapes = (e.roadmap && e.roadmap.etapes) || [];
  for (const n of document.querySelectorAll('#vue-roadmap [data-direct]')) {
    if (n.dataset.direct === 'attente') n.textContent = chrono(Date.now() - (e.travail.attenteDepuis || Date.now()));
    else if (n.dataset.direct === 'travail') n.textContent = chrono(travailDuTour(e));
    else {
      const etape = etapes.find((x) => x.id === n.dataset.etape);
      if (etape) n.textContent = duree(reelEnDirect(e, etape));
    }
  }
}

async function demanderRoadmap(type, etape = '') {
  if (!etatUi.terminalActif) {
    toast('Le terminal n\'est pas démarré : clique sur Redémarrer.', 'erreur');
    return;
  }
  const ok = resultat(await P.demandeRoadmap({ type, jeu: etatUi.jeu, etape }));
  // Claude répond (et demande parfois une permission) dans le terminal.
  if (ok) afficherOnglet('terminal');
}

function libelleRoadmap(e) {
  const zone = $('roadmap-source');
  zone.textContent = '';
  const fort = document.createElement('strong');
  let suite = '';
  if (!e || !e.panel) fort.textContent = 'Aucun dossier panel';
  else if (!e.jeu) fort.textContent = 'Aucun jeu choisi';
  else if (!e.existe) fort.textContent = `${e.jeu} : pas encore de roadmap`;
  else {
    fort.textContent = `Roadmap de ${e.jeu}`;
    suite = ` · jeux/${e.jeu}/ROADMAP.json`;
  }
  zone.append(fort, document.createTextNode(suite));
  if (e && e.maj) zone.append(document.createTextNode(` · ${dateCourte(e.maj)}`));
  zone.title = zone.textContent;
}

function rendreRoadmap(e) {
  const a = e && e.ok ? e : null;
  roadmapUi.etat = a;
  libelleRoadmap(a);
  const avecJeu = Boolean(a && a.panel && a.jeu);
  const lisible = Boolean(a && a.roadmap && a.resume);
  $('btn-roadmap-maj').disabled = !(avecJeu && a.existe);
  $('btn-roadmap-ouvrir').disabled = !(avecJeu && a.existe);
  $('btn-roadmap-recharger').disabled = !(a && a.panel);
  $('btn-roadmap-generer').disabled = !avecJeu;

  // Pastille de l'onglet : pourcentage du jeu choisi.
  const pastille = $('roadmap-pastille');
  pastille.hidden = !lisible;
  pastille.textContent = lisible ? `${a.resume.pourcentage} %` : '';

  $('roadmap-contenu').hidden = !lisible;
  $('roadmap-vide').hidden = lisible;
  if (lisible) rendreContenuRoadmap(a);
  else rendreRoadmapVide(a);
  majChronos();
}

function rendreRoadmapVide(a) {
  let titre = 'Pas encore de roadmap';
  let detail = '';
  let generer = true;
  if (!a || !a.panel) {
    titre = 'Choisis d\'abord le dossier Roblox-Dev-Panel';
    detail = 'Roue dentée en haut à droite.';
    generer = false;
  } else if (!a.jeu) {
    titre = 'Choisis un jeu';
    detail = 'Chaque jeu a sa propre roadmap : choisis-le dans la liste à gauche.';
    generer = false;
  } else if (a.existe) {
    titre = 'ROADMAP.json illisible';
    detail = `${a.jeu} : ${a.erreur || 'contenu invalide'}. Ouvre le fichier pour le corriger, ou Mettre à jour pour que Claude le répare.`;
    generer = false;
  } else {
    titre = `Pas encore de roadmap pour ${a.jeu}`;
    detail = `Générer demande à Claude de lire NOTES.md et le code de ${a.jeu}, puis d'écrire jeux/${a.jeu}/ROADMAP.json.`;
  }
  $('roadmap-vide-titre').textContent = titre;
  $('roadmap-vide-detail').textContent = detail;
  $('roadmap-vide-detail').classList.toggle('erreur', Boolean(a && a.existe && !a.roadmap));
  $('btn-roadmap-generer').hidden = !generer;
}

function rendreContenuRoadmap(e) {
  const zone = $('roadmap-contenu');
  // Garde le focus et le défilement à travers la reconstruction.
  const focus = document.activeElement && zone.contains(document.activeElement) ? document.activeElement.dataset.cle : '';
  const defilement = zone.scrollTop;
  zone.textContent = '';
  zone.append(enteteRoadmap(e));
  if (e.resume.paliers.length) zone.append(tableauPaliers(e));
  const avant = carteEnAvant(e);
  if (avant) zone.append(avant);
  if (e.roadmap.avertissements.length) zone.append(avertissementsRoadmap(e.roadmap.avertissements));
  for (const bloc of phasesRoadmap(e)) zone.append(bloc);
  if (e.roadmap.etapes.length === 0) zone.append(el('p', 'vide rm-sans-etape', 'Aucune étape : Mettre à jour demande à Claude de découper le jeu en étapes.'));
  zone.scrollTop = defilement;
  if (focus) {
    const cible = zone.querySelector(`[data-cle="${CSS.escape(focus)}"]`);
    if (cible) cible.focus();
  }
}

function enteteRoadmap(e) {
  const r = e.resume;
  const tete = el('div', 'rm-tete');
  const texte = el('div', 'rm-tete-texte', null, el('div', 'rm-surtitre', 'Roadmap'), el('h2', 'rm-jeu', e.jeu));
  if (e.roadmap.objectif) texte.append(el('p', 'rm-objectif', e.roadmap.objectif));
  const pct = el('div', 'rm-pct', null, el('span', 'rm-pct-valeur', String(r.pourcentage)), el('span', 'rm-pct-signe', '%'));
  pct.append(el('span', 'rm-pct-legende', 'du jeu terminé'));
  pct.title = `Pourcentage pondéré par les estimations : ${dureeMin(r.estimeTermineMin)} terminées sur ${dureeMin(r.estimeTotalMin)}.`;
  tete.append(texte, pct);

  const bloc = el('section', 'rm-resume', null, tete, barre(r.pourcentage, 'grande', `Avancement de ${e.jeu}`));

  // « X/Y étapes · estimé total … · réel mesuré … (tours … · workflows …) · reste ajusté ~… (ratio ×1,3) »
  const t = r.totaux;
  const ligne = el('p', 'rm-ligne-resume');
  const decoupe = t.reelWorkflowsS > 0 ? ` (tours ${duree(t.reelToursS)} · workflows ${duree(t.reelWorkflowsS)})` : '';
  const morceaux = [
    `${r.compte.terminee}/${r.total} étapes`,
    `estimé total ${dureeMin(r.estimeTotalMin)}`,
    `réel mesuré ${duree(r.reelMesureS)}${decoupe}${r.nonMesurees ? ` (${r.nonMesurees} non mesurée${r.nonMesurees > 1 ? 's' : ''})` : ''}`,
    r.ratio === null ? `reste ~${dureeMin(r.resteMin)} (pas encore de mesure pour ajuster)` : `reste ajusté ~${dureeMin(r.resteAjusteMin)} (ratio ${ratioTexte(r.ratio)})`,
  ];
  ligne.textContent = morceaux.join(' · ');
  ligne.title =
    'Temps de travail de Claude, pas le tien. Ratio = réel / estimé sur les étapes terminées et mesurées de tous les jeux ' +
    `(${e.calibration.jeux} roadmap${e.calibration.jeux > 1 ? 's' : ''}).`;
  bloc.append(ligne);

  // « 1,2 M tokens (partiel) · 3 workflows · 12 tours · 450 k tokens / h réelle · reste ~590 k tokens »
  const lt = el('p', 'rm-ligne-resume rm-ligne-tokens');
  // Même règle que tokensAgregat et que la CLI : « non mesurés » seulement s'il manque une mesure, sinon « 0 tokens ».
  const fort = el('strong', '', t.tokensMesures > 0 || !t.tokensPartiel ? `${tokensCompact(t.tokens)} tokens` : 'tokens non mesurés');
  lt.append(fort);
  if (t.tokensMesures > 0 && t.tokensPartiel) lt.append(el('span', 'rm-partiel', 'partiel'));
  const suite = [pluriel(t.nbWorkflows, 'workflow'), pluriel(t.nbTours, 'tour')];
  if (r.tokensParHeure !== null) suite.push(`${tokensCompact(r.tokensParHeure)} tokens / h réelle`);
  if (r.resteTokens !== null && r.resteMin > 0) suite.push(`reste ~${tokensCompact(r.resteTokens)} tokens`);
  lt.append(document.createTextNode(` · ${suite.join(' · ')}`));
  lt.title =
    'Tokens = entrée + cache écrit + sortie (≈ le chiffre de Claude Code ; le cache lu est à part, dans le détail des étapes). ' +
    'Partiel : des sessions n\'ont pas de mesure de tokens, ou des étapes terminées ne sont pas mesurées. ' +
    'Débit = tokens / heures réelles des sessions mesurées, tous les jeux. Les tokens du tour en cours sont comptés à la fin du tour.';
  bloc.append(lt);

  const puces = el('div', 'rm-comptes');
  for (const s of ['terminee', 'en_cours', 'a_faire', 'bloquee']) {
    if (!r.compte[s] && s === 'bloquee') continue;
    const p = el('span', `rm-compte ${STATUTS[s].classe}`, null, el('span', 'rm-puce'));
    const pluriel = r.compte[s] > 1 && (s === 'terminee' || s === 'bloquee') ? 's' : '';
    p.append(document.createTextNode(`${r.compte[s]} ${STATUTS[s].texte.toLowerCase()}${pluriel}`));
    puces.append(p);
  }
  bloc.append(puces);

  // Claude travaille sans étape active dans ce jeu : ce temps n'est pas compté ici.
  const actifIci = e.actif && e.actif.jeu === e.jeu;
  if (e.actif && !actifIci) {
    bloc.append(el('p', 'rm-note', `Étape active dans ${e.actif.jeu} (${e.actif.etape}) : le temps de Claude est compté là-bas.`));
  } else if (!e.actif && e.travail.actif) {
    const n = el('p', 'rm-note', null, ...etatClaude(e));
    n.append(document.createTextNode(' : aucune étape active, ce temps n\'est compté dans aucune roadmap.'));
    bloc.append(n);
  }
  return bloc;
}

// « Par palier » : une ligne par phase et une ligne Total (agrégats calculés par le processus principal).
// Le tableau défile horizontalement dans sa propre boîte quand la colonne centrale est étroite.
function tableauPaliers(e) {
  const r = e.resume;
  const sec = el('section', 'rm-paliers');
  sec.append(el('div', 'rm-paliers-tete', null, el('h3', '', 'Par palier'), el('span', 'rm-discret', 'temps de travail de Claude et tokens')));
  const boite = el('div', 'rm-table-boite');
  boite.tabIndex = 0;
  boite.setAttribute('role', 'region');
  boite.setAttribute('aria-label', 'Résumé par palier');
  const table = el('table', 'rm-table');
  const entetes = [
    ['Palier', ''],
    ['Fini', 'Pourcentage pondéré par les estimations'],
    ['Étapes', 'Terminées / total'],
    ['Estimé', 'Estimation totale du palier'],
    ['Réel', 'Temps réel mesuré (tours + workflows)'],
    ['Écart', 'Réel − estimé sur les étapes terminées et mesurées'],
    ['Tokens', 'Entrée + cache écrit + sortie'],
    ['Workflows', 'Workflows et agents en arrière-plan enregistrés'],
  ];
  const tr = el('tr');
  for (const [texte, titre] of entetes) {
    const th = el('th', texte === 'Palier' || texte === 'Fini' ? 'gauche' : '', texte);
    th.scope = 'col';
    if (titre) th.title = titre;
    tr.append(th);
  }
  table.append(el('thead', '', null, tr));
  const corps = el('tbody');
  r.paliers.forEach((p, i) => corps.append(lignePalier(p, p.id ? String(i + 1) : '?', false)));
  table.append(corps, el('tfoot', '', null, lignePalier(Object.assign({ titre: 'Total' }, r.totaux), '', true)));
  boite.append(table);
  sec.append(boite);
  if (r.paliers.some((p) => p.tokensPartiel) || r.totaux.tokensPartiel) {
    sec.append(el('p', 'rm-legende', '* partiel : des sessions n\'ont pas de mesure de tokens, ou des étapes terminées ne sont pas mesurées.'));
  }
  return sec;
}

function lignePalier(p, numero, total) {
  const tr = el('tr', total ? 'total' : p.etapes && p.terminees === p.etapes ? 'finie' : '');
  const nom = el(total ? 'th' : 'td', 'rm-col-palier');
  if (total) nom.scope = 'row';
  if (numero) nom.append(el('span', 'rm-phase-num petit', numero));
  nom.append(el('span', 'rm-palier-titre', p.titre));
  nom.title = p.titre;
  const pct = el('td', 'rm-col-pct', null, el('span', '', `${p.pourcentage} %`), barre(p.pourcentage, 'petite', `Avancement de ${p.titre}`));
  const etapes = el('td', 'nombre', `${p.terminees}/${p.etapes}`);
  const estime = el('td', 'nombre', p.estimeMin > 0 ? dureeMin(p.estimeMin) : '—');
  const reel = el('td', 'nombre', p.reelS > 0 ? duree(p.reelS) : '—');
  reel.title = `Tours ${duree(p.reelToursS)} (${pluriel(p.nbTours, 'tour')}) · workflows et agents ${duree(p.reelWorkflowsS)}`;
  const ecart = el('td', 'nombre', p.ecartEtapes ? ecartTexte(p.ecartS) : '—');
  if (p.ecartEtapes) {
    ecart.classList.add(Math.abs(p.ecartS) < 60 ? 'juste' : p.ecartS < 0 ? 'vite' : 'lent');
    ecart.title = `Réel − estimé sur ${pluriel(p.ecartEtapes, 'étape terminée mesurée', 'étapes terminées mesurées')}`;
  } else ecart.title = 'Aucune étape terminée et mesurée';
  const tok = el('td', 'nombre', tokensAgregat(p));
  if (p.tokensPartiel && p.tokensMesures > 0) {
    tok.append(el('span', 'rm-etoile', '*'));
    tok.title = 'Partiel : au moins une session sans mesure de tokens, ou une étape terminée non mesurée.';
  }
  if (p.tokensMesures === 0) tok.classList.add('vide');
  const wf = el('td', 'nombre', p.nbWorkflows ? String(p.nbWorkflows) : '—');
  if (p.nbWorkflows) wf.title = `${pluriel(p.nbWorkflows, 'workflow ou agent', 'workflows ou agents')} · ${duree(p.reelWorkflowsS)}`;
  tr.append(nom, pct, etapes, estime, reel, ecart, tok, wf);
  return tr;
}

function carteEnAvant(e) {
  const choix = etapeAMettreEnAvant(e);
  if (!choix) return null;
  const { etape, mode } = choix;
  const carte = el('section', `rm-avant ${mode}`);
  const titres = { active: 'Étape en cours', pause: 'En cours · en pause', prochaine: 'Prochaine étape' };
  const phase = e.roadmap.phases.find((p) => p.id === etape.phase);
  const haut = el('div', 'rm-avant-haut', null, el('span', 'rm-surtitre', titres[mode]), el('span', 'rm-id', etape.id));
  if (phase) haut.append(el('span', 'rm-avant-phase', phase.titre));
  carte.append(haut, el('h3', 'rm-avant-titre', etape.titre));

  const temps = el('div', 'rm-avant-temps');
  temps.append(el('span', 'rm-chiffre', null, el('small', '', 'Estimé'), el('strong', '', dureeMin(etape.estimationMin))));
  if (mode !== 'prochaine') {
    const reel = marquerDirect(el('strong', '', duree(reelEnDirect(e, etape))), e, etape);
    temps.append(el('span', 'rm-chiffre', null, el('small', '', 'Réel jusqu\'ici'), reel));
    const part = etape.estimationMin > 0 ? Math.round((100 * reelEnDirect(e, etape)) / 60 / etape.estimationMin) : 0;
    const b = barre(Math.min(100, part), part > 100 ? 'depasse' : '', 'Temps réel par rapport à l\'estimation');
    b.title = `${part} % de l'estimation`;
    temps.append(b);
  }
  carte.append(temps);

  const etatTravail = el('div', 'rm-travail');
  if (mode === 'active' && e.travail.actif) {
    etatTravail.append(...etatClaude(e));
    if (e.travail.sessions > 1) etatTravail.append(el('span', 'rm-discret', `${e.travail.sessions} sessions`));
  } else if (mode === 'active') {
    etatTravail.append(el('span', 'point gris'), el('span', '', 'En attente de Claude : le temps se compte pendant ses tours.'));
    if (e.actif.depuis) etatTravail.append(el('span', 'rm-discret', `active depuis ${dateCourte(e.actif.depuis)}`));
  } else if (mode === 'pause') {
    etatTravail.append(el('span', 'point orange'), el('span', '', 'Pas d\'étape active : aucun temps n\'est compté.'));
    etatTravail.append(boutonEtape('Reprendre', 'reprendre', etape, `Demande à Claude : /roadmap ${e.jeu} : reprends l'étape ${etape.id}`));
  } else {
    etatTravail.append(el('span', 'point gris'), el('span', '', 'Dépendances terminées : prête à commencer.'));
    etatTravail.append(boutonEtape('Commencer', 'commencer', etape, `Demande à Claude : /roadmap ${e.jeu} : commence l'étape ${etape.id}`));
  }
  carte.append(etatTravail);
  return carte;
}

function boutonEtape(texte, type, etape, titre) {
  const b = el('button', 'btn petit accent rm-commencer', null, icone('i-lecture'));
  b.append(document.createTextNode(texte));
  b.type = 'button';
  b.title = titre;
  b.dataset.cle = `${type}:${etape.id}`;
  b.addEventListener('click', () => demanderRoadmap(type, etape.id));
  return b;
}

function avertissementsRoadmap(liste) {
  const d = el('details', 'rm-avertissements');
  d.append(el('summary', '', `${liste.length} incohérence${liste.length > 1 ? 's' : ''} dans ROADMAP.json`));
  const ul = el('ul');
  for (const t of liste) ul.append(el('li', '', t));
  d.append(ul, el('p', 'aide', 'Mettre à jour demande à Claude de corriger (il valide avec python scripts/roadmap.py valider).'));
  return d;
}

// Une section par phase (dans l'ordre du fichier), puis les étapes sans phase connue.
function phasesRoadmap(e) {
  const groupes = e.roadmap.phases.map((p) => ({ phase: p, etapes: e.roadmap.etapes.filter((x) => x.phase === p.id) }));
  const orphelines = e.roadmap.etapes.filter((x) => x.phase === '');
  if (orphelines.length) groupes.push({ phase: { id: '', titre: 'Sans phase', description: '' }, etapes: orphelines });
  return groupes.filter((g) => g.etapes.length || g.phase.id).map((g, i) => sectionPhase(e, g.phase, g.etapes, i + 1));
}

function sectionPhase(e, phase, etapes, numero) {
  const total = etapes.reduce((s, x) => s + x.estimationMin, 0);
  const fini = etapes.filter((x) => x.statut === 'terminee');
  const pct = total > 0 ? Math.round((100 * fini.reduce((s, x) => s + x.estimationMin, 0)) / total) : 0;
  const sec = el('section', `rm-phase${etapes.length && fini.length === etapes.length ? ' finie' : ''}`);
  const agregat = e.resume.paliers.find((p) => p.id === phase.id);
  const tete = el('div', 'rm-phase-tete');
  tete.append(el('span', 'rm-phase-num', phase.id ? String(numero) : '?'), el('h3', '', phase.titre));
  const stats = [`${fini.length}/${etapes.length}`, `${pct} %`];
  if (agregat && agregat.tokensMesures > 0) stats.push(`${tokensCompact(agregat.tokens)} tokens${agregat.tokensPartiel ? '*' : ''}`);
  if (agregat && agregat.nbWorkflows) stats.push(pluriel(agregat.nbWorkflows, 'workflow'));
  tete.append(el('span', 'rm-phase-stats', stats.join(' · ')));
  sec.append(tete);
  if (phase.description) sec.append(el('p', 'rm-phase-desc', phase.description));
  sec.append(barre(pct, 'petite', `Avancement de la phase ${phase.titre}`));
  const liste = el('ol', 'rm-etapes');
  for (const etape of etapes) liste.append(ligneEtape(e, etape));
  if (!etapes.length) liste.append(el('li', 'rm-vide-phase', 'Aucune étape dans cette phase.'));
  sec.append(liste);
  return sec;
}

function ligneEtape(e, etape) {
  const parId = new Map(e.roadmap.etapes.map((x) => [x.id, x]));
  const ouverte = roadmapUi.ouvertes.has(etape.id);
  const active = estActive(e, etape);
  const li = el('li', `rm-etape ${STATUTS[etape.statut].classe}${ouverte ? ' ouverte' : ''}${active ? ' active' : ''}`);
  const idDetail = `rm-detail-${etape.id}`;

  const ligne = el('div', 'rm-ligne');
  const deplier = el('button', 'rm-deplier', null, icone('i-chevron'), pilule(etape.statut), el('span', 'rm-id', etape.id), el('span', 'rm-titre', etape.titre));
  deplier.type = 'button';
  deplier.setAttribute('aria-expanded', String(ouverte));
  deplier.setAttribute('aria-controls', idDetail);
  deplier.dataset.cle = `deplier:${etape.id}`;
  deplier.title = etape.titre;
  ligne.append(deplier);

  if (etape.dependances.length) {
    const deps = el('span', 'rm-deps');
    for (const d of etape.dependances) {
      const cible = parId.get(d);
      const chip = el('span', `rm-dep ${cible ? STATUTS[cible.statut].classe : 'inconnue'}`, d);
      chip.title = cible ? `Dépend de ${d} « ${cible.titre} » (${STATUTS[cible.statut].texte.toLowerCase()})` : `Dépendance ${d} inconnue`;
      deps.append(chip);
    }
    ligne.append(deps);
  }

  const temps = el('span', 'rm-temps');
  const est = el('span', 'rm-est', dureeMin(etape.estimationMin));
  est.title = 'Temps estimé de travail de Claude';
  temps.append(est);
  if (etape.statut === 'terminee') {
    if (etape.reelS !== null && etape.reelS > 0) {
      const reel = el('span', 'rm-reel', duree(etape.reelS));
      const ecart = etape.reelS / 60 - etape.estimationMin;
      reel.title = `Réel mesuré : ${duree(etape.reelS)} pour ${dureeMin(etape.estimationMin)} estimées`;
      temps.append(reel);
      if (Math.abs(ecart) >= 1) {
        const delta = el('span', `rm-delta ${ecart < 0 ? 'vite' : 'lent'}`, `${ecart < 0 ? '−' : '+'}${dureeMin(Math.abs(ecart))}`);
        delta.title = ecart < 0 ? 'Plus rapide que l\'estimation' : 'Plus lent que l\'estimation';
        temps.append(delta);
      } else {
        temps.append(el('span', 'rm-delta juste', '≈'));
      }
    } else {
      const nm = el('span', 'rm-reel non-mesure', 'non mesuré');
      nm.title = 'Étape finie avant le suivi du temps (reel_s null)';
      temps.append(nm);
    }
  } else if (etape.statut === 'en_cours' || (etape.reelS !== null && etape.reelS > 0)) {
    const reel = marquerDirect(el('span', 'rm-reel en-cours', duree(reelEnDirect(e, etape))), e, etape);
    reel.title = 'Réel jusqu\'ici';
    temps.append(reel);
  }
  const m = etape.mesure;
  if (m.tokensMesures > 0) {
    const partiel = m.sansTokens > 0;
    const tok = el('span', `rm-tok${partiel ? ' partiel' : ''}`, tokensCompact(m.tokens));
    tok.title = `${m.tokens.toLocaleString('fr-FR')} tokens (entrée + cache écrit + sortie)${partiel ? ` ; partiel : ${pluriel(m.sansTokens, 'session')} sans mesure` : ''}`;
    temps.append(tok);
  }
  if (m.nbWorkflows) {
    const badge = el('span', 'rm-wf', null, icone('i-workflow'), el('span', '', String(m.nbWorkflows)));
    const tokWf = m.workflows.reduce((s, w) => s + (w.tokens || 0), 0);
    badge.title = `${pluriel(m.nbWorkflows, 'workflow ou agent', 'workflows ou agents')} · ${duree(m.reelWorkflowsS)}${tokWf ? ` · ${tokensCompact(tokWf)} tokens` : ''}`;
    temps.append(badge);
  }
  ligne.append(temps);

  if (etape.statut === 'a_faire' && etape.pret) {
    ligne.append(boutonEtape('Commencer', 'commencer', etape, `Demande à Claude : /roadmap ${e.jeu} : commence l'étape ${etape.id}`));
  }
  li.append(ligne);

  const detail = el('div', 'rm-detail');
  detail.id = idDetail;
  detail.hidden = !ouverte;
  remplirDetail(detail, e, etape, parId);
  li.append(detail);

  deplier.addEventListener('click', () => {
    const ouvrir = detail.hidden;
    detail.hidden = !ouvrir;
    li.classList.toggle('ouverte', ouvrir);
    deplier.setAttribute('aria-expanded', String(ouvrir));
    if (ouvrir) roadmapUi.ouvertes.add(etape.id);
    else roadmapUi.ouvertes.delete(etape.id);
  });
  return li;
}

function remplirDetail(detail, e, etape, parId) {
  if (etape.statut === 'bloquee') {
    detail.append(el('p', 'rm-bloque', `Bloquée : ${etape.bloqueeRaison || 'raison non précisée'}`));
  }
  if (etape.description) detail.append(el('p', 'rm-description', etape.description));
  if (etape.criteres.length) {
    const fait = etape.statut === 'terminee';
    const ul = el('ul', 'rm-criteres');
    ul.setAttribute('aria-label', 'Critères d\'acceptation');
    for (const c of etape.criteres) {
      const li = el('li', fait ? 'fait' : '', null, el('span', 'rm-case', fait ? '✓' : ''));
      li.append(el('span', '', c));
      ul.append(li);
    }
    detail.append(el('h4', '', 'Critères d\'acceptation'), ul);
  }
  const infos = el('div', 'rm-infos');
  if (etape.skills.length) {
    const s = el('span', 'rm-info', null, el('small', '', 'Skills'));
    for (const k of etape.skills) s.append(el('code', '', k));
    infos.append(s);
  }
  if (etape.dependances.length) {
    const textes = etape.dependances.map((d) => (parId.get(d) ? `${d} « ${parId.get(d).titre} »` : `${d} (inconnue)`));
    infos.append(el('span', 'rm-info', null, el('small', '', 'Dépend de'), el('span', '', textes.join(', '))));
  }
  const dates = [];
  if (etape.debutLe) dates.push(`commencée le ${dateCourte(etape.debutLe)}`);
  if (etape.finLe) dates.push(`terminée le ${dateCourte(etape.finLe)}`);
  if (dates.length) infos.append(el('span', 'rm-info', null, el('small', '', 'Dates'), el('span', '', dates.join(' · '))));
  if (infos.childNodes.length) detail.append(infos);
  detail.append(...mesureDetail(e, etape));
  if (etape.notes) detail.append(el('p', 'rm-notes', etape.notes));
  if (!detail.childNodes.length) detail.append(el('p', 'vide', 'Pas de détail pour cette étape.'));
}

// Détail d'une étape : tours de Claude (résumé) puis workflows et agents un par un ; « non mesuré » si inconnu.
function mesureDetail(e, etape) {
  const m = etape.mesure;
  const t = m.tours;
  const blocs = [];
  const enCours = estActive(e, etape) && tourEnCours(e);
  if (!t.n && !m.nbWorkflows && !enCours) {
    if (etape.statut === 'terminee' && !etapeMesureeUi(etape)) blocs.push(el('p', 'rm-discret', 'Temps et tokens non mesurés : étape finie avant le suivi.'));
    return blocs;
  }
  blocs.push(el('h4', '', 'Tours de Claude'));
  if (t.n) {
    const morceaux = [pluriel(t.n, 'tour'), duree(t.dureeS)];
    const mesures = t.n - t.sansTokens;
    if (mesures > 0) {
      morceaux.push(`${tokensCompact(t.tokens)} tokens${t.sansTokens ? ` (${pluriel(t.sansTokens, 'tour')} non ${t.sansTokens > 1 ? 'mesurés' : 'mesuré'})` : ''}`);
    } else morceaux.push('tokens non mesurés');
    morceaux.push(t.avecOutils ? pluriel(t.outils, 'outil') : 'outils non mesurés');
    if (t.agents) morceaux.push(pluriel(t.agents, 'sous-agent'));
    morceaux.push(t.attenteS > 0 ? `attentes retirées ${duree(t.attenteS)}` : 'aucune attente retirée');
    blocs.push(el('p', 'rm-mesure', morceaux.join(' · ')));
    if (t.avecDetail) {
      const d = t.detail;
      const det = el('p', 'rm-tokens-detail');
      for (const [libelle, v] of [['entrée', d.entree], ['cache écrit', d.cacheEcrit], ['cache lu', d.cacheLu], ['sortie', d.sortie]]) {
        const c = el('span', 'rm-tok-part', null, el('small', '', libelle), el('strong', '', tokensCompact(v)));
        c.title = `${v.toLocaleString('fr-FR')} tokens`;
        det.append(c);
      }
      if (t.avecDetail < t.n) det.append(el('span', 'rm-discret', `sur ${pluriel(t.avecDetail, 'tour')}`));
      det.title = 'Le cache lu n\'entre pas dans le total de tokens (même règle que Claude Code).';
      blocs.push(det);
    }
  } else blocs.push(el('p', 'rm-discret', 'Aucun tour terminé sur cette étape.'));
  if (enCours) blocs.push(el('p', 'rm-discret', 'Tour en cours : ses tokens sont comptés à la fin du tour.'));

  if (m.nbWorkflows) {
    blocs.push(el('h4', '', `Workflows et agents (${m.nbWorkflows})`));
    const ul = el('ul', 'rm-workflows');
    for (const w of m.workflows.slice().reverse()) {
      const li = el('li');
      li.append(el('span', `rm-wf-type ${w.source}`, w.source === 'agent' ? 'agent' : 'workflow'));
      li.append(el('span', 'rm-wf-nom', w.nom || (w.source === 'agent' ? 'Agent sans nom' : 'Workflow sans nom')));
      const infos = [];
      const quand = w.fin || w.debut;
      if (quand) infos.push(dateCourte(quand));
      infos.push(duree(w.dureeS));
      infos.push(w.tokens === null ? 'tokens non mesurés' : `${tokensCompact(w.tokens)} tokens`);
      if (w.agents !== null) infos.push(pluriel(w.agents, 'agent'));
      if (w.outils !== null) infos.push(pluriel(w.outils, 'outil'));
      li.append(el('span', 'rm-wf-infos', infos.join(' · ')));
      if (w.ref) {
        const ref = el('code', 'rm-wf-ref', w.ref);
        ref.title = 'Identifiant de la tâche';
        li.append(ref);
      }
      if (w.tokens !== null) li.title = `${w.tokens.toLocaleString('fr-FR')} tokens`;
      ul.append(li);
    }
    blocs.push(ul);
    if (m.workflowsMasques) blocs.push(el('p', 'rm-discret', `… et ${pluriel(m.workflowsMasques, 'plus ancien', 'plus anciens')} (voir python scripts/roadmap.py detail ${e.jeu} ${etape.id}).`));
  }
  return blocs;
}
const etapeMesureeUi = (etape) => etape.statut === 'terminee' && etape.reelS !== null && etape.reelS > 0;

$('btn-roadmap-generer').addEventListener('click', () => demanderRoadmap('generer'));
$('btn-roadmap-maj').addEventListener('click', () => demanderRoadmap('maj'));
$('btn-roadmap-ouvrir').addEventListener('click', async () => resultat(await P.ouvrirRoadmap()));
$('btn-roadmap-recharger').addEventListener('click', () => rafraichirRoadmap());

// ROADMAP.json réécrit, étape activée, tour de Claude commencé ou fini (surveillance du processus principal).
P.surRoadmap((e) => {
  if (e && e.jeu === (roadmapUi.jeuSuivi || '')) rendreRoadmap(e);
});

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
  suivreJeuRoadmap();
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

// Cas de référence du temps net (attentes de l'utilisateur exclues), en secondes depuis T : segment [0, 600].
// Copie de CAS_ATTENTES de main.js (mêmes résultats calculés à la main) : les deux jumelles sont vérifiées.
const CAS_ATTENTES = [
  { nom: 'sans attente', attentes: [], enCours: 0, attendu: 600 },
  { nom: 'une attente dedans', attentes: [[100, 160]], enCours: 0, attendu: 540 },
  { nom: 'attente avant le segment', attentes: [[-200, -50]], enCours: 0, attendu: 600 },
  { nom: 'chevauche le début', attentes: [[-100, 50]], enCours: 0, attendu: 550 },
  { nom: 'chevauche la fin', attentes: [[550, 700]], enCours: 0, attendu: 550 },
  { nom: 'deux attentes qui se chevauchent', attentes: [[100, 200], [150, 300]], enCours: 0, attendu: 400 },
  { nom: 'attente en cours', attentes: [], enCours: 500, attendu: 500 },
  { nom: 'en cours + fermée qui la chevauche', attentes: [[450, 520]], enCours: 500, attendu: 450 },
  { nom: 'tout le segment en attente', attentes: [[-10, 610]], enCours: 0, attendu: 0 },
  { nom: 'paires invalides ignorées', attentes: [[null, 5], 'x', [300, Number.NaN]], enCours: 0, attendu: 600 },
];

function essaiAttentes() {
  const T = Date.UTC(2026, 0, 1, 12, 0, 0);
  const s = (x) => (Number.isFinite(x) ? T + x * 1000 : x);
  const rates = CAS_ATTENTES.filter((c) => {
    const obtenu = travailNetMs(T, T + 600000, c.attentes.map((a) => (Array.isArray(a) ? a.map(s) : a)), c.enCours ? s(c.enCours) : 0) / 1000;
    return obtenu !== c.attendu;
  });
  for (const c of rates) erreursPage.push(`attentes : cas « ${c.nom} » faux`);
  return rates.length === 0 && travailNetMs(T, T, [], 0) === 0 && travailNetMs(T, T - 1000, [], 0) === 0;
}

// Affichage des agrégats (calculés dans main.js) : formats et tableau rendu hors de la page.
function essaiPaliersUi() {
  const formats =
    tokensCompact(950) === '950' &&
    tokensCompact(8200) === '8,2 k' &&
    tokensCompact(820000) === '820 k' &&
    tokensCompact(999600) === '1 M' &&
    tokensCompact(1234567) === '1,2 M' &&
    tokensCompact(15e6) === '15 M' &&
    // Mêmes cas que test_formats de tests/roadmap/test_roadmap.py (moitiés vers le haut, milliers de M).
    tokensCompact(1250) === '1,3 k' &&
    tokensCompact(2250) === '2,3 k' &&
    tokensCompact(10500) === '11 k' &&
    tokensCompact(1250000) === '1,3 M' &&
    tokensCompact(10500000) === '11 M' &&
    tokensCompact(1234567890) === '1\u202f235 M' &&
    duree(150) === '3 min' &&
    duree(210) === '4 min' &&
    duree(3570) === '1 h' &&
    duree(5370) === '1 h 30' &&
    duree(4290) === '1 h 12' &&
    duree(7170) === '2 h' &&
    ecartTexte(-600) === '−10 min' &&
    ecartTexte(1500) === '+25 min' &&
    ecartTexte(30) === '≈';
  const agregat = (titre, extra) =>
    Object.assign({ id: titre, titre, etapes: 2, terminees: 1, estimeMin: 60, termineMin: 30, pourcentage: 50, reelS: 1800, reelToursS: 1200, reelWorkflowsS: 600, tokens: 450000, tokensMesures: 3, tokensPartiel: false, nbTours: 2, nbWorkflows: 1, ecartS: -600, ecartEtapes: 1 }, extra);
  const t = tableauPaliers({ resume: { paliers: [agregat('Fondations', { tokensPartiel: true }), agregat('Contenu', { tokensMesures: 0, tokens: 0 })], totaux: agregat('Total', { tokensPartiel: true }) } });
  const lignes = t.querySelectorAll('tbody tr');
  const cellules = (tr) => [...tr.children].map((c) => c.textContent);
  const l1 = cellules(lignes[0]);
  const tot = cellules(t.querySelector('tfoot tr'));
  const tableau =
    lignes.length === 2 &&
    l1.join('|') === '1Fondations|50 %|1/2|1 h|30 min|−10 min|450 k*|1' &&
    cellules(lignes[1])[6] === '—' &&
    tot[0] === 'Total' &&
    tot[6] === '450 k*' &&
    Boolean(t.querySelector('.rm-legende'));
  if (!formats) erreursPage.push('paliers : format des tokens ou des écarts faux');
  if (!tableau) erreursPage.push(`paliers : tableau inattendu (${l1.join('|')} / ${tot.join('|')})`);
  return formats && tableau;
}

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
    roadmap: false,
    paliers: false,
    attentes: false,
    erreurs: erreursPage,
  };
  try {
    const ta = document.querySelector('#terminal .xterm-helper-textarea');
    r.css = Boolean(ta) && getComputedStyle(ta).position === 'absolute';
    r.styles = getComputedStyle($('barre')).display === 'flex';
    r.carte = $('carte-cadre').getAttribute('sandbox') === 'allow-scripts' && $('vue-carte').hidden;
    // Fenêtre d'import présente, fermée au démarrage, avec ses deux sources.
    r.import = Boolean($('btn-importer')) && $('import').hidden && document.querySelectorAll('#import-choix [data-source]').length === 2;
    // Onglet Roadmap présent et caché au démarrage ; formats de durée.
    r.roadmap =
      document.querySelectorAll('.onglets [role="tab"]').length === 3 &&
      $('vue-roadmap').hidden &&
      duree(2700) === '45 min' &&
      duree(4500) === '1 h 15' &&
      duree(7200) === '2 h' &&
      chrono(3723000) === '1:02:03';
    // Tokens compacts et tableau « Par palier » (une ligne par palier + Total) sur un résumé en mémoire.
    r.paliers = essaiPaliersUi();
    // Temps net de Claude : attentes de l'utilisateur exclues (mêmes cas que main.js).
    r.attentes = essaiAttentes();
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
  rafraichirRoadmap();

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
