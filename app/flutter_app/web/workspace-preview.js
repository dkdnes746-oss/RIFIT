(() => {
  'use strict';
  let database;

  function open() {
    return database ??= new Promise((resolve, reject) => {
      const request = indexedDB.open('refit-blue-workspace-preview', 1);
      request.onupgradeneeded = () => {
        request.result.createObjectStore('records');
        request.result.createObjectStore('files');
      };
      request.onsuccess = () => {
        const db = request.result;
        db.onversionchange = () => { db.close(); database = undefined; };
        resolve(db);
      };
      request.onerror = () => reject(request.error);
      request.onblocked = () => reject(new Error('Preview storage is blocked'));
    }).catch(error => {
      database = undefined;
      throw error;
    });
  }

  async function get(store, key) {
    const db = await open();
    return new Promise((resolve, reject) => {
      const transaction = db.transaction(store, 'readonly');
      const request = transaction.objectStore(store).get(key);
      transaction.oncomplete = () => resolve(request.result ?? null);
      transaction.onabort = () => reject(transaction.error);
    });
  }

  async function write(key, record, filePath, bytes) {
    const db = await open();
    return new Promise((resolve, reject) => {
      const transaction = db.transaction(
        filePath == null ? ['records'] : ['records', 'files'], 'readwrite'
      );
      transaction.oncomplete = resolve;
      transaction.onabort = () => reject(transaction.error ?? new Error('Save interrupted'));
      transaction.objectStore('records').put(record, key);
      if (filePath != null) transaction.objectStore('files').put(bytes, filePath);
    });
  }

  window.refitWorkspacePreview = Object.freeze({
    read: key => get('records', key),
    write,
    readFile: key => get('files', key),
  });
})();
