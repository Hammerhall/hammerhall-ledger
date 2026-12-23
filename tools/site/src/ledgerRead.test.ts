import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import ledgerJs from '../public/ledger/ledger.js?raw';
import validation from '../public/ledger/spring/7-validation/index.html?raw';
import beforeSpring from '../public/ledger/articles/0-before-spring/index.html?raw';

/**
 * Дочитанная статья — день и задачи из неё в этом браузере (`wireRead` в `ledger.js`). Дочитана — виден конец текста,
 * и страница открыта хотя бы сорок секунд.
 */
const KEY = 'hammerhall-read';
const kept = () => JSON.parse(localStorage.getItem(KEY) ?? 'null') as { day: string; tasks: string[] } | null;

describe('дочитанная статья', () => {
  let seen: ((entries: { isIntersecting: boolean }[]) => void) | null = null;
  let watched: Element | null = null;

  beforeAll(() => {
    new Function(ledgerJs)();
  });

  beforeEach(() => {
    localStorage.clear();
    seen = null;
    watched = null;
    vi.useFakeTimers();
    vi.setSystemTime(new Date(2026, 11, 23, 20, 0));
    vi.stubGlobal('IntersectionObserver', class {
      constructor(f: typeof seen) { seen = f; }
      observe(el: Element) { watched = el; }
      disconnect() { seen = null; }
    });
  });

  afterEach(() => {
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  function open(html: string) {
    const doc = new DOMParser().parseFromString(html, 'text/html');
    document.body.innerHTML = doc.querySelector('main')!.outerHTML;
    document.dispatchEvent(new Event('DOMContentLoaded'));
  }

  it('🔴 конец текста и сорок секунд — записаны день и задачи статьи, без повторов', () => {
    open(validation);
    expect(watched).toBe(document.querySelector('.lg-art')!.lastElementChild);
    seen!([{ isIntersecting: false }]);
    vi.advanceTimersByTime(10_000);
    seen!([{ isIntersecting: true }]);
    vi.advanceTimersByTime(29_000);
    expect(kept()).toBeNull();
    vi.advanceTimersByTime(2_000);
    expect(kept()!.day).toBe('2026-12-23');
    expect(kept()!.tasks.length).toBeGreaterThan(0);
    expect(new Set(kept()!.tasks).size).toBe(kept()!.tasks.length);
    for (const task of kept()!.tasks) expect(task).toMatch(/^[a-z0-9-]+\/[A-Za-z0-9]+$/);
  });

  it('вторая статья за день дополняет первую, новый день — начинает заново; не больше тридцати', () => {
    localStorage.setItem(KEY, JSON.stringify({ day: '2026-12-23', tasks: Array.from({ length: 30 }, (_, i) => `stream-forge/Old${i}`) }));
    const read = () => { open(validation); vi.advanceTimersByTime(50_000); seen!([{ isIntersecting: true }]); vi.advanceTimersByTime(1); };
    read();
    expect(kept()!.tasks).toHaveLength(30);
    expect(kept()!.tasks[0]).not.toContain('Old');
    expect(kept()!.tasks).toContain('stream-forge/Old0');
    vi.setSystemTime(new Date(2026, 11, 24, 9, 0));
    read();
    expect(kept()!.day).toBe('2026-12-24');
    expect(kept()!.tasks.some((task) => task.includes('Old'))).toBe(false);
  });

  it('статья без задач и старый браузер — ничего не пишем; мусор в хранилище — запись заново', () => {
    open(beforeSpring);
    expect(watched).toBeNull();
    vi.stubGlobal('IntersectionObserver', undefined);
    open(validation);
    expect(kept()).toBeNull();
    vi.stubGlobal('IntersectionObserver', class { constructor(f: typeof seen) { seen = f; } observe() {} disconnect() {} });
    localStorage.setItem(KEY, '{');
    open(validation);
    vi.advanceTimersByTime(50_000);
    seen!([{ isIntersecting: true }]);
    vi.advanceTimersByTime(1);
    expect(kept()!.tasks.length).toBeGreaterThan(0);
  });
});
