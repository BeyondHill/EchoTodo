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
  let unmounted = false;
  onMounted(async () => {
    await nextTick();
    if (unmounted) return;
    (dialog.value?.querySelector<HTMLElement>('input') ?? focusable()[0])?.focus();
    document.addEventListener('keydown', trap);
  });
  onUnmounted(() => {
    unmounted = true;
    document.removeEventListener('keydown', trap);
    if (previous instanceof HTMLElement && previous.isConnected) previous.focus();
  });
  return dialog;
}
