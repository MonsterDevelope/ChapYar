<script setup lang="ts">
import { ref, computed, watch, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useToast } from 'primevue/usetoast'
import Button from 'primevue/button'
import Select from 'primevue/select'
import InputNumber from 'primevue/inputnumber'
import InputText from 'primevue/inputtext'
import SelectButton from 'primevue/selectbutton'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import ProgressBar from 'primevue/progressbar'
import Dialog from 'primevue/dialog'
import { api, type RegisteredPrinter, type UploadInspectResponse } from '../services/api'
import { consumeSharedFiles } from '../services/shareStore'
import { categoryMeta, formatFileSize } from '../utils/formatters'

const route = useRoute()
const router = useRouter()
const toast = useToast()

const printers = ref<RegisteredPrinter[]>([])
const loadingPrinters = ref(true)
const selectedPrinterId = ref<number | null>(null)

const isDragging = ref(false)
const uploading = ref(false)
const uploadedFiles = ref<UploadInspectResponse[]>([])
const activePreviewId = ref<string | null>(null)
const showPreview = ref(true)
const iosShortcutDialog = ref(false)
const fileInputRef = ref<HTMLInputElement | null>(null)

const quickShareEndpoint = computed(() => `${window.location.origin}/api/files/quick-share`)

async function copyShareUrl() {
  try {
    await navigator.clipboard.writeText(quickShareEndpoint.value)
    toast.add({ severity: 'success', summary: 'کپی شد', detail: 'آدرس سرور برای شورتکات آیفون کپی شد.', life: 2500 })
  } catch {
    toast.add({ severity: 'info', summary: 'آدرس سرور', detail: quickShareEndpoint.value, life: 4000 })
  }
}

const SETTINGS_STORAGE_KEY = 'chapyar_print_settings'

// Collapsible settings drawer (collapsed by default)
const settingsOpen = ref(false)

// Print settings (persisted in localStorage)
const copies = ref(1)
const pageMode = ref<'all' | 'custom'>('all')
const customPageRange = ref('')
const orientation = ref<'Auto' | 'Portrait' | 'Landscape'>('Auto')
const paperSize = ref('A4')
const colorMode = ref<'Color' | 'Grayscale'>('Color')
const duplexMode = ref<'Simplex' | 'LongEdge' | 'ShortEdge'>('Simplex')
const scaleMode = ref<'Fit' | 'Actual'>('Fit')
const flipMode = ref<'None' | 'Horizontal' | 'Vertical' | 'Both'>('None')
const submitting = ref(false)

function loadSavedSettings() {
  try {
    const raw = localStorage.getItem(SETTINGS_STORAGE_KEY)
    if (!raw) return
    const saved = JSON.parse(raw)
    if (typeof saved.copies === 'number' && saved.copies >= 1) copies.value = saved.copies
    if (['Auto', 'Portrait', 'Landscape'].includes(saved.orientation)) orientation.value = saved.orientation
    if (typeof saved.paperSize === 'string' && saved.paperSize) paperSize.value = saved.paperSize
    if (['Color', 'Grayscale'].includes(saved.colorMode)) colorMode.value = saved.colorMode
    if (['Simplex', 'LongEdge', 'ShortEdge'].includes(saved.duplexMode)) duplexMode.value = saved.duplexMode
    if (['Fit', 'Actual'].includes(saved.scaleMode)) scaleMode.value = saved.scaleMode
    if (['None', 'Horizontal', 'Vertical', 'Both'].includes(saved.flipMode)) flipMode.value = saved.flipMode
    if (typeof saved.printerId === 'number') selectedPrinterId.value = saved.printerId
  } catch {
    // Ignore corrupted storage
  }
}

watch(
  [selectedPrinterId, copies, orientation, paperSize, colorMode, duplexMode, scaleMode, flipMode],
  () => {
    try {
      localStorage.setItem(
        SETTINGS_STORAGE_KEY,
        JSON.stringify({
          printerId: selectedPrinterId.value,
          copies: copies.value,
          orientation: orientation.value,
          paperSize: paperSize.value,
          colorMode: colorMode.value,
          duplexMode: duplexMode.value,
          scaleMode: scaleMode.value,
          flipMode: flipMode.value
        })
      )
    } catch {
      // Ignore storage quota errors
    }
  }
)

const pageModeOptions = [
  { label: 'همه صفحات', value: 'all', icon: 'pi pi-book' },
  { label: 'محدوده دلخواه', value: 'custom', icon: 'pi pi-sliders-v' }
]

const orientationOptions = [
  { label: 'خودکار', value: 'Auto', icon: 'pi pi-sparkles' },
  { label: 'عمودی', value: 'Portrait', icon: 'pi pi-mobile' },
  { label: 'افقی', value: 'Landscape', icon: 'pi pi-desktop' }
]

const colorOptions = [
  { label: 'رنگی', value: 'Color', icon: 'pi pi-palette' },
  { label: 'سیاه‌وسفید', value: 'Grayscale', icon: 'pi pi-circle-fill' }
]

const duplexOptions = [
  { label: 'یک‌رو', value: 'Simplex', icon: 'pi pi-file' },
  { label: 'دورو (مثل کتاب)', value: 'LongEdge', icon: 'pi pi-book' },
  { label: 'دورو (مثل تقویم)', value: 'ShortEdge', icon: 'pi pi-calendar' }
]

const scaleOptions = [
  { label: 'متناسب با صفحه', value: 'Fit', icon: 'pi pi-arrows-alt' },
  { label: 'اندازه واقعی', value: 'Actual', icon: 'pi pi-expand' }
]

const flipOptions = [
  { label: 'عادی', value: 'None', icon: 'pi pi-check-circle' },
  { label: 'آینه‌ای', value: 'Horizontal', icon: 'pi pi-arrows-h' },
  { label: 'برعکس', value: 'Vertical', icon: 'pi pi-arrows-v' },
  { label: '۱۸۰°', value: 'Both', icon: 'pi pi-refresh' }
]

const selectedPrinter = computed(() =>
  printers.value.find((p) => p.id === selectedPrinterId.value) || null
)

const availablePaperSizes = computed(() => {
  const sizes = selectedPrinter.value?.paperSizes || ['A4', 'A5', 'A3', 'Letter']
  return sizes.map((s) => ({ label: s, value: s }))
})

const activePreviewFile = computed(() =>
  uploadedFiles.value.find((f) => f.fileId === activePreviewId.value) || uploadedFiles.value[0] || null
)

const totalPagesAllFiles = computed(() =>
  uploadedFiles.value.reduce((sum, f) => sum + (f.pageCount || 0), 0)
)

const submitButtonLabel = computed(() => {
  const count = uploadedFiles.value.length
  if (count <= 1) return 'ارسال به پرینتر'
  return `ارسال ${count} فایل به پرینتر`
})

watch(selectedPrinter, (printer) => {
  if (!printer) return
  paperSize.value = printer.defaultPaperSize || 'A4'
  if (!printer.supportsColor) colorMode.value = 'Grayscale'
  if (!printer.supportsDuplex) duplexMode.value = 'Simplex'
})

async function loadPrinters() {
  loadingPrinters.value = true
  try {
    printers.value = await api.getPrinters(true)
    const savedStillExists = printers.value.some((p) => p.id === selectedPrinterId.value)
    if (!savedStillExists) {
      const def = printers.value.find((p) => p.isDefault) || printers.value[0]
      if (def) selectedPrinterId.value = def.id
    }
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 4000 })
  } finally {
    loadingPrinters.value = false
  }
}

function triggerFilePicker() {
  fileInputRef.value?.click()
}

function onFileChange(e: Event) {
  const input = e.target as HTMLInputElement
  const files = input.files ? Array.from(input.files) : []
  if (files.length > 0) handleUploadFiles(files)
  input.value = ''
}

function onDrop(e: DragEvent) {
  isDragging.value = false
  const files = e.dataTransfer?.files ? Array.from(e.dataTransfer.files) : []
  if (files.length > 0) handleUploadFiles(files)
}

async function handleUploadFiles(files: File[], fromShare = false) {
  if (files.length === 0) return
  uploading.value = true
  try {
    const results = await api.uploadFilesBatch(files)
    let addedCount = 0
    for (const item of results) {
      if (item.success && item.file) {
        uploadedFiles.value.push(item.file)
        if (!activePreviewId.value) {
          activePreviewId.value = item.file.fileId
        }
        addedCount++
      } else {
        toast.add({
          severity: 'error',
          summary: `خطا در فایل ${item.fileName}`,
          detail: item.error || 'فایل قابل پردازش نیست.',
          life: 6000
        })
      }
    }

    if (addedCount > 0) {
      toast.add({
        severity: 'success',
        summary: fromShare ? 'فایل‌های اشتراک‌گذاری‌شده دریافت شد' : 'فایل‌ها آماده چاپ هستند',
        detail: `${addedCount} فایل با موفقیت شناسایی و آماده چاپ شد.`,
        life: 3500
      })
    }
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا در آپلود فایل‌ها', detail: err.message, life: 6000 })
  } finally {
    uploading.value = false
  }
}

function removeFile(fileId: string) {
  uploadedFiles.value = uploadedFiles.value.filter((f) => f.fileId !== fileId)
  if (activePreviewId.value === fileId) {
    activePreviewId.value = uploadedFiles.value[0]?.fileId || null
  }
}

function clearAllFiles() {
  uploadedFiles.value = []
  activePreviewId.value = null
}

async function checkIncomingSharedFiles() {
  // 1. Files passed via iPhone Shortcut (?fileIds=id1,id2)
  const fileIdsParam =
    route.query.fileIds?.toString() ||
    new URLSearchParams(window.location.search).get('fileIds') ||
    ''
  if (fileIdsParam) {
    const ids = fileIdsParam.split(',').map((s) => s.trim()).filter(Boolean)
    let loaded = 0
    for (const id of ids) {
      try {
        const info = await api.getFileInfo(id)
        if (!uploadedFiles.value.some((f) => f.fileId === info.fileId)) {
          uploadedFiles.value.push(info)
          if (!activePreviewId.value) activePreviewId.value = info.fileId
          loaded++
        }
      } catch {
        // Ignore expired ids
      }
    }
    if (loaded > 0) {
      toast.add({
        severity: 'success',
        summary: 'دریافت از شورتکات آیفون',
        detail: `${loaded} فایل آماده چاپ شد.`,
        life: 3500
      })
    }
    window.history.replaceState({}, '', '/')
    return
  }

  // 2. Files passed via Android Web Share Target (IndexedDB)
  const shared = await consumeSharedFiles()
  if (shared.length > 0) {
    await handleUploadFiles(shared, true)
  }
  if (route.query.shared) {
    window.history.replaceState({}, '', '/')
  }
}

watch(
  () => route.query.fileIds,
  (val) => {
    if (val) checkIncomingSharedFiles()
  }
)

async function submitPrint() {
  if (uploadedFiles.value.length === 0 || !selectedPrinterId.value) return

  if (pageMode.value === 'custom' && !customPageRange.value.trim()) {
    toast.add({
      severity: 'warn',
      summary: 'محدوده صفحات',
      detail: 'لطفاً شماره صفحات را وارد کنید (مثلاً 1-3, 5)',
      life: 3500
    })
    return
  }

  submitting.value = true
  try {
    const jobs = await api.createBatchJobs({
      fileIds: uploadedFiles.value.map((f) => f.fileId),
      printerId: selectedPrinterId.value,
      copies: copies.value,
      pageRange: pageMode.value === 'custom' ? customPageRange.value.trim() : null,
      orientation: orientation.value,
      paperSize: paperSize.value,
      colorMode: colorMode.value,
      duplexMode: duplexMode.value,
      scaleMode: scaleMode.value,
      flipMode: flipMode.value
    })

    toast.add({
      severity: 'success',
      summary: 'به صف چاپ ارسال شد',
      detail: `${jobs.length} فایل برای چاپ به پرینتر ارسال شد.`,
      life: 4000
    })
    router.push('/queue')
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا در ارسال چاپ', detail: err.message, life: 5000 })
  } finally {
    submitting.value = false
  }
}

onMounted(async () => {
  loadSavedSettings()
  await loadPrinters()
  await checkIncomingSharedFiles()
})
</script>

<template>
  <div class="print-page">
    <div class="page-header header-with-action">
      <div>
        <h1>ارسال سند برای چاپ</h1>
        <p class="subtitle">امکان انتخاب همزمان چند فایل (PDF، آفیس، AutoCAD، تصویر و متن) و دریافت مستقیم از اشتراک‌گذاری.</p>
      </div>
      <Button
        label="شورتکات آیفون"
        icon="pi pi-apple"
        size="small"
        severity="secondary"
        outlined
        @click="iosShortcutDialog = true"
      />
    </div>

    <Message v-if="!loadingPrinters && printers.length === 0" severity="warn" :closable="false" class="mb-4">
      <div class="no-printer-msg">
        <span>هیچ پرینتر فعالی یافت نشد. از بخش مدیریت پرینترها وضعیت پرینترها را بررسی کنید.</span>
        <Button label="مدیریت پرینترها" icon="pi pi-server" size="small" @click="router.push('/printers')" />
      </div>
    </Message>

    <div class="print-grid">
      <!-- Upload & Preview Column -->
      <div class="app-card upload-column">
        <div class="section-header-row">
          <div class="section-title">
            <i class="pi pi-cloud-upload"></i>
            <span>۱. انتخاب فایل‌ها و پیش‌نمایش</span>
          </div>
          <div v-if="uploadedFiles.length > 0" class="file-toolbar">
            <Button label="افزودن فایل" icon="pi pi-plus" size="small" outlined @click="triggerFilePicker" :disabled="uploading" />
            <Button label="پاک کردن همه" icon="pi pi-trash" size="small" severity="danger" text @click="clearAllFiles" :disabled="uploading" />
          </div>
        </div>

        <input
          ref="fileInputRef"
          type="file"
          multiple
          class="hidden-input"
          accept=".pdf,.doc,.docx,.xls,.xlsx,.ppt,.pptx,.odt,.ods,.odp,.rtf,.jpg,.jpeg,.png,.bmp,.webp,.gif,.tif,.tiff,.heic,.heif,.txt,.csv,.log,.md,.dwg,.dxf"
          @change="onFileChange"
        />

        <!-- Dropzone -->
        <div
          v-if="uploadedFiles.length === 0 && !uploading"
          class="dropzone"
          :class="{ dragging: isDragging }"
          @click="triggerFilePicker"
          @dragover.prevent="isDragging = true"
          @dragleave.prevent="isDragging = false"
          @drop.prevent="onDrop"
        >
          <div class="dropzone-icon">
            <i class="pi pi-file-arrow-up"></i>
          </div>
          <div class="dropzone-title">یک یا چند فایل را اینجا بکشید یا کلیک کنید</div>
          <div class="dropzone-formats">
            <Tag value="PDF" severity="danger" />
            <Tag value="Word / Excel / PowerPoint" severity="info" />
            <Tag value="AutoCAD (DWG / DXF)" severity="contrast" />
            <Tag value="JPG / PNG / WebP" severity="success" />
            <Tag value="TXT" severity="warn" />
          </div>
        </div>

        <!-- Uploading Progress -->
        <div v-if="uploading" class="uploading-box">
          <i class="pi pi-spin pi-spinner" style="font-size: 2rem; color: var(--brand-primary)"></i>
          <div class="uploading-text">در حال شناسایی نوع فایل‌ها و آماده‌سازی پیش‌نمایش...</div>
          <ProgressBar mode="indeterminate" style="height: 6px; width: 100%; max-width: 320px" />
        </div>

        <!-- Uploaded Files List + Active Preview -->
        <div
          v-if="uploadedFiles.length > 0"
          class="files-ready"
          @dragover.prevent="isDragging = true"
          @dragleave.prevent="isDragging = false"
          @drop.prevent="onDrop"
        >
          <div class="batch-summary">
            <span><i class="pi pi-copy"></i> <strong>{{ uploadedFiles.length }}</strong> فایل آماده چاپ</span>
            <span><i class="pi pi-book"></i> مجموع <strong>{{ totalPagesAllFiles }}</strong> صفحه</span>
          </div>

          <TransitionGroup name="list-slide" tag="div" class="files-list">
            <div
              v-for="f in uploadedFiles"
              :key="f.fileId"
              class="file-item"
              :class="{ active: activePreviewFile?.fileId === f.fileId }"
              @click="activePreviewId = f.fileId"
            >
              <div class="file-meta">
                <Tag
                  :value="categoryMeta(f.detectedCategory).label"
                  :icon="categoryMeta(f.detectedCategory).icon"
                  :severity="categoryMeta(f.detectedCategory).severity"
                />
                <span class="file-name ltr-text" :title="f.fileName">{{ f.fileName }}</span>
              </div>
              <div class="file-stats">
                <span>{{ f.pageCount }} صفحه</span>
                <span>{{ formatFileSize(f.fileSizeBytes) }}</span>
                <Button
                  icon="pi pi-times"
                  severity="danger"
                  text
                  rounded
                  size="small"
                  aria-label="حذف فایل"
                  @click.stop="removeFile(f.fileId)"
                />
              </div>
            </div>
          </TransitionGroup>

          <div v-if="activePreviewFile?.previewAvailable" class="preview-wrapper">
            <div class="preview-toggle-row">
              <Button
                :label="showPreview ? 'مخفی کردن پیش‌نمایش' : 'نمایش پیش‌نمایش'"
                :icon="showPreview ? 'pi pi-eye-slash' : 'pi pi-eye'"
                size="small"
                severity="secondary"
                text
                @click="showPreview = !showPreview"
              />
              <a :href="activePreviewFile.previewUrl" target="_blank" rel="noopener">
                <Button label="تمام‌صفحه" icon="pi pi-external-link" size="small" text />
              </a>
            </div>
            <iframe
              v-if="showPreview"
              :key="activePreviewFile.fileId"
              :src="`${activePreviewFile.previewUrl}#toolbar=0&navpanes=0`"
              class="pdf-frame"
              title="پیش‌نمایش فایل"
            ></iframe>
          </div>
        </div>
      </div>

      <!-- Settings Column (Collapsible Drawer + Always-Visible Print Action) -->
      <div class="settings-wrapper">
        <div class="app-card settings-column">
          <button
            type="button"
            class="settings-accordion-trigger"
            :aria-expanded="settingsOpen"
            @click="settingsOpen = !settingsOpen"
          >
            <div class="trigger-right">
              <div class="section-title m-0">
                <i class="pi pi-sliders-h"></i>
                <span>۲. تنظیمات چاپ</span>
              </div>
              <div class="settings-quick-summary">
                <span>{{ selectedPrinter?.displayName || 'بدون پرینتر' }}</span>
                <span>{{ copies }} نسخه</span>
                <span>{{ paperSize }}</span>
                <span>{{ colorMode === 'Grayscale' ? 'سیاه‌وسفید' : 'رنگی' }}</span>
                <span>{{ duplexMode === 'Simplex' ? 'یک‌رو' : duplexMode === 'LongEdge' ? 'دورو کتابی' : 'دورو تقویمی' }}</span>
              </div>
            </div>
            <div class="trigger-chevron" :class="{ open: settingsOpen }">
              <i class="pi pi-chevron-down"></i>
            </div>
          </button>

          <Transition name="drawer-slide">
            <div v-show="settingsOpen" class="settings-drawer-body">
              <div class="form-stack">
          <div class="field">
            <label class="field-label"><i class="pi pi-print"></i> پرینتر مقصد</label>
            <Select
              v-model="selectedPrinterId"
              :options="printers"
              optionLabel="displayName"
              optionValue="id"
              placeholder="انتخاب پرینتر..."
              :loading="loadingPrinters"
              fluid
            >
              <template #option="{ option }">
                <div class="printer-option">
                  <div>
                    <div class="printer-opt-name">{{ option.displayName }}</div>
                    <small class="printer-opt-sub">{{ option.location || option.systemName }}</small>
                  </div>
                  <Tag
                    :value="option.liveStatus"
                    :severity="option.isOffline ? 'danger' : 'success'"
                  />
                </div>
              </template>
            </Select>
          </div>

          <div class="two-col">
            <div class="field">
              <label class="field-label"><i class="pi pi-copy"></i> تعداد نسخه‌ها</label>
              <InputNumber
                v-model="copies"
                :min="1"
                :max="200"
                showButtons
                buttonLayout="horizontal"
                fluid
              />
            </div>

            <div class="field">
              <label class="field-label"><i class="pi pi-file"></i> سایز کاغذ</label>
              <Select
                v-model="paperSize"
                :options="availablePaperSizes"
                optionLabel="label"
                optionValue="value"
                fluid
              />
            </div>
          </div>

          <div class="field">
            <label class="field-label"><i class="pi pi-list"></i> محدوده صفحات</label>
            <SelectButton
              v-model="pageMode"
              :options="pageModeOptions"
              optionLabel="label"
              optionValue="value"
              :allowEmpty="false"
            >
              <template #option="{ option }">
                <span class="opt-pill"><i :class="option.icon"></i><span>{{ option.label }}</span></span>
              </template>
            </SelectButton>
            <InputText
              v-if="pageMode === 'custom'"
              v-model="customPageRange"
              placeholder="مثال: 1-3, 5, 8-10"
              class="ltr-text mt-2"
              fluid
            />
          </div>

          <div class="field">
            <label class="field-label"><i class="pi pi-compass"></i> جهت چاپ</label>
            <SelectButton
              v-model="orientation"
              :options="orientationOptions"
              optionLabel="label"
              optionValue="value"
              :allowEmpty="false"
            >
              <template #option="{ option }">
                <span class="opt-pill"><i :class="option.icon"></i><span>{{ option.label }}</span></span>
              </template>
            </SelectButton>
          </div>

          <div class="field">
            <label class="field-label">
              <i class="pi pi-palette"></i>
              حالت رنگ
              <small v-if="selectedPrinter && !selectedPrinter.supportsColor" class="hint-text">(این پرینتر سیاه‌وسفید است)</small>
            </label>
            <SelectButton
              v-model="colorMode"
              :options="colorOptions"
              optionLabel="label"
              optionValue="value"
              :allowEmpty="false"
              :disabled="Boolean(selectedPrinter && !selectedPrinter.supportsColor)"
            >
              <template #option="{ option }">
                <span class="opt-pill"><i :class="option.icon"></i><span>{{ option.label }}</span></span>
              </template>
            </SelectButton>
          </div>

          <div class="field">
            <label class="field-label">
              <i class="pi pi-clone"></i>
              چاپ دورو
              <small v-if="selectedPrinter && !selectedPrinter.supportsDuplex" class="hint-text">(عدم پشتیبانی پرینتر از دورو)</small>
            </label>
            <SelectButton
              v-model="duplexMode"
              :options="duplexOptions"
              optionLabel="label"
              optionValue="value"
              :allowEmpty="false"
              :disabled="Boolean(selectedPrinter && !selectedPrinter.supportsDuplex)"
            >
              <template #option="{ option }">
                <span class="opt-pill"><i :class="option.icon"></i><span>{{ option.label }}</span></span>
              </template>
            </SelectButton>
          </div>

          <div class="field">
            <label class="field-label"><i class="pi pi-search-plus"></i> مقیاس صفحه</label>
            <SelectButton
              v-model="scaleMode"
              :options="scaleOptions"
              optionLabel="label"
              optionValue="value"
              :allowEmpty="false"
            >
              <template #option="{ option }">
                <span class="opt-pill"><i :class="option.icon"></i><span>{{ option.label }}</span></span>
              </template>
            </SelectButton>
          </div>

          <div class="field">
            <label class="field-label"><i class="pi pi-sync"></i> وارونه‌سازی چاپ (Flip)</label>
            <SelectButton
              v-model="flipMode"
              :options="flipOptions"
              optionLabel="label"
              optionValue="value"
              :allowEmpty="false"
            >
              <template #option="{ option }">
                <span class="opt-pill"><i :class="option.icon"></i><span>{{ option.label }}</span></span>
              </template>
            </SelectButton>
          </div>
              </div>
            </div>
          </Transition>
        </div>

        <Button
          :label="submitButtonLabel"
          icon="pi pi-print"
          size="large"
          fluid
          class="submit-print-btn"
          :loading="submitting"
          :disabled="uploadedFiles.length === 0 || !selectedPrinterId || uploading"
          @click="submitPrint"
        />
      </div>
    </div>

    <!-- iPhone Shortcut Guide & Download Dialog -->
    <Dialog
      v-model:visible="iosShortcutDialog"
      modal
      header="شورتکات آیفون (چاپ مستقیم از واتساپ و تلگرام)"
      :style="{ width: 'min(94vw, 520px)' }"
    >
      <div class="ios-dialog-body">
        <p class="ios-intro">
          با این شورتکات می‌توانید روی آیفون، فایل‌ها و عکس‌ها را مستقیماً از منوی <strong>Share</strong> واتساپ و تلگرام به <strong>چاپ‌یار</strong> بفرستید (حتی روی HTTP شبکه داخلی).
        </p>

        <div class="ios-url-box">
          <span class="ios-url-label">آدرس ارسال فایل (URL):</span>
          <div class="ios-url-row">
            <code class="ltr-text">{{ quickShareEndpoint }}</code>
            <Button icon="pi pi-copy" size="small" text rounded aria-label="کپی" @click="copyShareUrl" />
          </div>
        </div>

        <ol class="ios-steps">
          <li>برنامه <strong>Shortcuts</strong> آیفون را باز کنید و روی <strong>+</strong> بزنید (نام آن را <strong>چاپ‌یار</strong> بگذارید).</li>
          <li>از تنظیمات پایین صفحه (<i class="pi pi-info-circle"></i>)، گزینه <strong>Show in Share Sheet</strong> را روشن کنید و ورودی را روی <em>Any</em> یا <em>Files, PDFs, Images</em> بگذارید.</li>
          <li>برای پشتیبانی از <strong>چند فایل همزمان</strong>، اکشن <strong>Repeat with Each</strong> را با ورودی <strong>Shortcut Input</strong> اضافه کنید.</li>
          <li>داخل حلقه Repeat، اکشن <strong>Get Contents of URL</strong> را اضافه کنید:
            <ul>
              <li><strong>URL:</strong> آدرس بالا را Paste کنید</li>
              <li><strong>Method:</strong> روی <code>POST</code></li>
              <li><strong>Request Body:</strong> روی <code>File</code> و مقدار آن را <strong>Repeat Item</strong> انتخاب کنید.</li>
            </ul>
          </li>
          <li><strong>بیرون از End Repeat</strong>، اکشن <strong>Open URLs</strong> را با همین آدرس بالا اضافه کنید تا تمام فایل‌های ارسالی همزمان در چاپ‌یار باز شوند.</li>
        </ol>
      </div>
    </Dialog>
  </div>
</template>

<style scoped>
.page-header {
  margin-bottom: 1.25rem;
}

.header-with-action {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
}

.ios-dialog-body {
  display: flex;
  flex-direction: column;
  gap: 0.9rem;
  font-size: 0.9rem;
  line-height: 1.7;
}

.ios-intro {
  margin: 0;
  color: var(--text-secondary);
}

.ios-url-box {
  background: var(--surface-ground);
  border: 1px solid var(--surface-border);
  border-radius: 12px;
  padding: 0.65rem 0.85rem;
}

.ios-url-label {
  font-size: 0.78rem;
  color: var(--text-secondary);
  display: block;
  margin-bottom: 0.25rem;
}

.ios-url-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
}

.ios-url-row code {
  font-size: 0.82rem;
  word-break: break-all;
  color: var(--brand-primary);
  font-weight: 600;
}

.ios-steps {
  margin: 0;
  padding-right: 1.25rem;
  display: flex;
  flex-direction: column;
  gap: 0.45rem;
}

.ios-steps ul {
  margin: 0.3rem 0;
  padding-right: 1.1rem;
}

.ios-download-row {
  display: flex;
  flex-direction: column;
  gap: 0.45rem;
  padding-top: 0.5rem;
  border-top: 1px solid var(--surface-border);
}

.no-underline {
  text-decoration: none;
}

.page-header h1 {
  margin: 0 0 0.25rem;
  font-size: 1.45rem;
  font-weight: 800;
}

.subtitle {
  margin: 0;
  color: var(--text-secondary);
  font-size: 0.9rem;
}

.m-0 { margin: 0; }
.mb-3 { margin-bottom: 0.9rem; }
.mb-4 { margin-bottom: 1rem; }
.mt-2 { margin-top: 0.5rem; }

.settings-wrapper {
  display: flex;
  flex-direction: column;
  gap: 0.9rem;
}

.settings-accordion-trigger {
  width: 100%;
  border: none;
  background: transparent;
  padding: 0;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  cursor: pointer;
  text-align: right;
  color: var(--text-primary);
}

.trigger-right {
  display: flex;
  flex-direction: column;
  gap: 0.45rem;
  min-width: 0;
}

.settings-quick-summary {
  display: flex;
  flex-wrap: wrap;
  gap: 0.35rem;
}

.settings-quick-summary span {
  font-size: 0.75rem;
  color: var(--text-secondary);
  background: var(--surface-ground);
  border: 1px solid var(--surface-border);
  border-radius: 8px;
  padding: 0.15rem 0.5rem;
}

.trigger-chevron {
  width: 34px;
  height: 34px;
  border-radius: 10px;
  background: var(--surface-ground);
  color: var(--brand-primary);
  display: flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
  transition: transform 0.25s cubic-bezier(0.22, 1, 0.36, 1), background-color 0.2s ease;
}

.trigger-chevron.open {
  transform: rotate(180deg);
  background: var(--brand-soft);
}

.settings-drawer-body {
  margin-top: 1rem;
  padding-top: 1rem;
  border-top: 1px solid var(--surface-border);
}

.drawer-slide-enter-active,
.drawer-slide-leave-active {
  transition: opacity 0.22s ease, transform 0.22s cubic-bezier(0.22, 1, 0.36, 1);
}

.drawer-slide-enter-from,
.drawer-slide-leave-to {
  opacity: 0;
  transform: translateY(-6px);
}

.no-printer-msg {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  width: 100%;
}

.print-grid {
  display: grid;
  grid-template-columns: 0.9fr 1.15fr;
  gap: 1.1rem;
  align-items: start;
}

.section-header-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  margin-bottom: 0.9rem;
}

.section-title {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  font-weight: 700;
  font-size: 1rem;
  color: var(--brand-primary);
}

.file-toolbar {
  display: flex;
  align-items: center;
  gap: 0.35rem;
}

.hidden-input {
  display: none;
}

.dropzone {
  border: 2px dashed var(--surface-border);
  border-radius: 14px;
  padding: 1.35rem 1rem;
  text-align: center;
  cursor: pointer;
  transition: all 0.22s cubic-bezier(0.22, 1, 0.36, 1);
  background: var(--surface-ground);
}

.dropzone:hover,
.dropzone.dragging {
  border-color: var(--brand-primary);
  background: var(--brand-soft);
  transform: scale(1.01);
}

.dropzone-icon {
  font-size: 2rem;
  color: var(--brand-primary);
  margin-bottom: 0.45rem;
  transition: transform 0.2s ease;
}

.dropzone:hover .dropzone-icon {
  transform: translateY(-3px);
}

.dropzone-title {
  font-weight: 700;
  font-size: 0.95rem;
  margin-bottom: 0.3rem;
}

.dropzone-hint {
  font-size: 0.78rem;
  color: var(--text-secondary);
  margin-bottom: 0.75rem;
  line-height: 1.5;
}

.dropzone-formats {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 0.45rem;
}

.uploading-box {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 0.9rem;
  padding: 2rem 1rem;
}

.uploading-text {
  font-weight: 600;
  color: var(--text-secondary);
}

.batch-summary {
  display: flex;
  align-items: center;
  gap: 1.25rem;
  font-size: 0.86rem;
  color: var(--text-secondary);
  margin-bottom: 0.65rem;
}

.batch-summary i {
  color: var(--brand-primary);
  margin-left: 0.25rem;
}

.files-list {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  margin-bottom: 0.9rem;
  max-height: 220px;
  overflow-y: auto;
}

.file-item {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  padding: 0.6rem 0.8rem;
  border-radius: 12px;
  background: var(--surface-ground);
  border: 2px solid transparent;
  cursor: pointer;
  transition: border-color 0.15s ease;
}

.file-item.active {
  border-color: var(--brand-primary);
  background: var(--brand-soft);
}

.file-meta {
  display: flex;
  align-items: center;
  gap: 0.55rem;
  min-width: 0;
}

.file-name {
  font-weight: 600;
  font-size: 0.9rem;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  max-width: 220px;
}

.file-stats {
  display: flex;
  align-items: center;
  gap: 0.7rem;
  font-size: 0.82rem;
  color: var(--text-secondary);
}

.preview-wrapper {
  display: flex;
  flex-direction: column;
  gap: 0.45rem;
}

.preview-toggle-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
}

.preview-toggle-row a {
  text-decoration: none;
}

.pdf-frame {
  width: 100%;
  height: 260px;
  border: 1px solid var(--surface-border);
  border-radius: 12px;
  background: #fff;
}

.form-stack {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

.field {
  display: flex;
  flex-direction: column;
  gap: 0.45rem;
}

.field label {
  font-size: 0.88rem;
  font-weight: 600;
}

.field-label {
  display: flex;
  align-items: center;
  gap: 0.4rem;
}

.field-label i {
  color: var(--brand-primary);
  font-size: 0.9rem;
}

.opt-pill {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  font-size: 0.85rem;
}

.opt-pill i {
  font-size: 0.88rem;
}

.hint-text {
  color: var(--text-secondary);
  font-weight: 400;
  margin-right: 0.35rem;
}

.two-col {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.85rem;
}

.printer-option {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  width: 100%;
}

.printer-opt-name {
  font-weight: 600;
}

.printer-opt-sub {
  color: var(--text-secondary);
  font-size: 0.78rem;
}

@media (max-width: 980px) {
  .print-grid {
    grid-template-columns: 1fr;
  }

  .pdf-frame {
    height: 220px;
  }
}

@media (max-width: 520px) {
  .two-col {
    grid-template-columns: 1fr;
  }
}
</style>
