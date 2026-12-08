import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import ledgerJs from '../public/ledger/ledger.js?raw';
import ledgerCss from '../public/ledger/ledger.css?raw';
import ruPage from '../public/ledger/index.html?raw';
import enPage from '../public/en/ledger/index.html?raw';

/**
 * Метка «набор» у «Буткемпа» в шапке статей — как в шапке сайта (08.12).
 *
 * <h3>🔴 Зачем тест</h3>
 *
 * Владелец 08.12, 14:16: «когда перехожу на "Доброе утро" и на статьи, то у буткемпа нет набора… статьи должны
 * знать об этом». Правило — то же, что у сайта (`src/g/labNow.ts`): на витрине `GET /api/bootcamp/streams` есть
 * поток вида `lab` с числами `capacity`, `seatsFree`, `priceMinor` и `seatsFree > 0`. Иначе метки нет — и при
 * сбое витрины тоже, без ошибок.
 *
 * Проверяется собранный файл (`public/ledger/ledger.js`) на шапке собранной страницы: на сайт уезжают они.
 * Видимость — правилом из собранного `ledger.css`: метка в разметке есть всегда, показывает её `<html data-lab>`.
 */

type Reply = { ok: boolean; status: number; json: () => Promise<unknown> };
const reply = (body: unknown, status = 200): Reply => ({
  ok: status >= 200 && status < 300,
  status,
  json: () => Promise.resolve(body),
});

const LAB = { streamId: 'lab', kind: 'lab', capacity: 8, seatsFree: 3, priceMinor: 2_000_000 };
const KEY = 'hammerhall-ledger-lab';

/** Правило видимости метки — из собранного ledger.css. */
const VISIBILITY = /:root:not\(\[data-lab='open'\]\) \[data-lab-badge\] \{[^}]*\}/.exec(ledgerCss)?.[0] ?? '';

/** Шапка собранной страницы — в документ, с правилом видимости метки. */
function mount(page: string): void {
  const doc = new DOMParser().parseFromString(page, 'text/html');
  document.head.innerHTML = `<style>${VISIBILITY}</style>`;
  document.body.innerHTML = doc.querySelector('header.g-head')?.outerHTML ?? '';
}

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

/** Платформа: вход — гость (401), витрина — как скажет тест. */
function serve(streams: () => Promise<Reply>) {
  const fetchMock = vi.fn((url: string) => {
    if (url === '/api/auth/me') return Promise.resolve(reply(null, 401));
    if (url === '/api/bootcamp/streams') return streams();
    return Promise.reject(new Error(`неожиданный запрос ${url}`));
  });
  vi.stubGlobal('fetch', fetchMock);
  (window as unknown as { fetch: unknown }).fetch = fetchMock;
  return fetchMock;
}

const settle = () => new Promise((resolve) => setTimeout(resolve, 0));
const link = () => document.querySelector<HTMLAnchorElement>('.g-head .g-nav a[href="/bootcamp"]');
const badge = () => link()?.querySelector<HTMLElement>('[data-lab-badge]') ?? null;
const shown = () => badge() !== null && getComputedStyle(badge() as HTMLElement).display !== 'none';
const streamsCalls = (m: ReturnType<typeof serve>) => m.mock.calls.filter(([url]) => url === '/api/bootcamp/streams');

describe('метка «набор» у «Буткемпа» — как в шапке сайта', () => {
  let errors: ReturnType<typeof vi.spyOn>;
  beforeEach(() => {
    sessionStorage.clear();
    delete document.documentElement.dataset.lab;
    errors = vi.spyOn(console, 'error');
  });
  afterEach(() => {
    expect(errors).not.toHaveBeenCalled();
    errors.mockRestore();
    vi.unstubAllGlobals();
    document.head.innerHTML = '';
  });

  it('🔑 в разметке у «Буткемпа» — метка сайта: «набор», для экранного диктора скрыта; без ответа не видна', () => {
    expect(VISIBILITY).toContain('display: none !important');
    expect(ledgerCss).toMatch(/\.g \.g-nav \.g-badge \{[^}]*background: var\(--accent\);/);
    mount(ruPage);
    expect(badge()).toHaveClass('g-badge');
    expect(badge()).toHaveTextContent('набор');
    expect(badge()?.getAttribute('aria-hidden')).toBe('true');
    expect(document.querySelectorAll('[data-lab-badge]')).toHaveLength(1);
    expect(shown()).toBe(false);
  });

  it('🔴 места есть (seatsFree > 0) — метка видна, у пункта подсказка; витрина спрошена без кук', async () => {
    mount(ruPage);
    const fetchMock = serve(() => Promise.resolve(reply([{ streamId: 's2', kind: 'intensive' }, LAB])));
    load()();
    await settle();
    expect(shown()).toBe(true);
    expect(link()?.title).toBe('Идёт набор в лабораторию');
    expect(streamsCalls(fetchMock)).toEqual([
      ['/api/bootcamp/streams', { credentials: 'omit', headers: { Accept: 'application/json' } }],
    ]);
    expect(JSON.parse(sessionStorage.getItem(KEY) ?? 'null')).toMatchObject({ open: true });
  });

  it('🔴 мест нет (seatsFree 0) — метки нет', async () => {
    mount(ruPage);
    serve(() => Promise.resolve(reply([{ ...LAB, seatsFree: 0 }])));
    load()();
    await settle();
    expect(shown()).toBe(false);
    expect(link()?.hasAttribute('title')).toBe(false);
    expect(JSON.parse(sessionStorage.getItem(KEY) ?? 'null')).toMatchObject({ open: false });
  });

  it.each([
    ['нет потока лаборатории', [{ streamId: 's2', kind: 'intensive', capacity: 8, seatsFree: 3, priceMinor: 1 }]],
    ['нет цены', [{ streamId: 'lab', kind: 'lab', capacity: 8, seatsFree: 3 }]],
    ['места — не число', [{ ...LAB, seatsFree: '3' }]],
    ['не список', { streams: [LAB] }],
  ])('витрина без набора (%s) — метки нет', async (_, body) => {
    mount(ruPage);
    serve(() => Promise.resolve(reply(body)));
    load()();
    await settle();
    expect(shown()).toBe(false);
  });

  it('🔴 витрина не ответила (сеть) — метки нет, без ошибок; не запомнено — следующая страница спросит снова', async () => {
    mount(ruPage);
    serve(() => Promise.reject(new TypeError('Failed to fetch')));
    load()();
    await settle();
    expect(shown()).toBe(false);
    expect(sessionStorage.getItem(KEY)).toBeNull();
  });

  it('🔴 витрина ответила ошибкой (502) — метки нет', async () => {
    mount(ruPage);
    serve(() => Promise.resolve(reply({ error: 'bad gateway' }, 502)));
    load()();
    await settle();
    expect(shown()).toBe(false);
    expect(sessionStorage.getItem(KEY)).toBeNull();
  });

  it('ответ не JSON — метки нет, без ошибок', async () => {
    mount(ruPage);
    serve(() => Promise.resolve({ ok: true, status: 200, json: () => Promise.reject(new SyntaxError('не JSON')) }));
    load()();
    await settle();
    expect(shown()).toBe(false);
  });

  it('🔑 ответ вкладка помнит 5 минут: метка — сразу, до разбора страницы, витрину второй раз не спрашивают', async () => {
    sessionStorage.setItem(KEY, JSON.stringify({ open: true, at: Date.now() - 60_000 }));
    mount(ruPage);
    const fetchMock = serve(() => Promise.resolve(reply([])));
    const ready = load();
    expect(document.documentElement.dataset.lab).toBe('open');
    expect(shown()).toBe(true);
    ready();
    await settle();
    expect(shown()).toBe(true);
    expect(link()?.title).toBe('Идёт набор в лабораторию');
    expect(streamsCalls(fetchMock)).toHaveLength(0);
  });

  it('старше 5 минут — спрашивает витрину заново', async () => {
    sessionStorage.setItem(KEY, JSON.stringify({ open: true, at: Date.now() - 6 * 60_000 }));
    mount(ruPage);
    const fetchMock = serve(() => Promise.resolve(reply([{ ...LAB, seatsFree: 0 }])));
    const ready = load();
    expect(shown()).toBe(false);
    ready();
    await settle();
    expect(streamsCalls(fetchMock)).toHaveLength(1);
    expect(shown()).toBe(false);
  });

  it('короткая шапка перевода — «Буткемпа» нет, витрину не спрашивают', async () => {
    mount(enPage);
    const fetchMock = serve(() => Promise.resolve(reply([LAB])));
    load()();
    await settle();
    expect(document.querySelector('[data-lab-badge]')).toBeNull();
    expect(streamsCalls(fetchMock)).toHaveLength(0);
  });
});
