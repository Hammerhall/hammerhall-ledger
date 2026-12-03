import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import ledgerJs from '../public/ledger/ledger.js?raw';
import streamsOne from '../public/ledger/streams/1-stream-instead-of-loop/index.html?raw';
import articleZero from '../public/ledger/articles/0-before-spring/index.html?raw';
import articleZeroEn from '../public/en/ledger/articles/0-before-spring/index.html?raw';

/**
 * «Попробуй» и код в статьях — как в концепте «Г» (владелец 01.12, 11:32: «„попробуй“ в статьях
 * сделать, код в статьях подправить… посмотри по концепту»).
 *
 * <h3>🔴 Что проверяется</h3>
 *
 * Схемы — статика генератора (`tools/site/tries.py`), оживляет их `ledger.js` (`wireTry`).
 * Проверяется и разметка (схема стоит в своём разделе, у каждого текста — по варианту на каждое
 * состояние, нет `style="…"`), и поведение: кнопки меняют состояние, тексты и классы — те, что
 * на столе концепта. Код: у фрагмента в шапке — файл, вывод программы — рамкой «out».
 */

const parse = (html: string) => new DOMParser().parseFromString(html, 'text/html');

/** Стоит ли элемент в разделе заголовка: после него и до следующего <h2>/<h3>. */
function inSection(doc: Document, id: string, el: Element): boolean {
  const heads = [...doc.querySelectorAll('h2[id], h3[id]')];
  const at = heads.findIndex((h) => h.id === id);
  const after = heads[at].compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING;
  const next = heads[at + 1];
  return Boolean(after) && (next === undefined || Boolean(el.compareDocumentPosition(next) & Node.DOCUMENT_POSITION_FOLLOWING));
}

describe('«Попробуй» в разметке статей', () => {
  it('🔴 схемы стоят в своих разделах — как на досках концепта', () => {
    const one = parse(streamsOne);
    const zero = parse(articleZero);
    const at = (doc: Document, kind: string) => doc.querySelector(`[data-try="${kind}"]`)!;
    expect(inSection(one, 'три-части', one.querySelector('figure.lg-fig .lg-cv')!)).toBe(true);
    expect(inSection(one, 'порядок-шагов-важен', at(one, 'order'))).toBe(true);
    expect(inSection(one, 'с-конечной-операцией--по-одному-элементу-через-весь-конвейер', at(one, 'lazy'))).toBe(true);
    expect(inSection(one, 'второй-раз--исключение', at(one, 'once'))).toBe(true);
    expect(inSection(zero, 'фабричный-метод-вместо-конструктора', at(zero, 'parse'))).toBe(true);
    expect(inSection(zero, 'одна-команда--много-шагов', at(zero, 'phase'))).toBe(true);
    expect(inSection(zero, 'решение-один-тест--много-строк', at(zero, 'run'))).toBe(true);
    expect(inSection(zero, 'покрытие-что-тесты-на-самом-деле-прошли', at(zero, 'cover'))).toBe(true);
    // Схема — после вывода компилятора, до объяснения под ним.
    expect(at(one, 'order').previousElementSibling?.classList.contains('out')).toBe(true);
  });

  it('у каждого текста и класса — вариант на каждое состояние; без style="…"; перевод — без схем', () => {
    for (const doc of [parse(streamsOne), parse(articleZero)]) {
      for (const fig of doc.querySelectorAll('.lg-try')) {
        const states = Number(fig.getAttribute('data-states'));
        expect(states).toBeGreaterThan(1);
        for (const el of fig.querySelectorAll('[data-alt], [data-cls]')) {
          for (const name of ['data-alt', 'data-cls']) {
            if (el.hasAttribute(name)) expect(JSON.parse(el.getAttribute(name)!)).toHaveLength(states);
          }
        }
        expect(fig.querySelector('[style]')).toBeNull();
      }
    }
    expect(parse(articleZeroEn).querySelector('.lg-try')).toBeNull();
  });

  it('🔴 код: у фрагмента — файл, из которого он взят; вывод — рамкой «out» без шапки, ошибка — fail', () => {
    const one = parse(streamsOne);
    const files = [...one.querySelectorAll('.code-h')].filter((h) => h.firstElementChild?.textContent === 'Java')
      .map((h) => h.lastElementChild?.textContent);
    expect(new Set(files)).toEqual(new Set(['Coffee.java']));
    const outs = [...one.querySelectorAll('.code.out')];
    expect(outs.length).toBeGreaterThan(3);
    expect(outs.every((out) => out.querySelector('.code-h') === null)).toBe(true);
    expect(outs.filter((out) => out.classList.contains('fail')).map((out) => out.textContent?.split('\n')[0]))
      .toEqual(['Coffee.java:60: error: cannot find symbol', 'Exception in thread "main" java.lang.IllegalStateException: stream has already been operated upon or closed']);

    const names = [...parse(articleZero).querySelectorAll('.code-h > span:last-child')].map((s) => s.textContent);
    expect(names).toContain('TaskKeyTest.java');
    expect(names).toContain('Area.java');
  });
});

describe('«Попробуй» — ledger.js', () => {
  beforeAll(() => {
    // Скрипт ставит обработчик DOMContentLoaded один раз; каждая проверка кладёт свою разметку и будит его.
    new Function(ledgerJs)();
  });

  function mount(html: string) {
    const figs = [...parse(html).querySelectorAll('figure.lg-try')].map((f) => f.outerHTML).join('');
    document.body.innerHTML = `<main class="lg">${figs}</main>`;
    document.dispatchEvent(new Event('DOMContentLoaded'));
  }

  const fig = (kind: string) => document.querySelector(`[data-try="${kind}"]`) as HTMLElement;
  const click = (kind: string, text: string) => {
    const button = [...fig(kind).querySelectorAll('button')].find((b) => b.textContent === text)!;
    button.click();
  };
  const out = (kind: string) => fig(kind).querySelector('[role="status"]') as HTMLElement;

  beforeEach(() => {
    document.body.innerHTML = '';
  });

  it('🔴 порядок шагов: map → filter — ошибка компилятора, кнопка нажата', () => {
    mount(streamsOne);
    expect(out('order')).toHaveTextContent('[Глеб, Дина, Вера, Борис]');
    expect(out('order')).toHaveClass('ok');

    click('order', 'map → filter');
    expect(out('order').textContent).toMatch(/^Coffee\.java:60: error: cannot find symbol/);
    expect(out('order')).toHaveClass('lg-try-out', 'fail');
    expect(out('order')).not.toHaveClass('ok');
    expect(fig('order').querySelector('[data-set="1"]')).toHaveAttribute('aria-pressed', 'true');
    expect(fig('order').querySelector('[data-set="0"]')).toHaveAttribute('aria-pressed', 'false');
    expect(fig('order').querySelector('.lg-try-flow')).toHaveTextContent('Stream<Order>→map→Stream<String>→filter→у String нет total() ✗');
    expect(fig('order').getAttribute('data-state')).toBe('1');
  });

  it('конечная операция: с toList() конвейер едет и печатает по заказу', () => {
    mount(streamsOne);
    expect(fig('lazy').querySelector('.lg-cv')).toHaveClass('paused');
    click('lazy', '.toList()');
    expect(fig('lazy').querySelector('.lg-cv')).not.toHaveClass('paused');
    expect(fig('lazy').querySelector('.lg-cv')).toHaveClass('lg-cv');
    expect(out('lazy').textContent).toContain('map:    заказ 4');
  });

  it('🔴 дважды по одному стриму: 4, потом исключение; дальше не идёт; новый стрим — сначала', () => {
    mount(streamsOne);
    const cells = () => [...fig('once').querySelectorAll('.lg-try-cell > b')].map((b) => b.textContent);
    expect(cells()).toEqual(['—', '—']);
    click('once', 'lazy.count()');
    expect(cells()).toEqual(['4', '—']);
    click('once', 'lazy.count()');
    click('once', 'lazy.count()');
    expect(cells()).toEqual(['4', 'IllegalStateException: stream has already been operated upon or closed']);
    expect(fig('once').querySelectorAll('.lg-try-cell')[1]).toHaveClass('bad');
    click('once', 'новый стрим');
    expect(cells()).toEqual(['—', '—']);
  });

  it('🔴 TaskKey.parse: разбор встаёт на своей проверке, итог — ошибкой', () => {
    mount(articleZero);
    click('parse', 'GD-0130');
    const steps = [...fig('parse').querySelectorAll('.lg-try-step')].map((s) => s.className.replace('lg-try-step', '').trim());
    expect(steps).toEqual(['ok', 'ok', 'ok', 'bad', '', '']);
    expect(out('parse')).toHaveTextContent('IllegalArgumentException: после GD- нужен номер: цифры, без нуля впереди: GD-0130');
    expect(out('parse')).toHaveClass('fail');
    expect(fig('parse').querySelector('figcaption')).toHaveTextContent('Разбор остановился на подсвеченной проверке');
    click('parse', 'GD-99999999999');
    expect(fig('parse').querySelector('figcaption')).toHaveTextContent('Номер не влез в int');
  });

  it('фазы сборки: verify по умолчанию; test — две фазы, анимация заново', () => {
    mount(articleZero);
    const rows = () => [...fig('phase').querySelectorAll('.lg-ph-row')].map((r) => r.classList.contains('on'));
    expect(rows()).toEqual([true, true, true, true]);
    expect(out('phase').textContent).toMatch(/^\$ \.\/mvnw verify/);
    click('phase', './mvnw test');
    expect(rows()).toEqual([true, true, false, false]);
    expect(fig('phase').querySelector('.lg-ph')).toHaveClass('play-b');
    expect(out('phase').textContent).toBe('$ ./mvnw test\n[INFO] compile ✓\n[INFO] test ✓\nBUILD SUCCESS');
  });

  it('таблица → тесты: ▶ прогоняет строки, второй раз — заново', () => {
    mount(articleZero);
    const run = fig('run').querySelector('.lg-run')!;
    expect(run).not.toHaveClass('play-a');
    click('run', '▶ ./mvnw test');
    expect(run).toHaveClass('play-a');
    expect(out('run')).toHaveTextContent('9 из 9 строк таблицы проверены');
    expect(out('run')).toHaveClass('ok');
    click('run', '▶ ./mvnw test');
    expect(run).toHaveClass('play-b');
    expect(run).not.toHaveClass('play-a');
  });

  it('отчёт JaCoCo: с rejectsZero() ветка и throw — зелёные', () => {
    mount(articleZero);
    const rows = () => [...fig('cover').querySelectorAll('.lg-cov-row')].map((r) => r.className.replace('lg-cov-row', '').trim());
    expect(rows()).toEqual(['', 'full', 'part', 'miss', '', '', 'full', '']);
    click('cover', '+ rejectsZero()');
    expect(rows()).toEqual(['', 'full', 'full', 'full', '', '', 'full', '']);
    expect(out('cover')).toHaveTextContent('строка с throw стала зелёной');
  });

  it('клик мимо кнопок и испорченные данные — ничего не ломают', () => {
    document.body.innerHTML = `<main class="lg"><figure class="lg-try" data-try="x" data-state="0" data-states="2">
      <button type="button" data-set="1">дальше</button><p data-alt="{не json">как было</p>
      <p data-alt="[1, 2]">числа</p><span data-cls="[1]" class="keep">класс</span><button type="button">просто</button></figure></main>`;
    document.dispatchEvent(new Event('DOMContentLoaded'));
    fig('x').querySelector('p')!.click();
    expect(fig('x').getAttribute('data-state')).toBe('0');
    click('x', 'просто');
    expect(fig('x').getAttribute('data-state')).toBe('0');
    click('x', 'дальше');
    expect(fig('x').getAttribute('data-state')).toBe('1');
    expect(fig('x').querySelector('p')).toHaveTextContent('как было');
    expect(fig('x').querySelectorAll('p')[1]).toHaveTextContent('числа');
    expect(fig('x').querySelector('span')).toHaveClass('keep');
  });
});
