package workspace

import (
	"fmt"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"
)

var (
	dayPattern     = regexp.MustCompile(`^[0-9]{4}-[0-9]{2}-[0-9]{2}$`)
	instantPattern = regexp.MustCompile(`^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?(Z|[+-]([01][0-9]|2[0-3]):[0-5][0-9])$`)
)

func invalid(field, reason string) error { return &ValidationError{Field: field, Reason: reason} }

func validateText(field, value string, max int, required bool) error {
	if !utf8.ValidString(value) {
		return invalid(field, "invalid_utf8")
	}
	if utf8.RuneCountInString(value) > max {
		return invalid(field, "text_too_long")
	}
	if required && strings.TrimSpace(value) == "" {
		return invalid(field, "text_required")
	}
	return nil
}

func oneOf(value string, allowed ...string) bool {
	for _, candidate := range allowed {
		if value == candidate {
			return true
		}
	}
	return false
}

func validDay(value *string) bool {
	if value == nil {
		return true
	}
	if !dayPattern.MatchString(*value) {
		return false
	}
	day, err := time.Parse("2006-01-02", *value)
	return err == nil && day.Year() > 0
}

func validInstant(value *string) bool {
	if value == nil {
		return true
	}
	if !instantPattern.MatchString(*value) {
		return false
	}
	instant, err := time.Parse(time.RFC3339Nano, *value)
	return err == nil && instant.Year() > 0
}

func sameReference(a, b *string) bool {
	if a == nil || b == nil {
		return a == nil && b == nil
	}
	return *a == *b
}

// Validate rejects invalid snapshots rather than silently fixing client state.
func Validate(state Workspace) error {
	if state.SchemaVersion != 1 {
		return invalid("workspace.schemaVersion", "schema_version")
	}
	if state.Projects == nil {
		return invalid("workspace.projects", "required_array")
	}
	if state.Tasks == nil {
		return invalid("workspace.tasks", "required_array")
	}
	if len(state.Projects) > 1000 {
		return invalid("workspace.projects", "item_limit")
	}
	if len(state.Tasks) > 5000 {
		return invalid("workspace.tasks", "item_limit")
	}
	if len(state.Habits) > 200 {
		return invalid("workspace.habits", "item_limit")
	}
	if len(state.Rewards) > 200 {
		return invalid("workspace.rewards", "item_limit")
	}
	if state.Settings.DailyEntertainmentMinutes < 0 || state.Settings.DailyEntertainmentMinutes > 720 {
		return invalid("workspace.settings.dailyEntertainmentMinutes", "range")
	}
	projects := make(map[string]Project, len(state.Projects))
	for index, project := range state.Projects {
		field := fmt.Sprintf("workspace.projects[%d]", index)
		if err := validateText(field+".id", project.ID, 128, true); err != nil {
			return err
		}
		if err := validateText(field+".title", project.Title, 200, true); err != nil {
			return err
		}
		if err := validateText(field+".description", project.Description, 10000, false); err != nil {
			return err
		}
		if _, exists := projects[project.ID]; exists {
			return invalid(field+".id", "duplicate_id")
		}
		if !oneOf(project.Status, "active", "paused", "completed", "archived") {
			return invalid(field+".status", "invalid_enum")
		}
		if !oneOf(project.Building, "house", "lighthouse", "garden") {
			return invalid(field+".building", "invalid_enum")
		}
		if project.Color != "" && !oneOf(project.Color, "ocean", "amber", "terracotta", "sage", "lavender") {
			return invalid(field+".color", "invalid_enum")
		}
		if !validDay(project.StartOn) {
			return invalid(field+".startOn", "invalid_date")
		}
		if !validDay(project.DueOn) {
			return invalid(field+".dueOn", "invalid_date")
		}
		if project.StartOn != nil && project.DueOn != nil && *project.StartOn > *project.DueOn {
			return invalid(field+".dueOn", "date_range")
		}
		if err := validateText(field+".notes", project.Notes, 10000, false); err != nil {
			return err
		}
		projects[project.ID] = project
	}
	tasks := make(map[string]Task, len(state.Tasks))
	for index, task := range state.Tasks {
		field := fmt.Sprintf("workspace.tasks[%d]", index)
		if err := validateText(field+".id", task.ID, 128, true); err != nil {
			return err
		}
		if err := validateText(field+".title", task.Title, 200, true); err != nil {
			return err
		}
		if err := validateText(field+".description", task.Description, 10000, false); err != nil {
			return err
		}
		if err := validateText(field+".nextStep", task.NextStep, 1000, false); err != nil {
			return err
		}
		if _, exists := tasks[task.ID]; exists {
			return invalid(field+".id", "duplicate_id")
		}
		if !oneOf(task.Kind, "task", "stage") {
			return invalid(field+".kind", "invalid_enum")
		}
		if !oneOf(task.Status, "todo", "doing", "done") {
			return invalid(field+".status", "invalid_enum")
		}
		if !oneOf(task.Category, "work", "study", "life", "entertainment") {
			return invalid(field+".category", "invalid_enum")
		}
		if !validDay(task.ScheduledOn) {
			return invalid(field+".scheduledOn", "invalid_date")
		}
		if !validDay(task.StartOn) {
			return invalid(field+".startOn", "invalid_date")
		}
		if !validDay(task.DueOn) {
			return invalid(field+".dueOn", "invalid_date")
		}
		if task.StartOn != nil && task.DueOn != nil && *task.StartOn > *task.DueOn {
			return invalid(field+".dueOn", "date_range")
		}
		if !validInstant(task.ReminderAt) {
			return invalid(field+".reminderAt", "invalid_timestamp")
		}
		if !validInstant(task.CompletedAt) {
			return invalid(field+".completedAt", "invalid_timestamp")
		}
		if (task.Status == "done") != (task.CompletedAt != nil) {
			return invalid(field+".completedAt", "completion_state")
		}
		if task.ProjectID != nil {
			project, exists := projects[*task.ProjectID]
			if !exists {
				return invalid(field+".projectId", "missing_project")
			}
			if project.Status == "completed" && task.Status != "done" {
				return invalid(field+".status", "completed_project")
			}
		}
		tasks[task.ID] = task
	}
	type progress struct{ total, done, nonTodo int }
	children := make(map[string]progress)
	for index, task := range state.Tasks {
		if task.ParentID == nil {
			continue
		}
		parent, exists := tasks[*task.ParentID]
		field := fmt.Sprintf("workspace.tasks[%d]", index)
		if !exists {
			return invalid(field+".parentId", "missing_parent")
		}
		if parent.ID == task.ID {
			return invalid(field+".parentId", "self_parent")
		}
		if parent.Kind != "stage" || parent.ParentID != nil {
			return invalid(field+".parentId", "invalid_parent")
		}
		if task.Kind != "task" {
			return invalid(field+".kind", "child_kind")
		}
		if !sameReference(task.ProjectID, parent.ProjectID) {
			return invalid(field+".projectId", "project_mismatch")
		}
		p := children[parent.ID]
		p.total++
		if task.Status == "done" {
			p.done++
		}
		if task.Status != "todo" {
			p.nonTodo++
		}
		children[parent.ID] = p
	}
	for index, task := range state.Tasks {
		p, exists := children[task.ID]
		if !exists {
			continue
		}
		status := "todo"
		if p.done == p.total {
			status = "done"
		} else if p.nonTodo > 0 {
			status = "doing"
		}
		if task.Status != status {
			return invalid(fmt.Sprintf("workspace.tasks[%d].status", index), "stage_status")
		}
	}
	habits := make(map[string]Habit, len(state.Habits))
	for index, habit := range state.Habits {
		field := fmt.Sprintf("workspace.habits[%d]", index)
		if err := validateText(field+".id", habit.ID, 128, true); err != nil {
			return err
		}
		if err := validateText(field+".title", habit.Title, 100, true); err != nil {
			return err
		}
		if err := validateText(field+".note", habit.Note, 500, false); err != nil {
			return err
		}
		if _, exists := habits[habit.ID]; exists {
			return invalid(field+".id", "duplicate_id")
		}
		if !oneOf(habit.Color, "ocean", "amber", "terracotta", "sage", "lavender") {
			return invalid(field+".color", "invalid_enum")
		}
		if !oneOf(habit.Frequency, "daily", "weekdays", "weekly") {
			return invalid(field+".frequency", "invalid_enum")
		}
		if habit.WeeklyTarget < 1 || habit.WeeklyTarget > 7 {
			return invalid(field+".weeklyTarget", "range")
		}
		if !oneOf(habit.Status, "active", "paused", "archived") {
			return invalid(field+".status", "invalid_enum")
		}
		if len(habit.Checkins) > 4000 {
			return invalid(field+".checkins", "item_limit")
		}
		seenDays := make(map[string]bool, len(habit.Checkins))
		for dayIndex, day := range habit.Checkins {
			d := day
			if !validDay(&d) {
				return invalid(fmt.Sprintf("%s.checkins[%d]", field, dayIndex), "invalid_date")
			}
			if seenDays[day] {
				return invalid(fmt.Sprintf("%s.checkins[%d]", field, dayIndex), "duplicate_day")
			}
			seenDays[day] = true
		}
		habits[habit.ID] = habit
	}
	rewards := make(map[string]Reward, len(state.Rewards))
	for index, reward := range state.Rewards {
		field := fmt.Sprintf("workspace.rewards[%d]", index)
		if err := validateText(field+".id", reward.ID, 128, true); err != nil {
			return err
		}
		if err := validateText(field+".title", reward.Title, 100, true); err != nil {
			return err
		}
		if err := validateText(field+".note", reward.Note, 500, false); err != nil {
			return err
		}
		if err := validateText(field+".targetTitle", reward.TargetTitle, 200, false); err != nil {
			return err
		}
		if _, exists := rewards[reward.ID]; exists {
			return invalid(field+".id", "duplicate_id")
		}
		if !oneOf(reward.TargetKind, "habit", "project") {
			return invalid(field+".targetKind", "invalid_enum")
		}
		if !oneOf(reward.Status, "active", "redeemed") {
			return invalid(field+".status", "invalid_enum")
		}
		if reward.TargetKind == "habit" {
			if reward.TargetDays == nil || *reward.TargetDays < 1 || *reward.TargetDays > 3650 {
				return invalid(field+".targetDays", "range")
			}
		} else if reward.TargetDays != nil {
			return invalid(field+".targetDays", "unexpected_value")
		}
		if reward.TargetID != nil {
			if err := validateText(field+".targetId", *reward.TargetID, 128, true); err != nil {
				return err
			}
		}
		if reward.Status == "active" {
			if reward.TargetID == nil {
				return invalid(field+".targetId", "required")
			}
			if reward.TargetKind == "habit" {
				if _, exists := habits[*reward.TargetID]; !exists {
					return invalid(field+".targetId", "missing_habit")
				}
			} else {
				if _, exists := projects[*reward.TargetID]; !exists {
					return invalid(field+".targetId", "missing_project")
				}
			}
			if reward.RedeemedOn != nil {
				return invalid(field+".redeemedOn", "unexpected_value")
			}
		} else {
			if reward.RedeemedOn == nil || !validDay(reward.RedeemedOn) {
				return invalid(field+".redeemedOn", "invalid_date")
			}
		}
		rewards[reward.ID] = reward
	}
	return nil
}
