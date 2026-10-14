import { nextTick, onMounted, onUnmounted, ref } from 'vue';

export function useDialogFocus() {
  const dialog = ref<HTMLElement>();
  const previous = document.activeElement;
  const focusable = () => Array.from(dialog.value?.querySelectorAll<HTMLElement>('button:not(:disabled), input:not(:disabled), select:not(:disabled), textarea:not(:disabled), a[href]') ?? []).filter(el => el.getClientRects().length);
  function trap(event: KeyboardEvent) {
    if (event.key !== 'Tab') return;
    const elements = focusable();
    const first = elements[0];
    const last = elements.at(-1);
    if (!first || !last) { event.preventDefault(); return; }
    if (event.shiftKey && (document.activeElement === first || !dialog.value?.contains(document.activeElement))) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && (document.activeElement === last || !dialog.value?.contains(document.activeElement))) { event.preventDefault(); first.focus(); }
  }
  onMounted(async () => { await nextTick(); (dialog.value?.querySelector<HTMLElement>('input') ?? focusable()[0])?.focus(); document.addEventListener('keydown',trap); });
  onUnmounted(() => { document.removeEventListener('keydown',trap); if (previous instanceof HTMLElement && previous.isConnected) previous.focus(); });
  return dialog;
}
