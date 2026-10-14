package workspace

import (
	"context"
	"encoding/json"
	"errors"
	"sync"
	"testing"
)

// memoryStore replaces only external storage, not workspace validation.
// Its CAS tests exercise service behavior; they are not MySQL integration tests.
type memoryStore struct {
	mu        sync.Mutex
	snapshots map[uint64]Snapshot
	fail      error
}

func newMemoryStore() *memoryStore { return &memoryStore{snapshots: map[uint64]Snapshot{}} }
func cloneSnapshot(s Snapshot) Snapshot {
	b, _ := json.Marshal(s)
	var c Snapshot
	_ = json.Unmarshal(b, &c)
	return c
}
func (m *memoryStore) Load(_ context.Context, id uint64) (Snapshot, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	s, ok := m.snapshots[id]
	if !ok {
		return Snapshot{}, ErrNotFound
	}
	return cloneSnapshot(s), nil
}
func (m *memoryStore) Save(_ context.Context, id, expected uint64, w Workspace) (Snapshot, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.fail != nil {
		return Snapshot{}, m.fail
	}
	s := m.snapshots[id]
	if s.ServerRevision != expected {
		return Snapshot{}, ErrConflict
	}
	saved := cloneSnapshot(Snapshot{ServerRevision: expected + 1, Workspace: w})
	m.snapshots[id] = saved
	return cloneSnapshot(saved), nil
}

func TestServiceLoadEmptyAndSave(t *testing.T) {
	ctx := context.Background()
	service := NewService(newMemoryStore())
	empty, err := service.Load(ctx, 1)
	if err != nil || empty.ServerRevision != 0 || empty.Workspace.SchemaVersion != 1 || empty.Workspace.Projects == nil || empty.Workspace.Tasks == nil || empty.Workspace.Settings.DailyEntertainmentMinutes != 90 {
		t.Fatalf("invalid empty snapshot: %#v, %v", empty, err)
	}
	saved, err := service.Save(ctx, 1, 0, validWorkspace())
	if err != nil || saved.ServerRevision != 1 || saved.Workspace.Tasks[1].Title != "事项" {
		t.Fatalf("save: %#v %v", saved, err)
	}
	loaded, err := service.Load(ctx, 1)
	if err != nil || loaded.ServerRevision != 1 || len(loaded.Workspace.Tasks) != 2 {
		t.Fatalf("load: %#v %v", loaded, err)
	}
	other, err := service.Load(ctx, 2)
	if err != nil || other.ServerRevision != 0 || len(other.Workspace.Tasks) != 0 {
		t.Fatalf("user isolation: %#v %v", other, err)
	}
	_, err = service.Save(ctx, 1, 0, validWorkspace())
	if !errors.Is(err, ErrConflict) {
		t.Fatalf("old revision: %v", err)
	}
}

func TestServiceInvalidAndFailedSavePreserveSnapshot(t *testing.T) {
	ctx := context.Background()
	store := newMemoryStore()
	service := NewService(store)
	_, err := service.Save(ctx, 1, 0, validWorkspace())
	if err != nil {
		t.Fatal(err)
	}
	bad := validWorkspace()
	bad.Tasks[0].Status = "bad"
	if _, err = service.Save(ctx, 1, 1, bad); !errors.Is(err, ErrInvalidWorkspace) {
		t.Fatalf("invalid save: %v", err)
	}
	store.fail = errors.New("disk unavailable")
	candidate := validWorkspace()
	candidate.Tasks[1].Title = "未保存"
	if _, err = service.Save(ctx, 1, 1, candidate); !errors.Is(err, store.fail) {
		t.Fatalf("failed save: %v", err)
	}
	loaded, err := service.Load(ctx, 1)
	if err != nil || loaded.ServerRevision != 1 || loaded.Workspace.Tasks[1].Title != "事项" {
		t.Fatalf("saved state was changed: %#v %v", loaded, err)
	}
}

func TestServiceRevisionLimit(t *testing.T) {
	service := NewService(newMemoryStore())
	for _, revision := range []uint64{9007199254740991, 9007199254740992} {
		if _, err := service.Save(context.Background(), 1, revision, validWorkspace()); !errors.Is(err, ErrInvalidWorkspace) {
			t.Fatalf("revision %d: %v", revision, err)
		}
		_, err := service.Save(context.Background(), 1, revision, validWorkspace())
		var detail *ValidationError
		if !errors.As(err, &detail) || detail.Field != "expectedServerRevision" || detail.Reason != "revision_limit" {
			t.Fatalf("revision validation detail: %v", err)
		}
	}
}

func TestServiceConcurrentCAS(t *testing.T) {
	for _, initial := range []uint64{0, 1} {
		t.Run(map[uint64]string{0: "initialize", 1: "update"}[initial], func(t *testing.T) {
			ctx := context.Background()
			service := NewService(newMemoryStore())
			if initial == 1 {
				if _, err := service.Save(ctx, 1, 0, validWorkspace()); err != nil {
					t.Fatal(err)
				}
			}
			start := make(chan struct{})
			results := make(chan error, 2)
			for i := 0; i < 2; i++ {
				go func() { <-start; _, err := service.Save(ctx, 1, initial, validWorkspace()); results <- err }()
			}
			close(start)
			success, conflict := 0, 0
			for i := 0; i < 2; i++ {
				err := <-results
				switch {
				case err == nil:
					success++
				case errors.Is(err, ErrConflict):
					conflict++
				default:
					t.Fatal(err)
				}
			}
			if success != 1 || conflict != 1 {
				t.Fatalf("success=%d conflict=%d", success, conflict)
			}
			loaded, err := service.Load(ctx, 1)
			if err != nil || loaded.ServerRevision != initial+1 {
				t.Fatalf("revision %#v %v", loaded, err)
			}
		})
	}
}
