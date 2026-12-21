export interface SystemPrinter {
  systemName: string
  driverName: string
  portName: string
  status: string
  isOffline: boolean
  isDefaultOnWindows: boolean
  isRegistered: boolean
  supportsColor: boolean
  supportsDuplex: boolean
  paperSizes: string[]
}

export interface RegisteredPrinter {
  id: number
  systemName: string
  displayName: string
  description?: string | null
  location?: string | null
  isDefault: boolean
  isEnabled: boolean
  supportsColor: boolean
  supportsDuplex: boolean
  defaultPaperSize: string
  liveStatus: string
  isOffline: boolean
  paperSizes: string[]
  createdAt: string
}

export interface UploadInspectResponse {
  fileId: string
  fileName: string
  detectedCategory: 'PDF' | 'Office' | 'Image' | 'Text' | string
  contentType: string
  fileSizeBytes: number
  pageCount: number
  previewAvailable: boolean
  previewUrl: string
  warning?: string | null
}

export interface CreatePrintJobRequest {
  fileId: string
  printerId: number
  copies: number
  pageRange?: string | null
  orientation: 'Auto' | 'Portrait' | 'Landscape'
  paperSize: string
  colorMode: 'Color' | 'Grayscale'
  duplexMode: 'Simplex' | 'LongEdge' | 'ShortEdge'
  scaleMode: 'Fit' | 'Actual'
  flipMode: 'None' | 'Horizontal' | 'Vertical' | 'Both'
  submittedBy?: string | null
}

export interface BatchUploadItemResult {
  fileName: string
  success: boolean
  file?: UploadInspectResponse | null
  error?: string | null
}

export interface CreateBatchPrintJobsRequest {
  fileIds: string[]
  printerId: number
  copies: number
  pageRange?: string | null
  orientation: 'Auto' | 'Portrait' | 'Landscape'
  paperSize: string
  colorMode: 'Color' | 'Grayscale'
  duplexMode: 'Simplex' | 'LongEdge' | 'ShortEdge'
  scaleMode: 'Fit' | 'Actual'
  flipMode: 'None' | 'Horizontal' | 'Vertical' | 'Both'
  submittedBy?: string | null
}

export interface PrintJob {
  id: string
  printerId: number
  printerSystemName: string
  printerDisplayName: string
  originalFileName: string
  detectedCategory: string
  contentType: string
  fileSizeBytes: number
  totalPages?: number | null
  copies: number
  pageRange?: string | null
  orientation: string
  paperSize: string
  colorMode: string
  duplexMode: string
  scaleMode: string
  flipMode: string
  status: 'Queued' | 'Converting' | 'Printing' | 'Completed' | 'Failed' | 'Cancelled' | string
  errorMessage?: string | null
  submittedBy?: string | null
  createdAt: string
  completedAt?: string | null
}

export interface SystemStatus {
  machineName: string
  osDescription: string
  libreOfficeAvailable: boolean
  libreOfficePath?: string | null
  cadConverterAvailable: boolean
  cadConverterName?: string | null
  registeredPrinterCount: number
  systemPrinterCount: number
  activeJobCount: number
  totalJobCount: number
}

async function request<T>(url: string, options?: RequestInit): Promise<T> {
  const res = await fetch(url, {
    headers: options?.body instanceof FormData
      ? options.headers
      : { 'Content-Type': 'application/json', ...(options?.headers || {}) },
    ...options
  })

  if (!res.ok) {
    let msg = `خطای سرور (${res.status})`
    try {
      const data = await res.json()
      if (data?.message) msg = data.message
    } catch {
      // ignore non-JSON error
    }
    throw new Error(msg)
  }

  if (res.status === 204) return undefined as T
  return res.json() as Promise<T>
}

export const api = {
  getSystemStatus: () => request<SystemStatus>('/api/system/status'),

  getSystemPrinters: () => request<SystemPrinter[]>('/api/printers/system'),
  syncPrinters: () => request<{ added: number; message: string }>('/api/printers/sync', { method: 'POST' }),
  getPrinters: (onlyEnabled = false) =>
    request<RegisteredPrinter[]>(`/api/printers?onlyEnabled=${onlyEnabled}`),
  registerPrinter: (payload: {
    systemName: string
    displayName: string
    description?: string
    location?: string
    isDefault: boolean
    isEnabled: boolean
    defaultPaperSize: string
  }) => request<RegisteredPrinter>('/api/printers', { method: 'POST', body: JSON.stringify(payload) }),
  updatePrinter: (
    id: number,
    payload: {
      displayName: string
      description?: string
      location?: string
      isDefault: boolean
      isEnabled: boolean
      defaultPaperSize: string
    }
  ) => request<RegisteredPrinter>(`/api/printers/${id}`, { method: 'PUT', body: JSON.stringify(payload) }),
  deletePrinter: (id: number) => request<void>(`/api/printers/${id}`, { method: 'DELETE' }),
  testPrinter: (id: number) => request<{ message: string }>(`/api/printers/${id}/test`, { method: 'POST' }),

  uploadFile: (file: File) => {
    const form = new FormData()
    form.append('file', file)
    return request<UploadInspectResponse>('/api/files/upload', { method: 'POST', body: form })
  },
  uploadFilesBatch: (files: File[]) => {
    const form = new FormData()
    for (const f of files) {
      form.append('files', f)
    }
    return request<BatchUploadItemResult[]>('/api/files/upload-batch', { method: 'POST', body: form })
  },
  getFileInfo: (fileId: string) => request<UploadInspectResponse>(`/api/files/${encodeURIComponent(fileId)}/info`),

  getJobs: (status?: string) => {
    const qs = status ? `?status=${encodeURIComponent(status)}` : ''
    return request<PrintJob[]>(`/api/jobs${qs}`)
  },
  createJob: (payload: CreatePrintJobRequest) =>
    request<PrintJob>('/api/jobs', { method: 'POST', body: JSON.stringify(payload) }),
  createBatchJobs: (payload: CreateBatchPrintJobsRequest) =>
    request<PrintJob[]>('/api/jobs/batch', { method: 'POST', body: JSON.stringify(payload) }),
  reprintJob: (id: string) => request<PrintJob>(`/api/jobs/${id}/reprint`, { method: 'POST' }),
  cancelJob: (id: string) => request<PrintJob>(`/api/jobs/${id}/cancel`, { method: 'POST' }),
  deleteJob: (id: string) => request<void>(`/api/jobs/${id}`, { method: 'DELETE' })
}
