<script setup lang="ts">
import { computed } from 'vue';
import { ConfigProvider } from 'tdesign-vue-next';
import 'tdesign-vue-next/es/style/index.css';
import type { AppLocale } from '../i18n/core.ts';
import { tdesignLocaleFor } from '../i18n/tdesignLocale.ts';

const props = defineProps<{ locale: AppLocale }>();
const globalConfig = computed(() => tdesignLocaleFor(props.locale));
</script>

<template>
  <ConfigProvider :global-config="globalConfig">
    <slot />
  </ConfigProvider>
</template>
