export function formatFileSize(bytes: number): string {
  if (bytes < 1024) return `${bytes} بایت`
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} کیلوبایت`
  return `${(bytes / (1024 * 1024)).toFixed(2)} مگابایت`
}

export function formatPersianDate(iso: string): string {
  try {
    const d = new Date(iso)
    return new Intl.DateTimeFormat('fa-IR', {
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit'
    }).format(d)
  } catch {
    return iso
  }
}

export function categoryMeta(category: string): { label: string; icon: string; severity: 'danger' | 'info' | 'success' | 'warn' | 'secondary' } {
  switch (category) {
    case 'PDF':
      return { label: 'سند PDF', icon: 'pi pi-file-pdf', severity: 'danger' }
    case 'Office':
      return { label: 'فایل آفیس', icon: 'pi pi-file-word', severity: 'info' }
    case 'Image':
      return { label: 'تصویر', icon: 'pi pi-image', severity: 'success' }
    case 'Text':
      return { label: 'فایل متنی', icon: 'pi pi-file-edit', severity: 'warn' }
    case 'CAD':
      return { label: 'نقشه AutoCAD', icon: 'pi pi-compass', severity: 'info' }
    default:
      return { label: 'سند', icon: 'pi pi-file', severity: 'secondary' }
  }
}

export function statusMeta(status: string): { label: string; severity: 'secondary' | 'info' | 'warn' | 'success' | 'danger' } {
  switch (status) {
    case 'Queued':
      return { label: 'در صف انتظار', severity: 'secondary' }
    case 'Converting':
      return { label: 'در حال تبدیل', severity: 'info' }
    case 'Printing':
      return { label: 'در حال چاپ', severity: 'warn' }
    case 'Completed':
      return { label: 'تکمیل شد', severity: 'success' }
    case 'Failed':
      return { label: 'خطا در چاپ', severity: 'danger' }
    case 'Cancelled':
      return { label: 'لغو شده', severity: 'secondary' }
    default:
      return { label: status, severity: 'secondary' }
  }
}

export function duplexLabel(mode: string): string {
  switch (mode) {
    case 'LongEdge':
      return 'دورو (مثل کتاب)'
    case 'ShortEdge':
      return 'دورو (مثل تقویم)'
    default:
      return 'یک‌رو'
  }
}

export function flipLabel(mode?: string): string {
  switch (mode) {
    case 'Horizontal':
      return 'آینه‌ای (افقی)'
    case 'Vertical':
      return 'برعکس (عمودی)'
    case 'Both':
      return 'وارونه کامل (۱۸۰°)'
    default:
      return 'عادی'
  }
}

export function orientationLabel(orientation: string): string {
  switch (orientation) {
    case 'Portrait':
      return 'عمودی'
    case 'Landscape':
      return 'افقی'
    default:
      return 'خودکار'
  }
}
