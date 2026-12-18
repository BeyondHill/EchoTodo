package journal

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"
)

type fakeRepo struct {
	focus map[uint64]map[string]FocusRecord
	notes map[uint64]map[string]string
	inbox EchoInbox
}

func newFakeRepo() *fakeRepo {
	return &fakeRepo{
		focus: map[uint64]map[string]FocusRecord{},
		notes: map[uint64]map[string]string{},
	}
}

func (f *fakeRepo) ListFocusRecords(_ context.Context, uid uint64, _ int) ([]FocusRecord, error) {
	var out []FocusRecord
	for _, r := range f.focus[uid] {
		out = append(out, r)
	}
	return out, nil
}

func (f *fakeRepo) MergeFocusRecords(_ context.Context, uid uint64, recs []FocusRecord) error {
	if f.focus[uid] == nil {
		f.focus[uid] = map[string]FocusRecord{}
	}
	for _, r := range recs {
		if _, exists := f.focus[uid][r.ID]; !exists {
			f.focus[uid][r.ID] = r
		}
	}
	return nil
}

func (f *fakeRepo) ListReviewNotes(_ context.Context, uid uint64) (map[string]string, error) {
	out := map[string]string{}
	for k, v := range f.notes[uid] {
		out[k] = v
	}
	return out, nil
}

func (f *fakeRepo) SaveReviewNote(_ context.Context, uid uint64, day, note string) error {
	if f.notes[uid] == nil {
		f.notes[uid] = map[string]string{}
	}
	if strings.TrimSpace(note) == "" {
		delete(f.notes[uid], day)
		return nil
	}
	f.notes[uid][day] = note
	return nil
}

func (f *fakeRepo) ListEchoInbox(_ context.Context, _ uint64, _ string, _ int) (EchoInbox, error) {
	return f.inbox, nil
}

func TestFocusMergeIdempotencyAndValidation(t *testing.T) {
	repo := newFakeRepo()
	svc := NewService(repo)
	now := time.Date(2026, 12, 18, 9, 0, 0, 0, time.UTC)

	merged, err := svc.MergeFocusRecords(context.Background(), 1, []FocusRecord{
		{ID: "f1", Mode: "focus", Title: "整理文档", Category: "work", DurationMs: 1500000, CompletedAt: now, ActivityByDate: map[string]int{"2026-12-18": 1500000}},
		{ID: "f1", Mode: "focus", Title: "重复提交", Category: "work", DurationMs: 900000, CompletedAt: now},
	})
	if err != nil {
		t.Fatalf("merge failed: %v", err)
	}
	if len(merged) != 1 || merged[0].Title != "整理文档" {
		t.Fatalf("expected 1 deduplicated record, got %+v", merged)
	}

	if _, err := svc.MergeFocusRecords(context.Background(), 1, []FocusRecord{
		{ID: "bad", DurationMs: 0, CompletedAt: now},
	}); !errors.Is(err, ErrValidation) {
		t.Fatalf("expected validation error for 0 duration, got %v", err)
	}
}

func TestReviewNotesSaveClearAndValidate(t *testing.T) {
	repo := newFakeRepo()
	svc := NewService(repo)
	if _, err := svc.SaveReviewNote(context.Background(), 1, "2026-12-18", "今天推进很稳"); err != nil {
		t.Fatalf("save note failed: %v", err)
	}
	notes, err := svc.ListReviewNotes(context.Background(), 1)
	if err != nil || notes["2026-12-18"] != "今天推进很稳" {
		t.Fatalf("unexpected notes: %+v, err=%v", notes, err)
	}
	if _, err := svc.SaveReviewNote(context.Background(), 1, "2026-12-18", "   "); err != nil {
		t.Fatalf("clear note failed: %v", err)
	}
	notes, _ = svc.ListReviewNotes(context.Background(), 1)
	if len(notes) != 0 {
		t.Fatalf("expected cleared note, got %+v", notes)
	}
	if _, err := svc.SaveReviewNote(context.Background(), 1, "not-a-day", "x"); !errors.Is(err, ErrValidation) {
		t.Fatalf("expected validation error for invalid day, got %v", err)
	}
}
