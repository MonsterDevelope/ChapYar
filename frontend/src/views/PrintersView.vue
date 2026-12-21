<script setup lang="ts">
import { ref, onMounted } from 'vue'
import { useToast } from 'primevue/usetoast'
import { useConfirm } from 'primevue/useconfirm'
import Button from 'primevue/button'
import Tag from 'primevue/tag'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import ToggleSwitch from 'primevue/toggleswitch'
import {
  api,
  type RegisteredPrinter,
  type SystemPrinter,
  type SystemStatus
} from '../services/api'

const toast = useToast()
const confirm = useConfirm()

const registeredPrinters = ref<RegisteredPrinter[]>([])
const systemPrinters = ref<SystemPrinter[]>([])
const systemStatus = ref<SystemStatus | null>(null)
const loading = ref(true)
const syncing = ref(false)
const testingId = ref<number | null>(null)

// Dialog state (Register or Edit)
const dialogVisible = ref(false)
const dialogMode = ref<'register' | 'edit'>('register')
const saving = ref(false)
const editingId = ref<number | null>(null)
const dialogPaperSizes = ref<string[]>(['A4', 'A5', 'A3', 'Letter'])

const form = ref({
  systemName: '',
  displayName: '',
  location: '',
  description: '',
  defaultPaperSize: 'A4',
  isDefault: false,
  isEnabled: true
})

async function loadAll() {
  loading.value = true
  try {
    const [reg, sys, status] = await Promise.all([
      api.getPrinters(false),
      api.getSystemPrinters(),
      api.getSystemStatus()
    ])
    registeredPrinters.value = reg
    systemPrinters.value = sys
    systemStatus.value = status
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 4500 })
  } finally {
    loading.value = false
  }
}

function openRegisterDialog(sp: SystemPrinter) {
  dialogMode.value = 'register'
  editingId.value = null
  dialogPaperSizes.value = sp.paperSizes.length ? sp.paperSizes : ['A4', 'A5', 'A3', 'Letter']
  form.value = {
    systemName: sp.systemName,
    displayName: sp.systemName,
    location: '',
    description: '',
    defaultPaperSize: dialogPaperSizes.value.includes('A4') ? 'A4' : dialogPaperSizes.value[0] || 'A4',
    isDefault: registeredPrinters.value.length === 0,
    isEnabled: true
  }
  dialogVisible.value = true
}

function openEditDialog(p: RegisteredPrinter) {
  dialogMode.value = 'edit'
  editingId.value = p.id
  dialogPaperSizes.value = p.paperSizes.length ? p.paperSizes : ['A4', 'A5', 'A3', 'Letter']
  form.value = {
    systemName: p.systemName,
    displayName: p.displayName,
    location: p.location || '',
    description: p.description || '',
    defaultPaperSize: p.defaultPaperSize || 'A4',
    isDefault: p.isDefault,
    isEnabled: p.isEnabled
  }
  dialogVisible.value = true
}

async function savePrinter() {
  if (!form.value.displayName.trim()) {
    toast.add({ severity: 'warn', summary: 'نام نمایشی', detail: 'لطفاً نام نمایشی پرینتر را وارد کنید.', life: 3000 })
    return
  }

  saving.value = true
  try {
    if (dialogMode.value === 'register') {
      await api.registerPrinter({
        systemName: form.value.systemName,
        displayName: form.value.displayName.trim(),
        location: form.value.location.trim() || undefined,
        description: form.value.description.trim() || undefined,
        defaultPaperSize: form.value.defaultPaperSize,
        isDefault: form.value.isDefault,
        isEnabled: form.value.isEnabled
      })
      toast.add({ severity: 'success', summary: 'معرفی شد', detail: `پرینتر «${form.value.displayName}» با موفقیت اضافه شد.`, life: 3500 })
    } else if (editingId.value !== null) {
      await api.updatePrinter(editingId.value, {
        displayName: form.value.displayName.trim(),
        location: form.value.location.trim() || undefined,
        description: form.value.description.trim() || undefined,
        defaultPaperSize: form.value.defaultPaperSize,
        isDefault: form.value.isDefault,
        isEnabled: form.value.isEnabled
      })
      toast.add({ severity: 'success', summary: 'ذخیره شد', detail: 'تنظیمات پرینتر به‌روزرسانی شد.', life: 3000 })
    }
    dialogVisible.value = false
    await loadAll()
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 4500 })
  } finally {
    saving.value = false
  }
}

async function sendTestPage(p: RegisteredPrinter) {
  testingId.value = p.id
  try {
    const res = await api.testPrinter(p.id)
    toast.add({ severity: 'success', summary: 'صفحه آزمایشی', detail: res.message, life: 3500 })
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 5000 })
  } finally {
    testingId.value = null
  }
}

function confirmDelete(p: RegisteredPrinter) {
  confirm.require({
    message: `آیا از حذف پرینتر «${p.displayName}» از لیست نرم‌افزار مطمئن هستید؟`,
    header: 'حذف پرینتر',
    icon: 'pi pi-exclamation-triangle',
    acceptLabel: 'بله، حذف شود',
    rejectLabel: 'انصراف',
    acceptProps: { severity: 'danger' },
    accept: async () => {
      try {
        await api.deletePrinter(p.id)
        toast.add({ severity: 'info', summary: 'حذف شد', detail: `پرینتر «${p.displayName}» حذف شد.`, life: 3000 })
        await loadAll()
      } catch (err: any) {
        toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 4000 })
      }
    }
  })
}

async function syncWindowsPrinters() {
  syncing.value = true
  try {
    const res = await api.syncPrinters()
    toast.add({ severity: 'success', summary: 'همگام‌سازی خودکار', detail: res.message, life: 3500 })
    await loadAll()
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 4500 })
  } finally {
    syncing.value = false
  }
}

onMounted(loadAll)
</script>

<template>
  <div class="printers-page">
    <div class="header-row">
      <div>
        <h1>مدیریت و معرفی پرینترها</h1>
        <p class="subtitle">پرینترهای نصب‌شده روی ویندوز سرور را شناسایی و برای کاربران شبکه معرفی کنید.</p>
      </div>
      <div class="header-actions">
        <Button label="همگام‌سازی خودکار با ویندوز" icon="pi pi-sync" :loading="syncing" @click="syncWindowsPrinters" />
        <Button label="بروزرسانی لیست" icon="pi pi-refresh" severity="secondary" outlined :loading="loading" @click="loadAll" />
      </div>
    </div>

    <!-- Server Info Bar -->
    <div v-if="systemStatus" class="app-card server-status-card">
      <div class="server-meta">
        <div class="stat-pill">
          <i class="pi pi-desktop"></i>
          <span>سرور: <strong class="ltr-text">{{ systemStatus.machineName }}</strong></span>
        </div>
        <div class="stat-pill">
          <i class="pi pi-print"></i>
          <span>پرینترهای معرفی‌شده: <strong>{{ systemStatus.registeredPrinterCount }}</strong> از {{ systemStatus.systemPrinterCount }}</span>
        </div>
      </div>
    </div>

    <!-- Section 1: Registered Printers -->
    <section class="section-block">
      <h2 class="block-title">پرینترهای معرفی‌شده در نرم‌افزار</h2>

      <div v-if="!loading && registeredPrinters.length === 0" class="app-card empty-box">
        هنوز پرینتری معرفی نشده است. از لیست «پرینترهای متصل به ویندوز سرور» در پایین، پرینتر مورد نظر را اضافه کنید.
      </div>

      <div class="cards-grid">
        <div v-for="p in registeredPrinters" :key="p.id" class="app-card printer-card">
          <div class="card-top">
            <div>
              <div class="printer-name">
                {{ p.displayName }}
                <Tag v-if="p.isDefault" value="پیش‌فرض" severity="info" />
                <Tag v-if="!p.isEnabled" value="غیرفعال" severity="secondary" />
              </div>
              <div class="printer-sys ltr-text">{{ p.systemName }}</div>
            </div>
            <Tag :value="p.liveStatus" :severity="p.isOffline ? 'danger' : 'success'" />
          </div>

          <div v-if="p.location || p.description" class="printer-desc">
            <span v-if="p.location"><i class="pi pi-map-marker"></i> {{ p.location }}</span>
            <span v-if="p.description">{{ p.description }}</span>
          </div>

          <div class="cap-tags">
            <Tag :value="p.supportsColor ? 'رنگی' : 'سیاه‌وسفید'" severity="secondary" />
            <Tag :value="p.supportsDuplex ? 'پشتیبانی دورو' : 'تک‌رو'" severity="secondary" />
            <Tag :value="`کاغذ: ${p.defaultPaperSize}`" severity="secondary" />
          </div>

          <div class="card-actions">
            <Button
              label="تست پرینت"
              icon="pi pi-file-check"
              size="small"
              outlined
              :loading="testingId === p.id"
              @click="sendTestPage(p)"
            />
            <Button label="ویرایش" icon="pi pi-pencil" size="small" severity="secondary" outlined @click="openEditDialog(p)" />
            <Button icon="pi pi-trash" size="small" severity="danger" text @click="confirmDelete(p)" />
          </div>
        </div>
      </div>
    </section>

    <!-- Section 2: Discovered Windows Printers -->
    <section class="section-block">
      <h2 class="block-title">پرینترهای شناسایی‌شده روی ویندوز سرور</h2>

      <div class="cards-grid">
        <div v-for="sp in systemPrinters" :key="sp.systemName" class="app-card system-printer-card">
          <div class="card-top">
            <div class="min-w-0">
              <div class="printer-name ltr-text">{{ sp.systemName }}</div>
              <div class="printer-sys ltr-text">{{ sp.driverName }} • {{ sp.portName }}</div>
            </div>
            <Tag :value="sp.status" :severity="sp.isOffline ? 'danger' : 'success'" />
          </div>

          <div class="cap-tags">
            <Tag v-if="sp.isDefaultOnWindows" value="پیش‌فرض ویندوز" severity="info" />
            <Tag :value="sp.supportsColor ? 'رنگی' : 'سیاه‌وسفید'" severity="secondary" />
            <Tag :value="sp.supportsDuplex ? 'دورو' : 'تک‌رو'" severity="secondary" />
          </div>

          <div class="card-actions">
            <Button
              v-if="!sp.isRegistered"
              label="معرفی به نرم‌افزار"
              icon="pi pi-plus"
              size="small"
              @click="openRegisterDialog(sp)"
            />
            <Tag v-else value="قبلاً معرفی شده" icon="pi pi-check" severity="success" />
          </div>
        </div>
      </div>
    </section>

    <!-- Register / Edit Dialog -->
    <Dialog
      v-model:visible="dialogVisible"
      modal
      :header="dialogMode === 'register' ? 'معرفی پرینتر جدید' : 'ویرایش مشخصات پرینتر'"
      :style="{ width: 'min(92vw, 480px)' }"
    >
      <div class="dialog-form">
        <div class="field">
          <label>نام سیستمی در ویندوز</label>
          <InputText :modelValue="form.systemName" disabled class="ltr-text" fluid />
        </div>

        <div class="field">
          <label>نام نمایشی (برای کاربران)</label>
          <InputText v-model="form.displayName" placeholder="مثلاً پرینتر لیزری اتاق حسابداری" fluid />
        </div>

        <div class="field">
          <label>محل قرارگیری (اختیاری)</label>
          <InputText v-model="form.location" placeholder="مثلاً طبقه دوم - واحد مالی" fluid />
        </div>

        <div class="field">
          <label>سایز کاغذ پیش‌فرض</label>
          <Select v-model="form.defaultPaperSize" :options="dialogPaperSizes" fluid />
        </div>

        <div class="field">
          <label>توضیحات (اختیاری)</label>
          <Textarea v-model="form.description" rows="2" placeholder="مثلاً فقط برای اسناد رسمی" fluid />
        </div>

        <div class="switch-row">
          <span>تنظیم به‌عنوان پرینتر پیش‌فرض</span>
          <ToggleSwitch v-model="form.isDefault" />
        </div>

        <div class="switch-row">
          <span>فعال برای ارسال چاپ</span>
          <ToggleSwitch v-model="form.isEnabled" />
        </div>
      </div>

      <template #footer>
        <Button label="انصراف" severity="secondary" text @click="dialogVisible = false" />
        <Button :label="dialogMode === 'register' ? 'معرفی پرینتر' : 'ذخیره تغییرات'" icon="pi pi-check" :loading="saving" @click="savePrinter" />
      </template>
    </Dialog>
  </div>
</template>

<style scoped>
.header-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  margin-bottom: 1rem;
}

.header-row h1 {
  margin: 0 0 0.2rem;
  font-size: 1.45rem;
  font-weight: 800;
}

.header-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.subtitle {
  margin: 0;
  color: var(--text-secondary);
  font-size: 0.9rem;
}

.server-status-card {
  margin-bottom: 1.5rem;
}

.server-meta {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 1.25rem;
}

.stat-pill {
  display: flex;
  align-items: center;
  gap: 0.45rem;
  font-size: 0.9rem;
}

.stat-pill i {
  color: var(--brand-primary);
}

.mt-3 {
  margin-top: 0.85rem;
}

.section-block {
  margin-bottom: 1.75rem;
}

.block-title {
  font-size: 1.05rem;
  font-weight: 700;
  margin: 0 0 0.85rem;
}

.empty-box {
  text-align: center;
  color: var(--text-secondary);
  padding: 2rem 1rem;
}

.cards-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(310px, 1fr));
  gap: 1rem;
}

.printer-card,
.system-printer-card {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.card-top {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 0.5rem;
}

.min-w-0 {
  min-width: 0;
}

.printer-name {
  font-weight: 700;
  font-size: 1rem;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.4rem;
}

.printer-sys {
  color: var(--text-secondary);
  font-size: 0.8rem;
  margin-top: 0.2rem;
  word-break: break-word;
}

.printer-desc {
  display: flex;
  flex-direction: column;
  gap: 0.2rem;
  font-size: 0.85rem;
  color: var(--text-secondary);
}

.cap-tags {
  display: flex;
  flex-wrap: wrap;
  gap: 0.35rem;
}

.card-actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  margin-top: auto;
  padding-top: 0.35rem;
}

.dialog-form {
  display: flex;
  flex-direction: column;
  gap: 0.95rem;
}

.field {
  display: flex;
  flex-direction: column;
  gap: 0.35rem;
}

.field label {
  font-size: 0.88rem;
  font-weight: 600;
}

.switch-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 0.25rem 0;
  font-size: 0.9rem;
}
</style>
