import { createRouter, createWebHistory } from 'vue-router'
import PrintView from './views/PrintView.vue'
import QueueView from './views/QueueView.vue'
import PrintersView from './views/PrintersView.vue'

const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/', name: 'print', component: PrintView, meta: { title: 'ارسال چاپ' } },
    { path: '/queue', name: 'queue', component: QueueView, meta: { title: 'صف چاپ و تاریخچه' } },
    { path: '/printers', name: 'printers', component: PrintersView, meta: { title: 'مدیریت پرینترها' } },
    { path: '/:pathMatch(.*)*', redirect: (to) => ({ path: '/', query: to.query }) }
  ]
})

export default router
