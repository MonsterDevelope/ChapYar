<script setup lang="ts">
import { ref, computed, onMounted, onUnmounted } from 'vue'
import { useToast } from 'primevue/usetoast'
import Button from 'primevue/button'
import Tag from 'primevue/tag'
import SelectButton from 'primevue/selectbutton'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import { api, type PrintJob } from '../services/api'
import { printHub } from '../services/signalr'
import {
  categoryMeta,
  statusMeta,
  formatPersianDate,
  duplexLabel,
  flipLabel,
  orientationLabel
} from '../utils/formatters'

const toast = useToast()

const jobs = ref<PrintJob[]>([])
const loading = ref(true)
const statusFilter = ref('All')
let unsubscribe: (() => void) | null = null

const filterOptions = [
  { label: 'همه', value: 'All' },
  { label: 'در جریان', value: 'Active' },
  { label: 'تکمیل‌شده', value: 'Completed' },
  { label: 'خطا', value: 'Failed' }
]

const filteredJobs = computed(() => {
  if (statusFilter.value === 'All') return jobs.value
  if (statusFilter.value === 'Active') {
    return jobs.value.filter((j) => ['Queued', 'Converting', 'Printing'].includes(j.status))
  }
  return jobs.value.filter((j) => j.status === statusFilter.value)
})

async function loadJobs() {
  loading.value = true
  try {
    jobs.value = await api.getJobs()
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 4000 })
  } finally {
    loading.value = false
  }
}

function handleLiveUpdate(updated: PrintJob) {
  const idx = jobs.value.findIndex((j) => j.id === updated.id)
  if (idx >= 0) {
    jobs.value[idx] = updated
  } else {
    jobs.value.unshift(updated)
  }
}

async function reprint(job: PrintJob) {
  try {
    await api.reprintJob(job.id)
    toast.add({ severity: 'success', summary: 'چاپ مجدد', detail: `فایل «${job.originalFileName}» دوباره به صف ارسال شد.`, life: 3000 })
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 4500 })
  }
}

async function cancelJob(job: PrintJob) {
  try {
    await api.cancelJob(job.id)
    toast.add({ severity: 'info', summary: 'لغو شد', detail: 'کار چاپ لغو گردید.', life: 3000 })
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 4000 })
  }
}

async function removeJob(job: PrintJob) {
  try {
    await api.deleteJob(job.id)
    jobs.value = jobs.value.filter((j) => j.id !== job.id)
  } catch (err: any) {
    toast.add({ severity: 'error', summary: 'خطا', detail: err.message, life: 4000 })
  }
}

onMounted(() => {
  loadJobs()
  unsubscribe = printHub.onJobUpdated(handleLiveUpdate)
})

onUnmounted(() => {
  unsubscribe?.()
})
</script>

<template>
  <div class="queue-page">
    <div class="header-row">
      <div>
        <h1>صف چاپ و تاریخچه</h1>
        <p class="subtitle">وضعیت کارهای چاپ به‌صورت لحظه‌ای به‌روزرسانی می‌شود.</p>
      </div>
      <Button label="بروزرسانی" icon="pi pi-refresh" severity="secondary" outlined @click="loadJobs" :loading="loading" />
    </div>

    <div class="filter-bar">
      <SelectButton
        v-model="statusFilter"
        :options="filterOptions"
        optionLabel="label"
        optionValue="value"
        :allowEmpty="false"
      />
    </div>

    <!-- Desktop Table -->
    <div class="app-card desktop-table">
      <DataTable :value="filteredJobs" :loading="loading" paginator :rows="10" responsiveLayout="scroll">
        <template #empty>
          <div class="empty-state">هیچ کار چاپی ثبت نشده است.</div>
        </template>

        <Column header="فایل">
          <template #body="{ data }">
            <div class="file-cell">
              <Tag
                :value="categoryMeta(data.detectedCategory).label"
                :icon="categoryMeta(data.detectedCategory).icon"
                :severity="categoryMeta(data.detectedCategory).severity"
              />
              <div>
                <div class="job-filename ltr-text">{{ data.originalFileName }}</div>
                <small class="muted">{{ data.totalPages || '-' }} صفحه • IP: <span class="ltr-text">{{ data.submittedBy || '-' }}</span></small>
              </div>
            </div>
          </template>
        </Column>

        <Column header="پرینتر" field="printerDisplayName" />

        <Column header="تنظیمات چاپ">
          <template #body="{ data }">
            <div class="settings-pills">
              <span>{{ data.copies }} نسخه</span>
              <span>{{ data.paperSize }}</span>
              <span>{{ data.colorMode === 'Grayscale' ? 'سیاه‌وسفید' : 'رنگی' }}</span>
              <span>{{ duplexLabel(data.duplexMode) }}</span>
              <span>{{ orientationLabel(data.orientation) }}</span>
              <span v-if="data.flipMode && data.flipMode !== 'None'">{{ flipLabel(data.flipMode) }}</span>
              <span v-if="data.pageRange" class="ltr-text">صفحات: {{ data.pageRange }}</span>
            </div>
          </template>
        </Column>

        <Column header="وضعیت">
          <template #body="{ data }">
            <div class="status-cell">
              <Tag :value="statusMeta(data.status).label" :severity="statusMeta(data.status).severity" />
              <small v-if="data.errorMessage" class="error-msg">{{ data.errorMessage }}</small>
            </div>
          </template>
        </Column>

        <Column header="زمان">
          <template #body="{ data }">
            <span class="muted">{{ formatPersianDate(data.createdAt) }}</span>
          </template>
        </Column>

        <Column header="عملیات">
          <template #body="{ data }">
            <div class="actions-cell">
              <Button
                v-if="['Queued', 'Converting'].includes(data.status)"
                icon="pi pi-ban"
                severity="warn"
                text
                rounded
                v-tooltip.top="'لغو'"
                aria-label="لغو"
                @click="cancelJob(data)"
              />
              <Button
                icon="pi pi-replay"
                severity="info"
                text
                rounded
                aria-label="چاپ مجدد"
                @click="reprint(data)"
              />
              <Button
                icon="pi pi-trash"
                severity="danger"
                text
                rounded
                aria-label="حذف"
                @click="removeJob(data)"
              />
            </div>
          </template>
        </Column>
      </DataTable>
    </div>

    <!-- Mobile Cards -->
    <div class="mobile-cards">
      <div v-if="!loading && filteredJobs.length === 0" class="app-card empty-state">
        هیچ کار چاپی ثبت نشده است.
      </div>
      <div v-for="job in filteredJobs" :key="job.id" class="app-card job-card">
        <div class="job-card-top">
          <Tag
            :value="categoryMeta(job.detectedCategory).label"
            :icon="categoryMeta(job.detectedCategory).icon"
            :severity="categoryMeta(job.detectedCategory).severity"
          />
          <Tag :value="statusMeta(job.status).label" :severity="statusMeta(job.status).severity" />
        </div>
        <div class="job-filename ltr-text mt-2">{{ job.originalFileName }}</div>
        <div class="muted mt-1">{{ job.printerDisplayName }} • {{ formatPersianDate(job.createdAt) }}</div>
        <div class="settings-pills mt-2">
          <span>{{ job.copies }} نسخه</span>
          <span>{{ job.paperSize }}</span>
          <span>{{ job.colorMode === 'Grayscale' ? 'سیاه‌وسفید' : 'رنگی' }}</span>
          <span>{{ duplexLabel(job.duplexMode) }}</span>
          <span v-if="job.flipMode && job.flipMode !== 'None'">{{ flipLabel(job.flipMode) }}</span>
        </div>
        <div v-if="job.errorMessage" class="error-msg mt-2">{{ job.errorMessage }}</div>
        <div class="job-card-actions mt-3">
          <Button
            v-if="['Queued', 'Converting'].includes(job.status)"
            label="لغو"
            icon="pi pi-ban"
            severity="warn"
            size="small"
            outlined
            @click="cancelJob(job)"
          />
          <Button label="چاپ مجدد" icon="pi pi-replay" severity="info" size="small" outlined @click="reprint(job)" />
          <Button icon="pi pi-trash" severity="danger" size="small" text @click="removeJob(job)" />
        </div>
      </div>
    </div>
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

.subtitle {
  margin: 0;
  color: var(--text-secondary);
  font-size: 0.9rem;
}

.filter-bar {
  margin-bottom: 1rem;
  overflow-x: auto;
}

.file-cell {
  display: flex;
  align-items: center;
  gap: 0.65rem;
}

.job-filename {
  font-weight: 600;
  word-break: break-word;
}

.muted {
  color: var(--text-secondary);
  font-size: 0.82rem;
}

.settings-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 0.35rem;
}

.settings-pills span {
  background: var(--surface-ground);
  border: 1px solid var(--surface-border);
  border-radius: 8px;
  padding: 0.15rem 0.5rem;
  font-size: 0.78rem;
}

.status-cell {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}

.error-msg {
  color: #dc2626;
  font-size: 0.8rem;
}

.actions-cell {
  display: flex;
  align-items: center;
  gap: 0.2rem;
}

.empty-state {
  text-align: center;
  padding: 2rem 1rem;
  color: var(--text-secondary);
}

.mobile-cards {
  display: none;
}

.mt-1 { margin-top: 0.25rem; }
.mt-2 { margin-top: 0.5rem; }
.mt-3 { margin-top: 0.75rem; }

@media (max-width: 860px) {
  .desktop-table {
    display: none;
  }

  .mobile-cards {
    display: flex;
    flex-direction: column;
    gap: 0.85rem;
  }

  .job-card-top {
    display: flex;
    align-items: center;
    justify-content: space-between;
  }

  .job-card-actions {
    display: flex;
    align-items: center;
    gap: 0.5rem;
  }
}
</style>
