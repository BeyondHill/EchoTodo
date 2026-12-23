package workspace

import (
	"errors"
	"strings"
	"testing"
)

func ptr(s string) *string { return &s }
func validWorkspace() Workspace {
	return Workspace{SchemaVersion: 1, Projects: []Project{{ID: "p", Title: "项目", Status: "active", Building: "house"}}, Tasks: []Task{
		{ID: "stage", Title: "阶段", Kind: "stage", Status: "doing", Category: "work", ProjectID: ptr("p")},
		{ID: "child", Title: "事项", Kind: "task", Status: "doing", Category: "study", ProjectID: ptr("p"), ParentID: ptr("stage"), StartOn: ptr("2024-02-29"), DueOn: ptr("2024-03-01"), ReminderAt: ptr("2024-02-29T12:00:00.123+08:00")},
	}, Settings: Settings{DailyEntertainmentMinutes: 90}}
}

func TestValidateValidWorkspace(t *testing.T) {
	if err := Validate(validWorkspace()); err != nil {
		t.Fatal(err)
	}
	state := validWorkspace()
	state.Tasks[0].Status = "done"
	state.Tasks[1].Status = "done"
	state.Tasks[0].CompletedAt = ptr("2024-02-29T04:00:00Z")
	state.Tasks[1].CompletedAt = ptr("2024-02-29T04:00:00.12Z")
	state.Projects[0].Color = "sage"
	state.Projects[0].StartOn = ptr("2024-02-01")
	state.Projects[0].DueOn = ptr("2024-03-15")
	state.Projects[0].Notes = "项目备忘与复盘"
	state.Projects[0].Status = "completed"
	if err := Validate(state); err != nil {
		t.Fatal(err)
	}
	state = validWorkspace()
	state.Tasks[0].Status = "todo"
	state.Tasks[1].Status = "todo"
	state.Tasks[0].Title = strings.Repeat("事", 200)
	state.Tasks[1].Description = strings.Repeat("文", 10000)
	state.Tasks[1].NextStep = strings.Repeat("步", 1000)
	state.Settings.DailyEntertainmentMinutes = 720
	if err := Validate(state); err != nil {
		t.Fatal(err)
	}
	state.Tasks = state.Tasks[:1]
	state.Tasks[0].Status = "done"
	state.Tasks[0].CompletedAt = ptr("2024-02-29T12:00:00+08:00")
	if err := Validate(state); err != nil {
		t.Fatal(err)
	}
}

func TestValidateRejectsInvalidWorkspace(t *testing.T) {
	cases := map[string]func(*Workspace){
		"nil-projects":         func(w *Workspace) { w.Projects = nil },
		"nil-tasks":            func(w *Workspace) { w.Tasks = nil },
		"invalid-completed-at": func(w *Workspace) { w.Tasks[1].Status = "done"; w.Tasks[1].CompletedAt = ptr("not-a-time") },
		"stage-all-todo":       func(w *Workspace) { w.Tasks[1].Status = "todo" },
		"stage-all-done":       func(w *Workspace) { w.Tasks[1].Status = "done"; w.Tasks[1].CompletedAt = ptr("2024-02-29T12:00:00Z") },
		"schema":               func(w *Workspace) { w.SchemaVersion = 2 },
		"minutes-negative":     func(w *Workspace) { w.Settings.DailyEntertainmentMinutes = -1 },
		"minutes-too-large":    func(w *Workspace) { w.Settings.DailyEntertainmentMinutes = 721 },
		"project-duplicate":    func(w *Workspace) { w.Projects = append(w.Projects, w.Projects[0]) },
		"task-duplicate":       func(w *Workspace) { w.Tasks = append(w.Tasks, w.Tasks[0]) },
		"empty-id":             func(w *Workspace) { w.Tasks[0].ID = "" },
		"long-id":              func(w *Workspace) { w.Tasks[0].ID = strings.Repeat("a", 129) },
		"invalid-utf8":         func(w *Workspace) { w.Tasks[0].Title = string([]byte{0xff}) },
		"empty-title":          func(w *Workspace) { w.Tasks[0].Title = " \n" },
		"long-title":           func(w *Workspace) { w.Tasks[0].Title = strings.Repeat("事", 201) },
		"long-description":     func(w *Workspace) { w.Tasks[0].Description = strings.Repeat("a", 10001) },
		"long-next-step":       func(w *Workspace) { w.Tasks[0].NextStep = strings.Repeat("a", 1001) },
		"project-title":        func(w *Workspace) { w.Projects[0].Title = strings.Repeat("a", 201) },
		"project-description":  func(w *Workspace) { w.Projects[0].Description = strings.Repeat("a", 10001) },
		"project-status":       func(w *Workspace) { w.Projects[0].Status = "bad" },
		"project-color":        func(w *Workspace) { w.Projects[0].Color = "neon" },
		"project-start-date":   func(w *Workspace) { w.Projects[0].StartOn = ptr("2023-02-29") },
		"project-due-date":     func(w *Workspace) { w.Projects[0].DueOn = ptr("bad-day") },
		"project-date-order":   func(w *Workspace) { w.Projects[0].StartOn = ptr("2024-03-10"); w.Projects[0].DueOn = ptr("2024-03-01") },
		"project-notes":        func(w *Workspace) { w.Projects[0].Notes = strings.Repeat("a", 10001) },
		"building":             func(w *Workspace) { w.Projects[0].Building = "bad" },
		"task-status":          func(w *Workspace) { w.Tasks[0].Status = "bad" },
		"task-kind":            func(w *Workspace) { w.Tasks[1].Kind = "bad" },
		"category":             func(w *Workspace) { w.Tasks[0].Category = "bad" },
		"project-reference":    func(w *Workspace) { w.Tasks[0].ProjectID = ptr("missing") },
		"parent-reference":     func(w *Workspace) { w.Tasks[1].ParentID = ptr("missing") },
		"self-parent":          func(w *Workspace) { w.Tasks[1].ParentID = ptr("child") },
		"nested-stage":         func(w *Workspace) { w.Tasks[1].Kind = "stage" },
		"nested-parent":        func(w *Workspace) { w.Tasks[0].ParentID = ptr("child") },
		"non-stage-parent":     func(w *Workspace) { w.Tasks[0].Kind = "task" },
		"different-project":    func(w *Workspace) { w.Tasks[1].ProjectID = nil },
		"invalid-day":          func(w *Workspace) { w.Tasks[1].StartOn = ptr("2023-02-29") },
		"empty-day":            func(w *Workspace) { w.Tasks[1].ScheduledOn = ptr("") },
		"zero-year":            func(w *Workspace) { w.Tasks[1].DueOn = ptr("0000-01-01") },
		"date-order":           func(w *Workspace) { w.Tasks[1].DueOn = ptr("2024-02-28") },
		"timezone-required":    func(w *Workspace) { w.Tasks[1].ReminderAt = ptr("2024-02-29T12:00:00") },
		"invalid-instant":      func(w *Workspace) { w.Tasks[1].ReminderAt = ptr("2024-02-30T12:00:00Z") },
		"offset-out-of-range":  func(w *Workspace) { w.Tasks[1].ReminderAt = ptr("2024-02-29T12:00:00+24:00") },
		"comma-fraction":       func(w *Workspace) { w.Tasks[1].ReminderAt = ptr("2024-02-29T12:00:00,123Z") },
		"done-without-time":    func(w *Workspace) { w.Tasks[1].Status = "done" },
		"time-without-done":    func(w *Workspace) { w.Tasks[1].CompletedAt = ptr("2024-02-29T12:00:00Z") },
		"stage-mismatch":       func(w *Workspace) { w.Tasks[0].Status = "todo" },
		"completed-project":    func(w *Workspace) { w.Projects[0].Status = "completed" },
		"too-many-projects":    func(w *Workspace) { w.Projects = make([]Project, 1001) },
		"too-many-tasks":       func(w *Workspace) { w.Tasks = make([]Task, 5001) },
	}
	for name, mutate := range cases {
		t.Run(name, func(t *testing.T) {
			state := validWorkspace()
			mutate(&state)
			if err := Validate(state); !errors.Is(err, ErrInvalidWorkspace) {
				t.Fatalf("want invalid workspace, got %v", err)
			}
			var detail *ValidationError
			if err := Validate(state); !errors.As(err, &detail) || detail.Field == "" || detail.Reason == "" {
				t.Fatalf("want a named validation error, got %v", err)
			}
		})
	}
}

func TestValidationErrorIdentifiesFieldAndReason(t *testing.T) {
	cases := []struct {
		name, field, reason string
		mutate              func(*Workspace)
	}{
		{"date-range", "workspace.tasks[1].dueOn", "date_range", func(w *Workspace) { w.Tasks[1].DueOn = ptr("2024-02-28") }},
		{"scheduled-date", "workspace.tasks[1].scheduledOn", "invalid_date", func(w *Workspace) { w.Tasks[1].ScheduledOn = ptr("bad") }},
		{"start-date", "workspace.tasks[1].startOn", "invalid_date", func(w *Workspace) { w.Tasks[1].StartOn = ptr("2023-02-29") }},
		{"due-date", "workspace.tasks[1].dueOn", "invalid_date", func(w *Workspace) { w.Tasks[1].DueOn = ptr("0000-01-01") }},
		{"reminder", "workspace.tasks[1].reminderAt", "invalid_timestamp", func(w *Workspace) { w.Tasks[1].ReminderAt = ptr("bad") }},
		{"completion", "workspace.tasks[1].completedAt", "completion_state", func(w *Workspace) { w.Tasks[1].Status = "done" }},
		{"completed-time", "workspace.tasks[1].completedAt", "invalid_timestamp", func(w *Workspace) { w.Tasks[1].Status = "done"; w.Tasks[1].CompletedAt = ptr("bad") }},
		{"project", "workspace.tasks[1].projectId", "missing_project", func(w *Workspace) { w.Tasks[1].ProjectID = ptr("missing") }},
		{"parent", "workspace.tasks[1].parentId", "missing_parent", func(w *Workspace) { w.Tasks[1].ParentID = ptr("missing") }},
		{"project-mismatch", "workspace.tasks[1].projectId", "project_mismatch", func(w *Workspace) { w.Tasks[1].ProjectID = nil }},
		{"stage", "workspace.tasks[0].status", "stage_status", func(w *Workspace) { w.Tasks[0].Status = "todo" }},
		{"task-title", "workspace.tasks[0].title", "text_too_long", func(w *Workspace) { w.Tasks[0].Title = strings.Repeat("a", 201) }},
		{"project-enum", "workspace.projects[0].status", "invalid_enum", func(w *Workspace) { w.Projects[0].Status = "bad" }},
		{"duplicate", "workspace.tasks[2].id", "duplicate_id", func(w *Workspace) { w.Tasks = append(w.Tasks, w.Tasks[0]) }},
		{"schema", "workspace.schemaVersion", "schema_version", func(w *Workspace) { w.SchemaVersion = 2 }},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			state := validWorkspace()
			tc.mutate(&state)
			err := Validate(state)
			var detail *ValidationError
			if !errors.Is(err, ErrInvalidWorkspace) || !errors.As(err, &detail) {
				t.Fatalf("want ValidationError wrapping ErrInvalidWorkspace, got %v", err)
			}
			if detail.Field != tc.field || detail.Reason != tc.reason {
				t.Fatalf("got %s/%s, want %s/%s", detail.Field, detail.Reason, tc.field, tc.reason)
			}
		})
	}
}
