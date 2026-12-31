// @vitest-environment jsdom
import { describe, expect, it } from 'vitest'
import en from '../locales/en.json'
import { pickLanguage } from './i18n'

const translations = import.meta.glob<Record<string, unknown>>(
  '../locales/*.json',
  { eager: true, import: 'default' },
)
function keys(value: Record<string, unknown>, prefix = ''): string[] {
  return Object.entries(value)
    .flatMap(([key, item]) =>
      item && typeof item === 'object'
        ? keys(Object.fromEntries(Object.entries(item)), `${prefix}${key}.`)
        : [`${prefix}${key}`],
    )
    .sort()
}

describe('translation completeness', () => {
  it.each(Object.entries(translations))(
    '%s has every English key',
    (_, translation) => {
      expect(keys(translation)).toEqual(keys(en))
    },
  )
})

describe('language selection', () => {
  it.each([
    [['nb-NO', 'en'], 'no'],
    [['nn'], 'no'],
    [['ja', 'de-CH', 'en'], 'de'],
    [['zh-Hans-CN'], 'zh'],
    [['ja', 'constructor'], 'en'],
    [[], 'en'],
  ])('picks a translation for %j', (preferred, expected) => {
    expect(pickLanguage(preferred)).toBe(expected)
  })
})
