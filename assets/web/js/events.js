(function (global) {
  'use strict';

  function createEventSocket(getCredentials, handlers) {
    let socket = null;
    let closedByUser = false;
    let retryTimer = null;
    let retryDelayMs = 1000;
    let pingTimer = null;

    function connect() {
      const creds = getCredentials();
      if (!creds || !creds.clientToken) return;
      closedByUser = false;

      const proto = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
      const url = proto + '//' + window.location.host +
        '/api/v1/web/events?token=' + encodeURIComponent(creds.clientToken);

      try {
        socket = new WebSocket(url);
      } catch (_) {
        scheduleReconnect();
        return;
      }

      socket.onopen = () => {
        retryDelayMs = 1000;
        handlers.onConnectionState && handlers.onConnectionState(true);
        clearInterval(pingTimer);
        pingTimer = setInterval(() => {
          if (socket && socket.readyState === WebSocket.OPEN) {
            socket.send('ping');
          }
        }, 15000);
      };

      socket.onmessage = (event) => {
        try {
          const msg = JSON.parse(event.data);
          handlers.onMessage && handlers.onMessage(msg);
        } catch (_) {}
      };

      socket.onclose = (event) => {
        clearInterval(pingTimer);
        handlers.onConnectionState && handlers.onConnectionState(false);
        if (event.code === 4401) {
          closedByUser = true;
          handlers.onSessionEnded && handlers.onSessionEnded(event.reason || 'Session ended by host.');
          return;
        }
        if (!closedByUser) {
          scheduleReconnect();
        }
      };

      socket.onerror = () => {
        // onclose handles reconnect cleanly.
      };
    }

    function scheduleReconnect() {
      if (closedByUser || retryTimer) return;
      retryTimer = setTimeout(() => {
        retryTimer = null;
        retryDelayMs = Math.min(retryDelayMs * 1.5, 5000);
        connect();
      }, retryDelayMs);
    }

    function close() {
      closedByUser = true;
      clearTimeout(retryTimer);
      retryTimer = null;
      clearInterval(pingTimer);
      if (socket) {
        try { socket.close(1000, 'Client disconnect'); } catch (_) {}
        socket = null;
      }
    }

    return { connect, close };
  }

  global.SimpleShareEvents = { createEventSocket };
})(window);
