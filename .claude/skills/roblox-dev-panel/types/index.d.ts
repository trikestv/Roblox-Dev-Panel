export type Plateforme = 'windows' | 'mac' | 'autre'

export type Liaison = {
  etat: 'connecte' | 'absent' | 'inconnu'
  detail: string
}

export type Outil = { nom: string; version: string | null }

export type EtatPanel = {
  plateforme: Plateforme
  racine: string
  jeux: string[]
  studio: Liaison
  blender: Liaison
  outils: Outil[]
  verifieA: string
}

declare module 'claude-code' {
  interface PluginState {
    'roblox-dev-panel': { etat: Shaped<EtatPanel>; jeu: Shaped<string> }
  }
}
