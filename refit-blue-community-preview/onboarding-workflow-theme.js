(() => {
  const lightMobile = matchMedia('(max-width: 959px) and (prefers-color-scheme: light)');
  const root = document.documentElement;

  function applyAutomaticBackground() {
    if (root.hasAttribute('data-frame-background')) return;

    root.dataset.overviewBackground = lightMobile.matches ? 'white' : 'navy';
    document.querySelector('meta[name="theme-color"]').content = lightMobile.matches ? '#ffffff' : '#071322';
  }

  applyAutomaticBackground();
  lightMobile.addEventListener('change', applyAutomaticBackground);
})();
