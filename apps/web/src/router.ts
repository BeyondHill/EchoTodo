import { createRouter, createWebHashHistory } from 'vue-router';
import ProjectsView from './views/ProjectsView.vue';
import WorkspaceView from './views/WorkspaceView.vue';
import ReviewView from './views/ReviewView.vue';
import FocusView from './views/FocusView.vue';
import HabitsView from './views/HabitsView.vue';
import TeamsView from './views/TeamsView.vue';
export const router = createRouter({
  history:createWebHashHistory(),
  routes:[
    {path:'/',redirect:'/today'},
    {path:'/habits',component:HabitsView},
    {path:'/teams',component:TeamsView},
    {path:'/focus',component:FocusView},
    {path:'/review',component:ReviewView},
    {path:'/projects',component:ProjectsView},
    {path:'/projects/:id',component:WorkspaceView},
    {path:'/done',redirect:{path:'/all',query:{status:'done'}}},
    {path:'/:view(today|all|future|inbox|settings)',component:WorkspaceView},
    {path:'/:pathMatch(.*)*',redirect:'/today'},
  ],
});
