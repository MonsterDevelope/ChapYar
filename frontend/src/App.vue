<script setup lang="ts">
import { ref, onMounted, onUnmounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Toast from 'primevue/toast'
import ConfirmDialog from 'primevue/confirmdialog'
import Button from 'primevue/button'
import { printHub } from './services/signalr'

const route = useRoute()
const router = useRouter()

const isDark = ref(false)
const isOffline = ref(!navigator.onLine)
const deferredInstallPrompt = ref<any>(null)
const canInstallPwa = ref(false)
let systemThemeMedia: MediaQueryList | null = null

const navItems = [
  { name: 'print', path: '/', label: 'ارسال چاپ', icon: 'pi pi-print' },
  { name: 'queue', path: '/queue', label: 'صف چاپ', icon: 'pi pi-list-check' },
  { name: 'printers', path: '/printers', label: 'مدیریت پرینترها', icon: 'pi pi-server' }
]

const mobileNavItems = [
  { name: 'queue', path: '/queue', label: 'صف چاپ', icon: 'pi pi-list-check', isCenter: false },
  { name: 'print', path: '/', label: 'ارسال چاپ', icon: 'pi pi-print', isCenter: true },
  { name: 'printers', path: '/printers', label: 'پرینترها', icon: 'pi pi-server', isCenter: false }
]

function applyThemeState(nextDark: boolean, persistChoice = false) {
  isDark.value = nextDark
  document.documentElement.classList.toggle('app-dark', nextDark)
  if (persistChoice) {
    const osDark = window.matchMedia('(prefers-color-scheme: dark)').matches
    // If user returns to OS theme, clear manual override so app keeps syncing with OS
    if (nextDark === osDark) {
      localStorage.removeItem('printserver_theme')
    } else {
      localStorage.setItem('printserver_theme', nextDark ? 'dark' : 'light')
    }
  }
  const metaTheme = document.querySelector('meta[name="theme-color"]')
  if (metaTheme) {
    metaTheme.setAttribute('content', nextDark ? '#0f172a' : '#f97316')
  }
}

function runThemeDropTransition(nextDark: boolean, persistChoice: boolean, event?: MouseEvent) {
  const startViewTransition = (document as any).startViewTransition?.bind(document)

  if (!startViewTransition || window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
    applyThemeState(nextDark, persistChoice)
    return
  }

  const x = event?.clientX ?? window.innerWidth / 2
  const y = event?.clientY ?? 36
  const maxRadius = Math.hypot(
    Math.max(x, window.innerWidth - x),
    Math.max(y, window.innerHeight - y)
  )

  document.documentElement.classList.add('theme-transitioning')

  const transition = startViewTransition(() => {
    applyThemeState(nextDark, persistChoice)
  })

  transition.ready.then(() => {
    document.documentElement.animate(
      {
        clipPath: [
          `circle(0px at ${x}px ${y}px)`,
          `circle(${Math.ceil(maxRadius)}px at ${x}px ${y}px)`
        ]
      },
      {
        duration: 360,
        easing: 'cubic-bezier(0.4, 0, 0.2, 1)',
        fill: 'forwards',
        pseudoElement: '::view-transition-new(root)'
      }
    )
  })

  transition.finished.finally(() => {
    document.documentElement.classList.remove('theme-transitioning')
  })
}

function toggleDarkMode(event?: MouseEvent) {
  runThemeDropTransition(!isDark.value, true, event)
}

function handleOsThemeChange(e: MediaQueryListEvent) {
  if (!localStorage.getItem('printserver_theme')) {
    runThemeDropTransition(e.matches, false)
  }
}

async function installPwa() {
  if (!deferredInstallPrompt.value) return
  deferredInstallPrompt.value.prompt()
  const { outcome } = await deferredInstallPrompt.value.userChoice
  if (outcome === 'accepted') {
    canInstallPwa.value = false
  }
  deferredInstallPrompt.value = null
}

function handleBeforeInstallPrompt(e: Event) {
  e.preventDefault()
  deferredInstallPrompt.value = e
  canInstallPwa.value = true
}

function handleOnlineStatus() {
  isOffline.value = !navigator.onLine
}

onMounted(() => {
  systemThemeMedia = window.matchMedia('(prefers-color-scheme: dark)')
  const saved = localStorage.getItem('printserver_theme')
  if (saved === 'dark' || saved === 'light') {
    applyThemeState(saved === 'dark', false)
  } else {
    applyThemeState(systemThemeMedia.matches, false)
  }
  systemThemeMedia.addEventListener('change', handleOsThemeChange)
  window.addEventListener('beforeinstallprompt', handleBeforeInstallPrompt)
  window.addEventListener('online', handleOnlineStatus)
  window.addEventListener('offline', handleOnlineStatus)
  printHub.start()

  // Smoothly dismiss startup splash screen once app is mounted
  const splash = document.getElementById('app-splash')
  if (splash) {
    setTimeout(() => {
      splash.classList.add('splash-hide')
      setTimeout(() => splash.remove(), 360)
    }, 320)
  }
})

onUnmounted(() => {
  systemThemeMedia?.removeEventListener('change', handleOsThemeChange)
  window.removeEventListener('beforeinstallprompt', handleBeforeInstallPrompt)
  window.removeEventListener('online', handleOnlineStatus)
  window.removeEventListener('offline', handleOnlineStatus)
})
</script>

<template>
  <Toast position="top-left" />
  <ConfirmDialog />

  <div class="layout-shell">
    <!-- Desktop Right Sidebar (RTL) -->
    <aside class="desktop-sidebar">
      <div class="brand-header">
        <div class="brand-icon">
          <i class="pi pi-print"></i>
        </div>
        <div>
          <div class="brand-title">چاپ‌یار</div>
          <div class="brand-sub">سرور پرینتر تحت شبکه</div>
        </div>
      </div>

      <nav class="sidebar-nav">
        <button
          v-for="item in navItems"
          :key="item.name"
          type="button"
          class="nav-item"
          :class="{ active: route.name === item.name }"
          @click="router.push(item.path)"
        >
          <i :class="item.icon"></i>
          <span>{{ item.label }}</span>
        </button>
      </nav>

      <div class="sidebar-footer">
        <Button
          v-if="canInstallPwa"
          label="نصب اپلیکیشن"
          icon="pi pi-download"
          size="small"
          severity="secondary"
          outlined
          fluid
          @click="installPwa"
        />
        <Button
          :label="isDark ? 'حالت روشن' : 'حالت تاریک'"
          :icon="isDark ? 'pi pi-sun' : 'pi pi-moon'"
          size="small"
          severity="secondary"
          text
          fluid
          @click="toggleDarkMode($event)"
        />
      </div>
    </aside>

    <!-- Main Column -->
    <div class="main-column">
      <!-- iPhone / Mobile Standard Safe-Area Header -->
      <header class="mobile-header">
        <div class="mobile-header-inner">
          <div class="mobile-brand">
            <div class="brand-icon small">
              <i class="pi pi-print"></i>
            </div>
            <div class="mobile-titles">
              <span class="mobile-app-name">چاپ‌یار</span>
            </div>
          </div>
          <div class="mobile-actions">
            <Button
              v-if="canInstallPwa"
              icon="pi pi-download"
              rounded
              text
              severity="secondary"
              aria-label="نصب برنامه"
              @click="installPwa"
            />
            <button
              type="button"
              class="theme-drop-btn"
              :aria-label="isDark ? 'حالت روشن' : 'حالت تاریک'"
              @click="toggleDarkMode($event)"
            >
              <i :class="isDark ? 'pi pi-sun' : 'pi pi-moon'"></i>
            </button>
          </div>
        </div>
      </header>

      <div v-if="isOffline" class="offline-banner">
        <i class="pi pi-wifi"></i>
        <span>حالت آفلاین — برنامه از حافظه گوشی باز شده است (برای ارسال چاپ به شبکه متصل شوید)</span>
      </div>

      <main class="page-content">
        <router-view v-slot="{ Component }">
          <Transition name="page-fade" mode="out-in">
            <component :is="Component" :key="String(route.name || 'print')" />
          </Transition>
        </router-view>
      </main>
    </div>

    <!-- Mobile Floating Liquid-Glass Flat Capsule Navigation -->
    <nav class="mobile-bottom-nav" aria-label="منوی اصلی">
      <button
        v-for="item in mobileNavItems"
        :key="item.name"
        type="button"
        class="bottom-nav-item"
        :class="{
          active: route.name === item.name,
          'center-print-btn': item.isCenter
        }"
        @click="router.push(item.path)"
      >
        <i :class="item.icon"></i>
        <span>{{ item.label }}</span>
      </button>
    </nav>
  </div>
</template>

<style scoped>
.layout-shell {
  min-height: 100vh;
  min-height: 100dvh;
  display: flex;
}

.desktop-sidebar {
  width: 256px;
  flex-shrink: 0;
  background: var(--surface-card);
  border-left: 1px solid var(--surface-border);
  padding: 1.25rem 1rem;
  display: flex;
  flex-direction: column;
  position: sticky;
  top: 0;
  height: 100vh;
}

.brand-header {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  padding: 0.25rem 0.5rem 1.25rem;
  border-bottom: 1px solid var(--surface-border);
  margin-bottom: 1rem;
}

.brand-icon {
  width: 42px;
  height: 42px;
  border-radius: 12px;
  background: linear-gradient(135deg, #fb923c, #ea580c);
  color: #fff;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 1.25rem;
  box-shadow: 0 4px 12px rgba(234, 88, 12, 0.28);
}

.brand-icon.small {
  width: 36px;
  height: 36px;
  border-radius: 11px;
  font-size: 1.05rem;
}

.brand-title {
  font-weight: 800;
  font-size: 1.05rem;
}

.brand-sub {
  font-size: 0.78rem;
  color: var(--text-secondary);
}

.sidebar-nav {
  display: flex;
  flex-direction: column;
  gap: 0.35rem;
  flex: 1;
}

.nav-item {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  width: 100%;
  padding: 0.75rem 0.9rem;
  border: none;
  background: transparent;
  color: var(--text-secondary);
  border-radius: 999px;
  font-size: 0.95rem;
  font-weight: 500;
  cursor: pointer;
  transition: all 0.18s ease;
  text-align: right;
}

.nav-item:hover {
  background: var(--surface-ground);
  color: var(--text-primary);
  transform: translateX(-2px);
}

.nav-item.active {
  background: var(--brand-soft);
  color: var(--brand-primary);
  font-weight: 700;
}

.sidebar-footer {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding-top: 1rem;
  border-top: 1px solid var(--surface-border);
}

.main-column {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
}

.offline-banner {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  padding: 0.5rem 1rem;
  background: #f97316;
  color: #ffffff;
  font-size: 0.82rem;
  font-weight: 600;
  text-align: center;
}

.mobile-header {
  display: none;
}

.page-content {
  flex: 1;
  padding: 1.4rem;
  max-width: 1280px;
  width: 100%;
  margin: 0 auto;
}

.mobile-bottom-nav {
  display: none;
}

@media (max-width: 860px) {
  .desktop-sidebar {
    display: none;
  }

  .mobile-header {
    display: block;
    position: sticky;
    top: 0;
    z-index: 40;
    background: linear-gradient(135deg, rgba(255, 247, 237, 0.92), rgba(255, 237, 213, 0.9));
    backdrop-filter: blur(20px);
    -webkit-backdrop-filter: blur(20px);
    border-bottom: 1px solid rgba(249, 115, 22, 0.18);
    box-shadow: 0 4px 16px rgba(234, 88, 12, 0.08);
    padding-top: env(safe-area-inset-top);
    padding-left: env(safe-area-inset-left);
    padding-right: env(safe-area-inset-right);
  }

  .mobile-header-inner {
    display: flex;
    align-items: center;
    justify-content: space-between;
    height: 60px;
    padding: 0 1rem;
  }

  .mobile-brand {
    display: flex;
    align-items: center;
    gap: 0.7rem;
  }

  .mobile-titles {
    display: flex;
    flex-direction: column;
    line-height: 1.3;
  }

  .mobile-app-name {
    font-weight: 800;
    font-size: 1.02rem;
    color: var(--brand-primary);
    letter-spacing: -0.01em;
  }

  .mobile-page-name {
    font-size: 0.75rem;
    font-weight: 500;
    color: var(--text-secondary);
  }

  .mobile-actions {
    display: flex;
    align-items: center;
    gap: 0.4rem;
  }

  .theme-drop-btn {
    width: 38px;
    height: 38px;
    border-radius: 999px;
    border: 1px solid rgba(249, 115, 22, 0.24);
    background: var(--surface-card);
    color: var(--brand-primary);
    display: flex;
    align-items: center;
    justify-content: center;
    cursor: pointer;
    font-size: 1rem;
    box-shadow: 0 2px 8px rgba(234, 88, 12, 0.12);
    transition: transform 0.2s ease, background-color 0.2s ease;
  }

  .theme-drop-btn:active {
    transform: scale(0.9);
  }

  .page-content {
    padding: 0.9rem 0.85rem calc(6.4rem + env(safe-area-inset-bottom));
  }

  .mobile-bottom-nav {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 0.35rem;
    position: fixed;
    bottom: calc(0.75rem + env(safe-area-inset-bottom));
    left: 50%;
    transform: translateX(-50%);
    width: min(calc(100% - 1.5rem), 380px);
    padding: 0.38rem 0.45rem;
    border-radius: 999px;
    background: rgba(255, 255, 255, 0.72);
    backdrop-filter: blur(22px) saturate(180%);
    -webkit-backdrop-filter: blur(22px) saturate(180%);
    border: 1px solid rgba(255, 255, 255, 0.78);
    box-shadow: 0 8px 28px rgba(15, 23, 42, 0.1);
    z-index: 40;
  }

  .bottom-nav-item {
    flex: 1;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 0.16rem;
    padding: 0.5rem 0.45rem;
    border: none;
    background: transparent;
    color: var(--text-secondary);
    font-size: 0.74rem;
    font-weight: 600;
    border-radius: 999px;
    cursor: pointer;
    transition: transform 0.16s ease, color 0.2s ease, background-color 0.22s ease;
  }

  .bottom-nav-item:active {
    transform: scale(0.94);
  }

  .bottom-nav-item i {
    font-size: 1.08rem;
  }

  .bottom-nav-item.active {
    background: #f97316;
    color: #ffffff;
    font-weight: 700;
  }

  .bottom-nav-item.center-print-btn {
    flex: 1.15;
  }
}
</style>
