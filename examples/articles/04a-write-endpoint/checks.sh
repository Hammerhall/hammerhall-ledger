# Статья 4а «Ручка, которая принимает» — утверждения статьи, которые проверяет прогон.
# Запускает tools/run_examples.sh из папки собранного примера; функции — tools/checks_lib.sh.
#
# Тесты статьи уже прошли в mvn verify: IncidentChangeControllerTest и IncidentChangeServiceTest.
# Здесь — то, что статья обещает словами в «что будет, если»: без методов обработчика для тела
# кривой JSON получает 500, а {} — 400 без нашего code; без @Valid {} доходит до службы.

MAIN=src/main/java/example/gameday
HANDLER=$MAIN/ErrorHandler.java
CONTROLLER=$MAIN/journal/IncidentChangeController.java

variant_test() { (cd "$1" && shift && mvn -B -ntp test "$@" 2>&1); }

section "Без метода для HttpMessageNotReadableException: три строки таблицы — 500 вместо 400"
v=$(make_variant no-unreadable)
sed -i '/@ExceptionHandler(HttpMessageNotReadableException.class)/,/^    }$/d' "$v/$HANDLER"
expect_not_contains "$(cat "$v/$HANDLER")" "unreadableBody" "метод unreadableBody убран из варианта"
out=$(variant_test "$v" -Dtest=IncidentChangeControllerTest); code=$?
expect_failed "$code" "IncidentChangeControllerTest без метода для нечитаемого тела"
expect_regex "$out" "Tests run: 13, Failures: 3, Errors: 0" "покраснели ровно три строки — оборванный JSON, массив, пустое тело"
expect_contains "$out" '"code":"unexpected_error"' "ответ — 500 unexpected_error: «сломалось у нас»"
expect_regex "$out" ' ERROR .*example\.gameday\.ErrorHandler' "и строка ERROR от ErrorHandler в логе"
show "$(grep -E 'Tests run:.*IncidentChangeControllerTest|badBodyIs400' <<<"$out" | head -n 4)"

section "Без метода для MethodArgumentNotValidException: 400 приходит, но без нашего code"
v=$(make_variant no-invalid)
sed -i '/@ExceptionHandler(MethodArgumentNotValidException.class)/,/^    }$/d' "$v/$HANDLER"
expect_not_contains "$(cat "$v/$HANDLER")" "invalidBody" "метод invalidBody убран из варианта"
out=$(variant_test "$v" -Dtest=IncidentChangeControllerTest); code=$?
expect_failed "$code" "IncidentChangeControllerTest без метода для нарушенных правил"
expect_regex "$out" "Tests run: 13, Failures: 0, Errors: 3" \
    "три ошибки — {}, пробелы и 201 знак: статус 400 есть, тела с code нет"
expect_not_contains "$out" "Status = 500" "ни одного 500: ошибку Spring обработчик отдал Spring"
show "$(grep -E 'Tests run:.*IncidentChangeControllerTest' <<<"$out" | head -n 2)"

section "Без @Valid: {} доходит до службы"
v=$(make_variant no-valid)
sed -i 's/@Valid @RequestBody/@RequestBody/' "$v/$CONTROLLER"
expect_not_contains "$(cat "$v/$CONTROLLER")" "@Valid @RequestBody" "@Valid убрана из варианта"
out=$(variant_test "$v" -Dtest=IncidentChangeControllerTest); code=$?
expect_failed "$code" "IncidentChangeControllerTest без @Valid"
expect_regex "$out" "Tests run: 13, Failures: 3, Errors: 0" "покраснели три проверки — {}, пробелы и 201 знак"
expect_contains "$out" 'badBodyIs400(String, String)[1] -- ' "среди них строка {}"
expect_contains "$out" 'badBodyIs400(String, String)[2] -- ' "и строка пробелов"
expect_regex "$out" "but was: 500" "вместо 400 — 500"
expect_contains "$out" 'because "opened" is null' "заголовок дошёл до службы: заглушка ответила null, и ручка упала"
show "$(grep -E 'Tests run:.*IncidentChangeControllerTest|<<< FAILURE' <<<"$out" | head -n 4)"
