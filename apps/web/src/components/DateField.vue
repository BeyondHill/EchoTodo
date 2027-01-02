<script setup lang="ts">
import { computed, onMounted, ref, useId } from 'vue';
import { DatePicker } from 'tdesign-vue-next';
import type { DatePickerProps } from 'tdesign-vue-next';
import { dateOutsideRange, quickDate } from '../domain/dates.ts';
import { useWorkspaceI18n } from '../i18n/workspace.ts';

const props=withDefaults(defineProps<{modelValue:string;label:string;hint?:string;min?:string;max?:string;disabled?:boolean}>(),{min:'',max:''});
const emit=defineEmits<{'update:modelValue':[value:string]}>();
const { tx } = useWorkspaceI18n();
const id=useId();
const host=ref<HTMLElement>();
const visible=ref(false);
// TDesign forwards undeclared input props to its wrapper, not the native input.
onMounted(()=>{
  const input=host.value?.querySelector('input');
  if(input){input.id=id;input.setAttribute('aria-label',props.label);if(props.hint)input.setAttribute('aria-describedby',`${id}-hint`);}
});
const disableDate:DatePickerProps['disableDate']=(date)=>dateOutsideRange(date instanceof Date?date:new Date(date),props.min,props.max);
const change:DatePickerProps['onChange']=(value)=>{emit('update:modelValue',typeof value==='string'?value:'');visible.value=false;};
function shortcut(offset:number) {const day=quickDate(offset,props.min,props.max);if(day!==null)emit('update:modelValue',day);visible.value=false;}
// Attach within the form so the existing dialog focus trap includes the calendar.
const popup=computed(()=>({attach:()=>host.value!,visible:visible.value,onVisibleChange:(value:boolean)=>visible.value=value,destroyOnClose:true,overlayClassName:'isle-date-popup',placement:'bottom-left' as const,zIndex:60,popperOptions:{modifiers:[{name:'preventOverflow',options:{padding:8}},{name:'flip',options:{padding:8}}]}}));
function escape(event:KeyboardEvent) {if(visible.value){event.stopPropagation();visible.value=false;}}
function enter(event:KeyboardEvent) {if(event.target===host.value?.querySelector('input')){event.preventDefault();visible.value=true;}}
</script>
<template>
  <div ref="host" class="field date-field" @keydown.esc="escape" @keydown.enter="enter">
    <label :for="id">{{label}}</label>
    <DatePicker :value="modelValue" value-type="YYYY-MM-DD" format="YYYY-MM-DD" :placeholder="tx('点击选择日期', 'Select date', '日付を選択', '날짜 선택')" :allow-input="false" :clearable="true" :disabled="disabled" :first-day-of-week="1" :disable-date="disableDate" :input-props="{autocomplete:'off'}" :popup-props="popup" @change="change"/>
    <div class="date-shortcuts"><button type="button" :disabled="disabled||quickDate(0,min,max)===null" @click="shortcut(0)">{{ tx('今天', 'Today', '今日', '오늘') }}</button><button type="button" :disabled="disabled||quickDate(1,min,max)===null" @click="shortcut(1)">{{ tx('明天', 'Tomorrow', '明日', '내일') }}</button><button v-if="modelValue" type="button" :disabled="disabled" @click="emit('update:modelValue','');visible=false">{{ tx('清空', 'Clear', 'クリア', '비우기') }}</button></div>
    <small v-if="hint" :id="`${id}-hint`">{{hint}}</small>
  </div>
</template>
