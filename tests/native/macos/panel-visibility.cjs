/* eslint-disable @typescript-eslint/no-require-imports, @typescript-eslint/explicit-function-return-type */
// Run in a graphical macOS session with node_modules/.bin/electron tests/native/macos/panel-visibility.cjs
const assert = require('node:assert/strict')
const { app, BrowserWindow } = require('electron')
const { configureElectronPanel, isNativeWindowVisible } = require('@dictol/macos-native')

app
  .whenReady()
  .then(async () => {
    const window = new BrowserWindow({
      show: false,
      type: 'panel',
      frame: false,
      transparent: true,
      width: 300,
      height: 150
    })
    const handle = window.getNativeWindowHandle()
    configureElectronPanel(handle)
    window.setAlwaysOnTop(true, 'screen-saver')
    assert.throws(() => isNativeWindowVisible(Buffer.alloc(0)), /NSView handle/)
    assert.equal(isNativeWindowVisible(handle), false)

    // Read synchronously inside the event, just like the explanation window.
    async function check(event, action, expected) {
      const visible = new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(new Error('No ' + event + ' after ' + action)), 5000)
        window.once(event, () => {
          clearTimeout(timer)
          resolve(isNativeWindowVisible(handle))
        })
      })
      action()
      assert.equal(await visible, expected)
    }
    await check('show', () => window.showInactive(), true)
    const { x, y, width, height } = window.getBounds()
    // Cover the shadow as well so AppKit reports full occlusion.
    const cover = new BrowserWindow({
      x: x - 60,
      y: y - 60,
      width: width + 120,
      height: height + 120,
      show: false,
      frame: false,
      backgroundColor: '#555555'
    })
    cover.setAlwaysOnTop(true, 'screen-saver', 1)
    await check('hide', () => cover.show(), true)
    await check('show', () => cover.hide(), true)
    await check('hide', () => window.hide(), false)
    await check('show', () => window.showInactive(), true)
    await check('hide', () => app.hide(), false)
    assert.equal(app.isHidden(), true)
    await check('show', () => app.show(), true)
    console.log('macOS panel visibility passed (occlusion, orderOut, application hide and restore)')
    app.exit(0)
  })
  .catch((error) => {
    console.error(error)
    app.exit(1)
  })
