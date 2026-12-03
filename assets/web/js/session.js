(function (global) {
  'use strict';

  const STORAGE_KEY = 'simpleshare.web.session';

  function createSessionController(api) {
    let credentials = null;

    function loadStored() {
      try {
        const raw = sessionStorage.getItem(STORAGE_KEY);
        if (!raw) return null;
        return JSON.parse(raw);
      } catch (_) {
        return null;
      }
    }

    function saveStored(data) {
      credentials = {
        clientId: data.clientId,
        clientName: data.clientName,
        clientToken: data.clientToken,
        csrfToken: data.csrfToken,
        sessionId: data.sessionId,
        expiresAt: data.expiresAt,
        host: data.host,
      };
      try {
        sessionStorage.setItem(STORAGE_KEY, JSON.stringify(credentials));
      } catch (_) {}
      return credentials;
    }

    function clearStored() {
      credentials = null;
      try {
        sessionStorage.removeItem(STORAGE_KEY);
      } catch (_) {}
    }

    function consumeQueryToken() {
      const params = new URLSearchParams(window.location.search);
      const token = params.get('token');
      if (token) {
        window.history.replaceState({}, document.title, window.location.pathname);
      }
      return token;
    }

    async function tryAutoConnect() {
      const queryToken = consumeQueryToken();
      const stored = loadStored();

      if (queryToken) {
        const connected = await api.post('/api/v1/web/session/connect', {
          bootstrapToken: queryToken,
        });
        return saveStored(connected);
      }

      if (stored && stored.clientToken) {
        try {
          const resumed = await api.post('/api/v1/web/session/connect', {
            clientToken: stored.clientToken,
          });
          return saveStored(resumed);
        } catch (_) {
          clearStored();
          return null;
        }
      }

      return null;
    }

    async function connectWithCode(accessCode) {
      const connected = await api.post('/api/v1/web/session/connect', {
        accessCode: accessCode.trim(),
      });
      return saveStored(connected);
    }

    async function disconnect() {
      try {
        if (credentials) {
          await api.post('/api/v1/web/session/disconnect', {});
        }
      } catch (_) {
      } finally {
        clearStored();
      }
    }

    return {
      getCredentials: () => credentials,
      tryAutoConnect,
      connectWithCode,
      disconnect,
      clearStored,
    };
  }

  global.SimpleShareSession = { createSessionController };
})(window);
