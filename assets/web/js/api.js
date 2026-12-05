(function (global) {
  'use strict';

  function createApiClient(getSessionCredentials) {
    async function requestJson(method, path, body) {
      const creds = getSessionCredentials();
      const headers = {};
      if (creds && creds.clientToken) {
        headers['Authorization'] = 'Bearer ' + creds.clientToken;
      }
      if (method !== 'GET' && creds && creds.csrfToken) {
        headers['X-SimpleShare-CSRF'] = creds.csrfToken;
      }
      if (body !== undefined) {
        headers['Content-Type'] = 'application/json';
      }

      const resp = await fetch(path, {
        method,
        headers,
        body: body !== undefined ? JSON.stringify(body) : undefined,
      });

      const data = await resp.json().catch(() => ({}));
      if (!resp.ok) {
        const err = new Error(data.error || ('Request failed (' + resp.status + ')'));
        err.code = data.errorCode || 'HTTP_ERROR';
        err.status = resp.status;
        throw err;
      }
      return data;
    }

    function uploadBlobStream(path, file, { offset = 0, onProgress, signal }) {
      return new Promise((resolve, reject) => {
        const creds = getSessionCredentials();
        const xhr = new XMLHttpRequest();
        xhr.open('PUT', path, true);
        if (creds && creds.clientToken) {
          xhr.setRequestHeader('Authorization', 'Bearer ' + creds.clientToken);
        }
        if (creds && creds.csrfToken) {
          xhr.setRequestHeader('X-SimpleShare-CSRF', creds.csrfToken);
        }
        xhr.setRequestHeader('X-SimpleShare-Offset', String(offset));

        if (xhr.upload && onProgress) {
          xhr.upload.onprogress = (e) => {
            if (e.lengthComputable) onProgress(offset + e.loaded);
          };
        }

        if (signal) {
          if (signal.aborted) {
            xhr.abort();
            reject(new Error('Cancelled'));
            return;
          }
          signal.addEventListener('abort', () => xhr.abort(), { once: true });
        }

        xhr.onload = () => {
          let parsed = {};
          try { parsed = JSON.parse(xhr.responseText || '{}'); } catch (_) {}
          if (xhr.status >= 200 && xhr.status < 300) {
            resolve(parsed);
          } else {
            const err = new Error(parsed.error || ('Upload failed (' + xhr.status + ')'));
            err.code = parsed.errorCode || 'UPLOAD_FAILED';
            err.status = xhr.status;
            reject(err);
          }
        };
        xhr.onerror = () => reject(new Error('Network error during upload.'));
        xhr.onabort = () => reject(new Error('Transfer cancelled.'));
        const payload = offset > 0 ? file.slice(offset) : file;
        xhr.send(payload);
      });
    }

    async function fetchAuthorizedStream(path, signal) {
      const creds = getSessionCredentials();
      const headers = {};
      if (creds && creds.clientToken) {
        headers['Authorization'] = 'Bearer ' + creds.clientToken;
      }
      const resp = await fetch(path, { method: 'GET', headers, signal });
      if (!resp.ok) {
        throw new Error('Download failed (' + resp.status + ')');
      }
      return resp;
    }

    return {
      get: (path) => requestJson('GET', path),
      post: (path, body) => requestJson('POST', path, body),
      uploadBlobStream,
      fetchAuthorizedStream,
      getCredentials: getSessionCredentials,
    };
  }

  global.SimpleShareApi = { createApiClient };
})(window);
