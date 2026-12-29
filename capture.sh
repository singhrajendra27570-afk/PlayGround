#!/usr/bin/env bash
set -euo pipefail

CAPTURE_URL="${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
CAPTURE_DIR="${CAPTURE_DIR:?Set CAPTURE_DIR for screenshot evidence}"
RUNTIME_DIR="${RUNTIME_DIR:-/home/runner/work/_temp/omgithub-runtime}"
PLAYWRIGHT_HOME="${HOME}/.local/share/omgithub-playwright"

/usr/bin/time -p mkdir -p "$CAPTURE_DIR"
/usr/bin/time -p node --input-type=module <<'JS'
import { createRequire } from 'node:module'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const url = process.env.CAPTURE_URL
const output = process.env.CAPTURE_DIR
const runtime = join(process.env.HOME, '.local/share/omgithub-playwright')
const require = createRequire(join(runtime, 'package.json'))
let chromium
let browser
let exitCode = 1

try {
  ({ chromium } = require('playwright'))
  const configPath = join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json')
  const config = JSON.parse(readFileSync(configPath, 'utf8'))
  if (process.platform === 'linux') {
    process.env.DISPLAY ||= ':' + readFileSync(join(runtime, 'display'), 'utf8').trim()
  }
  browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 })

  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const page = await browser.newPage({ viewport: { width, height } })
    page.setDefaultTimeout(30000)
    const pageErrors = []
    page.on('pageerror', error => pageErrors.push(error.message))

    let response
    try {
      response = await page.goto(url, { waitUntil: 'load', timeout: 45000 })
    } catch (error) {
      console.error(`Navigation failed (${name}): ${error.message}`)
      exitCode = 75
      await page.close()
      break
    }
    if (!response?.ok()) {
      const status = response?.status()
      console.error(`Preview returned HTTP ${status ?? 'no response'} (${name}).`)
      exitCode = !status || [408, 429, 500, 502, 503, 504].includes(status) ? 75 : 1
      await page.close()
      break
    }

    try {
      await page.locator('canvas#game').waitFor({ state: 'visible', timeout: 10000 })
      await page.waitForFunction(() => {
        const canvas = document.querySelector('canvas#game')
        if (!canvas || canvas.width < 100 || canvas.height < 100) return false
        const ctx = canvas.getContext('2d')
        if (!ctx) return false
        const pixels = ctx.getImageData(Math.floor(canvas.width / 2), Math.floor(canvas.height / 2), 1, 1).data
        return pixels[3] > 0
      }, undefined, { timeout: 10000 })
      await page.waitForTimeout(1200)
      if (pageErrors.length) throw new Error(`Page JavaScript error: ${pageErrors.join('; ')}`)
      await page.screenshot({ path: join(output, `final-${name}.png`), fullPage: false, timeout: 30000 })
      console.log(`Captured ${name} ${width}x${height}: ${join(output, `final-${name}.png`)}`)
    } catch (error) {
      console.error(`Render/capture failed (${name}): ${error.message}`)
      exitCode = error.name === 'TimeoutError' && !browser.isConnected() ? 75 : 1
      await page.close()
      break
    }
    await page.close()
    exitCode = 0
  }
} catch (error) {
  console.error(`Browser capture infrastructure failed: ${error.message}`)
  exitCode = 75
} finally {
  try { await browser?.close() } catch (error) {
    console.error(`Could not close capture browser cleanly: ${error.message}`)
    if (exitCode === 0) exitCode = 75
  }
}
process.exitCode = exitCode
JS
