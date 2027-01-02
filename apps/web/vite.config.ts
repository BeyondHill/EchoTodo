import { defineConfig, loadEnv } from 'vite';
import vue from '@vitejs/plugin-vue';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '');
  return {
    plugins: [vue(), tailwindcss()],
    server: {
      proxy: {
        '/api/v1': {
          target: env.ECHOTODO_API_PROXY_TARGET || 'http://127.0.0.1:18082',
          changeOrigin: true,
        },
      },
    },
    build: {
      rollupOptions: {
        output: {
          manualChunks(id) {
            const normalized = id.replace(/\\/g, '/');
            if (normalized.endsWith('.css') || normalized.includes('.css?')) return undefined;
            if (!normalized.includes('/node_modules/')) return undefined;
            if (
              normalized.includes('/node_modules/vue/') ||
              normalized.includes('/node_modules/@vue/') ||
              normalized.includes('/node_modules/vue-router/') ||
              normalized.includes('/node_modules/pinia/')
            ) {
              return 'vendor-vue';
            }
            if (
              normalized.includes('/node_modules/lodash-es/') ||
              normalized.includes('/node_modules/lodash/') ||
              normalized.includes('/node_modules/dayjs/') ||
              normalized.includes('/node_modules/@popperjs/') ||
              normalized.includes('/node_modules/tdesign-icons-vue-next/')
            ) {
              return 'vendor-tdesign-deps';
            }
            if (normalized.includes('/node_modules/tdesign-vue-next/')) {
              return 'vendor-tdesign';
            }
            return undefined;
          },
        },
      },
    },
  };
});
