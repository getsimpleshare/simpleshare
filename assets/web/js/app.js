(function (global) {
  'use strict';

  async function bootstrap() {
    const ui = global.SimpleShareUi.createUiController();
    let sessionCtrl = null;
    const api = global.SimpleShareApi.createApiClient(() =>
      sessionCtrl ? sessionCtrl.getCredentials() : null
    );
    sessionCtrl = global.SimpleShareSession.createSessionController(api);
    const transferCtrl = global.SimpleShareTransfers.createTransferController(api, ui);

    const folderInput = document.getElementById('folder-picker-input');
    const isAppleMobile = /iPhone|iPad|iPod/i.test(navigator.userAgent) ||
      (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    const isTouchDevice = isAppleMobile || (window.matchMedia && window.matchMedia('(pointer: coarse)').matches);
    const supportsFolderInput = !isAppleMobile && ('webkitdirectory' in folderInput);
    ui.configureBrowserCapabilities(
      supportsFolderInput,
      transferCtrl.supportsDirectoryPicker(),
      { isAppleMobile, isTouchDevice }
    );
    ui.setOnRemoveFile((id) => transferCtrl.removeSelected(id));

    const eventSocket = global.SimpleShareEvents.createEventSocket(
      () => sessionCtrl.getCredentials(),
      {
        onConnectionState: (connected) => {
          if (sessionCtrl.getCredentials()) {
            ui.setConnectionStatus(
              connected ? 'Connected' : 'Reconnecting...',
              connected ? 'active' : 'warning'
            );
          }
        },
        onSessionEnded: (reason) => {
          sessionCtrl.clearStored();
          ui.setConnectionStatus('Disconnected', 'error');
          ui.showBanner('Browser Session Ended', reason);
        },
        onMessage: (msg) => {
          if (msg.type === 'transfer_offer' && msg.transfer) {
            transferCtrl.handleIncomingOffer(msg.transfer);
          } else if (msg.type === 'transfer_update' && msg.transfer) {
            transferCtrl.handleServerTransferUpdate(msg.transfer);
          }
        },
      }
    );

    async function initConnection() {
      ui.hideBanner();
      let sessionMeta = null;
      try {
        sessionMeta = await api.get('/api/v1/web/session');
      } catch (err) {
        ui.setConnectionStatus('Offline', 'error');
        ui.showBanner('Host Unreachable', 'Could not reach the SimpleShare host device.');
        return;
      }

      if (!sessionMeta.active) {
        ui.setConnectionStatus('Inactive', 'error');
        ui.showBanner(
          'Browser Sharing Inactive',
          'Start Browser Sharing on the SimpleShare app and refresh this page.'
        );
        return;
      }

      try {
        const creds = await sessionCtrl.tryAutoConnect();
        if (creds) {
          ui.showWorkspace(creds);
          ui.setConnectionStatus('Connected', 'active');
          eventSocket.connect();
        } else {
          ui.setConnectionStatus('Approval Needed', 'warning');
          ui.showAuthGate(sessionMeta.host, null);
        }
      } catch (err) {
        ui.setConnectionStatus('Auth Failed', 'error');
        ui.showAuthGate(sessionMeta.host, err.message);
      }
    }

    // Bind navigation & UI events
    document.querySelectorAll('.nav-tab').forEach((btn) => {
      btn.addEventListener('click', () => ui.switchView(btn.dataset.view));
    });
    document.getElementById('home-go-send').addEventListener('click', () => ui.switchView('send'));
    document.getElementById('home-go-receive').addEventListener('click', () => ui.switchView('receive'));

    document.getElementById('code-form').addEventListener('submit', async (e) => {
      e.preventDefault();
      const input = document.getElementById('access-code-input');
      try {
        const creds = await sessionCtrl.connectWithCode(input.value);
        input.value = '';
        ui.showWorkspace(creds);
        ui.setConnectionStatus('Connected', 'active');
        eventSocket.connect();
      } catch (err) {
        ui.showAuthGate(null, err.message);
      }
    });

    document.getElementById('disconnect-btn').addEventListener('click', async () => {
      eventSocket.close();
      await sessionCtrl.disconnect();
      ui.setConnectionStatus('Disconnected', 'neutral');
      ui.showBanner('Disconnected', 'You disconnected from the host.');
    });

    document.getElementById('reconnect-btn').addEventListener('click', initConnection);

    document.getElementById('file-picker-input').addEventListener('change', (e) => {
      if (e.target.files && e.target.files.length > 0) {
        transferCtrl.addFileObjects(e.target.files);
        e.target.value = '';
      }
    });

    const mediaInput = document.getElementById('media-picker-input');
    if (mediaInput) {
      mediaInput.addEventListener('change', (e) => {
        if (e.target.files && e.target.files.length > 0) {
          transferCtrl.addFileObjects(e.target.files);
          e.target.value = '';
        }
      });
    }

    folderInput.addEventListener('change', (e) => {
      if (e.target.files && e.target.files.length > 0) {
        transferCtrl.addFileObjects(e.target.files);
        e.target.value = '';
      }
    });

    const dropZone = document.getElementById('drop-zone');
    dropZone.addEventListener('dragover', (e) => {
      e.preventDefault();
      dropZone.classList.add('drag-over');
    });
    dropZone.addEventListener('dragleave', () => dropZone.classList.remove('drag-over'));
    dropZone.addEventListener('drop', async (e) => {
      e.preventDefault();
      dropZone.classList.remove('drag-over');
      if (e.dataTransfer) {
        await transferCtrl.collectDroppedDataTransfer(e.dataTransfer);
      }
    });

    document.getElementById('clear-selection-btn').addEventListener('click', () =>
      transferCtrl.clearSelection()
    );
    document.getElementById('start-send-btn').addEventListener('click', () =>
      transferCtrl.sendSelectedFiles()
    );
    document.getElementById('accept-offer-btn').addEventListener('click', () =>
      transferCtrl.acceptPendingOffer()
    );
    document.getElementById('decline-offer-btn').addEventListener('click', () =>
      transferCtrl.declinePendingOffer()
    );
    document.getElementById('cancel-transfer-btn').addEventListener('click', () =>
      transferCtrl.cancelActiveTransfer()
    );
    document.getElementById('transfer-done-btn').addEventListener('click', () =>
      ui.hideTransferPanel()
    );
    document.getElementById('choose-dir-btn').addEventListener('click', async () => {
      const name = await transferCtrl.chooseSaveDirectory();
      if (name) ui.setSaveDirLabel(name);
    });

    await initConnection();
  }

  document.addEventListener('DOMContentLoaded', bootstrap);
})(window);
