(function (global) {
  'use strict';

  function generateUuid() {
    if (window.crypto && typeof window.crypto.randomUUID === 'function') {
      return window.crypto.randomUUID();
    }
    const bytes = new Uint8Array(16);
    if (window.crypto && window.crypto.getRandomValues) {
      window.crypto.getRandomValues(bytes);
    } else {
      for (let i = 0; i < 16; i++) bytes[i] = Math.floor(Math.random() * 256);
    }
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    return Array.from(bytes, (b) => b.toString(16).padStart(2, '0'))
      .join('')
      .replace(/^(.{8})(.{4})(.{4})(.{4})(.{12})$/, '$1-$2-$3-$4-$5');
  }

  function formatBytes(bytes) {
    if (!bytes || bytes < 1024) return (bytes || 0) + ' B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    let value = bytes;
    let idx = -1;
    while (value >= 1024 && idx < units.length - 1) {
      value /= 1024;
      idx++;
    }
    return value.toFixed(idx === 0 || value >= 100 ? 1 : 2) + ' ' + units[idx];
  }

  function formatSpeed(bytesPerSec) {
    if (!bytesPerSec || bytesPerSec <= 0) return '0 B/s';
    if (bytesPerSec < 1000) return Math.round(bytesPerSec) + ' B/s';
    const units = ['KB/s', 'MB/s', 'GB/s', 'TB/s'];
    let value = bytesPerSec;
    let idx = -1;
    while (value >= 1000 && idx < units.length - 1) {
      value /= 1000;
      idx++;
    }
    return value.toFixed(idx === 0 || value >= 100 ? 1 : 2) + ' ' + units[idx];
  }

  function formatDuration(seconds) {
    if (seconds == null) return 'Calculating...';
    if (seconds < 1) return '< 1s';
    const hrs = Math.floor(seconds / 3600);
    const mins = Math.floor((seconds % 3600) / 60);
    const secs = Math.floor(seconds % 60);
    if (hrs > 0) return hrs + 'h ' + mins + 'm';
    if (mins > 0) return mins + 'm ' + secs + 's';
    return secs + 's';
  }

  function createSpeedTracker(startMs) {
    const samples = [{ t: startMs, b: 0 }];
    let emaCurrent = 0;
    let peak = 0;

    return {
      record(nowMs, bytesTransferred, totalBytes) {
        const safeNow = nowMs < startMs ? startMs : nowMs;
        const last = samples[samples.length - 1];
        if (safeNow - last.t >= 50 || bytesTransferred !== last.b) {
          samples.push({ t: safeNow, b: bytesTransferred });
        }
        const cutoff = safeNow - 1500;
        while (samples.length > 2 && samples[0].t < cutoff) {
          samples.shift();
        }
        const elapsedMs = safeNow - startMs;
        const avg = elapsedMs >= 200 && bytesTransferred > 0
          ? bytesTransferred / (elapsedMs / 1000)
          : 0;
        let current = avg;
        if (samples.length >= 2) {
          const dt = samples[samples.length - 1].t - samples[0].t;
          const db = samples[samples.length - 1].b - samples[0].b;
          if (dt >= 150 && db >= 0) {
            const inst = db / (dt / 1000);
            emaCurrent = emaCurrent === 0 ? inst : emaCurrent * 0.6 + inst * 0.4;
            current = emaCurrent;
          }
        }
        if (elapsedMs >= 300 && current > peak) peak = current;

        const remaining = totalBytes - bytesTransferred;
        const readyForEta = elapsedMs >= 1000 &&
          (bytesTransferred >= 131072 || (totalBytes > 0 && bytesTransferred / totalBytes >= 0.02));
        let etaSec = null;
        if (remaining <= 0 && totalBytes > 0) {
          etaSec = 0;
        } else if (readyForEta && remaining > 0) {
          const eff = current > 0 && avg > 0 ? current * 0.65 + avg * 0.35 : (current || avg);
          if (eff > 0) etaSec = Math.round(remaining / eff);
        }
        return { current, avg, peak, etaSec };
      },
    };
  }

  function createTransferController(api, ui) {
    let selectedItems = []; // { fileId, file, relativePath }
    let activeTransfer = null;
    let pendingOffer = null;
    let abortController = null;
    let approvalWaiter = null;
    let saveDirHandle = null;
    let wakeLockSentinel = null;
    const downloadLinks = new Map(); // fileId -> { url, name }

    async function acquireScreenWakeLock() {
      if (wakeLockSentinel || !navigator.wakeLock || typeof navigator.wakeLock.request !== 'function') {
        return;
      }
      try {
        wakeLockSentinel = await navigator.wakeLock.request('screen');
        wakeLockSentinel.addEventListener('release', () => {
          wakeLockSentinel = null;
        });
      } catch (_) {
        // Ignored on plain HTTP LAN or when browser blocks WakeLock.
      }
    }

    async function releaseScreenWakeLock() {
      const sentinel = wakeLockSentinel;
      wakeLockSentinel = null;
      if (sentinel) {
        try {
          await sentinel.release();
        } catch (_) {}
      }
    }

    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible' && activeTransfer && activeTransfer.status === 'transferring') {
        acquireScreenWakeLock();
      }
    });

    function supportsDirectoryPicker() {
      return typeof window.showDirectoryPicker === 'function' && window.isSecureContext;
    }

    async function chooseSaveDirectory() {
      if (!supportsDirectoryPicker()) return null;
      try {
        saveDirHandle = await window.showDirectoryPicker({ mode: 'readwrite' });
        return saveDirHandle ? saveDirHandle.name : null;
      } catch (_) {
        return null;
      }
    }

    function addFileObjects(files, customPaths) {
      const seenPaths = new Set(selectedItems.map((i) => i.relativePath));
      const seenFingerprints = new Set(
        selectedItems.map((i) => i.relativePath + '|' + i.file.size + '|' + (i.file.lastModified || 0))
      );
      for (let i = 0; i < files.length; i++) {
        const file = files[i];
        const rawRel = (customPaths && customPaths[i]) ||
          (file.webkitRelativePath && file.webkitRelativePath.length > 0
            ? file.webkitRelativePath
            : (file.name || ('file_' + (i + 1))));
        let rel = rawRel.replace(/^\/+/, '').replace(/\\/g, '/');
        if (!rel) continue;
        const fp = rel + '|' + file.size + '|' + (file.lastModified || 0);
        if (seenFingerprints.has(fp)) continue;

        // Disambiguate duplicate filenames (common in iOS Photo Library picks).
        if (seenPaths.has(rel)) {
          const dotIdx = rel.lastIndexOf('.');
          const slashIdx = rel.lastIndexOf('/');
          const hasExt = dotIdx > slashIdx + 1;
          const base = hasExt ? rel.slice(0, dotIdx) : rel;
          const ext = hasExt ? rel.slice(dotIdx) : '';
          let suffix = 2;
          while (seenPaths.has(base + ' (' + suffix + ')' + ext)) {
            suffix++;
          }
          rel = base + ' (' + suffix + ')' + ext;
        }
        seenPaths.add(rel);
        seenFingerprints.add(fp);
        selectedItems.push({
          fileId: generateUuid(),
          file,
          relativePath: rel,
        });
      }
      ui.renderSelection(selectedItems);
    }

    async function collectDroppedDataTransfer(dataTransfer) {
      const items = dataTransfer.items;
      if (items && items.length > 0 && typeof items[0].webkitGetAsEntry === 'function') {
        const files = [];
        const paths = [];

        async function traverseEntry(entry, prefix) {
          if (!entry) return;
          if (entry.isFile) {
            await new Promise((resolve) => {
              entry.file(
                (file) => {
                  files.push(file);
                  paths.push(prefix ? prefix + '/' + file.name : file.name);
                  resolve();
                },
                () => resolve()
              );
            });
          } else if (entry.isDirectory) {
            const reader = entry.createReader();
            const nextPrefix = prefix ? prefix + '/' + entry.name : entry.name;
            await new Promise((resolve) => {
              function readBatch() {
                reader.readEntries(
                  async (entries) => {
                    if (!entries || entries.length === 0) {
                      resolve();
                      return;
                    }
                    for (const child of entries) {
                      await traverseEntry(child, nextPrefix);
                    }
                    readBatch();
                  },
                  () => resolve()
                );
              }
              readBatch();
            });
          }
        }

        for (let i = 0; i < items.length; i++) {
          const entry = items[i].webkitGetAsEntry();
          if (entry) await traverseEntry(entry, '');
        }
        if (files.length > 0) {
          addFileObjects(files, paths);
          return;
        }
      }

      if (dataTransfer.files && dataTransfer.files.length > 0) {
        addFileObjects(dataTransfer.files);
      }
    }

    function removeSelected(fileId) {
      selectedItems = selectedItems.filter((item) => item.fileId !== fileId);
      ui.renderSelection(selectedItems);
    }

    function clearSelection() {
      selectedItems = [];
      ui.renderSelection(selectedItems);
    }

    function buildDirectoryEntries(items) {
      const dirs = new Set();
      for (const item of items) {
        const parts = item.relativePath.split('/');
        for (let i = 1; i < parts.length; i++) {
          dirs.add(parts.slice(0, i).join('/'));
        }
      }
      return Array.from(dirs).map((relativePath) => ({
        relativePath,
        type: 'directory',
      }));
    }

    async function sendSelectedFiles() {
      if (selectedItems.length === 0) return;

      const transferId = generateUuid();
      const itemsSnapshot = selectedItems.slice();
      const totalBytes = itemsSnapshot.reduce((s, i) => s + i.file.size, 0);

      const entries = [
        ...buildDirectoryEntries(itemsSnapshot),
        ...itemsSnapshot.map((i) => ({
          fileId: i.fileId,
          relativePath: i.relativePath,
          type: 'file',
          size: i.file.size,
          mimeType: i.file.type || 'application/octet-stream',
        })),
      ];

      abortController = new AbortController();
      activeTransfer = {
        transferId,
        direction: 'outgoing',
        status: 'awaitingApproval',
        totalBytes,
        bytesTransferred: 0,
        completedFiles: 0,
        totalFiles: itemsSnapshot.length,
        speedBytesPerSec: 0,
        files: itemsSnapshot.map((i) => ({
          fileId: i.fileId,
          name: i.file.name,
          relativePath: i.relativePath,
          bytesTransferred: 0,
          totalBytes: i.file.size,
          status: 'pending',
        })),
      };
      ui.showTransferPanel(activeTransfer);
      acquireScreenWakeLock();

      try {
        await api.post('/api/v1/web/transfers/offer', {
          protocolVersion: 1,
          transferId,
          manifest: { transferId, entries },
        });

        const approved = await waitForHostApproval(transferId, abortController.signal);
        if (!approved) return;

        activeTransfer.status = 'transferring';
        ui.updateTransferPanel(activeTransfer);
        acquireScreenWakeLock();

        const queue = itemsSnapshot.slice();
        const uploadedBytesByFile = new Map();
        const speedTracker = createSpeedTracker(Date.now());
        let lastUiFlushMs = 0;

        function refreshSpeed(forceUi) {
          let sum = 0;
          uploadedBytesByFile.forEach((v) => { sum += v; });
          activeTransfer.bytesTransferred = sum;
          const m = speedTracker.record(Date.now(), sum, totalBytes);
          activeTransfer.speedBytesPerSec = m.current;
          activeTransfer.averageSpeedBytesPerSec = m.avg;
          activeTransfer.peakSpeedBytesPerSec = m.peak;
          activeTransfer.etaSeconds = m.etaSec;
          const now = Date.now();
          if (forceUi || now - lastUiFlushMs >= 100) {
            lastUiFlushMs = now;
            ui.updateTransferPanel(activeTransfer);
          }
        }

        async function uploadWithResumeRetry(item, fState) {
          let offset = 0;
          for (let attempt = 0; attempt < 2; attempt++) {
            try {
              await api.uploadBlobStream(
                '/api/v1/web/transfers/' + transferId + '/files/' + item.fileId,
                item.file,
                {
                  offset,
                  signal: abortController.signal,
                  onProgress: (loaded) => {
                    uploadedBytesByFile.set(item.fileId, loaded);
                    if (fState) fState.bytesTransferred = loaded;
                    refreshSpeed(false);
                  },
                }
              );
              return;
            } catch (err) {
              if (abortController.signal.aborted || attempt > 0) throw err;
              try {
                const resumeResp = await api.post(
                  '/api/v1/web/transfers/' + transferId + '/resume',
                  {}
                );
                const nextOffset = resumeResp && resumeResp.offsets
                  ? (resumeResp.offsets[item.fileId] || 0)
                  : 0;
                offset = Math.min(Math.max(0, nextOffset), item.file.size);
                uploadedBytesByFile.set(item.fileId, offset);
                if (fState) fState.bytesTransferred = offset;
              } catch (_) {
                throw err;
              }
            }
          }
        }

        async function worker() {
          while (queue.length > 0 && !abortController.signal.aborted) {
            const item = queue.shift();
            if (!item) break;
            const fState = activeTransfer.files.find((f) => f.fileId === item.fileId);
            if (fState) fState.status = 'transferring';
            refreshSpeed(true);

            await uploadWithResumeRetry(item, fState);

            if (fState) fState.status = 'verifying';
            refreshSpeed(true);

            const sha256 = await global.SimpleShareHash.hashBlobIncremental(item.file);
            await api.post(
              '/api/v1/web/transfers/' + transferId + '/files/' + item.fileId + '/verify',
              { sha256 }
            );

            uploadedBytesByFile.set(item.fileId, item.file.size);
            if (fState) {
              fState.status = 'completed';
              fState.bytesTransferred = item.file.size;
            }
            activeTransfer.completedFiles += 1;
            refreshSpeed(true);
          }
        }

        const avgSize = totalBytes / Math.max(1, itemsSnapshot.length);
        const workerCount = Math.min(itemsSnapshot.length, avgSize <= 524288 ? 3 : 2);
        await Promise.all(Array.from({ length: workerCount }, () => worker()));

        if (!abortController.signal.aborted) {
          activeTransfer.status = 'completed';
          activeTransfer.speedBytesPerSec = 0;
          ui.updateTransferPanel(activeTransfer);
          clearSelection();
        }
      } catch (err) {
        if (activeTransfer && activeTransfer.status !== 'cancelled' && activeTransfer.status !== 'declined') {
          activeTransfer.status = 'failed';
          activeTransfer.errorMessage = err.message || 'Upload failed.';
          ui.updateTransferPanel(activeTransfer);
        }
      } finally {
        releaseScreenWakeLock();
      }
    }

    function waitForHostApproval(transferId, signal) {
      return new Promise((resolve) => {
        let settled = false;
        let pollTimer = null;

        function finish(val) {
          if (settled) return;
          settled = true;
          clearInterval(pollTimer);
          approvalWaiter = null;
          resolve(val);
        }

        approvalWaiter = { transferId, finish };
        signal.addEventListener('abort', () => finish(false), { once: true });

        pollTimer = setInterval(async () => {
          if (settled) return;
          try {
            const st = await api.get('/api/v1/web/transfers/' + transferId + '/status');
            if (st.status === 'transferring') {
              finish(true);
            } else if (st.status === 'declined' || st.status === 'cancelled' || st.status === 'failed') {
              activeTransfer.status = st.status;
              activeTransfer.errorMessage = st.errorMessage || ('Transfer ' + st.status);
              ui.updateTransferPanel(activeTransfer);
              finish(false);
            }
          } catch (_) {}
        }, 1500);
      });
    }

    function handleIncomingOffer(transfer) {
      pendingOffer = transfer;
      ui.showIncomingOffer(transfer);
    }

    async function acceptPendingOffer() {
      if (!pendingOffer) return;
      const offer = pendingOffer;
      pendingOffer = null;
      ui.hideIncomingOffer();
      clearDownloadUrls();

      abortController = new AbortController();
      activeTransfer = {
        transferId: offer.transferId,
        direction: 'incoming',
        status: 'transferring',
        totalBytes: offer.totalBytes,
        bytesTransferred: 0,
        completedFiles: 0,
        totalFiles: offer.files.length,
        speedBytesPerSec: 0,
        files: offer.files.map((f) => ({
          fileId: f.fileId,
          name: f.name,
          relativePath: f.relativePath,
          bytesTransferred: 0,
          totalBytes: f.size,
          status: 'pending',
        })),
      };
      ui.showTransferPanel(activeTransfer);
      acquireScreenWakeLock();

      try {
        await api.post('/api/v1/web/transfers/' + offer.transferId + '/accept', {});
        const startTime = Date.now();
        const speedTracker = createSpeedTracker(startTime);
        let totalRead = 0;
        let lastUiFlushMs = 0;

        const isAppleMobile = /iPhone|iPad|iPod/i.test(navigator.userAgent) ||
          (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
        const streamThreshold = isAppleMobile ? 16 * 1024 * 1024 : 64 * 1024 * 1024;
        const creds = api.getCredentials ? api.getCredentials() : null;
        let streamedNativeCount = 0;

        for (const fState of activeTransfer.files) {
          if (abortController.signal.aborted) break;

          // Stream large files natively via Content-Disposition attachment without buffering in JS RAM.
          if (!saveDirHandle && fState.totalBytes > streamThreshold && creds && creds.clientToken) {
            const streamUrl =
              '/api/v1/web/transfers/' + offer.transferId +
              '/files/' + fState.fileId +
              '?token=' + encodeURIComponent(creds.clientToken);
            fState.downloadUrl = streamUrl;
            fState.status = 'transferring';
            ui.updateTransferPanel(activeTransfer);
            if (streamedNativeCount > 0) {
              await new Promise((r) => setTimeout(r, 350));
            }
            triggerBrowserDownload(streamUrl, fState.name);
            streamedNativeCount++;
            continue;
          }

          fState.status = 'transferring';
          ui.updateTransferPanel(activeTransfer);

          const resp = await api.fetchAuthorizedStream(
            '/api/v1/web/transfers/' + offer.transferId + '/files/' + fState.fileId,
            abortController.signal
          );

          const hasher = new global.SimpleShareHash.Sha256();
          const reader = resp.body.getReader();
          let fileWriter = null;
          const chunks = [];
          const writeBatchSize = 524288;
          let writeBatch = [];
          let writeBatchBytes = 0;

          if (saveDirHandle) {
            fileWriter = await openWritableInDirectory(saveDirHandle, fState.relativePath);
          }

          async function flushDiskBatch() {
            if (!fileWriter || writeBatchBytes === 0) return;
            const merged = new Uint8Array(writeBatchBytes);
            let pos = 0;
            for (const c of writeBatch) {
              merged.set(c, pos);
              pos += c.byteLength;
            }
            writeBatch = [];
            writeBatchBytes = 0;
            await fileWriter.write(merged);
          }

          try {
            while (true) {
              const { done, value } = await reader.read();
              if (done) break;
              hasher.update(value);
              if (fileWriter) {
                writeBatch.push(value);
                writeBatchBytes += value.byteLength;
                if (writeBatchBytes >= writeBatchSize) {
                  await flushDiskBatch();
                }
              } else {
                chunks.push(value);
              }
              fState.bytesTransferred += value.byteLength;
              totalRead += value.byteLength;
              activeTransfer.bytesTransferred = totalRead;
              const m = speedTracker.record(Date.now(), totalRead, offer.totalBytes);
              activeTransfer.speedBytesPerSec = m.current;
              activeTransfer.averageSpeedBytesPerSec = m.avg;
              activeTransfer.peakSpeedBytesPerSec = m.peak;
              activeTransfer.etaSeconds = m.etaSec;
              const now = Date.now();
              if (now - lastUiFlushMs >= 100) {
                lastUiFlushMs = now;
                ui.updateTransferPanel(activeTransfer);
              }
            }
            if (fileWriter) await flushDiskBatch();
          } finally {
            if (fileWriter) await fileWriter.close();
          }

          fState.status = 'verifying';
          ui.updateTransferPanel(activeTransfer);

          const sha256 = hasher.hex();
          await api.post(
            '/api/v1/web/transfers/' + offer.transferId + '/files/' + fState.fileId + '/ack',
            { sha256 }
          );

          if (!fileWriter) {
            const blob = new Blob(chunks, { type: 'application/octet-stream' });
            chunks.length = 0;
            const objUrl = URL.createObjectURL(blob);
            downloadLinks.set(fState.fileId, { url: objUrl, name: fState.name });
            if (activeTransfer.completedFiles > 0) {
              await new Promise((r) => setTimeout(r, 250));
            }
            triggerBrowserDownload(objUrl, fState.name);
            fState.downloadUrl = objUrl;
          }

          fState.status = 'completed';
          activeTransfer.completedFiles += 1;
          ui.updateTransferPanel(activeTransfer);
        }

        if (!abortController.signal.aborted && streamedNativeCount === 0) {
          activeTransfer.status = 'completed';
          activeTransfer.speedBytesPerSec = 0;
          ui.updateTransferPanel(activeTransfer);
        }
      } catch (err) {
        if (activeTransfer && activeTransfer.status !== 'cancelled') {
          activeTransfer.status = 'failed';
          activeTransfer.errorMessage = err.message || 'Download failed.';
          ui.updateTransferPanel(activeTransfer);
        }
      } finally {
        releaseScreenWakeLock();
      }
    }

    async function declinePendingOffer() {
      if (!pendingOffer) return;
      const offer = pendingOffer;
      pendingOffer = null;
      ui.hideIncomingOffer();
      try {
        await api.post('/api/v1/web/transfers/' + offer.transferId + '/decline', {});
      } catch (_) {}
    }

    async function openWritableInDirectory(rootHandle, relativePath) {
      const parts = relativePath.split('/').filter(Boolean);
      let dir = rootHandle;
      for (let i = 0; i < parts.length - 1; i++) {
        dir = await dir.getDirectoryHandle(parts[i], { create: true });
      }
      const fileHandle = await dir.getFileHandle(parts[parts.length - 1], { create: true });
      return fileHandle.createWritable();
    }

    function triggerBrowserDownload(url, filename) {
      const a = document.createElement('a');
      a.href = url;
      a.download = filename;
      a.style.display = 'none';
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
    }

    function clearDownloadUrls() {
      downloadLinks.forEach((entry) => URL.revokeObjectURL(entry.url));
      downloadLinks.clear();
    }

    async function cancelActiveTransfer() {
      if (!activeTransfer) return;
      const id = activeTransfer.transferId;
      if (abortController) abortController.abort();
      activeTransfer.status = 'cancelled';
      ui.updateTransferPanel(activeTransfer);
      try {
        await api.post('/api/v1/web/transfers/' + id + '/cancel', {});
      } catch (_) {}
    }

    function handleServerTransferUpdate(serverTransfer) {
      if (!activeTransfer || activeTransfer.transferId !== serverTransfer.transferId) {
        return;
      }
      if (approvalWaiter && approvalWaiter.transferId === serverTransfer.transferId) {
        if (serverTransfer.status === 'transferring') {
          approvalWaiter.finish(true);
        } else if (
          serverTransfer.status === 'declined' ||
          serverTransfer.status === 'cancelled' ||
          serverTransfer.status === 'failed'
        ) {
          activeTransfer.status = serverTransfer.status;
          activeTransfer.errorMessage = serverTransfer.errorMessage || ('Transfer ' + serverTransfer.status);
          ui.updateTransferPanel(activeTransfer);
          approvalWaiter.finish(false);
        }
      }
      if (serverTransfer.status === 'cancelled' && activeTransfer.status !== 'cancelled') {
        if (abortController) abortController.abort();
        activeTransfer.status = 'cancelled';
        activeTransfer.errorMessage = serverTransfer.errorMessage || 'Cancelled by host.';
        ui.updateTransferPanel(activeTransfer);
        return;
      }

      if (activeTransfer.direction === 'incoming' && Array.isArray(serverTransfer.files)) {
        let updatedAny = false;
        for (const sf of serverTransfer.files) {
          const local = activeTransfer.files.find((f) => f.fileId === sf.fileId);
          if (local && local.downloadUrl && !local.downloadUrl.startsWith('blob:')) {
            local.bytesTransferred = sf.bytesTransferred || local.bytesTransferred;
            local.status = sf.status || local.status;
            updatedAny = true;
          }
        }
        if (updatedAny) {
          activeTransfer.bytesTransferred = serverTransfer.bytesTransferred || activeTransfer.bytesTransferred;
          activeTransfer.completedFiles = serverTransfer.completedFiles != null
            ? serverTransfer.completedFiles
            : activeTransfer.completedFiles;
          activeTransfer.speedBytesPerSec = serverTransfer.speedBytesPerSec || 0;
          if (serverTransfer.status === 'completed' || serverTransfer.status === 'failed') {
            activeTransfer.status = serverTransfer.status;
            activeTransfer.errorMessage = serverTransfer.errorMessage || activeTransfer.errorMessage;
          }
          ui.updateTransferPanel(activeTransfer);
        }
      }
    }

    return {
      supportsDirectoryPicker,
      chooseSaveDirectory,
      addFileObjects,
      collectDroppedDataTransfer,
      removeSelected,
      clearSelection,
      sendSelectedFiles,
      handleIncomingOffer,
      acceptPendingOffer,
      declinePendingOffer,
      cancelActiveTransfer,
      handleServerTransferUpdate,
      formatBytes,
      formatSpeed,
      formatDuration,
    };
  }

  global.SimpleShareTransfers = {
    createTransferController,
    formatBytes,
    formatSpeed,
    formatDuration,
  };
})(window);
