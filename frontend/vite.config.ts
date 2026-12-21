import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'
import { VitePWA } from 'vite-plugin-pwa'

export default defineConfig({
  plugins: [
    vue(),
    VitePWA({
      strategies: 'injectManifest',
      srcDir: 'src',
      filename: 'sw.ts',
      registerType: 'autoUpdate',
      injectManifest: {
        globPatterns: ['**/*.{js,css,html,svg,png,woff2,woff,ttf,eot,webmanifest}']
      },
      includeAssets: ['icon.svg', 'font/digikala-variable.woff2'],
      manifest: {
        name: 'چاپ‌یار | سرور پرینتر تحت شبکه',
        short_name: 'چاپ‌یار',
        description: 'ارسال چاپ PDF، آفیس، AutoCAD، تصویر و متن به پرینترهای شبکه',
        theme_color: '#f97316',
        background_color: '#fff7ed',
        display: 'standalone',
        dir: 'rtl',
        lang: 'fa',
        start_url: '/',
        icons: [
          {
            src: '/icon.svg',
            sizes: '192x192 512x512',
            type: 'image/svg+xml',
            purpose: 'any maskable'
          }
        ],
        share_target: {
          action: '/share-target',
          method: 'POST',
          enctype: 'multipart/form-data',
          params: {
            title: 'title',
            text: 'text',
            url: 'url',
            files: [
              {
                name: 'files',
                accept: [
                  'application/pdf',
                  'image/*',
                  'text/plain',
                  'application/msword',
                  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                  'application/vnd.ms-excel',
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                  'application/vnd.ms-powerpoint',
                  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
                  'application/rtf',
                  '.pdf',
                  '.doc',
                  '.docx',
                  '.xls',
                  '.xlsx',
                  '.ppt',
                  '.pptx',
                  '.odt',
                  '.ods',
                  '.odp',
                  '.rtf',
                  '.txt',
                  '.dwg',
                  '.dxf',
                  '.jpg',
                  '.jpeg',
                  '.png',
                  '.webp',
                  '.bmp',
                  '.gif',
                  '.tiff'
                ]
              }
            ]
          }
        }
      }
    })
  ],
  server: {
    port: 5173,
    proxy: {
      '/api': {
        target: 'http://localhost:5150',
        changeOrigin: true
      },
      '/hubs': {
        target: 'http://localhost:5150',
        changeOrigin: true,
        ws: true
      }
    }
  }
})
