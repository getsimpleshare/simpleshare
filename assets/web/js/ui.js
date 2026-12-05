(function (global) {
  'use strict';

  function createUiController() {
    const el = (id) => document.getElementById(id);

    const els = {
      hostSummary: el('host-summary'),
      connectionPill: el('connection-pill'),
      disconnectBtn: el('disconnect-btn'),
      sessionBanner: el('session-banner'),
      sessionBannerTitle: el('session-banner-title'),
      sessionBannerText: el('session-banner-text'),
      authPanel: el('auth-panel'),
      authHostInfo: el('auth-host-info'),
      authError: el('auth-error'),
      workspace: el('workspace'),
      homeHostName: el('home-host-name'),
      homeHostPlatform: el('home-host-platform'),
      homeClientName: el('home-client-name'),
      homeSessionExpiry: el('home-session-expiry'),
      sendHostName: el('send-host-name'),
      receiveClientLabel: el('receive-client-label'),
      selectionSummary: el('selection-summary'),
      selectionStats: el('selection-stats'),
      selectedFilesList: el('selected-files-list'),
      incomingOfferBox: el('incoming-offer-box'),
      offerSummaryText: el('offer-summary-text'),
      offerFilesList: el('offer-files-list'),
      transferPanel: el('transfer-panel'),
      transferTitle: el('transfer-title'),
      transferSubtitle: el('transfer-subtitle'),
      transferStatusPill: el('transfer-status-pill'),
      transferPercent: el('transfer-percent'),
      transferBytes: el('transfer-bytes'),
      transferProgressBar: el('transfer-progress-bar'),
      transferSpeed: el('transfer-speed'),
      transferFileCounts: el('transfer-file-counts'),
      transferFilesList: el('transfer-files-list'),
      cancelTransferBtn: el('cancel-transfer-btn'),
      transferDoneBtn: el('transfer-done-btn'),
      folderPickerLabel: el('folder-picker-label'),
      mediaPickerLabel: el('media-picker-label'),
      folderSupportNote: el('folder-support-note'),
      dirPickerStatus: el('dir-picker-status'),
      chooseDirBtn: el('choose-dir-btn'),
    };

    function setConnectionStatus(label, tone) {
      els.connectionPill.textContent = label;
      els.connectionPill.className = 'status-pill status-' + tone;
    }

    function showBanner(title, text) {
      els.workspace.classList.add('hidden');
      els.authPanel.classList.add('hidden');
      els.disconnectBtn.classList.add('hidden');
      els.sessionBannerTitle.textContent = title;
      els.sessionBannerText.textContent = text;
      els.sessionBanner.classList.remove('hidden');
    }

    function hideBanner() {
      els.sessionBanner.classList.add('hidden');
    }

    function showAuthGate(hostInfo, errorMessage) {
      els.workspace.classList.add('hidden');
      els.disconnectBtn.classList.add('hidden');
      els.authPanel.classList.remove('hidden');
      if (hostInfo) {
        els.authHostInfo.textContent =
          'Enter the 6-digit pairing code shown on ' + hostInfo.deviceName + '.';
        els.hostSummary.textContent = hostInfo.deviceName + ' (' + hostInfo.platform + ')';
      }
      if (errorMessage) {
        els.authError.textContent = errorMessage;
        els.authError.classList.remove('hidden');
      } else {
        els.authError.classList.add('hidden');
      }
    }

    function showWorkspace(creds) {
      els.authPanel.classList.add('hidden');
      els.sessionBanner.classList.add('hidden');
      els.workspace.classList.remove('hidden');
      els.disconnectBtn.classList.remove('hidden');

      const host = creds.host || { deviceName: 'Host', platform: 'local' };
      els.hostSummary.textContent = 'Connected to ' + host.deviceName;
      els.homeHostName.textContent = host.deviceName;
      els.homeHostPlatform.textContent = host.platform.toUpperCase() + ' • Local Network';
      els.homeClientName.textContent = creds.clientName;
      els.sendHostName.textContent = host.deviceName;
      els.receiveClientLabel.textContent = creds.clientName;
      if (creds.expiresAt) {
        els.homeSessionExpiry.textContent = new Date(creds.expiresAt).toLocaleTimeString([], {
          hour: '2-digit',
          minute: '2-digit',
        });
      }
    }

    function switchView(viewName) {
      document.querySelectorAll('.nav-tab').forEach((btn) => {
        btn.classList.toggle('active', btn.dataset.view === viewName);
      });
      document.querySelectorAll('.view-section').forEach((sec) => {
        sec.classList.toggle('hidden', sec.id !== 'view-' + viewName);
      });
    }

    function configureBrowserCapabilities(supportsFolderInput, supportsDirPicker, env) {
      const isAppleMobile = Boolean(env && env.isAppleMobile);
      const isTouchDevice = Boolean(env && env.isTouchDevice);

      if (els.mediaPickerLabel) {
        els.mediaPickerLabel.classList.toggle('hidden', !isTouchDevice);
      }

      if (supportsFolderInput) {
        els.folderPickerLabel.classList.remove('hidden');
        els.folderSupportNote.textContent = 'Supports single files, multiple files, and nested folders.';
      } else if (isAppleMobile) {
        els.folderSupportNote.textContent =
          'Use Select Files for Documents/iCloud Drive or Photos & Videos for your Photo Library. Keep Safari open during large uploads.';
      } else {
        els.folderSupportNote.textContent = 'Folder upload is unavailable in this browser; select multiple files instead.';
      }

      if (supportsDirPicker) {
        els.chooseDirBtn.classList.remove('hidden');
        els.dirPickerStatus.textContent =
          'Optional: choose a destination folder for direct folder saving, or use standard downloads.';
      } else if (isAppleMobile) {
        els.dirPickerStatus.textContent =
          'Files save to your Safari Downloads folder (Files app). If Safari pauses extra files in a batch, tap Save on any remaining file row.';
      } else {
        els.dirPickerStatus.textContent =
          'Files will save individually through your browser’s standard downloads.';
      }
    }

    let onRemoveCallback = null;
    function setOnRemoveFile(cb) {
      onRemoveCallback = cb;
    }

    function renderSelection(items) {
      if (!items || items.length === 0) {
        els.selectionSummary.classList.add('hidden');
        els.selectedFilesList.innerHTML = '';
        return;
      }
      els.selectionSummary.classList.remove('hidden');
      const totalBytes = items.reduce((s, i) => s + i.file.size, 0);
      els.selectionStats.textContent =
        items.length + ' file(s) • ' + global.SimpleShareTransfers.formatBytes(totalBytes);

      els.selectedFilesList.innerHTML = '';
      for (const item of items) {
        const li = document.createElement('li');
        li.className = 'file-row';

        const main = document.createElement('div');
        main.className = 'file-main';
        const nameEl = document.createElement('div');
        nameEl.className = 'file-name';
        nameEl.textContent = item.relativePath;
        const metaEl = document.createElement('div');
        metaEl.className = 'file-meta';
        metaEl.textContent = global.SimpleShareTransfers.formatBytes(item.file.size);
        main.appendChild(nameEl);
        main.appendChild(metaEl);

        const removeBtn = document.createElement('button');
        removeBtn.type = 'button';
        removeBtn.className = 'btn btn-outline btn-sm';
        removeBtn.textContent = 'Remove';
        removeBtn.addEventListener('click', () => {
          onRemoveCallback && onRemoveCallback(item.fileId);
        });

        li.appendChild(main);
        li.appendChild(removeBtn);
        els.selectedFilesList.appendChild(li);
      }
    }

    function showIncomingOffer(offer) {
      switchView('receive');
      els.incomingOfferBox.classList.remove('hidden');
      els.offerSummaryText.textContent =
        offer.senderDeviceName + ' wants to send ' + offer.totalFiles + ' file(s) (' +
        global.SimpleShareTransfers.formatBytes(offer.totalBytes) + ').';

      els.offerFilesList.innerHTML = '';
      for (const file of offer.files) {
        const li = document.createElement('li');
        li.className = 'file-row';
        const main = document.createElement('div');
        main.className = 'file-main';
        const nameEl = document.createElement('div');
        nameEl.className = 'file-name';
        nameEl.textContent = file.relativePath;
        const metaEl = document.createElement('div');
        metaEl.className = 'file-meta';
        metaEl.textContent = global.SimpleShareTransfers.formatBytes(file.size);
        main.appendChild(nameEl);
        main.appendChild(metaEl);
        li.appendChild(main);
        els.offerFilesList.appendChild(li);
      }
    }

    function hideIncomingOffer() {
      els.incomingOfferBox.classList.add('hidden');
      els.offerFilesList.innerHTML = '';
    }

    let transferDomId = null;
    const transferRows = new Map();

    function showTransferPanel(state) {
      els.transferPanel.classList.remove('hidden');
      updateTransferPanel(state);
    }

    function updateTransferPanel(state) {
      const terminal = ['completed', 'declined', 'cancelled', 'failed'].includes(state.status);
      const pct = state.totalBytes > 0
        ? Math.min(100, Math.round((state.bytesTransferred / state.totalBytes) * 100))
        : (state.status === 'completed' ? 100 : 0);

      els.transferTitle.textContent = state.status === 'completed'
        ? (state.direction === 'outgoing' ? 'Files Sent' : 'Files Received')
        : state.status === 'awaitingApproval'
          ? 'Waiting for Approval...'
          : state.status === 'failed'
            ? 'Transfer Failed'
            : state.status === 'declined'
              ? 'Transfer Declined'
              : state.status === 'cancelled'
                ? 'Transfer Cancelled'
                : (state.direction === 'outgoing' ? 'Sending Files...' : 'Receiving Files...');

      els.transferSubtitle.textContent = state.errorMessage || '';
      els.transferStatusPill.textContent = state.status;
      els.transferStatusPill.className = 'status-pill ' + (
        state.status === 'completed' ? 'status-active'
          : state.status === 'failed' || state.status === 'declined' ? 'status-error'
            : state.status === 'awaitingApproval' ? 'status-warning'
              : 'status-neutral'
      );

      els.transferPercent.textContent = pct + '%';
      els.transferBytes.textContent =
        global.SimpleShareTransfers.formatBytes(state.bytesTransferred) + ' / ' +
        global.SimpleShareTransfers.formatBytes(state.totalBytes);
      els.transferProgressBar.style.width = pct + '%';
      const curSpeed = global.SimpleShareTransfers.formatSpeed(state.speedBytesPerSec || 0);
      const avgSpeed = global.SimpleShareTransfers.formatSpeed(state.averageSpeedBytesPerSec || 0);
      const etaText = state.etaSeconds != null
        ? global.SimpleShareTransfers.formatDuration(state.etaSeconds)
        : 'Calculating...';
      els.transferSpeed.textContent = terminal
        ? ('Avg ' + avgSpeed + ' • Peak ' + global.SimpleShareTransfers.formatSpeed(state.peakSpeedBytesPerSec || 0))
        : (curSpeed + ' • ETA ' + etaText);
      els.transferFileCounts.textContent = state.completedFiles + ' / ' + state.totalFiles + ' files';

      if (transferDomId !== state.transferId) {
        transferDomId = state.transferId;
        transferRows.clear();
        els.transferFilesList.innerHTML = '';

        const maxVisible = 200;
        const visibleFiles = state.files.slice(0, maxVisible);
        for (const f of visibleFiles) {
          const li = document.createElement('li');
          li.className = 'file-row';
          const main = document.createElement('div');
          main.className = 'file-main';
          const nameEl = document.createElement('div');
          nameEl.className = 'file-name';
          nameEl.textContent = f.relativePath;
          const metaEl = document.createElement('div');
          metaEl.className = 'file-meta';
          main.appendChild(nameEl);
          main.appendChild(metaEl);
          li.appendChild(main);
          els.transferFilesList.appendChild(li);
          transferRows.set(f.fileId, { li, metaEl, linkEl: null });
        }
        if (state.files.length > maxVisible) {
          const noteLi = document.createElement('li');
          noteLi.className = 'file-row';
          noteLi.textContent = '+ ' + (state.files.length - maxVisible) + ' additional file(s)';
          els.transferFilesList.appendChild(noteLi);
        }
      }

      for (const f of state.files) {
        const row = transferRows.get(f.fileId);
        if (!row) continue;
        const nextMeta =
          global.SimpleShareTransfers.formatBytes(f.bytesTransferred) + ' / ' +
          global.SimpleShareTransfers.formatBytes(f.totalBytes) + ' • ' + f.status;
        if (row.metaEl.textContent !== nextMeta) {
          row.metaEl.textContent = nextMeta;
        }
        if (f.downloadUrl && !row.linkEl) {
          const dl = document.createElement('a');
          dl.className = 'btn btn-outline btn-sm';
          dl.href = f.downloadUrl;
          dl.download = f.name;
          dl.textContent = 'Save';
          row.li.appendChild(dl);
          row.linkEl = dl;
        }
      }

      els.cancelTransferBtn.classList.toggle('hidden', terminal);
      els.transferDoneBtn.classList.toggle('hidden', !terminal);
    }

    function hideTransferPanel() {
      els.transferPanel.classList.add('hidden');
    }

    return {
      setConnectionStatus,
      showBanner,
      hideBanner,
      showAuthGate,
      showWorkspace,
      switchView,
      configureBrowserCapabilities,
      setOnRemoveFile,
      renderSelection,
      showIncomingOffer,
      hideIncomingOffer,
      showTransferPanel,
      updateTransferPanel,
      hideTransferPanel,
      setSaveDirLabel: (name) => {
        els.dirPickerStatus.textContent = 'Saving folder downloads directly to: ' + name;
      },
    };
  }

  global.SimpleShareUi = { createUiController };
})(window);
