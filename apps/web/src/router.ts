import { createRouter, createWebHashHistory } from 'vue-router';
import ProjectsView from './views/ProjectsView.vue';
import WorkspaceView from './views/WorkspaceView.vue';
import ReviewView from './views/ReviewView.vue';
import FocusView from './views/FocusView.vue';
export const router = createRouter({
  history:createWebHashHistory(),
  routes:[
    {path:'/',redirect:'/today'},
    {path:'/focus',component:FocusView},
    {path:'/review',component:ReviewView},
    {path:'/projects',component:ProjectsView},
    {path:'/projects/:id',component:WorkspaceView},
    {path:'/:view(today|all|future|inbox|done|settings)',component:WorkspaceView},
    {path:'/:pathMatch(.*)*',redirect:'/today'},
  ],
});
