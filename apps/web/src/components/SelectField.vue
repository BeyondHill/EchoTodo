<script setup lang="ts" generic="T extends string">
import { computed, onMounted, ref, useId } from 'vue';
import { Select } from 'tdesign-vue-next';
import type { SelectProps } from 'tdesign-vue-next';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const props=defineProps<{modelValue:T;label:string;options:{value:T;label:string;disabled?:boolean}[];disabled?:boolean;filterable?:boolean}>();
const emit=defineEmits<{'update:modelValue':[value:T]}>();
const { tx } = useWorkspaceI18n();
const id=useId();
const host=ref<HTMLElement>();
const visible=ref(false);
onMounted(()=>{
  const input=host.value?.querySelector('input');
  if(input){input.id=id;input.setAttribute('aria-label',props.label);}
});
const popup=computed(()=>({attach:()=>host.value!,destroyOnClose:true,overlayClassName:'isle-select-popup',placement:'bottom-left' as const,zIndex:60,popperOptions:{modifiers:[{name:'preventOverflow',options:{padding:8}},{name:'flip',options:{padding:8}}]}}));
const change:SelectProps['onChange']=(value)=>{
  if(typeof value==='string' && props.options.some(option=>option.value===value && !option.disabled))emit('update:modelValue',value as T);
  visible.value=false;
};
function escape(event:KeyboardEvent) {if(visible.value){event.stopPropagation();visible.value=false;}}
function enter(event:KeyboardEvent) {
  if(props.disabled || event.isComposing)return;
  event.preventDefault();
  if(!visible.value){visible.value=true;return;}
  // TDesign 1.20.9 sends Enter to onEnter, bypassing its selection keydown handler.
  host.value?.querySelector<HTMLElement>('.t-select-option__hover:not(.t-is-disabled)')?.click();
}
</script>
<template>
  <div ref="host" class="field select-field" @keydown.esc="escape" @keydown.enter="enter">
    <label :for="id">{{label}}</label>
    <Select :value="modelValue" :options="options" :disabled="disabled" :filterable="filterable" :clearable="false" :popup-props="popup" :popup-visible="visible" :placeholder="tx('请选择', 'Select…', '選択してください', '선택하세요')" :input-props="{autocomplete:'off'}" @popup-visible-change="visible=$event" @change="change"/>
  </div>
</template>
