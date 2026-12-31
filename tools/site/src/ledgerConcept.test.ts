import { beforeAll, describe, it, expect } from 'vitest';
import site from '../contract/site.json';
import ledgerCss from '../public/ledger/ledger.css?raw';

const STREAM_FACTS = site.streamFacts;
/** «834 задачи», «35 задач»: слово при числе — по правилам языка, а не как было при прежнем числе. */
const tasksSay = (n: number) => `${n} ${({ one: 'задача', few: 'задачи' } as Record<string, string>)[new Intl.PluralRules('ru').select(n)] ?? 'задач'}`;

/**
 * Раздел статей — как в концепте «Г» (01.12, владелец 30.11: «леджер тоже по концепту»).
 *
 * <h3>🔴 Зачем тест</h3>
 *
 * Страницы `/ledger` — статика генератора (`tools/site/build.py`). Подвал у них
 * свой, но должен быть тем же, что у сайта (`GFooter.tsx`): те же ссылки и тот же
 * порядок. Цифры кузницы в промо статей — те же, что `STREAM_FACTS` сайта.
 * С 03.12 кода сайта здесь нет: подвал и цифры — копией в договоре
 * (`contract/site.json`); сайт их поменял — поправь договор и пересобери раздел.
 *
 * <h3>⚠️ Каждая страница разбирается один раз (01.12)</h3>
 *
 * Тот же урок, что у `ledgerLinks.test.ts` (25.10): разбор 64 страниц в каждой проверке на машине
 * проверки шёл дольше 5 с, и проверка подвала упала по таймауту, хотя подвалы целы (PR #17).
 * Теперь страницы разбираются в `beforeAll`, у блока — свой запас времени.
 */

const pages = import.meta.glob('../public/ledger/**/index.html', {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>;

const page = (path: string) => pages[`../public/ledger/${path}index.html`];

function links(root: ParentNode, selector: string): string[] {
  return [...root.querySelectorAll(selector)].map(
    (a) => `${a.textContent?.trim()} → ${a.getAttribute('href')}`,
  );
}

/** Разобранные страницы: файл → документ. Заполняется один раз, в `beforeAll`. */
const docs = new Map<string, Document>();

function doc(html: string): Document {
  return new DOMParser().parseFromString(html, 'text/html');
}

const parsed = (path: string) => docs.get(`../public/ledger/${path}index.html`)!;

describe('раздел статей «Г»', { timeout: 30_000 }, () => {
  beforeAll(() => {
    for (const [file, html] of Object.entries(pages)) {
      docs.set(file, doc(html));
    }
  }, 120_000);

  it('🔴 подвал каждой страницы — тот же, что GFooter сайта: ссылки, порядок, реквизиты', () => {
    const footer = site.footer.links;
    // Реквизиты — не в репозитории (03.12): та же переменная, что у сборки.
    const legal = process.env.LEDGER_LEGAL?.trim();
    expect(legal, 'нет LEDGER_LEGAL — строка реквизитов подвала (README, «Реквизиты»)').toBeTruthy();
    expect(legal?.startsWith(site.footer.legalStart)).toBe(true);
    expect(footer.length).toBeGreaterThan(10);
    expect(docs.size).toBeGreaterThan(40);
    for (const [file, d] of docs) {
      expect(links(d, '.g-foot a'), file).toEqual(footer);
      expect(d.querySelector('.g-foot-legal')?.textContent?.replace(/\s+/g, ' ').trim(), file).toBe(legal);
    }
  });

  it('🔴 соцсети подвала — как у сайта: новая вкладка, подсказка, свой рисунок; Instagram, Facebook и YouTube — нет', () => {
    for (const [file, d] of docs) {
      const soc = [...d.querySelectorAll('.g-foot-cols > div:first-child .g-foot-soc a')];
      expect(soc.map((a) => a.getAttribute('href')), file).toEqual(['https://t.me/CovenantCode', 'https://github.com/Hammerhall']);
      for (const a of soc) {
        expect(a.getAttribute('target'), file).toBe('_blank');
        expect(a.getAttribute('rel'), file).toBe('noopener');
        expect(a.getAttribute('aria-label'), file).toBe(a.getAttribute('title'));
        expect(a.querySelector('svg')?.getAttribute('aria-hidden'), file).toBe('true');
      }
      const foot = d.querySelector('.g-foot')?.innerHTML.toLowerCase() ?? '';
      for (const banned of ['instagram', 'facebook', 'youtube']) expect(foot, file).not.toContain(banned);
    }
  });

  it('цифры кузницы в промо — те же, что на сайте', () => {
    const index = page('');
    expect(index).toContain(`Stream Forge: ${tasksSay(STREAM_FACTS.tasks)} с проверкой на сервере, ${STREAM_FACTS.free} — бесплатно.`);
    // У «Стримов» с 11-й две серии: блока справа на странице рубрики больше нет, цифры — в промо и у статей.
    expect(page('streams/')).toContain(`Stream Forge: ${tasksSay(STREAM_FACTS.tasks)} с проверкой на сервере, ${STREAM_FACTS.free} — бесплатно.`);
    const article = page('streams/1-stream-instead-of-loop/');
    expect(article).toContain(`${tasksSay(STREAM_FACTS.tasks)} на стримы`);
    expect(article).toContain(`Проверка на сервере, ${STREAM_FACTS.free} задач — бесплатно.`);
  });

  it('«Spring шаг за шагом»: у «Реши в кузнице» — кузница своей части, без цифр и цены Stream Forge; задачи — по подписке', () => {
    // Статьи о Boot (b1-…) — теория к Spring Context Forge, о вебе — к Spring Web Forge (26.12). Номера задач в двух
    // кузницах совпадают, поэтому чужая кузница в ссылке — не опечатка в одной букве, а другая задача.
    const articles = [...docs].filter(([file]) => /\/ledger\/spring\/[^/]+\/index\.html$/.test(file));
    expect(articles.length).toBeGreaterThanOrEqual(5);
    for (const [file, d] of articles) {
      const boot = /\/spring\/b\d/.test(file);
      const card = d.querySelector('.lg-with-aside .lg-card')?.textContent ?? '';
      expect(card, file).toContain(boot ? 'Spring Context Forge' : 'Spring Web Forge');
      expect(card, file).not.toMatch(/стрим|бесплатн|подписк|\d/);
      const tasks = [...d.querySelectorAll('.lg-art a[href*="/forge/"]')];
      expect(tasks.length, file).toBeGreaterThan(1);
      for (const a of tasks) {
        expect(a.getAttribute('href'), file).toMatch(boot
          ? /^https:\/\/hammerhall\.io\/forge\/spring-context-forge\/task\/[A-Z][a-z]{2}Code\d{4}$/
          : /^https:\/\/hammerhall\.io\/forge\/spring-web-forge\/task\/[A-Z][a-z]{2}Code\d{4}$/);
        expect(a.parentElement?.textContent?.replace(/\s+/g, ' '), file).toContain(`${a.textContent} · по подписке`);
      }
    }
  });

  it('главная раздела: плитки рубрик ведут на рубрики, выбрана первая; серии — сценой', () => {
    const d = parsed('');
    expect(d.querySelector('h1')?.textContent).toBe('Семь разделов. Читать\u00a0— бесплатно');
    expect(links(d, '.lg-tiles a')).toEqual([
      expect.stringMatching(/^Статьи22 статьи · 3 серии · ≈ .* → \/ledger\/articles$/),
      expect.stringMatching(/^Тесты7 статей · ≈ .* → \/ledger\/testing$/),
      expect.stringMatching(/^Assurance15 статей · 3 серии · ≈ .* → \/ledger\/assurance$/),
      expect.stringMatching(/^Фабрика данных21 статья · 2 серии · ≈ .* → \/ledger\/data$/),
      expect.stringMatching(/^Стримы11 статей · 2 серии · ≈ .* → \/ledger\/streams$/),
      expect.stringMatching(/^Алгоритмы19 статей · 3 серии · ≈ .* → \/ledger\/algorithms$/),
      expect.stringMatching(/^Spring шаг за шагом24 статьи · 3 серии · ≈ .* → \/ledger\/spring$/),
    ]);
    expect(d.querySelector('.lg-tile.on b')?.textContent).toBe('Статьи');
    const stage = d.querySelector('.lg-stage');
    expect(stage?.getAttribute('data-n')).toBe('3');
    expect([...d.querySelectorAll('.lg-series')].map((s) => s.id))
      .toEqual(['java-to-spring-boot', 'spring-to-system', 'system-to-business']);
    // Без скрипта серии читаются целиком: у каждой список статей со ссылками.
    for (const s of d.querySelectorAll('.lg-series')) {
      expect(s.querySelectorAll('.lg-list a').length, s.id).toBeGreaterThan(4);
    }
    // Публично — без имён сервисов лаборатории.
    expect(page('')).not.toMatch(/Gateway|Storage/);
  });

  it('живые значки — плашками, как на сайте: у каждой свой цвет и рисунок, вслух молчат; прежних линий 24×24 нет', () => {
    const d = parsed('');
    expect(d.querySelectorAll('.lg-tile > .lg-acc').length).toBe(d.querySelectorAll('.lg-tile').length);
    expect(d.querySelectorAll('.lg-promo > .lg-acc').length).toBe(d.querySelectorAll('.lg-promo').length);
    expect(d.querySelectorAll('.lg-shead > .lg-acc').length).toBe(1);
    for (const [file, page] of docs) {
      for (const plate of page.querySelectorAll('.lg-acc')) {
        expect(plate.getAttribute('style'), file).toMatch(/^--c:#[0-9A-F]{6};width:\d+px$/i);
        expect(plate.getAttribute('aria-hidden'), file).toBe('true');
        const svg = plate.querySelector(':scope > svg.lg-ic');
        expect(svg?.getAttribute('viewBox'), file).toBe('0 0 64 64');
        expect(svg?.children.length, file).toBeGreaterThan(0);
        // Каждый класс рисунка есть в стилях: опечатка молча оставила бы чёрную заливку или мёртвую деталь.
        for (const name of new Set([...svg!.querySelectorAll('[class]')].flatMap((e) => [...e.classList]))) {
          expect(ledgerCss, `${file}: ${name}`).toContain(`.${name}`);
        }
      }
    }
    expect(ledgerCss).not.toMatch(/\.k-(flow|blink|outl)/);
  });

  it('рубрика — та же страница со своим разделом; из одной серии — с блоком справа', () => {
    const d = parsed('testing/');
    expect(d.querySelector('h1')?.textContent).toMatch(/^Тесты · 7 статей/);
    expect(d.querySelector('.lg-tiles [aria-current="page"] b')?.textContent).toBe('Тесты');
    expect(d.querySelector('.lg-stage.one .lg-side')?.textContent).toContain('Тесты на настоящем проекте');
  });

  it('статья: путь, оглавление по разделам, «Проверь себя» флажками, соседи', () => {
    const d = parsed('articles/0-before-spring/');
    expect(d.querySelector('.lg-where [aria-current]')?.textContent).toBe('статья 0 из 8');
    const toc = [...d.querySelectorAll('.lg-toc a')].map((a) => a.textContent);
    expect(toc.slice(0, 4)).toEqual(['Зачем начинать не со Spring', '1. Java', '2. Maven', '3. Тесты по таблице']);
    for (const a of d.querySelectorAll('.lg-toc a')) {
      expect(d.getElementById(decodeURIComponent(a.getAttribute('href')!.slice(1))), a.textContent ?? '').not.toBeNull();
    }
    expect(d.querySelectorAll('.lg-intro-cols > div')).toHaveLength(2);
    expect(d.querySelectorAll('.lg-check input[type=checkbox]')).toHaveLength(8);
    expect(d.querySelector('[data-check-count]')?.hasAttribute('hidden')).toBe(true);
    expect(d.querySelectorAll('.lg-key').length).toBeGreaterThan(1);
    expect(d.querySelectorAll('.lg-warn').length).toBeGreaterThan(1);
    expect(d.querySelector('.code-h')?.textContent).toBe('JavaTaskKey.java');
    expect(links(d, '.lg-pn a')).toEqual([
      expect.stringMatching(/Все статьи серии → \/ledger\/articles#java-to-spring-boot$/),
      expect.stringMatching(/Зачем Spring → \/ledger\/articles\/1-why-spring$/),
    ]);
  });

  it('у каждой статьи — оглавление и «Проверь себя»; 🔑 — «главное», абзац с ⚠️ — «осторожно»', () => {
    const articles = [...docs].filter(([file]) => /\/ledger\/[a-z]+\/[^/]+\/index\.html$/.test(file));
    expect(articles.length).toBeGreaterThan(40);
    for (const [file, d] of articles) {
      expect(d.querySelectorAll('.lg-toc a').length, file).toBeGreaterThan(3);
      expect(d.querySelector('[data-check]'), file).not.toBeNull();
      expect(d.querySelector('.lg-art')?.textContent ?? '', file).not.toContain('🔑');
      // ⚠️ в заголовке, в строке таблицы, в комментарии кода — часть текста автора; рамкой — абзац с него.
      for (const p of d.querySelectorAll('.lg-art > p, .lg-with-aside > div > p')) {
        expect(p.textContent?.trimStart().startsWith('⚠️'), file).toBe(false);
      }
    }
  });
});
