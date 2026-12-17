package workspace

import (
	"errors"
	"testing"
	"time"
)

func TestHabitChangesAndValidation(t *testing.T) {
	now := time.Date(2026, 12, 17, 12, 0, 0, 0, time.UTC)
	base := EmptySnapshot()

	habit := Habit{
		ID:           "habit-read",
		Title:        "每天阅读 20 分钟",
		Note:         "睡前翻几页书",
		Color:        "ocean",
		Frequency:    "daily",
		WeeklyTarget: 7,
		Status:       "active",
		Checkins:     []string{"2026-12-17", "2026-12-15"},
	}

	next, err := MergeChanges(base, ChangeSet{
		Projects: []ProjectChange{},
		Tasks:    []TaskChange{},
		Habits: []HabitChange{
			{ID: habit.ID, ExpectedVersion: 0, Value: &habit},
		},
	}, now)
	if err != nil {
		t.Fatalf("create habit failed: %v", err)
	}
	if next.RecordVersions.Habits[habit.ID] != 1 {
		t.Fatalf("expected habit version 1, got %d", next.RecordVersions.Habits[habit.ID])
	}
	if len(next.Workspace.Habits) != 1 {
		t.Fatalf("expected 1 habit, got %d", len(next.Workspace.Habits))
	}
	gotDays := next.Workspace.Habits[0].Checkins
	if len(gotDays) != 2 || gotDays[0] != "2026-12-15" || gotDays[1] != "2026-12-17" {
		t.Fatalf("expected sorted checkins, got %v", gotDays)
	}

	// Stale version must return ErrConflict.
	updated := habit
	updated.Checkins = []string{"2026-12-15", "2026-12-16", "2026-12-17"}
	if _, err := MergeChanges(next, ChangeSet{
		Projects: []ProjectChange{},
		Tasks:    []TaskChange{},
		Habits:   []HabitChange{{ID: habit.ID, ExpectedVersion: 0, Value: &updated}},
	}, now); !errors.Is(err, ErrConflict) {
		t.Fatalf("expected ErrConflict on stale habit version, got %v", err)
	}

	// Valid update increments habit version.
	checked, err := MergeChanges(next, ChangeSet{
		Projects: []ProjectChange{},
		Tasks:    []TaskChange{},
		Habits:   []HabitChange{{ID: habit.ID, ExpectedVersion: 1, Value: &updated}},
	}, now)
	if err != nil {
		t.Fatalf("update habit failed: %v", err)
	}
	if checked.RecordVersions.Habits[habit.ID] != 2 || len(checked.Workspace.Habits[0].Checkins) != 3 {
		t.Fatalf("unexpected updated habit state: v=%d checkins=%v", checked.RecordVersions.Habits[habit.ID], checked.Workspace.Habits[0].Checkins)
	}

	// Invalid enum / duplicate date rejected.
	bad := updated
	bad.Checkins = []string{"2026-12-17", "2026-12-17"}
	if _, err := MergeChanges(checked, ChangeSet{
		Projects: []ProjectChange{},
		Tasks:    []TaskChange{},
		Habits:   []HabitChange{{ID: habit.ID, ExpectedVersion: 2, Value: &bad}},
	}, now); err == nil {
		t.Fatalf("expected validation error for duplicate checkin day")
	}

	// Delete increments tombstone version and empties active habits.
	deleted, err := MergeChanges(checked, ChangeSet{
		Projects: []ProjectChange{},
		Tasks:    []TaskChange{},
		Habits:   []HabitChange{{ID: habit.ID, ExpectedVersion: 2, Value: nil}},
	}, now)
	if err != nil {
		t.Fatalf("delete habit failed: %v", err)
	}
	if deleted.RecordVersions.Habits[habit.ID] != 3 || len(deleted.Workspace.Habits) != 0 {
		t.Fatalf("expected tombstone version 3 and 0 active habits, got v=%d len=%d", deleted.RecordVersions.Habits[habit.ID], len(deleted.Workspace.Habits))
	}
}
