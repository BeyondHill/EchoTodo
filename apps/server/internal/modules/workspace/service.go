package workspace

import (
	"context"
	"errors"
)

type Service struct{ store Store }

func NewService(store Store) *Service { return &Service{store: store} }

func EmptyWorkspace() Workspace {
	return Workspace{SchemaVersion: 1, Projects: []Project{}, Tasks: []Task{}, Habits: []Habit{}, Rewards: []Reward{}, Settings: Settings{DailyEntertainmentMinutes: 90}}
}

func (s *Service) Load(ctx context.Context, userID uint64) (Snapshot, error) {
	snapshot, err := s.store.Load(ctx, userID)
	if errors.Is(err, ErrNotFound) {
		return EmptySnapshot(), nil
	}
	return snapshot, err
}

func (s *Service) Apply(ctx context.Context, userID uint64, changes ChangeSet) (Snapshot, error) {
	if err := ValidateChanges(changes); err != nil {
		return Snapshot{}, err
	}
	store, ok := s.store.(RecordStore)
	if !ok {
		return Snapshot{}, errors.New("record store unavailable")
	}
	return store.Apply(ctx, userID, changes)
}

func (s *Service) Import(ctx context.Context, userID, expectedRevision uint64, state Workspace) (Snapshot, error) {
	if expectedRevision != 0 {
		return Snapshot{}, invalid("expectedServerRevision", "initial_import_only")
	}
	if err := Validate(state); err != nil {
		return Snapshot{}, err
	}
	store, ok := s.store.(RecordStore)
	if !ok {
		return Snapshot{}, errors.New("record store unavailable")
	}
	return store.Import(ctx, userID, expectedRevision, state)
}

func (s *Service) Save(ctx context.Context, userID uint64, expectedRevision uint64, state Workspace) (Snapshot, error) {
	if expectedRevision >= MaxServerRevision {
		return Snapshot{}, invalid("expectedServerRevision", "revision_limit")
	}
	if err := Validate(state); err != nil {
		return Snapshot{}, err
	}
	return s.store.Save(ctx, userID, expectedRevision, state)
}
