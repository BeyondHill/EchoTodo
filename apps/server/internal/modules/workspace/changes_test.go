package workspace

import (
	"errors"
	"testing"
	"time"
)

func recordSnapshot() Snapshot {
	w := EmptyWorkspace()
	w.Tasks = []Task{{ID: "a", Title: "A", Kind: "task", Status: "todo", Category: "work"}, {ID: "b", Title: "B", Kind: "task", Status: "todo", Category: "life"}}
	return Snapshot{ServerRevision: 3, Workspace: w, RecordVersions: RecordVersions{Projects: map[string]uint64{}, Tasks: map[string]uint64{"a": 1, "b": 1}, Settings: 1}}
}

func TestMergeChangesIndependentRecordsAndAtomicConflict(t *testing.T) {
	base := recordSnapshot()
	a, b := base.Workspace.Tasks[0], base.Workspace.Tasks[1]
	a.Title, b.Title = "A changed", "B changed"
	first, err := MergeChanges(base, ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "a", ExpectedVersion: 1, Value: &a}}}, time.Now())
	if err != nil {
		t.Fatal(err)
	}
	second, err := MergeChanges(first, ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "b", ExpectedVersion: 1, Value: &b}}}, time.Now())
	if err != nil || second.Workspace.Tasks[0].Title != a.Title || second.Workspace.Tasks[1].Title != b.Title || second.RecordVersions.Tasks["a"] != 2 || second.RecordVersions.Tasks["b"] != 2 {
		t.Fatalf("independent change: %#v %v", second, err)
	}
	_, err = MergeChanges(first, ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "a", ExpectedVersion: 1, Value: &a}, {ID: "b", ExpectedVersion: 1, Value: &b}}}, time.Now())
	if !errors.Is(err, ErrConflict) || first.Workspace.Tasks[1].Title != "B" || base.Workspace.Tasks[0].Title != "A" {
		t.Fatalf("conflict mutated state: %v", err)
	}
}

func TestMergeChangesTombstonesRequireExplicitRestoreVersion(t *testing.T) {
	base := recordSnapshot()
	deleted, err := MergeChanges(base, ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "a", ExpectedVersion: 1}}}, time.Now())
	if err != nil || len(deleted.Workspace.Tasks) != 1 || deleted.RecordVersions.Tasks["a"] != 2 {
		t.Fatalf("delete: %#v %v", deleted, err)
	}
	a := base.Workspace.Tasks[0]
	_, err = MergeChanges(deleted, ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "a", ExpectedVersion: 0, Value: &a}}}, time.Now())
	if !errors.Is(err, ErrConflict) {
		t.Fatalf("restore without deleted version: %v", err)
	}
	restored, err := MergeChanges(deleted, ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "a", ExpectedVersion: 2, Value: &a}}}, time.Now())
	if err != nil || restored.RecordVersions.Tasks["a"] != 3 || len(restored.Workspace.Tasks) != 2 {
		t.Fatalf("restore: %#v %v", restored, err)
	}
}

func TestMergeChangesDerivesParentAndValidatesReferences(t *testing.T) {
	base := recordSnapshot()
	base.Workspace.Tasks[0].Kind = "stage"
	parent := "a"
	base.Workspace.Tasks[1].ParentID = &parent
	child := base.Workspace.Tasks[1]
	doneAt := "2026-10-11T02:00:00Z"
	child.Status, child.CompletedAt = "done", &doneAt
	merged, err := MergeChanges(base, ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "b", ExpectedVersion: 1, Value: &child}}}, time.Now())
	if err != nil || merged.Workspace.Tasks[0].Status != "done" || merged.Workspace.Tasks[0].CompletedAt == nil || merged.RecordVersions.Tasks["a"] != 2 {
		t.Fatalf("parent: %#v %v", merged, err)
	}
	_, err = MergeChanges(base, ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "a", ExpectedVersion: 1}}}, time.Now())
	if !errors.Is(err, ErrInvalidWorkspace) {
		t.Fatalf("orphan child accepted: %v", err)
	}
	revision := uint64(2)
	_, err = MergeChanges(base, ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{}, ExpectedServerRevision: &revision}, time.Now())
	if !errors.Is(err, ErrConflict) {
		t.Fatalf("whole replacement must compare revision: %v", err)
	}
}

func TestMergeChangesRejectsDuplicatesMissingArraysAndMismatchedIDs(t *testing.T) {
	base := recordSnapshot()
	a := base.Workspace.Tasks[0]
	for _, changes := range []ChangeSet{
		{},
		{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "b", ExpectedVersion: 1, Value: &a}}},
		{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "a", ExpectedVersion: 1, Value: &a}, {ID: "a", ExpectedVersion: 1, Value: &a}}},
	} {
		if _, err := MergeChanges(base, changes, time.Now()); !errors.Is(err, ErrInvalidWorkspace) {
			t.Fatalf("accepted %#v: %v", changes, err)
		}
	}
}

func TestMergeChangesDerivesParentCompletionRatherThanTrustingSubmittedTimestamp(t *testing.T) {
	base := recordSnapshot()
	base.Workspace.Tasks[0].Kind = "stage"
	parentID := "a"
	base.Workspace.Tasks[1].ParentID = &parentID
	parent, child := base.Workspace.Tasks[0], base.Workspace.Tasks[1]
	realTime, fabricatedTime := "2026-10-11T01:00:00Z", "2099-01-01T00:00:00Z"
	child.Status, child.CompletedAt = "done", &realTime
	parent.Status, parent.CompletedAt = "done", &fabricatedTime
	changes := ChangeSet{Projects: []ProjectChange{}, Tasks: []TaskChange{{ID: "a", ExpectedVersion: 1, Value: &parent}, {ID: "b", ExpectedVersion: 1, Value: &child}}}
	merged, err := MergeChanges(base, changes, time.Now())
	if err != nil || merged.Workspace.Tasks[0].CompletedAt == nil || *merged.Workspace.Tasks[0].CompletedAt != realTime {
		t.Fatalf("parent completion not derived: %#v %v", merged, err)
	}
}
