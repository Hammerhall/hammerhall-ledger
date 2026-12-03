import { defineConfig } from 'vitest/config';

// Тесты собранных страниц: сначала `python3 build.py`, потом `npm test` —
// тесты читают tools/site/public/ (../public из src/), как читали public/ сайта.
export default defineConfig({
  test: {
    environment: 'jsdom',
    setupFiles: './src/setupTests.ts',
    globals: false,
    // Стили тесты читают текстом (`?raw`): правила шапки и токены сверяются с договором.
    css: { include: [/\.css\?raw$/] },
  },
});
