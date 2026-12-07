/* Light/dark switch for the site theme. Inlined into <head> so data-mode is set before first paint.
   Only active on the switchable theme (passed in as data-switchable-theme); other themes ignore it. */
(() => {
  const root = document.documentElement;
  const script = document.currentScript;
  if (!script || root.dataset.theme !== script.dataset.switchableTheme) return;

  const STORAGE_KEY = 'theme-mode';
  const systemDark = matchMedia('(prefers-color-scheme: dark)');

  const stored = () => {
    try {
      return localStorage.getItem(STORAGE_KEY);
    } catch {
      return null;
    }
  };

  const apply = (mode = stored() ?? (systemDark.matches ? 'dark' : 'light')) => {
    root.dataset.mode = mode;
    for (const button of document.querySelectorAll('.theme-mode-toggle')) {
      button.setAttribute('aria-pressed', String(mode === 'dark'));
    }
  };

  apply();
  systemDark.addEventListener('change', () => apply());
  window.addEventListener('storage', (event) => {
    if (event.key === STORAGE_KEY) apply();
  });
  document.addEventListener('DOMContentLoaded', () => apply());

  document.addEventListener('click', (event) => {
    if (!(event.target instanceof Element) || !event.target.closest('.theme-mode-toggle')) return;
    const next = root.dataset.mode === 'dark' ? 'light' : 'dark';
    try {
      localStorage.setItem(STORAGE_KEY, next);
    } catch {}
    apply(next);
  });
})();
