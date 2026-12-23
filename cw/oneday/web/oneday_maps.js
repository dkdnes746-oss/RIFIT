(() => {
  let loader;
  let authFailed = false;
  let onAuthFailure;

  window.onedayLoadGoogleMaps = (apiKey, listener) => {
    onAuthFailure = listener;
    if (authFailed) return Promise.resolve(false);
    if (loader) return loader;

    loader = new Promise((resolve) => {
      let finished = false;
      const finish = (ready) => {
        if (finished) return;
        finished = true;
        clearTimeout(timer);
        resolve(ready);
      };
      const timer = setTimeout(() => finish(false), 10000);

      window.gm_authFailure = () => {
        authFailed = true;
        finish(false);
        onAuthFailure?.();
      };
      window.onedayGoogleMapsReady = () => {
        finish(Boolean(window.google?.maps?.Map) && !authFailed);
      };

      const script = document.createElement('script');
      const uri = new URL('https://maps.googleapis.com/maps/api/js');
      uri.search = new URLSearchParams({
        key: apiKey,
        callback: 'onedayGoogleMapsReady',
        loading: 'async',
        language: 'ko',
        region: 'KR'
      }).toString();
      script.src = uri;
      script.async = true;
      script.onerror = () => finish(false);
      document.head.appendChild(script);
    });
    return loader;
  };
})();
