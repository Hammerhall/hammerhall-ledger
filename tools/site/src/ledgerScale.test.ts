import { describe, it, expect } from 'vitest';
import ledgerCss from '../public/ledger/ledger.css?raw';

/**
 * Масштаб и шкала шрифтов статей — те же, что у сайта (08.12; web-g-49 сайта).
 *
 * <h3>🔴 Зачем тест</h3>
 *
 * Владелец 08.12: «у всего проекта должен быть один масштаб… чтобы всё было одинаково». У сайта на компьютере
 * всё на 10 % мельче (`zoom: 0.9` у корня «Г») и одна шкала шрифтов (`--g-fs-*` у `.g`). Шапка у сайта и статей
 * общая: забыть zoom здесь — и шапка прыгает при переходе «сайт ↔ статьи». Своя величина заголовка у одной
 * страницы — и размеры снова разъезжаются (у статьи было 56 при 62 у сайта).
 */

type Rule = { media: string | null; selector: string; body: string };

/** Правила файла без комментариев: селектор, тело и @media, внутри которого правило стоит. */
function rules(css: string): Rule[] {
  const src = css.replace(/\/\*[\s\S]*?\*\//g, '');
  const out: Rule[] = [];
  const walk = (text: string, media: string | null) => {
    let i = 0;
    while (i < text.length) {
      const open = text.indexOf('{', i);
      if (open < 0) break;
      const head = text.slice(i, open).trim();
      let depth = 1;
      let j = open + 1;
      while (j < text.length && depth > 0) {
        if (text[j] === '{') depth++;
        else if (text[j] === '}') depth--;
        j++;
      }
      const body = text.slice(open + 1, j - 1);
      if (head.startsWith('@media')) walk(body, head);
      else if (!head.startsWith('@')) out.push({ media, selector: head.replace(/\s+/g, ' '), body });
      i = j;
    }
  };
  walk(src, null);
  return out;
}

const all = rules(ledgerCss);
const desktop = all.filter((r) => r.media === null);
const find = (selector: string, list = desktop) => list.filter((r) => r.selector === selector);

describe('масштаб статей — как у сайта', () => {
  it('🔴 шкала шрифтов — значения сайта', () => {
    const [root] = find('.lg, .g-foot');
    expect(root, 'нет блока переменных .lg, .g-foot').toBeDefined();
    const want = { h1: 62, h2: 40, h2s: 30, h3: 22, lead: 18, text: 17, kick: 12 };
    for (const [name, px] of Object.entries(want)) {
      expect(root.body, name).toMatch(new RegExp(`--g-fs-${name}: ${px}px;`));
    }
  });

  it('🔴 заголовки, вводные абзацы и текст берут размер из шкалы', () => {
    const uses: Array<[string, string]> = [
      ['.lg', '--g-fs-text'],
      ['.lg-h1', '--g-fs-h1'],
      ['.lg-art h1', '--g-fs-h1'],
      ['.lg-h2', '--g-fs-h2'],
      ['.lg-sh', '--g-fs-h2s'],
      ['.lg-art h2', '--g-fs-h2s'],
      ['.lg-art h3', '--g-fs-h3'],
      ['.lg-lead', '--g-fs-lead'],
      ['.lg-intro p', '--g-fs-lead'],
      ['.lg-kick, .lg-lab', '--g-fs-kick'],
    ];
    for (const [selector, token] of uses) {
      const found = find(selector).filter((r) => /font(-size)?:/.test(r.body));
      expect(found.length, selector).toBeGreaterThan(0);
      for (const r of found) expect(r.body, selector).toContain(`var(${token})`);
    }
  });

  it('у заголовков страниц нет своих размеров на компьютере', () => {
    for (const r of desktop.filter((x) => /(^|[ ,])(\.lg-h1|\.lg-art h1)($|[ ,:])/.test(x.selector))) {
      expect(r.body, r.selector).not.toMatch(/font-size:|font:[^;]*\d+px/);
    }
  });

  it('🔴 zoom 0.9 — один, у body и только от 1024 px; телефон без zoom', () => {
    const zoomed = all.filter((r) => /zoom:/.test(r.body));
    expect(zoomed).toEqual([
      {
        media: '@media (min-width: 1024px)',
        selector: 'body',
        body: expect.stringMatching(/zoom: 0\.9;[\s\S]*min-height: calc\(100svh \/ 0\.9\);/),
      },
    ]);
  });

  it('поле и подвал — 1360 и поля по 40, как у сайта: при переходе «сайт ↔ статьи» подвал не прыгает', () => {
    for (const selector of ['.lg', '.g-foot-cols', '.g-foot-legal']) {
      const [r] = find(selector).filter((x) => /max-width:/.test(x.body));
      expect(r?.body, selector).toMatch(/max-width: 1440px;/);
    }
  });

  it('телефон — прежние размеры: вводный абзац статьи 16, абзац «Прочитал — дальше» 17', () => {
    const phone = all.filter((r) => r.media === '@media (max-width: 820px)');
    expect(find('.lg-intro-cols p', phone)[0]?.body).toMatch(/font-size: 16px;/);
    expect(find('.lg-intro p', phone), 'у «Откуда серия» на телефоне — свои 15').toEqual([]);
    expect(find('.lg-after .lg-lead', phone)[0]?.body).toMatch(/font-size: 17px;/);
    expect(find('.lg-art h1', phone)[0]?.body).toMatch(/font-size: 34px;/);
    expect(find('.lg-art h2', phone)[0]?.body).toMatch(/font-size: 28px;/);
  });
});
