<script setup lang="ts">
withDefaults(defineProps<{kind?:'buddy'|'plot'|'sprout';building?:'house'|'lighthouse'|'garden'}>(),{kind:'buddy',building:'house'});
</script>

<template>
  <svg class="sketch-art" viewBox="0 0 180 160" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true" focusable="false">
    <g stroke="currentColor" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round">
      <template v-if="kind==='sprout'">
        <path d="M32 113 48 101 67 108 91 99 118 107 145 102 151 126 126 139 92 136 62 140 31 128Z" fill="#f5e5b1"/>
        <path d="M88 110c4-21 8-34 3-55"/>
        <path d="M91 78c-30 2-40-17-35-32 23 0 36 10 35 32Z" fill="#cddba0"/>
        <path d="M93 62c0-23 17-36 37-33 1 23-14 36-37 33Z" fill="#dde7bc"/>
        <path d="m70 119 13 2m24-3 12-2M44 127l10 2"/>
      </template>
      <template v-else-if="kind==='buddy'">
        <ellipse cx="91" cy="146" rx="48" ry="5" fill="#eeeDE8" stroke="none"/>
        <path d="m71 130-2 13 15 1 2-14m20-1 2 14 16-1-5-14" fill="#eee9dc"/>
        <path d="M58 69C52 43 67 28 90 29c27-2 42 13 39 44l5 34c2 23-17 31-39 29-28 2-48-10-42-33Z" fill="#fffdf5"/>
        <path d="M89 29c-3-10-1-17 4-22m-3 14c-15 0-20-8-19-15 13-1 20 5 19 15Z" fill="#cfdda1"/>
        <path d="M92 19c12-16 25-14 28-9-6 12-17 16-28 9Z" fill="#dce8b8"/>
        <path d="M59 78C41 68 43 57 37 56c-9 1-6 17 1 25 5 8 11 13 19 14" fill="#fffdf5"/>
        <path d="m131 81 14-14m-16 25c14 4 22-2 21-11-1-6-7-8-12-6" fill="#fffdf5"/>
        <path d="m146 56 8-17 6 3-8 18-5 3Z" fill="#f6d884"/>
        <path d="m154 39 3-4 3 7m-14 14 6 3"/>
        <path d="M69 105c17 5 34 5 49-1l-3 13-19-2-23 3Z" fill="#f7dfa0"/>
        <path d="m110 117 5 9 6-2-5-11" fill="#f7dfa0"/>
        <path d="M78 64v3m29-3v3" stroke-width="4"/>
        <path d="M87 76q6 7 12-1"/>
        <path d="m66 76 5 1m42-2 5-1" stroke="#d8a08e" stroke-width="5"/>
        <path d="m24 139 3 5 4-10 4 9m107-3 4 3 4-7m-9-109 5-5m9 12 5 1"/>
        <path d="M23 28c6-4 10-1 9 5-3 7-10 6-12 1-1-2 0-4 3-6Z" fill="#ffe4a1" stroke-width="2"/>
        <path d="m17 19-3-3m17-4 1-4m8 16 5-2" stroke-width="2"/>
      </template>
      <template v-else>
        <path d="m13 131 3-16 6 7 2-11 7 9 5-10 5 10 7-6 4 7 8-8 5 7 7-8 5 8 10-6 6 7 8-9 6 8 9-7 4 8 8-6 7 8 7-9 7 7 7-10 5 12 7-7-1 27-30 4-29-2-33 3-31-3-23 1Z" fill="#dfE8B9"/>
        <path d="M20 144c29 4 46-2 70 0 26 2 48 0 71-2" stroke="#a1b469" stroke-width="2"/>
        <template v-if="building==='lighthouse'">
          <path d="m77 68 4-39 23 1 5 39Z" fill="#fffdf5"/>
          <path d="m81 30-4-6 33 1-6 5m-25 0V15l12-8 14 8v15" fill="#f8dfa0"/>
          <path d="m76 16 33-1m-27 34 25 1m-17-18v11"/>
          <path d="m60 28-9 4m68-3 10 3" stroke="#c2cb94"/>
        </template>
        <template v-else-if="building==='garden'">
          <path d="M91 69V44m0 14c-16 3-24-5-24-16 14-1 23 5 24 16Zm1-12c0-16 9-23 21-21 0 14-8 21-21 21Z" fill="#c9d999"/>
          <path d="m75 66 5 15 23 1 6-16Z" fill="#edcfb9"/>
          <path d="M57 58V42m-6-4c-6-10 7-14 9-5 7-5 13 6 4 8 3 8-10 11-10 3-9 2-10-9-3-6Z" fill="#f7dfa0"/>
        </template>
        <template v-else>
          <path d="m63 69 2-29 27-21 28 24-2 26Z" fill="#fffdf5"/>
          <path d="m57 42 35-28 34 29-7 7-27-22-29 20Z" fill="#eed0ba"/>
          <path d="m86 68 1-19 12-1 1 20m7-32 6 1-1 8-6-1Z" fill="#f7e4ab"/>
          <path d="m110 26 1-12 7 1-1 17"/>
        </template>
        <path d="m84 108-1 21 12-1 1-20" fill="#e9dcc0"/>
        <path d="m26 72 127 2-1 40-126-2Z" fill="#fff9e7"/>
        <path d="m30 78 118 1m-117 28 116 2" stroke="#e7d7ad" stroke-width="2"/>
        <path d="m33 132 4-5 4 5m76 0 4-6 4 4m21-3 3-7 4 7" stroke-width="2"/>
      </template>
    </g>
  </svg>
</template>

<style scoped>
.sketch-art {display:block;width:100%;height:auto;color:#353532;}
</style>
