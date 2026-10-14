import { createRouter, createWebHashHistory } from 'vue-router';
import WorkspaceView from './views/WorkspaceView.vue';
import PetView from './views/PetView.vue';
import FocusView from './views/FocusView.vue';
export const router = createRouter({
  history:createWebHashHistory(),
  routes:[
    {path:'/',redirect:'/today'},
    {path:'/island',redirect:'/pet'},
    {path:'/pet',component:PetView},
    {path:'/focus',component:FocusView},
    {path:'/projects/:id',component:WorkspaceView},
    {path:'/:view(today|all|future|inbox|done|settings)',component:WorkspaceView},
    {path:'/:pathMatch(.*)*',redirect:'/today'},
  ],
});
