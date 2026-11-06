'use strict';

// Pont entre l'interface et le processus principal : seulement les fonctions utiles.

const { contextBridge, ipcRenderer } = require('electron');

function ecouter(canal, rappel) {
  const f = (_e, donnees) => rappel(donnees);
  ipcRenderer.on(canal, f);
  return () => ipcRenderer.removeListener(canal, f);
}

contextBridge.exposeInMainWorld('panel', {
  plateforme: process.platform,

  config: () => ipcRenderer.invoke('config:lire'),
  memoriserJeu: (jeu) => ipcRenderer.invoke('config:jeu', String(jeu || '')),
  choisirDossier: () => ipcRenderer.invoke('dossier:choisir'),
  utiliserDossier: (chemin) => ipcRenderer.invoke('dossier:utiliser', String(chemin || '')),

  etat: () => ipcRenderer.invoke('etat:lire'),
  actualiser: (forcer) => ipcRenderer.invoke('etat:actualiser', Boolean(forcer)),
  surEtat: (rappel) => ecouter('etat', rappel),

  demarrerTerminal: (cols, rows) => ipcRenderer.invoke('terminal:demarrer', { cols: Number(cols) || 0, rows: Number(rows) || 0 }),
  ecrireTerminal: (donnees) => ipcRenderer.send('terminal:ecrire', String(donnees)),
  redimensionnerTerminal: (cols, rows) => ipcRenderer.send('terminal:redimensionner', { cols: Number(cols) || 0, rows: Number(rows) || 0 }),
  surDonneesTerminal: (rappel) => ecouter('terminal:donnees', rappel),
  surSortieTerminal: (rappel) => ecouter('terminal:sortie', rappel),

  envoyerAClaude: (texte) => ipcRenderer.invoke('claude:envoyer', String(texte || '')),
  preremplir: (texte) => ipcRenderer.invoke('claude:preremplir', String(texte || '')),

  ouvrirStudio: (jeu) => ipcRenderer.invoke('studio:ouvrir', String(jeu || '')),
  ouvrirBlender: () => ipcRenderer.invoke('blender:ouvrir'),
  ouvrirDossier: (jeu) => ipcRenderer.invoke('dossier:ouvrir', String(jeu || '')),
  arrangerFenetres: () => ipcRenderer.invoke('fenetres:arranger'),

  // Import d'un jeu existant : fichier choisi par le dialogue du processus principal, ou jeu publié (IDs).
  choisirPlace: () => ipcRenderer.invoke('import:choisir'),
  importerJeu: (d) =>
    ipcRenderer.invoke('import:jeu', {
      source: String((d && d.source) || ''),
      nom: String((d && d.nom) || ''),
      chemin: String((d && d.chemin) || ''),
      placeId: String((d && d.placeId) || ''),
      universeId: String((d && d.universeId) || ''),
    }),

  // Carte du code (Graphify) : jeu suivi, rapport, ouverture dans le navigateur, mises à jour.
  etatCarte: (jeu) => ipcRenderer.invoke('carte:etat', String(jeu || '')),
  rapportCarte: () => ipcRenderer.invoke('carte:rapport'),
  ouvrirCarte: () => ipcRenderer.invoke('carte:ouvrir'),
  surCarte: (rappel) => ecouter('carte:maj', rappel),

  // Roadmap du jeu choisi : état calculé par le processus principal, ouverture du fichier, demandes à Claude, mises à jour.
  etatRoadmap: (jeu) => ipcRenderer.invoke('roadmap:etat', String(jeu || '')),
  ouvrirRoadmap: () => ipcRenderer.invoke('roadmap:ouvrir'),
  demandeRoadmap: (d) =>
    ipcRenderer.invoke('roadmap:demande', {
      type: String((d && d.type) || ''),
      jeu: String((d && d.jeu) || ''),
      etape: String((d && d.etape) || ''),
    }),
  surRoadmap: (rappel) => ecouter('roadmap:maj', rappel),

  lirePressePapiers: () => ipcRenderer.invoke('presse-papiers:lire'),
  ecrirePressePapiers: (texte) => ipcRenderer.invoke('presse-papiers:ecrire', String(texte || '')),
  ouvrirLien: (url) => ipcRenderer.invoke('lien:ouvrir', String(url || '')),

  // CI seulement : le processus principal n'écoute ce canal qu'en mode autotest.
  rapportAutotest: (rapport) => ipcRenderer.send('autotest:rapport', JSON.parse(JSON.stringify(rapport))),
});
