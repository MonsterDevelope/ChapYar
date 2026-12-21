const SHARE_DB_NAME = 'printserver-share-db'
const SHARE_STORE_NAME = 'shared-files'

function openShareDb(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(SHARE_DB_NAME, 1)
    req.onupgradeneeded = () => {
      const db = req.result
      if (!db.objectStoreNames.contains(SHARE_STORE_NAME)) {
        db.createObjectStore(SHARE_STORE_NAME, { autoIncrement: true })
      }
    }
    req.onsuccess = () => resolve(req.result)
    req.onerror = () => reject(req.error)
  })
}

export async function consumeSharedFiles(): Promise<File[]> {
  try {
    const db = await openShareDb()
    const files = await new Promise<File[]>((resolve, reject) => {
      const tx = db.transaction(SHARE_STORE_NAME, 'readwrite')
      const store = tx.objectStore(SHARE_STORE_NAME)
      const getAllReq = store.getAll()
      getAllReq.onsuccess = () => {
        const result = (getAllReq.result || []).filter((f): f is File => f instanceof File)
        store.clear()
        resolve(result)
      }
      getAllReq.onerror = () => reject(getAllReq.error)
    })
    db.close()
    return files
  } catch {
    return []
  }
}
