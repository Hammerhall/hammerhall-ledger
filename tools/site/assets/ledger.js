/*
 * Iron Ledger — тема, кнопка «Копировать», шапка вошедшего, сцена серий,
 * «Проверь себя» и «Попробуй» (концепт «Г», 01.12).
 *
 * 🔴 Файл СОБРАН генератором (tools/ledger/build.py репозитория фронта):
 * правится исходник tools/ledger/assets/ledger.js.
 *
 * 🔑 Оформление то же, что у приложения: ключ `hammerhall-theme` в localStorage
 * и атрибут data-theme у <html>. Выбрал «Утро» на сайте — статьи тоже
 * в «Утре», и наоборот. С 30.11 оформлений пять, по кругу от тёмного
 * к светлому, как в шапке «Г» (src/theme.ts): Сталь → Ночь → Утро →
 * Пергамент → Луна. При первом входе — «Сталь».
 *
 * 🔑 Общая кука оформления (01.12) — та же, что у сайта (src/theme.ts) и газеты
 * gm.hammerhall.io: `hh-theme` на весь .hammerhall.io, имена нейтральные (steel,
 * night, morning, parchment, moon). Кто прав, если кука и хранилище разошлись:
 * кука сменилась с тех пор, как её видели (`hammerhall-theme-cookie` — общий
 * с сайтом ключ), — оформление переключили в газете, берём куку. Не сменилась —
 * правда в хранилище, и кука догоняет его.
 *
 * ⚠️ Подключается в <head> без defer: тема ставится до первой отрисовки,
 * иначе у выбравшего светлую страница мигнёт тёмным. Кнопки ищутся уже
 * после разбора страницы.
 *
 * 🔑 Метка «набор» у «Буткемпа» (08.12) — как в шапке сайта: витрина GET /api/bootcamp/streams, без кук.
 *
 * 🔑 Языки (25.10): один файл на все языки раздела. Подписи — по языку
 * страницы (<html lang>). Выбор языка переключателем запоминается в
 * localStorage 'hammerhall-lang' — на будущее, для кабинета и главной;
 * сам раздел никуда по нему не уводит: язык страницы — её адрес.
 */
(function () {
    var KEY = 'hammerhall-theme';
    var root = document.documentElement;

    // Круг — как THEMES в src/theme.ts; имена — как THEME_NAMES. Ключи прежние:
    // dark — «Сталь», light — «Луна», они уже лежат в хранилище у читателей.
    var THEMES = ['dark', 'night', 'morning', 'parchment', 'light'];

    var TEXT = {
        ru: {
            names: ['Сталь', 'Ночь', 'Утро', 'Пергамент', 'Луна'],
            say: 'Оформление: {0}. Нажми — будет {1}',
            title: 'Оформление: {0} → {1}',
            copy: 'Копировать',
            copied: 'Скопировано'
        },
        en: {
            names: ['Steel', 'Night', 'Morning', 'Parchment', 'Moon'],
            say: 'Appearance: {0}. Press for {1}',
            title: 'Appearance: {0} → {1}',
            copy: 'Copy',
            copied: 'Copied'
        }
    };
    var LANG = (root.getAttribute('lang') || 'ru').slice(0, 2);
    var T = Object.prototype.hasOwnProperty.call(TEXT, LANG) ? TEXT[LANG] : TEXT.ru;
    var LANG_KEY = 'hammerhall-lang';

    function stored() {
        try {
            var value = localStorage.getItem(KEY);
            return THEMES.indexOf(value) >= 0 ? value : 'dark';
        } catch (e) {
            return 'dark';
        }
    }

    // Имена в куке — по местам THEMES: dark — steel, light — moon (src/theme.ts, TO_COOKIE).
    var COOKIE = 'hh-theme';
    var SEEN_KEY = 'hammerhall-theme-cookie';
    var SHARED = ['steel', 'night', 'morning', 'parchment', 'moon'];

    // ⚠️ Не readCookie: под этим именем ниже — чтение куки для выхода, и объявление ниже заменило бы это.
    function themeCookie() {
        var found = document.cookie.match(/(?:^|; )hh-theme=([a-z]+)/);
        return found ? found[1] : null;
    }

    // На боевых адресах — на весь .hammerhall.io; локально и в тестах — на свой адрес.
    function writeCookie(theme) {
        var domain = /(^|\.)hammerhall\.io$/.test(location.hostname) ? '; Domain=hammerhall.io' : '';
        var secure = location.protocol === 'https:' ? '; Secure' : '';
        document.cookie = COOKIE + '=' + SHARED[THEMES.indexOf(theme)] +
            '; Path=/; Max-Age=31536000; SameSite=Lax' + domain + secure;
    }

    // Хранилище и кука сошлись на этом оформлении — запомнить обе стороны.
    function remember(theme) {
        try {
            localStorage.setItem(KEY, theme);
            localStorage.setItem(SEEN_KEY, SHARED[THEMES.indexOf(theme)]);
        } catch (e) {
            // Не сохранилось — оформление всё равно сменится, просто не переживёт перезагрузку.
        }
        writeCookie(theme);
    }

    function lastSeen() {
        try {
            return localStorage.getItem(SEEN_KEY);
        } catch (e) {
            return null;
        }
    }

    function synced() {
        var cookie = themeCookie();
        var at = SHARED.indexOf(cookie);
        var theme = cookie !== null && cookie !== lastSeen() && at >= 0 ? THEMES[at] : stored();
        remember(theme);
        return theme;
    }

    root.dataset.theme = synced();

    /*
     * 🔑 Шапка вошедшего (08.10). Страница статическая и не знает, вошёл ли
     * человек, — спрашиваем /api/auth/me, как кабинет. Пока ответа нет,
     * видна шапка из прошлого ответа в этой вкладке: иначе вошедший
     * на каждой статье видел бы, как «Войти» мигает и сменяется его пунктами.
     *
     * ⚠️ Запоминается только вид шапки — guest, user, admin. Ни почты,
     * ни ника в хранилище браузера: они приходят с каждым ответом заново.
     */
    var WHO_KEY = 'hammerhall-ledger-who';

    function rememberedWho() {
        try {
            var who = sessionStorage.getItem(WHO_KEY);
            return who === 'user' || who === 'admin' ? who : 'guest';
        } catch (e) {
            return 'guest';
        }
    }

    root.dataset.who = rememberedWho();

    /*
     * 🔑 Метка «набор» у «Буткемпа» (08.12; владелец 08.12, 14:16: «что идёт набор… статьи должны знать об этом») —
     * как в шапке сайта (GHeader, src/g/labNow.ts; доска C): метка есть, пока у потока лаборатории на витрине
     * GET /api/bootcamp/streams открыт набор и есть места. Витрина общая для всех — спрашиваем без кук.
     * Мест нет, витрина не ответила или ответила не тем — метки нет, и ничего не ломается.
     * Ответ вкладка помнит 5 минут, как сайт: следующая статья ставит метку до первой отрисовки — шапка не сдвигается.
     * ⚠️ В хранилище — только «идёт набор или нет» и время ответа.
     */
    var LAB_KEY = 'hammerhall-ledger-lab';
    var LAB_TTL = 5 * 60 * 1000;

    function rememberedLab() {
        try {
            var seen = JSON.parse(sessionStorage.getItem(LAB_KEY) || 'null');
            var age = Date.now() - (seen && seen.at);
            return seen && typeof seen.open === 'boolean' && age >= 0 && age < LAB_TTL ? seen.open : null;
        } catch (e) {
            return null;
        }
    }

    var labSeen = rememberedLab();
    if (labSeen === true) {
        root.dataset.lab = 'open';
    }

    function wireTheme() {
        var button = document.querySelector('[data-theme-toggle]');
        if (!button) {
            return;
        }
        var half = button.querySelector('.g-half');
        /*
         * Значок поворачивается на 72° с каждым нажатием — пять оформлений,
         * полный круг, как в шапке сайта. Счётчик свой, а не номер темы:
         * от пятой к первой круг докручивается вперёд, а не отматывается.
         */
        var turns = 0;
        function index() {
            var i = THEMES.indexOf(root.dataset.theme);
            return i < 0 ? 0 : i;
        }
        // Подпись называет нынешнее оформление и следующее — как в GHeader.tsx.
        function paint() {
            var now = T.names[index()];
            var next = T.names[(index() + 1) % THEMES.length];
            button.setAttribute('aria-label', T.say.replace('{0}', now).replace('{1}', next));
            button.title = T.title.replace('{0}', now).replace('{1}', next);
            if (half) {
                half.style.transform = 'rotate(' + (turns * 72) + 'deg)';
            }
        }
        paint();
        button.addEventListener('click', function () {
            var next = THEMES[(index() + 1) % THEMES.length];
            root.dataset.theme = next;
            remember(next);
            turns += 1;
            paint();
        });
    }

    function wireCopy() {
        if (!navigator.clipboard) {
            return;                       // без https буфер недоступен — кнопки не рисуем
        }
        // Вывод программы («out» концепта) не копируют — это не код.
        document.querySelectorAll('.code:not(.out)').forEach(function (block) {
            var code = block.querySelector('code');
            var button = document.createElement('button');
            button.type = 'button';
            button.className = 'copy';
            button.textContent = T.copy;
            button.addEventListener('click', function () {
                navigator.clipboard.writeText(code.innerText).then(function () {
                    button.textContent = T.copied;
                    button.classList.add('done');
                    setTimeout(function () {
                        button.textContent = T.copy;
                        button.classList.remove('done');
                    }, 1500);
                });
            });
            var bar = block.querySelector('.code-h');
            (bar || block).appendChild(button);   // с шапкой «Г» — в шапку, справа от имени файла
        });
    }

    /*
     * 🔑 Сцена серий (01.12, концепт «Г»): выбранная серия — большой карточкой
     * слева, остальные — столбцом справа. Без скрипта серии идут подряд и
     * читаются целиком — разметка та же, скрипт только ставит .js и .on.
     * Адрес с #серия (из пути статьи «Статьи · «Серия»») открывает её.
     */
    function wireStage() {
        var stage = document.querySelector('.lg-stage');
        if (!stage || Number(stage.getAttribute('data-n')) < 2) {
            return;
        }
        var series = Array.prototype.slice.call(stage.querySelectorAll('.lg-series'));
        function pick(id, scroll) {
            var found = false;
            series.forEach(function (s) {
                var on = s.id === id;
                found = found || on;
                s.classList.toggle('on', on);
            });
            if (!found) {
                series[0].classList.add('on');
            }
            if (scroll) {
                var on = stage.querySelector('.lg-series.on');
                if (window.matchMedia('(max-width: 820px)').matches) {
                    on.scrollIntoView({ block: 'start', behavior: 'smooth' });
                }
            }
        }
        stage.classList.add('js');
        pick(location.hash.slice(1), false);
        stage.addEventListener('click', function (e) {
            var target = e.target.closest('[data-series]');
            if (!target) {
                return;
            }
            e.preventDefault();
            var id = target.getAttribute('data-series');
            pick(id, true);
            if (history.replaceState) {
                history.replaceState(null, '', '#' + id);
            }
            var next = stage.querySelector('.lg-series.on .lg-btn, .lg-series.on .lg-btn2');
            if (next && target.classList.contains('lg-mini')) {
                next.focus({ preventScroll: true });
            }
        });
        window.addEventListener('hashchange', function () {
            pick(location.hash.slice(1), true);
        });
    }

    /*
     * «Проверь себя»: отмеченное помнит этот браузер (у статьи свой ключ),
     * над списком — «Отмечено: k из n». Без скрипта флажки просто ставятся.
     */
    var CHECK_KEY = 'hammerhall-ledger-check';

    function wireCheck() {
        var list = document.querySelector('[data-check]');
        if (!list) {
            return;
        }
        var id = list.getAttribute('data-check');
        var boxes = Array.prototype.slice.call(list.querySelectorAll('input[type=checkbox]'));
        var count = document.querySelector('[data-check-count]');
        var done = document.querySelector('[data-check-done]');
        var all = {};
        try {
            all = JSON.parse(localStorage.getItem(CHECK_KEY) || '{}') || {};
        } catch (e) {
            all = {};
        }
        var mine = Array.isArray(all[id]) ? all[id] : [];
        boxes.forEach(function (box, i) {
            box.checked = mine.indexOf(i) >= 0;
        });
        function paint() {
            var on = [];
            boxes.forEach(function (box, i) {
                if (box.checked) {
                    on.push(i);
                }
            });
            if (done) {
                done.textContent = String(on.length);
            }
            return on;
        }
        paint();
        if (count) {
            count.hidden = false;
        }
        list.addEventListener('change', function () {
            all[id] = paint();
            try {
                localStorage.setItem(CHECK_KEY, JSON.stringify(all));
            } catch (e) {
                // Не сохранилось — отметки останутся до перезагрузки страницы.
            }
        });
    }

    function wireWho() {
        // Короткая шапка перевода — без пунктов кабинета: спрашивать платформу незачем.
        if (!window.fetch || !document.querySelector('[data-sign-out]')) {
            return;                       // старый браузер — остаётся гостевая шапка
        }
        fetch('/api/auth/me', { credentials: 'same-origin', headers: { Accept: 'application/json' } })
            .then(function (response) {
                // 401 — гость. Сбой платформы — шапку не трогаем: лучше
                // прошлый вид, чем «Войти» у вошедшего из-за минутного 502.
                if (response.status === 401) {
                    return null;
                }
                return response.ok ? response.json() : undefined;
            })
            .then(function (me) {
                if (me === undefined) {
                    return;
                }
                var who = me === null ? 'guest' : (me.admin === true ? 'admin' : 'user');
                root.dataset.who = who;
                try {
                    sessionStorage.setItem(WHO_KEY, who);
                } catch (e) {
                    // Не сохранилось — на следующей странице шапка просто спросит снова.
                }
                // Ник вместо почты, когда он есть, — как в кабинете; в кружке — его первая буква.
                showName(me === null ? '' : (me.nickname || me.email || ''));
            })
            .catch(function () {
                // Сеть недоступна — остаётся то, что было.
            });
    }

    /* Правило — как read() в src/g/labNow.ts сайта: первый поток вида lab, числа на месте, свободные места есть. */
    function labOpen(all) {
        if (!Array.isArray(all)) {
            return false;
        }
        var lab = null;
        for (var i = 0; i < all.length && lab === null; i++) {
            if (typeof all[i] === 'object' && all[i] !== null && all[i].kind === 'lab') {
                lab = all[i];
            }
        }
        return lab !== null && typeof lab.streamId === 'string' && typeof lab.capacity === 'number'
            && typeof lab.seatsFree === 'number' && typeof lab.priceMinor === 'number' && lab.seatsFree > 0;
    }

    function wireLab() {
        var link = document.querySelector('.g-head .g-nav a[href="/bootcamp"]');
        if (!link) {
            return;                       // короткая шапка перевода — «Буткемпа» в ней нет, спрашивать незачем
        }
        function paint(open) {
            if (open) {
                root.dataset.lab = 'open';
                link.title = 'Идёт набор в лабораторию';
            } else {
                delete root.dataset.lab;
                link.removeAttribute('title');
            }
        }
        if (labSeen !== null) {
            paint(labSeen);
            return;
        }
        if (!window.fetch) {
            return;
        }
        fetch('/api/bootcamp/streams', { credentials: 'omit', headers: { Accept: 'application/json' } })
            .then(function (response) {
                return response.ok ? response.json() : null;
            })
            .then(function (all) {
                if (all === null) {
                    return;                   // сбой витрины — метки нет; не запоминаем: следующая страница спросит снова
                }
                var open = labOpen(all);
                paint(open);
                try {
                    sessionStorage.setItem(LAB_KEY, JSON.stringify({ open: open, at: Date.now() }));
                } catch (e) {
                    // Не сохранилось — следующая страница спросит витрину сама.
                }
            })
            .catch(function () {
                // Сеть недоступна или ответ не JSON — метки нет.
            });
    }

    function showName(text) {
        var name = document.querySelector('[data-who-name]');
        if (name) {
            name.textContent = text;
        }
        var initial = document.querySelector('[data-who-initial]');
        if (initial) {
            // Как initial() в src/mentor.ts: первая буква, заглавная.
            initial.textContent = text.trim().charAt(0).toUpperCase();
        }
    }

    function becomeGuest() {
        root.dataset.who = 'guest';
        try {
            sessionStorage.setItem(WHO_KEY, 'guest');
        } catch (e) {
            // Не сохранилось — следующая страница спросит платформу сама.
        }
        showName('');
    }

    /*
     * Кука и заголовок защитного токена — те же, что в src/api.ts: значение
     * из куки XSRF-TOKEN уходит в X-XSRF-TOKEN. Куки нет — сначала
     * GET /api/auth/csrf, он её выставит.
     */
    function readCookie(name) {
        var prefix = name + '=';
        var parts = document.cookie.split(';');
        for (var i = 0; i < parts.length; i++) {
            var part = parts[i].trim();
            if (part.indexOf(prefix) === 0) {
                return decodeURIComponent(part.slice(prefix.length));
            }
        }
        return null;
    }

    function wireSignOut() {
        var button = document.querySelector('[data-sign-out]');
        if (!button || !window.fetch) {
            return;
        }
        button.addEventListener('click', function () {
            var ready = readCookie('XSRF-TOKEN') !== null
                ? Promise.resolve()
                : fetch('/api/auth/csrf', { credentials: 'same-origin' });
            ready
                .then(function () {
                    var token = readCookie('XSRF-TOKEN');
                    var headers = token === null ? {} : { 'X-XSRF-TOKEN': token };
                    return fetch('/api/auth/logout', { method: 'POST', credentials: 'same-origin', headers: headers });
                })
                .catch(function () {
                    // Как в кабинете: не удалось выйти — всё равно гость.
                    // Держать человека «вошедшим» хуже: он будет считать, что вышел.
                })
                .then(becomeGuest);
        });
    }

    /*
     * Глобус — обычная ссылка: адрес страницы на другом языке собран
     * генератором. Здесь только запоминаем выбор.
     */
    function wireLang() {
        document.querySelectorAll('[data-lang-switch]').forEach(function (link) {
            link.addEventListener('click', function () {
                try {
                    localStorage.setItem(LANG_KEY, link.getAttribute('data-lang-switch'));
                } catch (e) {
                    // Не сохранилось — ссылка всё равно откроет страницу на другом языке.
                }
            });
        });
    }

    /*
     * 🔑 «Попробуй» (01.12, концепт «Г»): живые схемы в статьях. Всё содержимое —
     * в разметке (tools/ledger/tries.py): у схемы несколько состояний, тексты
     * и классы всех состояний — JSON-массивами в data-alt / data-cls. Здесь —
     * только номер состояния: data-set="k" — выбрать, data-next — следующее
     * (до последнего), data-reset — к первому, data-replay — показать заново.
     * data-flip — перезапустить анимацию (play-a ↔ play-b).
     *
     * Без скрипта видно состояние из разметки — схема читается картинкой.
     */
    function parsed(el, name) {
        try {
            var value = JSON.parse(el.getAttribute(name));
            return Array.isArray(value) ? value : null;
        } catch (e) {
            return null;
        }
    }

    function wireTry() {
        document.querySelectorAll('.lg-try').forEach(function (fig) {
            var last = Math.max(0, (parseInt(fig.getAttribute('data-states'), 10) || 1) - 1);
            var texts = Array.prototype.slice.call(fig.querySelectorAll('[data-alt]'));
            var classed = Array.prototype.slice.call(fig.querySelectorAll('[data-cls]'));
            if (fig.hasAttribute('data-cls')) {
                classed.push(fig);
            }
            // Свой класс элемента — без классов состояний: их меняем, его — нет.
            classed.forEach(function (el) {
                var all = parsed(el, 'data-cls') || [];
                el._base = el.className.split(/\s+/).filter(function (c) {
                    return c && all.indexOf(c) < 0;
                });
            });

            function paint(state, flip) {
                fig.setAttribute('data-state', String(state));
                texts.forEach(function (el) {
                    var list = parsed(el, 'data-alt');
                    if (list && typeof list[state] === 'string') {
                        el.textContent = list[state];
                    }
                });
                classed.forEach(function (el) {
                    var list = parsed(el, 'data-cls') || [];
                    var extra = list[state] ? [list[state]] : [];
                    el.className = el._base.concat(extra).join(' ');
                });
                fig.querySelectorAll('[data-set]').forEach(function (b) {
                    b.setAttribute('aria-pressed', String(parseInt(b.getAttribute('data-set'), 10) === state));
                });
                if (flip) {
                    fig.querySelectorAll('[data-flip]').forEach(function (el) {
                        var a = el.classList.contains('play-a');
                        el.classList.remove('play-a', 'play-b');
                        el.classList.add(a ? 'play-b' : 'play-a');
                    });
                }
            }

            fig.addEventListener('click', function (e) {
                var b = e.target.closest ? e.target.closest('button') : null;
                if (!b || !fig.contains(b)) {
                    return;
                }
                var now = parseInt(fig.getAttribute('data-state'), 10) || 0;
                if (b.hasAttribute('data-set')) {
                    paint(Math.min(last, Math.max(0, parseInt(b.getAttribute('data-set'), 10) || 0)), true);
                } else if (b.hasAttribute('data-next')) {
                    paint(Math.min(last, now + 1), false);
                } else if (b.hasAttribute('data-reset')) {
                    paint(0, false);
                } else if (b.hasAttribute('data-replay')) {
                    paint(Math.min(last, 1), true);
                }
            });
        });
    }

    /*
     * Дочитанная статья: день и задачи, на которые она ссылается, остаются в этом
     * браузере — сайт на том же адресе читает их сам. Дочитана — виден конец текста,
     * и страница открыта хотя бы сорок секунд. Прошлый день стирается новым.
     */
    var READ_KEY = 'hammerhall-read';
    var READ_MS = 40000;
    var READ_MOST = 30;

    function readTasks(article) {
        var found = [];
        Array.prototype.forEach.call(article.querySelectorAll('a[href*="/task/"]'), function (link) {
            var m = /\/forge\/([a-z0-9-]+)\/task\/([A-Za-z0-9]+)/.exec(link.getAttribute('href'));
            if (m && found.indexOf(m[1] + '/' + m[2]) < 0) {
                found.push(m[1] + '/' + m[2]);
            }
        });
        return found;
    }

    function saveRead(tasks) {
        var now = new Date();
        var day = [now.getFullYear(), ('0' + (now.getMonth() + 1)).slice(-2), ('0' + now.getDate()).slice(-2)].join('-');
        var kept = null;
        try {
            kept = JSON.parse(localStorage.getItem(READ_KEY) || 'null');
        } catch (e) {
            // Записано не то — начнём заново.
        }
        try {
            var old = kept && kept.day === day && Array.isArray(kept.tasks) ? kept.tasks : [];
            var all = tasks.concat(old.filter(function (one) { return tasks.indexOf(one) < 0; }));
            localStorage.setItem(READ_KEY, JSON.stringify({ day: day, tasks: all.slice(0, READ_MOST) }));
        } catch (e) {
            // Хранилища нет — не беда: статья прочитана и так.
        }
    }

    function wireRead() {
        var article = document.querySelector('.lg-art');
        var tasks = article ? readTasks(article) : [];
        var end = article ? article.lastElementChild : null;
        if (!tasks.length || !end || !window.IntersectionObserver) {
            return;
        }
        var from = Date.now();
        var watch = new IntersectionObserver(function (entries) {
            if (!entries.some(function (entry) { return entry.isIntersecting; })) {
                return;
            }
            watch.disconnect();
            setTimeout(function () { saveRead(tasks); }, Math.max(0, READ_MS - (Date.now() - from)));
        });
        watch.observe(end);
    }

    document.addEventListener('DOMContentLoaded', function () {
        wireTheme();
        wireCopy();
        wireWho();
        wireLab();
        wireSignOut();
        wireLang();
        wireStage();
        wireCheck();
        wireTry();
        wireRead();
    });
})();
