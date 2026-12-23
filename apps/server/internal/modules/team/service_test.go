package team_test

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"testing"
	"time"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/team"
)

type memTeam struct {
	id         string
	name       string
	motto      string
	inviteCode string
	ownerID    uint64
	deleted    bool
	members    map[uint64]string
	habits     []memHabit
	projects   []memProject
	checkins   map[string]map[uint64]map[string]bool            // habitID -> userID -> day
	echoes     map[string]map[uint64]map[string]map[uint64]bool // habitID -> targetUserID -> day -> fromUserID
	tasks      []memTask
	rewards    []memReward
	events     []team.TeamEchoEvent
}

type memProject struct {
	id          string
	title       string
	description string
	status      string
	color       string
	startOn     *string
	dueOn       *string
	notes       string
	createdBy   uint64
	deleted     bool
}

type memHabit struct {
	id        string
	title     string
	note      string
	color     string
	createdBy uint64
	deleted   bool
}

type memTask struct {
	id            string
	projectID     *string
	title         string
	note          string
	stageTitle    string
	status        string
	scheduledOn   *string
	dueOn         *string
	assigneeID    *uint64
	completedByID *uint64
	completedAt   *string
	createdBy     uint64
	version       uint64
	deleted       bool
}

type memReward struct {
	id           string
	title        string
	note         string
	targetKind   string
	habitID      *string
	targetCount  int
	status       string
	redeemedOn   *string
	redeemedByID *uint64
	createdBy    uint64
	deleted      bool
}

type memoryRepo struct {
	users map[uint64]string
	teams map[string]*memTeam
	seq   int
}

func newMemoryRepo() *memoryRepo {
	return &memoryRepo{
		users: map[uint64]string{
			1: "小花",
			2: "阿杰",
			3: "小红",
		},
		teams: map[string]*memTeam{},
	}
}

func (m *memoryRepo) nameOf(uid uint64) string {
	if n, ok := m.users[uid]; ok {
		return n
	}
	return fmt.Sprintf("user%d", uid)
}

func (m *memoryRepo) addEvent(t *memTeam, kind string, actor uint64, msg string) {
	m.seq++
	t.events = append([]team.TeamEchoEvent{{
		ID:          strconv.Itoa(m.seq),
		Kind:        kind,
		ActorUserID: strconv.FormatUint(actor, 10),
		ActorName:   m.nameOf(actor),
		Message:     msg,
		CreatedAt:   "2026-12-18T12:00:00Z",
	}}, t.events...)
}

func (m *memoryRepo) detailFor(t *memTeam, userID uint64, day string) (team.TeamDetail, error) {
	if t == nil || t.deleted {
		return team.TeamDetail{}, team.ErrNotFound
	}
	role, ok := t.members[userID]
	if !ok {
		return team.TeamDetail{}, team.ErrNotFound
	}
	members := []team.TeamMember{}
	for uid, r := range t.members {
		members = append(members, team.TeamMember{
			UserID:   strconv.FormatUint(uid, 10),
			Username: fmt.Sprintf("u%d", uid),
			Nickname: m.nameOf(uid),
			Role:     r,
			JoinedAt: "2026-12-18T00:00:00Z",
		})
	}
	habits := []team.TeamHabit{}
	checkedTodayUsers := map[uint64]bool{}
	habitCounts := map[string]int{}
	totalTeamCheckins := 0
	for _, h := range t.habits {
		if h.deleted {
			continue
		}
		total := 0
		myTotal := 0
		myToday := false
		todayCheckins := []team.TeamHabitCheckin{}
		for uid, days := range t.checkins[h.id] {
			total += len(days)
			if uid == userID {
				myTotal = len(days)
			}
			if days[day] {
				checkedTodayUsers[uid] = true
				if uid == userID {
					myToday = true
				}
				echoMap := t.echoes[h.id][uid][day]
				todayCheckins = append(todayCheckins, team.TeamHabitCheckin{
					UserID:     strconv.FormatUint(uid, 10),
					Username:   fmt.Sprintf("u%d", uid),
					Nickname:   m.nameOf(uid),
					Day:        day,
					EchoCount:  len(echoMap),
					EchoedByMe: echoMap[userID],
				})
			}
		}
		habitCounts[h.id] = total
		totalTeamCheckins += total
		habits = append(habits, team.TeamHabit{
			ID:             h.id,
			Title:          h.title,
			Note:           h.note,
			Color:          h.color,
			Status:         "active",
			CreatedBy:      strconv.FormatUint(h.createdBy, 10),
			TotalCheckins:  total,
			MyCheckedToday: myToday,
			MyTotalDays:    myTotal,
			TodayCheckins:  todayCheckins,
		})
	}
	projectTitleByID := map[string]string{}
	projectTotal := map[string]int{}
	projectDoing := map[string]int{}
	projectDone := map[string]int{}
	projectOverdue := map[string]int{}
	for _, pr := range t.projects {
		if !pr.deleted {
			projectTitleByID[pr.id] = pr.title
		}
	}
	tasks := []team.TeamTask{}
	pendingTasks := 0
	doneTasks := 0
	for _, tk := range t.tasks {
		if tk.deleted {
			continue
		}
		if tk.status == "done" {
			doneTasks++
		} else {
			pendingTasks++
		}
		if tk.projectID != nil {
			pid := *tk.projectID
			projectTotal[pid]++
			if tk.status == "doing" {
				projectDoing[pid]++
			} else if tk.status == "done" {
				projectDone[pid]++
			}
			if tk.status != "done" && tk.dueOn != nil && *tk.dueOn < day {
				projectOverdue[pid]++
			}
		}
		out := team.TeamTask{
			ID:          tk.id,
			ProjectID:   tk.projectID,
			Title:       tk.title,
			Note:        tk.note,
			StageTitle:  tk.stageTitle,
			Status:      tk.status,
			ScheduledOn: tk.scheduledOn,
			DueOn:       tk.dueOn,
			CompletedAt: tk.completedAt,
			CreatedBy:   strconv.FormatUint(tk.createdBy, 10),
			Version:     tk.version,
		}
		if tk.projectID != nil {
			if pt, ok := projectTitleByID[*tk.projectID]; ok {
				ptCopy := pt
				out.ProjectTitle = &ptCopy
			}
		}
		if tk.assigneeID != nil {
			s := strconv.FormatUint(*tk.assigneeID, 10)
			n := m.nameOf(*tk.assigneeID)
			out.AssigneeUserID = &s
			out.AssigneeName = &n
		}
		if tk.completedByID != nil {
			s := strconv.FormatUint(*tk.completedByID, 10)
			n := m.nameOf(*tk.completedByID)
			out.CompletedByUserID = &s
			out.CompletedByName = &n
		}
		tasks = append(tasks, out)
	}
	projects := []team.TeamProject{}
	for _, pr := range t.projects {
		if pr.deleted {
			continue
		}
		projects = append(projects, team.TeamProject{
			ID:           pr.id,
			Title:        pr.title,
			Description:  pr.description,
			Status:       pr.status,
			Color:        pr.color,
			StartOn:      pr.startOn,
			DueOn:        pr.dueOn,
			Notes:        pr.notes,
			CreatedBy:    strconv.FormatUint(pr.createdBy, 10),
			TotalTasks:   projectTotal[pr.id],
			DoingTasks:   projectDoing[pr.id],
			DoneTasks:    projectDone[pr.id],
			OverdueTasks: projectOverdue[pr.id],
		})
	}
	rewards := []team.TeamReward{}
	unlockedCount := 0
	for _, rw := range t.rewards {
		if rw.deleted {
			continue
		}
		cur := 0
		if rw.targetKind == "habit_checkins" {
			if rw.habitID != nil {
				cur = habitCounts[*rw.habitID]
			} else {
				cur = totalTeamCheckins
			}
		} else {
			cur = doneTasks
		}
		unlocked := rw.status == "redeemed" || cur >= rw.targetCount
		if rw.status == "active" && unlocked {
			unlockedCount++
		}
		var rName *string
		if rw.redeemedByID != nil {
			n := m.nameOf(*rw.redeemedByID)
			rName = &n
		}
		rewards = append(rewards, team.TeamReward{
			ID:             rw.id,
			Title:          rw.title,
			Note:           rw.note,
			TargetKind:     rw.targetKind,
			HabitID:        rw.habitID,
			TargetCount:    rw.targetCount,
			CurrentCount:   cur,
			Unlocked:       unlocked,
			Status:         rw.status,
			RedeemedOn:     rw.redeemedOn,
			RedeemedByName: rName,
			CreatedBy:      strconv.FormatUint(rw.createdBy, 10),
		})
	}
	return team.TeamDetail{
		Team: team.TeamSummary{
			ID:                  t.id,
			Name:                t.name,
			Motto:               t.motto,
			InviteCode:          t.inviteCode,
			MyRole:              role,
			MemberCount:         len(members),
			CheckedInTodayCount: len(checkedTodayUsers),
			PendingTaskCount:    pendingTasks,
			UnlockedRewardCount: unlockedCount,
		},
		Day:      day,
		Members:  members,
		Habits:   habits,
		Projects: projects,
		Tasks:    tasks,
		Rewards:  rewards,
		Echoes:   t.events,
	}, nil
}

func (m *memoryRepo) ListTeams(ctx context.Context, userID uint64, day string) ([]team.TeamSummary, error) {
	out := []team.TeamSummary{}
	for _, t := range m.teams {
		if t.deleted {
			continue
		}
		if _, ok := t.members[userID]; ok {
			d, err := m.detailFor(t, userID, day)
			if err != nil {
				return nil, err
			}
			out = append(out, d.Team)
		}
	}
	return out, nil
}

func (m *memoryRepo) ListMyTasks(ctx context.Context, userID uint64, day string) ([]team.MyTeamTaskItem, error) {
	out := []team.MyTeamTaskItem{}
	for _, t := range m.teams {
		if t.deleted {
			continue
		}
		if _, ok := t.members[userID]; !ok {
			continue
		}
		d, err := m.detailFor(t, userID, day)
		if err != nil {
			return nil, err
		}
		for _, tk := range d.Tasks {
			if tk.AssigneeUserID != nil && *tk.AssigneeUserID == strconv.FormatUint(userID, 10) {
				if tk.Status != "done" && (tk.ScheduledOn == nil || *tk.ScheduledOn <= day) {
					out = append(out, team.MyTeamTaskItem{TeamID: t.id, TeamName: t.name, Task: tk})
				}
			}
		}
	}
	return out, nil
}

func (m *memoryRepo) ListMyProjects(ctx context.Context, userID uint64, day string) ([]team.MyTeamProjectItem, error) {
	out := []team.MyTeamProjectItem{}
	for _, t := range m.teams {
		if t.deleted {
			continue
		}
		if _, ok := t.members[userID]; !ok {
			continue
		}
		d, err := m.detailFor(t, userID, day)
		if err != nil {
			return nil, err
		}
		for _, pr := range d.Projects {
			if pr.Status != "archived" {
				out = append(out, team.MyTeamProjectItem{TeamID: t.id, TeamName: t.name, Project: pr})
			}
		}
	}
	return out, nil
}

func (m *memoryRepo) GetTeamDetail(ctx context.Context, userID uint64, teamID, day string) (team.TeamDetail, error) {
	return m.detailFor(m.teams[teamID], userID, day)
}

func (m *memoryRepo) CreateTeam(ctx context.Context, userID uint64, id, name, motto, inviteCode, day string) (team.TeamDetail, error) {
	t := &memTeam{
		id:         id,
		name:       name,
		motto:      motto,
		inviteCode: inviteCode,
		ownerID:    userID,
		members:    map[uint64]string{userID: "owner"},
		checkins:   map[string]map[uint64]map[string]bool{},
		echoes:     map[string]map[uint64]map[string]map[uint64]bool{},
	}
	m.teams[id] = t
	m.addEvent(t, "joined", userID, fmt.Sprintf("创建了小队「%s」", name))
	return m.detailFor(t, userID, day)
}

func (m *memoryRepo) JoinTeam(ctx context.Context, userID uint64, inviteCode, day string) (team.TeamDetail, error) {
	for _, t := range m.teams {
		if !t.deleted && t.inviteCode == inviteCode {
			if _, ok := t.members[userID]; !ok {
				if len(t.members) >= team.MaxTeamMembers {
					return team.TeamDetail{}, team.ErrTeamFull
				}
				t.members[userID] = "member"
				m.addEvent(t, "joined", userID, fmt.Sprintf("加入了小队「%s」", t.name))
			}
			return m.detailFor(t, userID, day)
		}
	}
	return team.TeamDetail{}, team.ErrInvalidInviteCode
}

func (m *memoryRepo) UpdateTeam(ctx context.Context, userID uint64, teamID, name, motto, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if t.members[userID] != "owner" {
		return team.TeamDetail{}, team.ErrForbidden
	}
	t.name = name
	t.motto = motto
	return m.detailFor(t, userID, day)
}

func (m *memoryRepo) RotateInviteCode(ctx context.Context, userID uint64, teamID, newCode, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if t.members[userID] != "owner" {
		return team.TeamDetail{}, team.ErrForbidden
	}
	t.inviteCode = newCode
	return m.detailFor(t, userID, day)
}

func (m *memoryRepo) LeaveTeam(ctx context.Context, userID uint64, teamID string) error {
	t := m.teams[teamID]
	if t == nil || t.deleted {
		return team.ErrNotFound
	}
	role, ok := t.members[userID]
	if !ok {
		return team.ErrNotFound
	}
	if role == "owner" {
		if len(t.members) > 1 {
			return team.ErrOwnerCannotLeave
		}
		t.deleted = true
		return nil
	}
	delete(t.members, userID)
	return nil
}

func (m *memoryRepo) DeleteTeam(ctx context.Context, userID uint64, teamID string) error {
	t := m.teams[teamID]
	if t == nil || t.deleted {
		return team.ErrNotFound
	}
	if t.members[userID] != "owner" {
		return team.ErrForbidden
	}
	t.deleted = true
	return nil
}

func (m *memoryRepo) RemoveMember(ctx context.Context, userID uint64, teamID string, targetUserID uint64, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if t.members[userID] != "owner" {
		return team.TeamDetail{}, team.ErrForbidden
	}
	delete(t.members, targetUserID)
	return m.detailFor(t, userID, day)
}

func (m *memoryRepo) CreateHabit(ctx context.Context, userID uint64, teamID, habitID, title, note, color, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted || t.members[userID] == "" {
		return team.TeamDetail{}, team.ErrNotFound
	}
	t.habits = append(t.habits, memHabit{id: habitID, title: title, note: note, color: color, createdBy: userID})
	return m.detailFor(t, userID, day)
}

func (m *memoryRepo) DeleteHabit(ctx context.Context, userID uint64, teamID, habitID, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted {
		return team.TeamDetail{}, team.ErrNotFound
	}
	role := t.members[userID]
	for i := range t.habits {
		if t.habits[i].id == habitID && !t.habits[i].deleted {
			if role != "owner" && t.habits[i].createdBy != userID {
				return team.TeamDetail{}, team.ErrForbidden
			}
			t.habits[i].deleted = true
			return m.detailFor(t, userID, day)
		}
	}
	return team.TeamDetail{}, team.ErrNotFound
}

func (m *memoryRepo) CheckInHabit(ctx context.Context, userID uint64, teamID, habitID, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted || t.members[userID] == "" {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if t.checkins[habitID] == nil {
		t.checkins[habitID] = map[uint64]map[string]bool{}
	}
	if t.checkins[habitID][userID] == nil {
		t.checkins[habitID][userID] = map[string]bool{}
	}
	if !t.checkins[habitID][userID][day] {
		t.checkins[habitID][userID][day] = true
		m.addEvent(t, "checkin", userID, "点亮了打卡")
	}
	return m.detailFor(t, userID, day)
}

func (m *memoryRepo) EchoHabitCheckin(ctx context.Context, userID uint64, teamID, habitID string, targetUserID uint64, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted || t.members[userID] == "" {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if !t.checkins[habitID][targetUserID][day] {
		return team.TeamDetail{}, team.ErrCheckinNotFound
	}
	if t.echoes[habitID] == nil {
		t.echoes[habitID] = map[uint64]map[string]map[uint64]bool{}
	}
	if t.echoes[habitID][targetUserID] == nil {
		t.echoes[habitID][targetUserID] = map[string]map[uint64]bool{}
	}
	if t.echoes[habitID][targetUserID][day] == nil {
		t.echoes[habitID][targetUserID][day] = map[uint64]bool{}
	}
	if !t.echoes[habitID][targetUserID][day][userID] {
		t.echoes[habitID][targetUserID][day][userID] = true
		m.addEvent(t, "echo", userID, "送出了回响")
	}
	return m.detailFor(t, userID, day)
}

func (m *memoryRepo) CreateProject(ctx context.Context, userID uint64, teamID, projectID string, input team.CreateProjectInput, initialTaskIDs []string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted || t.members[userID] == "" {
		return team.TeamDetail{}, team.ErrNotFound
	}
	t.projects = append(t.projects, memProject{
		id:          projectID,
		title:       input.Title,
		description: input.Description,
		status:      "active",
		color:       input.Color,
		startOn:     input.StartOn,
		dueOn:       input.DueOn,
		notes:       input.Notes,
		createdBy:   userID,
	})
	for i, initTask := range input.InitialTasks {
		pid := projectID
		st := initTask.Status
		if st == "" {
			st = "todo"
		}
		mt := memTask{
			id:         initialTaskIDs[i],
			projectID:  &pid,
			title:      initTask.Title,
			stageTitle: initTask.StageTitle,
			status:     st,
			dueOn:      initTask.DueOn,
			createdBy:  userID,
			version:    1,
		}
		if st == "done" {
			u := userID
			ts := "2026-12-23T10:00:00Z"
			mt.completedByID = &u
			mt.completedAt = &ts
		}
		t.tasks = append(t.tasks, mt)
	}
	m.addEvent(t, "project_created", userID, fmt.Sprintf("新建了协作项目「%s」", input.Title))
	return m.detailFor(t, userID, input.Day)
}

func (m *memoryRepo) UpdateProject(ctx context.Context, userID uint64, teamID, projectID string, input team.UpdateProjectInput) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted || t.members[userID] == "" {
		return team.TeamDetail{}, team.ErrNotFound
	}
	for i := range t.projects {
		pr := &t.projects[i]
		if pr.id != projectID || pr.deleted {
			continue
		}
		if input.Title != nil {
			pr.title = *input.Title
		}
		if input.Description != nil {
			pr.description = *input.Description
		}
		if input.Color != nil {
			pr.color = *input.Color
		}
		if input.Notes != nil {
			pr.notes = *input.Notes
		}
		if input.ClearStartOn {
			pr.startOn = nil
		} else if input.StartOn != nil {
			pr.startOn = input.StartOn
		}
		if input.ClearDueOn {
			pr.dueOn = nil
		} else if input.DueOn != nil {
			pr.dueOn = input.DueOn
		}
		if pr.startOn != nil && pr.dueOn != nil && *pr.dueOn < *pr.startOn {
			return team.TeamDetail{}, &team.ValidationError{Field: "dueOn", Reason: "date_range", Message: "截止日期不能早于开始日期"}
		}
		if input.Status != nil {
			if *input.Status == "completed" {
				for _, tk := range t.tasks {
					if !tk.deleted && tk.projectID != nil && *tk.projectID == projectID && tk.status != "done" {
						return team.TeamDetail{}, &team.ValidationError{Field: "status", Reason: "open_tasks", Message: "项目还有未完成的任务，无法标记为已完成"}
					}
				}
			}
			pr.status = *input.Status
		}
		return m.detailFor(t, userID, input.Day)
	}
	return team.TeamDetail{}, team.ErrNotFound
}

func (m *memoryRepo) DeleteProject(ctx context.Context, userID uint64, teamID, projectID, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted {
		return team.TeamDetail{}, team.ErrNotFound
	}
	role := t.members[userID]
	for i := range t.projects {
		if t.projects[i].id == projectID && !t.projects[i].deleted {
			if role != "owner" && t.projects[i].createdBy != userID {
				return team.TeamDetail{}, team.ErrForbidden
			}
			t.projects[i].deleted = true
			for j := range t.tasks {
				if t.tasks[j].projectID != nil && *t.tasks[j].projectID == projectID {
					t.tasks[j].projectID = nil
				}
			}
			return m.detailFor(t, userID, day)
		}
	}
	return team.TeamDetail{}, team.ErrNotFound
}

func (m *memoryRepo) CreateTask(ctx context.Context, userID uint64, teamID, taskID string, input team.CreateTaskInput) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted || t.members[userID] == "" {
		return team.TeamDetail{}, team.ErrNotFound
	}
	if input.ProjectID != nil {
		found := false
		for _, pr := range t.projects {
			if !pr.deleted && pr.id == *input.ProjectID {
				found = true
				break
			}
		}
		if !found {
			return team.TeamDetail{}, &team.ValidationError{Field: "projectId", Reason: "missing_project", Message: "所选协作项目不存在"}
		}
	}
	var assignee *uint64
	if input.AssignToMe {
		u := userID
		assignee = &u
	}
	t.tasks = append(t.tasks, memTask{
		id:          taskID,
		projectID:   input.ProjectID,
		title:       input.Title,
		note:        input.Note,
		stageTitle:  input.StageTitle,
		status:      "todo",
		scheduledOn: input.ScheduledOn,
		dueOn:       input.DueOn,
		assigneeID:  assignee,
		createdBy:   userID,
		version:     1,
	})
	return m.detailFor(t, userID, input.Day)
}

func (m *memoryRepo) UpdateTask(ctx context.Context, userID uint64, teamID, taskID string, input team.UpdateTaskInput) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted || t.members[userID] == "" {
		return team.TeamDetail{}, team.ErrNotFound
	}
	for i := range t.tasks {
		tk := &t.tasks[i]
		if tk.id != taskID || tk.deleted {
			continue
		}
		if input.Title != nil {
			tk.title = *input.Title
		}
		if input.Note != nil {
			tk.note = *input.Note
		}
		if input.StageTitle != nil {
			tk.stageTitle = *input.StageTitle
		}
		if input.ClearProjectID {
			tk.projectID = nil
		} else if input.ProjectID != nil {
			tk.projectID = input.ProjectID
		}
		if input.ClearScheduledOn {
			tk.scheduledOn = nil
		} else if input.ScheduledOn != nil {
			tk.scheduledOn = input.ScheduledOn
		}
		if input.ClearDueOn {
			tk.dueOn = nil
		} else if input.DueOn != nil {
			tk.dueOn = input.DueOn
		}
		if input.Claim {
			u := userID
			tk.assigneeID = &u
		} else if input.Unclaim {
			tk.assigneeID = nil
		}
		if input.Status != nil {
			becameDone := tk.status != "done" && *input.Status == "done"
			tk.status = *input.Status
			if tk.status == "done" {
				u := userID
				ts := "2026-12-18T12:00:00Z"
				tk.completedByID = &u
				tk.completedAt = &ts
				if becameDone {
					m.addEvent(t, "task_done", userID, fmt.Sprintf("完成了「%s」", tk.title))
				}
			} else {
				tk.completedByID = nil
				tk.completedAt = nil
			}
		}
		tk.version++
		return m.detailFor(t, userID, input.Day)
	}
	return team.TeamDetail{}, team.ErrNotFound
}

func (m *memoryRepo) DeleteTask(ctx context.Context, userID uint64, teamID, taskID, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted {
		return team.TeamDetail{}, team.ErrNotFound
	}
	role := t.members[userID]
	for i := range t.tasks {
		if t.tasks[i].id == taskID && !t.tasks[i].deleted {
			if role != "owner" && t.tasks[i].createdBy != userID {
				return team.TeamDetail{}, team.ErrForbidden
			}
			t.tasks[i].deleted = true
			return m.detailFor(t, userID, day)
		}
	}
	return team.TeamDetail{}, team.ErrNotFound
}

func (m *memoryRepo) CreateReward(ctx context.Context, userID uint64, teamID, rewardID, title, note, targetKind string, habitID *string, targetCount int, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted || t.members[userID] == "" {
		return team.TeamDetail{}, team.ErrNotFound
	}
	t.rewards = append(t.rewards, memReward{
		id:          rewardID,
		title:       title,
		note:        note,
		targetKind:  targetKind,
		habitID:     habitID,
		targetCount: targetCount,
		status:      "active",
		createdBy:   userID,
	})
	return m.detailFor(t, userID, day)
}

func (m *memoryRepo) RedeemReward(ctx context.Context, userID uint64, teamID, rewardID, day string, note *string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted || t.members[userID] == "" {
		return team.TeamDetail{}, team.ErrNotFound
	}
	d, err := m.detailFor(t, userID, day)
	if err != nil {
		return team.TeamDetail{}, err
	}
	for _, rw := range d.Rewards {
		if rw.ID != rewardID {
			continue
		}
		if rw.Status == "redeemed" {
			return team.TeamDetail{}, team.ErrRewardAlreadyRedeemed
		}
		if !rw.Unlocked {
			return team.TeamDetail{}, team.ErrRewardNotUnlocked
		}
		for i := range t.rewards {
			if t.rewards[i].id == rewardID {
				t.rewards[i].status = "redeemed"
				rd := day
				u := userID
				t.rewards[i].redeemedOn = &rd
				t.rewards[i].redeemedByID = &u
				if note != nil {
					t.rewards[i].note = *note
				}
				m.addEvent(t, "reward_redeemed", userID, fmt.Sprintf("全队兑现了心愿「%s」", t.rewards[i].title))
				return m.detailFor(t, userID, day)
			}
		}
	}
	return team.TeamDetail{}, team.ErrNotFound
}

func (m *memoryRepo) DeleteReward(ctx context.Context, userID uint64, teamID, rewardID, day string) (team.TeamDetail, error) {
	t := m.teams[teamID]
	if t == nil || t.deleted {
		return team.TeamDetail{}, team.ErrNotFound
	}
	role := t.members[userID]
	for i := range t.rewards {
		if t.rewards[i].id == rewardID && !t.rewards[i].deleted {
			if role != "owner" && t.rewards[i].createdBy != userID {
				return team.TeamDetail{}, team.ErrForbidden
			}
			t.rewards[i].deleted = true
			return m.detailFor(t, userID, day)
		}
	}
	return team.TeamDetail{}, team.ErrNotFound
}

func TestTeamFullLifecycleCheckinTasksAndRewards(t *testing.T) {
	ctx := context.Background()
	fixedNow := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	svc := team.NewService(newMemoryRepo()).WithClock(func() time.Time { return fixedNow })

	// 1. Create team & join via ECHO- prefixed invite code
	detail, err := svc.CreateTeam(ctx, 1, team.CreateTeamInput{
		Name:  "早起打卡小分队",
		Motto: "念念不忘，必有回响",
		Day:   "2026-12-18",
	})
	if err != nil {
		t.Fatalf("create team: %v", err)
	}
	if detail.Team.MyRole != "owner" || len(detail.Team.InviteCode) != 6 {
		t.Fatalf("unexpected team summary: %+v", detail.Team)
	}

	joined, err := svc.JoinTeam(ctx, 2, "ECHO-"+detail.Team.InviteCode, "2026-12-18")
	if err != nil {
		t.Fatalf("join team: %v", err)
	}
	if joined.Team.MemberCount != 2 || joined.Team.MyRole != "member" {
		t.Fatalf("unexpected joined detail: %+v", joined.Team)
	}

	// 2. Team habit + today-only check-in + teammate echo
	detail, err = svc.CreateHabit(ctx, 1, detail.Team.ID, team.CreateHabitInput{
		Title: "早起喝温水",
		Color: "sage",
		Day:   "2026-12-18",
	})
	if err != nil {
		t.Fatalf("create habit: %v", err)
	}
	habitID := detail.Habits[0].ID

	// Reject historical backfill
	if _, err := svc.CheckInHabit(ctx, 1, detail.Team.ID, habitID, "2026-12-10"); !errors.Is(err, team.ErrNotToday) {
		t.Fatalf("expected ErrNotToday, got %v", err)
	}
	// Both members check in today
	detail, err = svc.CheckInHabit(ctx, 1, detail.Team.ID, habitID, "2026-12-18")
	if err != nil {
		t.Fatalf("user 1 checkin: %v", err)
	}
	detail, err = svc.CheckInHabit(ctx, 2, detail.Team.ID, habitID, "2026-12-18")
	if err != nil {
		t.Fatalf("user 2 checkin: %v", err)
	}
	if detail.Team.CheckedInTodayCount != 2 || detail.Habits[0].TotalCheckins != 2 {
		t.Fatalf("expected 2 checkins today, got %+v", detail.Habits[0])
	}

	// Cannot echo self; teammate can echo user 1
	if _, err := svc.EchoHabitCheckin(ctx, 2, detail.Team.ID, habitID, 2, "2026-12-18"); !errors.Is(err, team.ErrCannotEchoSelf) {
		t.Fatalf("expected ErrCannotEchoSelf, got %v", err)
	}
	detail, err = svc.EchoHabitCheckin(ctx, 2, detail.Team.ID, habitID, 1, "2026-12-18")
	if err != nil {
		t.Fatalf("echo teammate: %v", err)
	}
	foundEcho := false
	for _, c := range detail.Habits[0].TodayCheckins {
		if c.UserID == "1" && c.EchoCount == 1 && c.EchoedByMe {
			foundEcho = true
		}
	}
	if !foundEcho {
		t.Fatalf("expected echo count 1 on user 1 checkin: %+v", detail.Habits[0].TodayCheckins)
	}

	// 3. Shared task claim + my-tasks + complete
	sched := "2026-12-18"
	detail, err = svc.CreateTask(ctx, 1, detail.Team.ID, team.CreateTaskInput{
		Title:       "订周末露营营地",
		ScheduledOn: &sched,
		Day:         "2026-12-18",
	})
	if err != nil {
		t.Fatalf("create task: %v", err)
	}
	taskID := detail.Tasks[0].ID

	detail, err = svc.UpdateTask(ctx, 2, detail.Team.ID, taskID, team.UpdateTaskInput{
		Claim: true,
		Day:   "2026-12-18",
	})
	if err != nil {
		t.Fatalf("claim task: %v", err)
	}
	myTasks, err := svc.ListMyTasks(ctx, 2, "2026-12-18")
	if err != nil || len(myTasks) != 1 || myTasks[0].Task.ID != taskID {
		t.Fatalf("expected 1 my team task, got %+v, err=%v", myTasks, err)
	}

	doneStatus := "done"
	detail, err = svc.UpdateTask(ctx, 2, detail.Team.ID, taskID, team.UpdateTaskInput{
		Status: &doneStatus,
		Day:    "2026-12-18",
	})
	if err != nil {
		t.Fatalf("complete task: %v", err)
	}
	if detail.Tasks[0].Status != "done" || detail.Team.PendingTaskCount != 0 {
		t.Fatalf("expected task done, got %+v", detail.Tasks[0])
	}

	// 4. Team reward unlocked by habit checkins & irreversible redeem
	detail, err = svc.CreateReward(ctx, 1, detail.Team.ID, team.CreateRewardInput{
		Title:       "周末一起吃顿火锅",
		TargetKind:  "habit_checkins",
		HabitID:     &habitID,
		TargetCount: 3,
		Day:         "2026-12-18",
	})
	if err != nil {
		t.Fatalf("create reward: %v", err)
	}
	rewardID := detail.Rewards[0].ID
	if detail.Rewards[0].Unlocked {
		t.Fatalf("expected reward locked at 2/3")
	}
	if _, err := svc.RedeemReward(ctx, 1, detail.Team.ID, rewardID, team.RedeemRewardInput{Day: "2026-12-18"}); !errors.Is(err, team.ErrRewardNotUnlocked) {
		t.Fatalf("expected ErrRewardNotUnlocked, got %v", err)
	}

	// Add 3rd member and check in -> unlocks 3/3!
	if _, err := svc.JoinTeam(ctx, 3, detail.Team.InviteCode, "2026-12-18"); err != nil {
		t.Fatalf("user 3 join: %v", err)
	}
	detail, err = svc.CheckInHabit(ctx, 3, detail.Team.ID, habitID, "2026-12-18")
	if err != nil {
		t.Fatalf("user 3 checkin: %v", err)
	}
	if !detail.Rewards[0].Unlocked || detail.Team.UnlockedRewardCount != 1 {
		t.Fatalf("expected reward unlocked at 3/3: %+v", detail.Rewards[0])
	}
	note := "吃到了超满足！"
	detail, err = svc.RedeemReward(ctx, 1, detail.Team.ID, rewardID, team.RedeemRewardInput{Day: "2026-12-18", Note: &note})
	if err != nil {
		t.Fatalf("redeem reward: %v", err)
	}
	if detail.Rewards[0].Status != "redeemed" || detail.Rewards[0].Note != note {
		t.Fatalf("unexpected redeemed reward: %+v", detail.Rewards[0])
	}
	if _, err := svc.RedeemReward(ctx, 2, detail.Team.ID, rewardID, team.RedeemRewardInput{Day: "2026-12-18"}); !errors.Is(err, team.ErrRewardAlreadyRedeemed) {
		t.Fatalf("expected ErrRewardAlreadyRedeemed, got %v", err)
	}

	// 5. Owner cannot leave while members exist; member can leave
	if err := svc.LeaveTeam(ctx, 1, detail.Team.ID); !errors.Is(err, team.ErrOwnerCannotLeave) {
		t.Fatalf("expected ErrOwnerCannotLeave, got %v", err)
	}
	if err := svc.LeaveTeam(ctx, 3, detail.Team.ID); err != nil {
		t.Fatalf("member leave: %v", err)
	}
}

func TestTeamProjectsKanbanAndLifecycle(t *testing.T) {
	ctx := context.Background()
	fixedNow := time.Date(2026, 12, 23, 10, 0, 0, 0, time.UTC)
	svc := team.NewService(newMemoryRepo()).WithClock(func() time.Time { return fixedNow })

	detail, err := svc.CreateTeam(ctx, 1, team.CreateTeamInput{
		Name: "冬日上线小队",
		Day:  "2026-12-23",
	})
	if err != nil {
		t.Fatalf("create team: %v", err)
	}
	if _, err := svc.JoinTeam(ctx, 2, detail.Team.InviteCode, "2026-12-23"); err != nil {
		t.Fatalf("join team: %v", err)
	}

	start := "2026-12-23"
	due := "2026-12-30"
	detail, err = svc.CreateProject(ctx, 1, detail.Team.ID, team.CreateProjectInput{
		Title:       "v2.0 发布冲刺",
		Description: "联合完成看板与小队项目",
		Color:       "sage",
		StartOn:     &start,
		DueOn:       &due,
		Notes:       "每周五同步一次进展",
		InitialTasks: []team.InitialProjectTask{
			{Title: "确认接口契约", StageTitle: "需求与设计"},
			{Title: "完成前端页面", StageTitle: "开发实现"},
		},
		Day: "2026-12-23",
	})
	if err != nil {
		t.Fatalf("create project: %v", err)
	}
	if len(detail.Projects) != 1 || detail.Projects[0].Status != "active" {
		t.Fatalf("expected 1 active project, got %+v", detail.Projects)
	}
	projectID := detail.Projects[0].ID
	if detail.Projects[0].TotalTasks != 2 || len(detail.Tasks) != 2 {
		t.Fatalf("expected 2 initial tasks, got %+v", detail.Projects[0])
	}

	// Cross-team my-projects feed
	myProjects, err := svc.ListMyProjects(ctx, 2, "2026-12-23")
	if err != nil || len(myProjects) != 1 || myProjects[0].Project.ID != projectID {
		t.Fatalf("expected 1 my team project, got %+v, err=%v", myProjects, err)
	}

	// Move first task to doing & claim, verify doingTasks count and ListMyTasks includes doing
	doing := "doing"
	t1ID := detail.Tasks[0].ID
	t2ID := detail.Tasks[1].ID
	detail, err = svc.UpdateTask(ctx, 2, detail.Team.ID, t1ID, team.UpdateTaskInput{
		Status: &doing,
		Claim:  true,
		Day:    "2026-12-23",
	})
	if err != nil {
		t.Fatalf("move task to doing: %v", err)
	}
	if detail.Projects[0].DoingTasks != 1 || detail.Team.PendingTaskCount != 2 {
		t.Fatalf("expected 1 doing task and 2 pending, got proj=%+v team=%+v", detail.Projects[0], detail.Team)
	}
	myTasks, err := svc.ListMyTasks(ctx, 2, "2026-12-23")
	if err != nil || len(myTasks) != 1 || myTasks[0].Task.Status != "doing" {
		t.Fatalf("expected doing task in myTasks, got %+v, err=%v", myTasks, err)
	}

	// Cannot complete project while tasks are still open
	completed := "completed"
	var verr *team.ValidationError
	if _, err := svc.UpdateProject(ctx, 1, detail.Team.ID, projectID, team.UpdateProjectInput{
		Status: &completed,
		Day:    "2026-12-23",
	}); !errors.As(err, &verr) || verr.Reason != "open_tasks" {
		t.Fatalf("expected ValidationError(open_tasks) when completing project with open tasks, got %v", err)
	}

	// Complete both tasks then complete project
	done := "done"
	if _, err := svc.UpdateTask(ctx, 2, detail.Team.ID, t1ID, team.UpdateTaskInput{Status: &done, Day: "2026-12-23"}); err != nil {
		t.Fatalf("complete t1: %v", err)
	}
	if _, err := svc.UpdateTask(ctx, 1, detail.Team.ID, t2ID, team.UpdateTaskInput{Status: &done, Day: "2026-12-23"}); err != nil {
		t.Fatalf("complete t2: %v", err)
	}
	retro := "如期完成发布，节奏很舒服。"
	detail, err = svc.UpdateProject(ctx, 1, detail.Team.ID, projectID, team.UpdateProjectInput{
		Status: &completed,
		Notes:  &retro,
		Day:    "2026-12-23",
	})
	if err != nil {
		t.Fatalf("complete project: %v", err)
	}
	if detail.Projects[0].Status != "completed" || detail.Projects[0].DoneTasks != 2 || detail.Projects[0].Notes != retro {
		t.Fatalf("unexpected completed project: %+v", detail.Projects[0])
	}

	// Member cannot delete project created by owner; owner can delete & unbind tasks
	if _, err := svc.DeleteProject(ctx, 2, detail.Team.ID, projectID, "2026-12-23"); !errors.Is(err, team.ErrForbidden) {
		t.Fatalf("expected ErrForbidden for non-creator delete, got %v", err)
	}
	detail, err = svc.DeleteProject(ctx, 1, detail.Team.ID, projectID, "2026-12-23")
	if err != nil {
		t.Fatalf("delete project: %v", err)
	}
	if len(detail.Projects) != 0 || detail.Tasks[0].ProjectID != nil {
		t.Fatalf("expected project deleted and tasks unbound, got projects=%+v tasks=%+v", detail.Projects, detail.Tasks)
	}
}
