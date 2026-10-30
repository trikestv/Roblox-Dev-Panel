import { expect, test } from 'claude-code/testing'

const PANNEAU = {
  plugin: 'roblox-dev-panel',
  component: 'Pane',
  requestId: 'roblox-dev-panel',
  props: {
    title: 'Roblox Dev Panel',
    isFocused: false,
    bodyColumns: 60,
    placement: 'dock',
    scroll: { offset: 0, bodyRows: 40 },
    view: {},
  },
} as const

test('le panneau se dessine sur chaque surface, avec ses actions', async $ => {
  for (const surface of ['terminal', 'desktop', 'vscode', 'mobile'] as const) {
    const ui = await $.ui.mount({ ...PANNEAU, surface })

    expect((await ui.find({ type: 'Text', text: /Session cloud/ }))?.text).toBeTruthy()
    expect((await ui.find({ type: 'Text', text: /Aucun jeu/ }))?.text).toBeTruthy()
    for (const libelle of ['Playtest', 'Capture', 'Console', 'UI', 'VFX', 'Animation', 'Modèle 3D', 'Vérifier le setup']) {
      expect(await ui.find({ type: 'Button', text: libelle })).toBeTruthy()
    }
    // Hors du PC (plateforme inconnue), pas de bouton d'ouverture.
    expect(await ui.find({ type: 'Button', text: 'Ouvrir Studio' })).toBeFalsy()
    await ui.unmount()
  }
})
