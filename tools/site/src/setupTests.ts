/**
 * Настройка тестов страниц статей.
 *
 * Матчеры разметки (`toHaveClass`, `toHaveTextContent`…) — как в тестах сайта:
 * без них отказ говорил бы «false не равно true», а не «у элемента нет класса».
 */
import '@testing-library/jest-dom/vitest';
import { afterEach } from 'vitest';

afterEach(() => {
  /*
    🔗 Кука оформления (общая с сайтом и газетой, 01.12) переживает тест, как и хранилище,
    но тесты чистят только хранилище: без этой строки тема следующего теста бралась бы
    из куки прошлого.
  */
  document.cookie = 'hh-theme=; Path=/; Max-Age=0';
  document.body.innerHTML = '';
});
