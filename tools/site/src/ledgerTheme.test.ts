import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import ledgerJs from '../public/ledger/ledger.js?raw';

/**
 * Оформление статей — общей кукой с сайтом и газетой (владелец 01.12, ~16:20: «давай всё соберём воедино»).
 *
 * <h3>🔑 Что проверяется</h3>
 *
 * Кука `hh-theme` на весь `.hammerhall.io` с нейтральными именами — та же, что пишет сайт (`src/theme.ts`)
 * и газета (`hammerhall-gm`, `theme.js`). Кто прав, если кука и хранилище разошлись: кука сменилась
 * с тех пор, как её видели (`hammerhall-theme-cookie`), — оформление переключили в газете; не сменилась —
 * правда в хранилище, и кука догоняет его.
 *
 * Проверяется собранный файл (`tools/site/public/ledger/ledger.js`), а не исходник: на сайт уезжает он.
 */

/** Запустить ledger.js как на странице; обработчик DOMContentLoaded вернуть, а не вешать на документ. */
function load(): () => void {
  let ready: () => void = () => undefined;
  const spy = vi.spyOn(document, 'addEventListener').mockImplementation(((type: string, listener: () => void) => {
    if (type === 'DOMContentLoaded') ready = listener;
  }) as never);
  try {
    new Function(ledgerJs)();
  } finally {
    spy.mockRestore();
  }
  return ready;
}

const cookie = (): string | null =>
  document.cookie.split('; ').find((part) => part.startsWith('hh-theme='))?.slice('hh-theme='.length) ?? null;
const setCookie = (value: string) => {
  document.cookie = `hh-theme=${value}; Path=/`;
};
const clearCookie = () => {
  document.cookie = 'hh-theme=; Path=/; Max-Age=0';
};
const theme = () => document.documentElement.dataset.theme;

describe('оформление статей — общая кука с сайтом и газетой', () => {
  beforeEach(() => {
    localStorage.clear();
    clearCookie();
    delete document.documentElement.dataset.theme;
  });
  afterEach(() => {
    clearCookie();
    document.body.innerHTML = '';
  });

  it('куки нет — оформление из хранилища, кука его догоняет', () => {
    localStorage.setItem('hammerhall-theme', 'morning');
    load();
    expect(theme()).toBe('morning');
    expect(cookie()).toBe('morning');
    expect(localStorage.getItem('hammerhall-theme-cookie')).toBe('morning');
  });

  it('первый вход — «Сталь», в куке — steel', () => {
    load();
    expect(theme()).toBe('dark');
    expect(cookie()).toBe('steel');
  });

  it('🔑 кука сменилась в газете — статьи берут её и запоминают', () => {
    localStorage.setItem('hammerhall-theme', 'morning');
    localStorage.setItem('hammerhall-theme-cookie', 'morning');
    setCookie('moon');
    load();
    expect(theme()).toBe('light');
    expect(localStorage.getItem('hammerhall-theme')).toBe('light');
    expect(localStorage.getItem('hammerhall-theme-cookie')).toBe('moon');
  });

  it('кука та же, что видели, — правда в хранилище (его меняет и сайт), кука догоняет', () => {
    localStorage.setItem('hammerhall-theme', 'parchment');
    localStorage.setItem('hammerhall-theme-cookie', 'night');
    setCookie('night');
    load();
    expect(theme()).toBe('parchment');
    expect(cookie()).toBe('parchment');
  });

  it('⚠️ незнакомое имя в куке — не оформление: остаётся хранилище', () => {
    for (const value of ['blue', 'dark', 'light', 'constructor', 'toString']) {
      localStorage.setItem('hammerhall-theme', 'night');
      localStorage.removeItem('hammerhall-theme-cookie');
      setCookie(value);
      load();
      expect(theme(), value).toBe('night');
      expect(cookie(), value).toBe('night');
    }
  });

  it('🔑 круг оформления пишет и хранилище, и куку', () => {
    localStorage.setItem('hammerhall-theme', 'parchment');
    const ready = load();
    document.body.innerHTML = '<button type="button" data-theme-toggle><span class="g-half"></span></button>';
    ready();
    const button = document.querySelector<HTMLButtonElement>('[data-theme-toggle]')!;
    button.click();
    expect(theme()).toBe('light');
    expect(localStorage.getItem('hammerhall-theme')).toBe('light');
    expect(cookie()).toBe('moon');
    expect(localStorage.getItem('hammerhall-theme-cookie')).toBe('moon');
    button.click();
    expect(theme()).toBe('dark');
    expect(cookie()).toBe('steel');
  });

  it('имена в куке — по местам круга, как у сайта и газеты', () => {
    const list = (re: RegExp) => (ledgerJs.match(re)?.[1] ?? '').split(',').map((s) => s.trim().replace(/'/g, ''));
    expect(list(/var THEMES = \[([^\]]*)\]/)).toEqual(['dark', 'night', 'morning', 'parchment', 'light']);
    expect(list(/var SHARED = \[([^\]]*)\]/)).toEqual(['steel', 'night', 'morning', 'parchment', 'moon']);
  });
});
