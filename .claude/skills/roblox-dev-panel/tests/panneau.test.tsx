import { expect, test } from 'claude-code/testing'
import type { TestBody } from 'claude-code/testing'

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
    for (const libelle of ['Playtest', 'Capture', 'Console', 'UI', 'VFX', 'Animation', 'Modèle 3D', 'Journal du projet', 'Vérifier le setup']) {
      expect(await ui.find({ type: 'Button', text: libelle })).toBeTruthy()
    }
    // Hors du PC (plateforme inconnue), pas de bouton d'ouverture.
    expect(await ui.find({ type: 'Button', text: 'Ouvrir Studio' })).toBeFalsy()
    await ui.unmount()
  }
})

// Ces hooks tiennent la place du moteur : ils notent ce que le panneau lance, envoie ou préremplit.
function noter(on: Parameters<TestBody>[1]) {
  const lance: string[] = []
  const envoye: string[] = []
  const rempli: string[] = []
  on('command.run', (_, e) => {
    lance.push(`/${e.command} ${e.args}`.trim())
    return { text: '' }
  })
  on('prompt.submit', (_, e) => {
    envoye.push(e.text)
    return { text: e.text }
  })
  on('prompt.fill', (_, e) => {
    rempli.push(e.text)
    return { isFilled: true }
  })
  return { lance, envoye, rempli }
}

test('Journal du projet sans jeu choisi : préremplit /journal-projet', async ($, on) => {
  const { lance, envoye, rempli } = noter(on)
  for (const surface of ['terminal', 'desktop'] as const) {
    const ui = await $.ui.mount({ ...PANNEAU, surface })
    await ui.press({ key: 'journal' })
    await ui.unmount()
  }
  expect(rempli).toEqual(['/journal-projet ', '/journal-projet '])
  expect(lance).toEqual([])
  expect(envoye).toEqual([])
})

test('Journal du projet avec un jeu choisi : lance /journal-projet <Jeu>', async ($, on) => {
  const { lance, envoye, rempli } = noter(on)
  // Jeu choisi plus tôt, rangé sous la forme de l'atome (tag jeu-1).
  on('state.get', { plugin: 'roblox-dev-panel', key: 'jeu' }, () => ({
    value: { value: { shape: 'jeu-1', value: 'OrbitAbyssTD' }, version: 1 },
  }))
  for (const surface of ['terminal', 'desktop'] as const) {
    const ui = await $.ui.mount({ ...PANNEAU, surface })
    await ui.press({ key: 'journal' })
    await ui.unmount()
  }
  expect(lance).toEqual(['/journal-projet OrbitAbyssTD', '/journal-projet OrbitAbyssTD'])
  expect(envoye).toEqual([])
  expect(rempli).toEqual([])
})

test('Vérifier le setup lance /verifier-setup comme une commande', async ($, on) => {
  const { lance, envoye } = noter(on)
  const ui = await $.ui.mount({ ...PANNEAU, surface: 'desktop' })
  await ui.press({ key: 'verifier-setup' })
  await ui.unmount()
  expect(lance).toEqual(['/verifier-setup'])
  expect(envoye).toEqual([])
})
