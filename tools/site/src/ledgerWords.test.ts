import { describe, it, expect } from 'vitest';

/**
 * На страницах статей нет слов обучения (13.12).
 *
 * <h3>🔴 Зачем тест</h3>
 *
 * Правило владельца: на сайте нет «обучение», «учебный», «занятия», «курс», «урок» — статьи не курс,
 * а серия; примеры не «учебные», а просто примеры («учебная CRM» — «CRM клуба»). Английская редакция —
 * так же: ни «course», ни «tutorial», ни «lesson», ни «learning example». Правка ledger-slova и ledger-slova-2
 * вычистила тексты; тест держит, чтобы новая статья не принесла слово обратно.
 *
 * <p>И уровни людей — правило владельца «без Junior/Middle» (ledger-slova-3): не «джун» и «мидл», а «новичок»
 * и «опытный разработчик»; в английской — не «junior», «mid-level», «senior», а «newcomer», «experienced developer».
 *
 * <h3>🔑 Исключения — списком, с причиной</h3>
 *
 * Слово в другом смысле или чужое имя: «курс валюты», «Экскурсия в киномузей» (задача кузницы), «курса CS246»
 * (чужой университетский курс — ссылка на прикидку), «The Java Tutorials» (название документации Oracle — ссылка
 * на источник). Новое исключение — сюда же, со строкой «почему».
 */

/** Собранные страницы раздела — как текст: русские и переводы (/en/ledger/…). */
const pages = import.meta.glob(['../public/ledger/**/index.html', '../public/*/ledger/**/index.html'], {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>;

/** Запретные слова: начало слова, любой регистр первой буквы. */
const RU = /(?<![а-яё])(?:[Кк]урс|[Уу]чебн|[Уу]чебник|[Уу]рок|[Оо]бучени|[Зз]аняти|[Дд]жун|[Мм]идл|[Сс]еньор|[Сс]иньор)[а-яё]*/g;
const EN = /\b(?:courses?|tutorials?|lessons?|learning|curriculum|syllabus|juniors?|seniors?|mid-level)\b/gi;

/** Слово в другом смысле — не нарушение. Ключ — найденное слово с соседями, как в тексте страницы. */
const ALLOWED: readonly { text: string; why: string }[] = [
  { text: 'курс валюты', why: 'обменный курс — пример правила с долей копейки (статья 14)' },
  { text: 'курса CS246', why: 'чужой университетский курс — откуда прикидка (алгоритмы 3)' },
  { text: 'The Java Tutorials', why: 'название документации Oracle — ссылка на источник (статья 11)' },
];

/** Видимый текст страницы: без тегов, скриптов и стилей; `&nbsp;` — пробел. */
function visible(html: string): string {
  return html
    .replace(/<script[\s\S]*?<\/script>/g, ' ')
    .replace(/<style[\s\S]*?<\/style>/g, ' ')
    .replace(/<[^>]+>/g, ' ')
    .replace(/&nbsp;| /g, ' ')
    .replace(/\s+/g, ' ');
}

/** Заголовок и описание страницы — их видят в поиске и в превью ссылки. */
function meta(html: string): string {
  const found = [...html.matchAll(/<(?:title)>([^<]*)<\/title>|<meta[^>]+content="([^"]*)"/g)];
  return found.map((m) => m[1] ?? m[2] ?? '').join(' ');
}

function offenders(text: string): string[] {
  let rest = text;
  for (const a of ALLOWED) rest = rest.split(a.text).join(' ');
  // «Экскурсия» — не «курс»: слово целиком другое.
  rest = rest.replace(/[Ээ]кскурси[а-яё]*/g, ' ');
  return [...rest.matchAll(RU), ...rest.matchAll(EN)].map((m) => {
    const at = m.index ?? 0;
    return rest.slice(Math.max(0, at - 30), at + m[0].length + 30).trim();
  });
}

describe('слова обучения на страницах статей', () => {
  it('🔑 страницы собраны', () => {
    expect(Object.keys(pages).length).toBeGreaterThan(40);
  });

  it('🔴 ни на одной странице — ни в тексте, ни в заголовке и описании', () => {
    const bad: string[] = [];
    for (const [file, html] of Object.entries(pages)) {
      for (const hit of offenders(`${visible(html)} ${meta(html)}`)) bad.push(`${file.replace('../public', '')}: …${hit}…`);
    }
    expect(bad).toEqual([]);
  });

  it('исключения — настоящие: каждое встречается хотя бы на одной странице', () => {
    const all = Object.values(pages).map(visible).join(' ');
    for (const a of ALLOWED) expect(all, a.why).toContain(a.text);
  });

  it('тест видит слово, если оно есть (проверка самой проверки)', () => {
    expect(offenders('Ты знаешь Java по курсу. A learning example. Учебный пример.')).toHaveLength(3);
    expect(offenders('Пишут джуны, решает мидл. A junior and a mid-level developer, a senior teammate.')).toHaveLength(5);
    expect(offenders('Пишут новички, решает опытный разработчик. In the middle of the game.')).toEqual([]);
    expect(offenders('курс валюты · «Экскурсия в киномузей»')).toEqual([]);
  });
});
