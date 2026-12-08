import { describe, it, expect } from 'vitest';
import site from '../contract/site.json';
import headerCss from '../contract/header.css?raw';
import ledgerCss from '../public/ledger/ledger.css?raw';
import ledgerJs from '../public/ledger/ledger.js?raw';

/**
 * Шапка раздела статей — общая шапка «Г», та же, что у сайта (30.11).
 *
 * <h3>🔴 Зачем тест</h3>
 *
 * Страницы `/ledger` — статика: их шапку пишет генератор (`tools/site/build.py`),
 * а шапку сайта — сам сайт. Разметка живёт в двух местах. Владелец 30.11, 18:00:
 * «шапка однозначная везде должна быть».
 * <p>
 * С 03.12 сборка статей живёт в Ledger, кода сайта здесь нет (три проекта — три
 * сборки, общий вид — договором). Договор — `contract/site.json`: разделы шапки сайта,
 * её правая часть для гостя, вошедшего и админа, круг оформлений, шрифты; правила
 * шапки — `contract/header.css`, копия блока `g.css` сайта. Тест сверяет собранные
 * страницы с договором. Сайт поменял шапку — поправь договор отдельным PR
 * (README, «Договор с сайтом») и пересобери раздел (`python3 tools/site/build.py`).
 *
 * <h3>🔑 Переводы</h3>
 *
 * У английских страниц (`/en/ledger/…`) — короткая шапка, как у английской
 * газеты: газета и статьи, глобус, оформление. Приложение пока только
 * по-русски — пунктов, ведущих на русские страницы, перевод не обещает.
 */

const LEDGER_PATH = site.ledgerPath;

/** Собранные страницы раздела — как текст: оглавление и статьи. Русские. */
const pages = import.meta.glob('../public/ledger/**/index.html', {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>;

/** Переводы: /en/ledger/… и следующие языки. */
const translated = import.meta.glob('../public/*/ledger/**/index.html', {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>;

/** Файлы шрифтов шапки, которые сборка положила рядом со стилями. */
const fontFiles = Object.keys(import.meta.glob('../public/ledger/fonts/*.woff2'));

type Role = 'guest' | 'user' | 'admin';
type Item = { label: string; href: string };

/**
 * Шапки, уже вынутые из страниц. ⚠️ Страница разбирается один раз (25.10):
 * проверки обходят 3 роли × все страницы.
 */
const headers = new Map<string, HTMLElement>();

function headerOf(page: string): HTMLElement {
  const cached = headers.get(page);
  if (cached) return cached;
  const doc = new DOMParser().parseFromString(page, 'text/html');
  const header = doc.querySelector('header.g-head');
  if (header === null) {
    throw new Error('на странице раздела нет общей шапки header.g-head');
  }
  headers.set(page, header as HTMLElement);
  return header as HTMLElement;
}

/** Что увидит человек с этой ролью: пометка data-for решает, кому пункт. */
function visibleTo(role: Role, el: Element): boolean {
  const forWho = el.getAttribute('data-for');
  if (forWho === null) return true;
  if (forWho === 'guest') return role === 'guest';
  if (forWho === 'user') return role !== 'guest';
  return role === 'admin';
}

/** Подпись пункта — без метки «набор»: её видно, только пока идёт набор (ledgerLab.test.ts). */
function labelOf(a: Element): string {
  const copy = a.cloneNode(true) as Element;
  copy.querySelectorAll('[data-lab-badge]').forEach((badge) => badge.remove());
  return copy.textContent?.trim() ?? '';
}

function items(links: Element[]): Item[] {
  return links.map((a) => ({ label: labelOf(a), href: a.getAttribute('href') ?? '' }));
}

function navOf(header: Element): Item[] {
  return items([...header.querySelectorAll('nav.g-nav a')]);
}

/**
 * Правая часть шапки так, как её видно: глобус, круг оформления, вход или кабинет.
 * Адрес глобуса у каждой страницы свой, ник вошедшего статика узнаёт скриптом —
 * их тест не сравнивает, сравнивает всё остальное.
 */
function toolsOf(header: Element, role: Role): string[] {
  return [...header.querySelectorAll('.g-tools > *')]
    .filter((el) => visibleTo(role, el))
    .map((el) => {
      const cls = el.getAttribute('class') ?? '';
      if (el.hasAttribute('hreflang')) {
        return `${el.tagName} ${cls} → ${el.getAttribute('hreflang')} «${el.getAttribute('aria-label')}»`;
      }
      if (cls.includes('g-pill')) return `${el.tagName} ${cls} ${el.getAttribute('href')} [ник]`;
      const label = el.getAttribute('aria-label') ?? el.textContent?.trim();
      return `${el.tagName} ${cls} ${el.getAttribute('href') ?? ''} «${label}»`;
    });
}


/** Шапка без глобуса: у каждой страницы он ведёт на свой адрес. */
function withoutGlobe(page: string): string {
  const header = headerOf(page).cloneNode(true) as HTMLElement;
  header.querySelectorAll('[data-lang-switch]').forEach((link) => link.remove());
  return header.outerHTML;
}

/** Язык страницы перевода по имени файла: ../public/en/ledger/… → en. */
const langOf = (name: string) => /\.\.\/public\/([a-z]{2})\/ledger\//.exec(name)?.[1] ?? 'ru';

const pageNames = Object.keys(pages);
const ROLES: Role[] = ['guest', 'user', 'admin'];

// ⚠️ Каждая проверка обходит ВСЕ страницы раздела, и время растёт вместе
// с разделом. Запас — на рост раздела; ошибку теста таймаут не прячет.
describe('шапка раздела статей', { timeout: 30_000 }, () => {
  it('🔑 страницы раздела собраны: оглавление и статьи', () => {
    // Пустой список сделал бы все проверки ниже зелёными и бессмысленными.
    expect(pageNames.length).toBeGreaterThanOrEqual(2);
    expect(pageNames.some((name) => name.endsWith('/ledger/index.html'))).toBe(true);
  });

  it('🔴 разделы те же, что в шапке сайта: подписи, адреса, порядок', () => {
    const expected: Item[] = site.nav;
    expect(expected).toHaveLength(8);
    for (const name of pageNames) {
      expect(navOf(headerOf(pages[name])), name).toEqual(expected);
    }
  });

  it.each<Role>(ROLES)('🔴 правая часть — та же, что у сайта: %s', (role) => {
    const expected = site.tools[role];
    expect(expected.length).toBeGreaterThanOrEqual(4);
    for (const name of pageNames) {
      expect(toolsOf(headerOf(pages[name]), role), name).toEqual(expected);
    }
  });

  it('🔑 глобус — перед кругом оформления, значком, без букв «RU / EN»', () => {
    for (const name of pageNames) {
      const globe = headerOf(pages[name]).querySelector('.g-tools > a[data-lang-switch="en"]');
      expect(globe?.getAttribute('aria-label'), name).toBe('Read in English');
      expect(globe?.textContent, name).toBe('');
      expect(globe?.querySelector('svg')?.getAttribute('aria-hidden'), name).toBe('true');
      expect(globe?.nextElementSibling?.hasAttribute('data-theme-toggle'), name).toBe(true);
    }
  });

  it('знак ведёт на главную сайта, как в шапке сайта', () => {
    for (const name of pageNames) {
      const mark = headerOf(pages[name]).querySelector('a.g-mark');
      expect(mark?.getAttribute('href'), name).toBe(site.mark);
      expect(mark?.textContent, name).toBe('Hammerhall');
    }
  });

  it('«Статьи» подсвечены на каждой странице раздела — и только они', () => {
    for (const name of pageNames) {
      const active = [...headerOf(pages[name]).querySelectorAll('nav.g-nav a.active')];
      expect(active.map((a) => a.getAttribute('href')), name).toEqual([LEDGER_PATH]);
      expect(active[0].getAttribute('aria-current'), name).toBe('page');
    }
  });

  it('⚠️ шапка одна на все страницы раздела — до символа, кроме глобуса', () => {
    const first = withoutGlobe(pages[pageNames[0]]);
    for (const name of pageNames) {
      expect(withoutGlobe(pages[name]), name).toBe(first);
    }
  });
});

const translatedNames = Object.keys(translated);

describe('шапка переводов', { timeout: 30_000 }, () => {
  it('🔴 короткая шапка, как у английской газеты: газета и статьи, «Articles» подсвечены', () => {
    expect(translatedNames.length).toBeGreaterThanOrEqual(1);
    for (const name of translatedNames) {
      const home = `/${langOf(name)}/ledger`;
      const header = headerOf(translated[name]);
      expect(header.querySelector('a.g-mark')?.getAttribute('href'), name).toBe(home);
      expect(navOf(header), name).toEqual([
        { label: 'GM, Midgard', href: 'https://gm.hammerhall.io/en' },
        { label: 'Articles', href: home },
      ]);
      const active = header.querySelector('nav.g-nav a.active');
      expect(active?.getAttribute('href'), name).toBe(home);
      expect(active?.getAttribute('aria-current'), name).toBe('page');
    }
  });

  it('🔴 ни кабинета, ни «Войти» и «Выйти»: приложение пока только по-русски', () => {
    for (const name of translatedNames) {
      const header = headerOf(translated[name]);
      expect(header.querySelectorAll('[data-for]').length, name).toBe(0);
      expect(header.querySelector('[data-sign-out]'), name).toBeNull();
      expect(header.querySelector('a[href="/login"], a[href="/sales"], a[href="/register"]'), name).toBeNull();
    }
  });

  it('глобус на русский, потом круг оформления с английской подписью', () => {
    for (const name of translatedNames) {
      expect(toolsOf(headerOf(translated[name]), 'guest'), name).toEqual([
        'A g-icon → ru «Читать по-русски»',
        'BUTTON g-icon  «Appearance: Steel. Press for Night»',
      ]);
    }
  });

  it('⚠️ шапка перевода одна на все его страницы — до символа, кроме глобуса', () => {
    const first = new Map<string, string>();
    for (const name of translatedNames) {
      const lang = langOf(name);
      const header = withoutGlobe(translated[name]);
      if (!first.has(lang)) first.set(lang, header);
      expect(header, name).toBe(first.get(lang));
    }
  });
});

describe('оформление шапки статей', () => {
  it('🔴 правила шапки в ledger.css — блок договора: поправил договор — пересобери раздел', () => {
    expect(headerCss.startsWith('/* ═══ ОБЩАЯ ШАПКА')).toBe(true);
    expect(headerCss).not.toContain('/* ═══ КОНЕЦ ОБЩЕЙ ШАПКИ');
    expect(ledgerCss).toContain(headerCss.trimEnd());
  });

  it('🔴 в блоке шапки договора — только правила шапки: остальное в статьи не уезжает', () => {
    const block = headerCss.replace(/\/\*[\s\S]*?\*\//g, '');
    const selectors = [...block.matchAll(/([^{}]+)\{/g)]
      .map((m) => m[1].trim())
      .filter((sel) => !sel.startsWith('@'));
    expect(selectors.length).toBeGreaterThan(10);
    const header = /\.g-(head|mark|nav|grow|tools|quiet|icon|half|cta|pill|ava|out|wideonly)\b/;
    for (const sel of selectors) {
      for (const part of sel.split(',')) {
        expect(part.trim(), part).toMatch(header);
      }
    }
  });

  it('шрифты шапки и текста — те же пакеты, что у сайта, файлы лежат рядом', () => {
    const urls = [...ledgerCss.matchAll(/url\((\/ledger\/fonts\/([\w-]+)\.woff2)\)/g)];
    expect(urls.length).toBeGreaterThanOrEqual(7);
    for (const [, url, file] of urls) {
      expect(fontFiles, url).toContain(`../public${url}`);
      const m = /^(ibm-plex-(?:sans|serif)|jetbrains-mono)-(cyrillic|latin)-(\d+)-normal$/.exec(file);
      expect(m, file).not.toBeNull();
      expect(site.fonts, file).toContain(`${m?.[1]}/${m?.[2]}-${m?.[3]}.css`);
    }
    expect(fontFiles).toHaveLength(urls.length);
  });

  it('🔴 круг оформления статей — тот же, что у сайта: ключи, порядок, имена', () => {
    const list = (re: RegExp) => [...(re.exec(ledgerJs)?.[1] ?? '').matchAll(/'([^']+)'/g)].map((m) => m[1]);
    expect(list(/var THEMES = \[([^\]]*)\]/)).toEqual(site.themes);
    expect(list(/names: \[([^\]]*)\]/)).toEqual(site.themeNames);
  });

  it('у каждого оформления сайта — свои цвета в ledger.css', () => {
    for (const theme of site.themes.filter((t) => t !== 'dark')) {
      expect(ledgerCss, theme).toMatch(new RegExp(`\\[data-theme='${theme}'\\] \\{\\s*--bg:`));
      expect(ledgerCss, theme).toMatch(new RegExp(`\\[data-theme='${theme}'\\] \\{\\s*--code-kw:`));
    }
  });
});
