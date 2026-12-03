import { beforeAll, describe, it, expect } from 'vitest';

/**
 * Ссылки раздела статей ведут туда, где страница есть (09.10).
 *
 * <h3>🔴 Зачем тест</h3>
 *
 * С 09.10 раздел — рубрики: `/ledger/articles/0-before-spring` вместо
 * `/ledger/do-spring`. Страницы связаны между собой десятками ссылок:
 * главная раздела → рубрика → статья, «назад» и «дальше», путь наверху,
 * «Продолжение следует». Ссылки пишет генератор (`tools/site/build.py`),
 * и ошибка в нём — опечатка в адресе, забытый номер — даёт не красную
 * сборку, а «Такой страницы нет» у человека на сайте: адрес, которого
 * нет в папке, сайт отдаёт приложению.
 * <p>
 * Тест читает собранные страницы и проверяет каждую ссылку внутрь раздела:
 * такая страница или такой файл в `public/ledger/` есть, адрес — без
 * слеша на конце. И что каждая страница есть в карте сайта под тем же
 * адресом, что в её canonical.
 *
 * <h3>⚠️ Каждая страница разбирается один раз (25.10)</h3>
 *
 * Прежде каждая проверка разбирала все страницы заново, а проверка якорей —
 * ещё и страницу-цель на КАЖДУЮ ссылку с якорем. На 37 страницах это шло
 * по 3–4 с на проверку; на 60, когда вышли статьи 3а–18 и «Тесты» 3–7,
 * на ноутбуке — по 7–9 с, и пять проверок падали по таймауту 5 с, хотя
 * ссылки целы. Теперь страницы разбираются один раз в `beforeAll`, а
 * проверки читают готовые документы — тот же приём, что таймаут блока
 * у теста шапки, только без лишних разборов.
 *
 * <h3>🔑 Переводы (25.10)</h3>
 *
 * Английские страницы — `/en/ledger/…`, тот же номер и то же слово. Те же
 * проверки идут и по ним; сверх того — пары `hreflang` взаимны (страница
 * называет перевод, перевод называет её), а переключатель языка ведёт
 * на страницу, которая есть. Пока перевода нет, эти проверки пусты — и это
 * не ошибка: страниц `/en/` просто не собрано.
 */

const SITE = 'https://hammerhall.io';

/** Собранные страницы раздела — как текст: русские и переводы (/en/ledger/…). */
const pages = import.meta.glob(['../public/ledger/**/index.html', '../public/*/ledger/**/index.html'], {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>;

/** Все файлы раздела — только имена: картинки и стили не загружаем. */
const files = Object.keys(import.meta.glob(['../public/ledger/**/*', '../public/*/ledger/**/*']));

/** Карты раздела — у каждого языка своя (03.12): /ledger/sitemap.xml, /en/ledger/sitemap.xml. */
const sitemaps = import.meta.glob(['../public/ledger/sitemap.xml', '../public/*/ledger/sitemap.xml'], {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>;
const sitemap = Object.values(sitemaps).join('\n');

/**
 * ../public/ledger/articles/0-before-spring/index.html → /ledger/articles/0-before-spring,
 * ../public/en/ledger/articles/4-web/index.html → /en/ledger/articles/4-web
 */
function addressOf(file: string): string {
  return file.replace('../public', '').replace(/\/index\.html$/, '');
}

const addresses = new Set(Object.keys(pages).map(addressOf));
const assets = new Set(files.map((f) => f.replace('../public', '')));

/** Разобранные страницы: файл → документ. Заполняется один раз, в `beforeAll`. */
const docs = new Map<string, Document>();

/** id элементов страницы по её адресу — для проверки якорей. */
const idsByAddress = new Map<string, Set<string>>();

function docOf(file: string): Document {
  const doc = docs.get(file);
  if (!doc) throw new Error(`страница не разобрана: ${file}`);
  return doc;
}

/** Раздел на любом языке: /ledger…, /en/ledger… */
const SECTION = /^(?:\/[a-z]{2})?\/ledger(?:[/#?]|$)/;

/** Язык страницы по её адресу: /en/ledger/… → en, /ledger/… → ru. */
const langOf = (address: string) => /^\/([a-z]{2})\/ledger/.exec(address)?.[1] ?? 'ru';

/** Ссылки внутрь раздела, с якорем: относительные и полные (https://hammerhall.io/ledger/…). */
function rawLinksOf(file: string): string[] {
  return [...docOf(file).querySelectorAll('a[href]')]
    .map((a) => a.getAttribute('href') ?? '')
    .map((href) => (href.startsWith(SITE + '/') ? href.slice(SITE.length) : href))
    .filter((href) => SECTION.test(href));
}

function linksOf(file: string): string[] {
  return rawLinksOf(file).map((href) => href.split('#')[0].split('?')[0]);
}

// 🔑 Таймаут блока — как у теста шапки: разбор всех страниц раздела растёт
// с каждым новым текстом, а под нагрузкой полного прогона идёт медленнее.
describe('ссылки раздела статей', { timeout: 30_000 }, () => {
  beforeAll(() => {
    const parser = new DOMParser();
    for (const [file, html] of Object.entries(pages)) {
      const doc = parser.parseFromString(html, 'text/html');
      docs.set(file, doc);
      idsByAddress.set(addressOf(file), new Set([...doc.querySelectorAll('[id]')].map((e) => e.id)));
    }
  }, 120_000);

  it('🔑 страницы собраны: главная раздела, рубрики и тексты', () => {
    // Пустой список сделал бы все проверки ниже зелёными и бессмысленными.
    expect(addresses.has('/ledger')).toBe(true);
    expect([...addresses].filter((a) => a.split('/').length === 4).length).toBeGreaterThanOrEqual(3);
  });

  it('🔴 каждая ссылка внутрь раздела ведёт на страницу или файл, который есть', () => {
    const broken: string[] = [];
    for (const file of Object.keys(pages)) {
      for (const href of linksOf(file)) {
        if (!addresses.has(href) && !assets.has(href)) {
          broken.push(`${addressOf(file)} → ${href}`);
        }
      }
    }
    expect(broken).toEqual([]);
  });

  it('якорь в ссылке (#red-to-green) есть на странице, куда ведёт ссылка', () => {
    const missing: string[] = [];
    for (const file of Object.keys(pages)) {
      for (const href of rawLinksOf(file)) {
        const [path, anchor] = href.split('#');
        const targetIds = idsByAddress.get(path.split('?')[0]);
        if (anchor && targetIds && !targetIds.has(decodeURIComponent(anchor))) {
          missing.push(`${addressOf(file)} → ${href}`);
        }
      }
    }
    expect(missing).toEqual([]);
  });

  it('⚠️ адреса страниц в ссылках — без слеша на конце', () => {
    const withSlash: string[] = [];
    for (const file of Object.keys(pages)) {
      for (const href of linksOf(file)) {
        if (href.endsWith('/')) withSlash.push(`${addressOf(file)} → ${href}`);
      }
    }
    expect(withSlash).toEqual([]);
  });

  it('в картах раздела — ровно страницы раздела: ни лишних, ни пропущенных', () => {
    const locs = [...sitemap.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1].slice(SITE.length));
    expect(locs.filter((loc) => !addresses.has(loc))).toEqual([]);
    expect(new Set(locs).size).toBe(addresses.size);
  });

  it('🔑 каждая карта — только адреса своего пути: /ledger — в /ledger/sitemap.xml, /en/ledger — в своей', () => {
    expect(Object.keys(sitemaps).sort()).toEqual(['../public/en/ledger/sitemap.xml', '../public/ledger/sitemap.xml']);
    for (const [file, xml] of Object.entries(sitemaps)) {
      const base = file.replace('../public', '').replace(/\/sitemap\.xml$/, '');
      const locs = [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1].slice(SITE.length));
      expect(locs.length, file).toBeGreaterThan(1);
      for (const loc of locs) {
        expect(loc === base || loc.startsWith(`${base}/`), `${file}: ${loc}`).toBe(true);
      }
    }
  });

  it('у каждой страницы canonical — её адрес, и он есть в карте сайта', () => {
    for (const file of Object.keys(pages)) {
      const canonical = docOf(file).querySelector('link[rel="canonical"]')?.getAttribute('href');
      expect(canonical, file).toBe(SITE + addressOf(file));
      expect(sitemap, file).toContain(`<loc>${canonical}</loc>`);
    }
  });

  it('у каждой страницы своя картинка превью лежит рядом', () => {
    for (const file of Object.keys(pages)) {
      const image = docOf(file).querySelector('meta[property="og:image"]')?.getAttribute('content') ?? '';
      expect(image, file).toBe(`${SITE}${addressOf(file)}/og.png`);
      expect(assets.has(`${addressOf(file)}/og.png`), file).toBe(true);
    }
  });
  it('🔑 у страницы свой язык: <html lang> — по адресу', () => {
    for (const file of Object.keys(pages)) {
      expect(docOf(file).documentElement.getAttribute('lang'), file).toBe(langOf(addressOf(file)));
    }
  });

  it('🔴 пары hreflang взаимны: перевод называет страницу, страница — перевод', () => {
    const broken: string[] = [];
    const alternatesOf = (file: string) =>
      new Map(
        [...docOf(file).querySelectorAll('link[rel="alternate"][hreflang]')].map((l) => [
          l.getAttribute('hreflang') ?? '',
          l.getAttribute('href') ?? '',
        ]),
      );
    const fileByAddress = new Map(Object.keys(pages).map((file) => [addressOf(file), file]));
    for (const file of Object.keys(pages)) {
      const self = SITE + addressOf(file);
      const alt = alternatesOf(file);
      if (alt.size === 0) continue;
      if (alt.get(langOf(addressOf(file))) !== self) broken.push(`${addressOf(file)}: нет hreflang на себя`);
      if (!alt.has('x-default') || alt.get('x-default') !== alt.get('ru')) {
        broken.push(`${addressOf(file)}: x-default — не русская версия`);
      }
      for (const [lang, href] of alt) {
        if (lang === 'x-default') continue;
        const target = fileByAddress.get(href.slice(SITE.length));
        if (!target) {
          broken.push(`${addressOf(file)} → ${lang}: ${href} — такой страницы нет`);
        } else if (alternatesOf(target).get(langOf(addressOf(file))) !== self) {
          broken.push(`${addressOf(file)} → ${lang}: ${href} не называет страницу в ответ`);
        }
      }
    }
    expect(broken).toEqual([]);
  });

  it('🔴 переключатель языка ведёт на страницу, которая есть, и на другом языке', () => {
    const broken: string[] = [];
    for (const file of Object.keys(pages)) {
      for (const link of docOf(file).querySelectorAll('[data-lang-switch]')) {
        const href = link.getAttribute('href') ?? '';
        const to = link.getAttribute('data-lang-switch');
        if (!addresses.has(href)) broken.push(`${addressOf(file)} → ${href}: страницы нет`);
        if (langOf(href) !== to || to === langOf(addressOf(file))) {
          broken.push(`${addressOf(file)} → ${href}: язык ${to} не тот`);
        }
      }
    }
    expect(broken).toEqual([]);
  });

  it('у страницы в карте сайта — те же пары hreflang, что на самой странице', () => {
    // <url><loc>адрес</loc>…<xhtml:link hreflang="…" href="…"/>…</url> → адрес → [(язык, адрес)]
    const inSitemap = new Map(
      [...sitemap.matchAll(/<url><loc>([^<]+)<\/loc>(.*?)<\/url>/gs)].map((m) => [
        m[1],
        [...m[2].matchAll(/hreflang="([^"]+)" href="([^"]+)"/g)].map((x) => `${x[1]} ${x[2]}`),
      ]),
    );
    for (const file of Object.keys(pages)) {
      const onPage = [...docOf(file).querySelectorAll('link[rel="alternate"][hreflang]')].map(
        (l) => `${l.getAttribute('hreflang')} ${l.getAttribute('href')}`,
      );
      expect(inSitemap.get(SITE + addressOf(file)), addressOf(file)).toEqual(onPage);
    }
  });
});
