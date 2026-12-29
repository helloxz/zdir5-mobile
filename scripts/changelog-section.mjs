#!/usr/bin/env node
// Extracts the changelog section for a given release version from CHANGELOG.md
// into README.md so soft.xiaoz.org serves it alongside the Android APK assets.
// Usage: node scripts/changelog-section.mjs <version> <output-file>
import { readFileSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'

const [rawVersion, output] = process.argv.slice(2)
if (!rawVersion || !output) {
  console.error('usage: node scripts/changelog-section.mjs <version> <output-file>')
  process.exit(1)
}

const version = rawVersion.replace(/^v/i, '')
const escaped = version.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
const heading = new RegExp(`^##\\s+\\[?v?${escaped}\\]?(?:\\s|$)`)
const lines = readFileSync(resolve(process.cwd(), 'CHANGELOG.md'), 'utf8').split(/\r?\n/)

let start = -1
for (let i = 0; i < lines.length; i += 1) {
  if (heading.test(lines[i])) {
    start = i
    break
  }
}
if (start === -1) {
  console.error(`CHANGELOG.md missing release notes section for ${version} (expected "## ${version}")`)
  process.exit(1)
}

let end = lines.length
for (let i = start + 1; i < lines.length; i += 1) {
  if (/^##\s+/.test(lines[i])) {
    end = i
    break
  }
}

const section = lines.slice(start, end).join('\n').trim()
if (!section) {
  console.error(`CHANGELOG.md release notes section for ${version} is empty`)
  process.exit(1)
}
writeFileSync(resolve(process.cwd(), output), `${section}\n`)
