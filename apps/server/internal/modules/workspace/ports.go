package workspace

import "context"

// Store persists snapshots by authenticated user and atomically compares revisions.
// Save returns the candidate actually saved, without a subsequent competing read.
type Store interface {
	Load(ctx context.Context, userID uint64) (Snapshot, error)
	Save(ctx context.Context, userID uint64, expectedRevision uint64, state Workspace) (Snapshot, error)
}

type RecordStore interface {
	Store
	Apply(context.Context, uint64, ChangeSet) (Snapshot, error)
	Import(context.Context, uint64, uint64, Workspace) (Snapshot, error)
}
