import { beforeAll, describe, it, expect } from 'vitest';

/**
 * Номера с буквой впереди и порядок частей (26.12).
 *
 * <h3>🔴 Зачем тест</h3>
 *
 * «Spring шаг за шагом» — одна рубрика на все кузницы Spring (владелец 22.12): «сначала boot, кто собрал
 * программу, потом веб, кто отвечает». Счёта в ней два: у веба — 0, 1, 2…, у Boot — Б1, Б2… с адресом `b1-…`.
 * Порядок чтения задаёт список частей в манифесте, а не номер, и сломать его молча легко: переставил
 * часть — «дальше» после статьи 6 ведёт не туда, а сборка зелёная. Тест идёт по собранным страницам, как читатель.
 *
 * <h3>⚠️ Часть Boot выходит вместе со своей кузницей</h3>
 *
 * До первой вышедшей статьи части на странице нет вовсе (`"quiet"` в `build.py`). Поэтому проверки
 * Boot смотрят, вышла ли часть: нет — её не должно быть ни в одном списке.
 */

const pages = import.meta.glob('../public/ledger/**/index.html', {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>;

/** Разобранные страницы: адрес → документ. Заполняется один раз, в `beforeAll`. */
const docs = new Map<string, Document>();

const RUBRICS = ['articles', 'testing', 'data', 'streams', 'algorithms', 'spring'];
const BOOT = 'who-built-the-program';

interface Row { num: string; href: string; title: string; part: string }

const text = (el: Element | null | undefined) => el?.textContent?.replace(/\s+/g, ' ').trim() ?? '';

/** Вышедшие статьи рубрики в том порядке, в каком они стоят на её странице, — через все части. */
function rows(rubric: string): Row[] {
  const page = docs.get(`/ledger/${rubric}`)!;
  return [...page.querySelectorAll('.lg-series')].flatMap((part) =>
    [...part.querySelectorAll('.lg-list li:not(.soon)')].map((li) => ({
      num: text(li.querySelector('.n')),
      href: li.querySelector('a')?.getAttribute('href') ?? '',
      title: text(li.querySelector('a')),
      part: part.id,
    })));
}

/** Номер → начало адреса: Б1 → b1, 3а → 3a, 9б → 9b. */
const latin = (num: string) => num.replace(/^Б/, 'b').replace(/а$/, 'a').replace(/б$/, 'b');

describe('части рубрики и номера с буквой', { timeout: 30_000 }, () => {
  beforeAll(() => {
    const parser = new DOMParser();
    for (const [file, html] of Object.entries(pages)) {
      docs.set(file.replace('../public', '').replace(/\/index\.html$/, ''), parser.parseFromString(html, 'text/html'));
    }
  }, 120_000);

  it('🔴 «Spring шаг за шагом»: сначала «Кто собрал программу», потом «Сервис отвечает», потом «Ручка всерьёз»', () => {
    const page = docs.get('/ledger/spring')!;
    const parts = [...page.querySelectorAll('.lg-series')].map((s) => `${s.id}: ${text(s.querySelector('.lg-sname'))}`);
    const web = ['first-time-in-spring: Сервис отвечает', 'handle-for-real: Ручка всерьёз'];
    const bootIsOut = [...docs.keys()].some((address) => /^\/ledger\/spring\/b\d/.test(address));
    expect(parts).toEqual(bootIsOut ? [`${BOOT}: Кто собрал программу`, ...web] : web);
    // Открыта первая часть, и у каждой названо место: «серия 1 из 3».
    expect(page.querySelector('.lg-series.on')?.id).toBe(parts[0].split(':')[0]);
    [...page.querySelectorAll('.lg-series')].forEach((s, k) => {
      expect(text(s.querySelector('.lg-kick')), s.id).toContain(`серия ${k + 1} из ${parts.length}`);
    });
  });

  it('🔴 у статей о Boot — Б1, Б2… и адрес b1-…; у веба — прежние числа; части счёт не смешивают', () => {
    const spring = rows('spring');
    expect(spring.length).toBeGreaterThanOrEqual(9);
    for (const row of spring) {
      expect(row.num, row.href).toMatch(row.part === BOOT ? /^Б\d+[аб]?$/ : /^\d+[аб]?$/);
    }
    // Вышедшие адреса не меняются никогда — на какой бы части ни стояла статья.
    expect(spring.map((row) => row.href)).toEqual(expect.arrayContaining([
      '0-what-happens', '1-menu', '2-json', '3-address', '4-order', '5-methods', '6-test', '7-validation', '8-errors',
    ].map((slug) => `/ledger/spring/${slug}`)));
  });

  it('🔑 номер один и тот же в списке, в адресе, в пути и над заголовком статьи', () => {
    for (const rubric of RUBRICS) {
      for (const row of rows(rubric)) {
        expect(row.href.startsWith(`/ledger/${rubric}/${latin(row.num)}-`), `${row.num} → ${row.href}`).toBe(true);
        const article = docs.get(row.href)!;
        expect(text(article.querySelector('.lg-where [aria-current]')), row.href).toMatch(new RegExp(`^статья ${row.num}( из \\d+)?$`));
        expect(text(article.querySelector('.lg-kick')), row.href).toContain(` · статья ${row.num} · `);
      }
    }
  });

  it('🔴 «статья n из m»: номер не больше счёта; серия, что продолжает нумерацию раздела, — без «из m»', () => {
    for (const [address, article] of docs) {
      const place = /^(?:статья|article) \D*(\d+)\D* (?:из|of) (\d+)$/i.exec(text(article.querySelector('.lg-where [aria-current]')));
      if (place) expect(Number(place[1]), address).toBeLessThanOrEqual(Number(place[2]));
    }
    expect(text(docs.get('/ledger/spring/8-errors')!.querySelector('.lg-where [aria-current]'))).toBe('статья 8');
    expect(text(docs.get('/ledger/spring/6-test')!.querySelector('.lg-where [aria-current]'))).toBe('статья 6 из 7');
  });

  it('🔴 «дальше» ведёт по списку рубрики — внутри части и через её границу; «назад» — к своей части', () => {
    for (const rubric of RUBRICS) {
      const list = rows(rubric);
      expect(list.length, rubric).toBeGreaterThan(5);
      list.forEach((row, i) => {
        const pager = docs.get(row.href)!.querySelector('.lg-pn')!;
        expect(pager.querySelector('a')?.getAttribute('href'), row.href).toBe(`/ledger/${rubric}#${row.part}`);
        const next = list[i + 1];
        const link = pager.querySelector('a.r');
        expect(link?.getAttribute('href'), row.href).toBe(next?.href);
        if (next) {
          expect(text(link?.querySelector('span')), row.href).toBe(`статья ${next.num} →`);
          expect(text(link?.querySelector('b')), row.href).toBe(next.title);
        }
      });
    }
  });

  it('граница частей в Spring: последняя статья о Boot → 0, статья 6 → 7', () => {
    const list = rows('spring');
    const after = (i: number) => docs.get(list[i].href)!.querySelector('.lg-pn a.r')?.getAttribute('href');
    const boot = list.filter((row) => row.part === BOOT);
    expect(list[boot.length].href).toBe('/ledger/spring/0-what-happens');
    if (boot.length) expect(after(boot.length - 1)).toBe('/ledger/spring/0-what-happens');
    expect(after(list.findIndex((row) => row.num === '6'))).toBe('/ledger/spring/7-validation');
  });
});
