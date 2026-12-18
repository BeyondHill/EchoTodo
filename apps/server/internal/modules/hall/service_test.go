package hall

import (
	"context"
	"errors"
	"testing"
	"time"
)

type fakeRepo struct {
	habits   map[string]*PublicHabitSummary
	members  map[string]map[uint64]string
	checkins map[string]map[uint64]map[string]bool
	echoes   map[string]map[string]map[uint64]bool
}

func newFakeRepo() *fakeRepo {
	return &fakeRepo{
		habits:   map[string]*PublicHabitSummary{},
		members:  map[string]map[uint64]string{},
		checkins: map[string]map[uint64]map[string]bool{},
		echoes:   map[string]map[string]map[uint64]bool{},
	}
}

func (f *fakeRepo) ListPublicHabits(_ context.Context, viewer uint64, day, category, _, _ string, joinedOnly bool) ([]PublicHabitSummary, error) {
	var out []PublicHabitSummary
	for _, h := range f.habits {
		if h.Visibility != "public" {
			continue
		}
		if category != "" && h.Category != category {
			continue
		}
		summary := f.hydrate(h, viewer, day)
		if joinedOnly && !summary.Joined {
			continue
		}
		out = append(out, summary)
	}
	return out, nil
}

func (f *fakeRepo) ListMyHabits(_ context.Context, uid uint64, day string) ([]PublicHabitSummary, error) {
	var out []PublicHabitSummary
	for id, h := range f.habits {
		if _, ok := f.members[id][uid]; ok {
			out = append(out, f.hydrate(h, uid, day))
		}
	}
	return out, nil
}

func (f *fakeRepo) hydrate(h *PublicHabitSummary, viewer uint64, day string) PublicHabitSummary {
	cp := *h
	cp.MemberCount = len(f.members[h.ID])
	if role, ok := f.members[h.ID][viewer]; ok {
		cp.Joined = true
		cp.MyRole = role
	}
	todayCount := 0
	for uid, days := range f.checkins[h.ID] {
		if days[day] {
			todayCount++
			if uid == viewer {
				cp.CheckedInToday = true
			}
		}
		if uid == viewer {
			cp.MyTotalDays = len(days)
		}
	}
	cp.CheckedInTodayCount = todayCount
	return cp
}

func (f *fakeRepo) GetHabitDetail(_ context.Context, viewer uint64, habitID, day string) (PublicHabitDetail, error) {
	h, ok := f.habits[habitID]
	if !ok {
		return PublicHabitDetail{}, ErrNotFound
	}
	_, joined := f.members[habitID][viewer]
	if h.Visibility != "public" && !joined {
		return PublicHabitDetail{}, ErrNotFound
	}
	return PublicHabitDetail{Habit: f.hydrate(h, viewer, day), Day: day}, nil
}

func (f *fakeRepo) CreateHabit(_ context.Context, owner uint64, id, title, note, category, color, visibility string, maxMembers int) error {
	f.habits[id] = &PublicHabitSummary{
		ID: id, Title: title, Note: note, Category: category, Color: color, Visibility: visibility, MaxMembers: maxMembers, OwnerUserID: owner,
	}
	f.members[id] = map[uint64]string{owner: "owner"}
	f.checkins[id] = map[uint64]map[string]bool{}
	f.echoes[id] = map[string]map[uint64]bool{}
	return nil
}

func (f *fakeRepo) UpdateHabit(_ context.Context, owner uint64, habitID string, title, note, category, color, visibility *string, maxMembers *int) error {
	h, ok := f.habits[habitID]
	if !ok {
		return ErrNotFound
	}
	if h.OwnerUserID != owner {
		return ErrForbidden
	}
	if title != nil {
		h.Title = *title
	}
	if note != nil {
		h.Note = *note
	}
	if category != nil {
		h.Category = *category
	}
	if color != nil {
		h.Color = *color
	}
	if visibility != nil {
		h.Visibility = *visibility
	}
	if maxMembers != nil {
		h.MaxMembers = *maxMembers
	}
	return nil
}

func (f *fakeRepo) DeleteHabit(_ context.Context, owner uint64, habitID string) error {
	h, ok := f.habits[habitID]
	if !ok {
		return ErrNotFound
	}
	if h.OwnerUserID != owner {
		return ErrForbidden
	}
	delete(f.habits, habitID)
	return nil
}

func (f *fakeRepo) JoinHabit(_ context.Context, uid uint64, habitID string) error {
	h, ok := f.habits[habitID]
	if !ok {
		return ErrNotFound
	}
	if _, already := f.members[habitID][uid]; already {
		return nil
	}
	if h.Visibility != "public" {
		return ErrForbidden
	}
	if h.MaxMembers > 0 && len(f.members[habitID]) >= h.MaxMembers {
		return ErrHabitFull
	}
	f.members[habitID][uid] = "member"
	return nil
}

func (f *fakeRepo) LeaveHabit(_ context.Context, uid uint64, habitID string) error {
	role, ok := f.members[habitID][uid]
	if !ok {
		return ErrNotFound
	}
	if role == "owner" {
		return ErrConflict
	}
	delete(f.members[habitID], uid)
	return nil
}

func (f *fakeRepo) CheckIn(_ context.Context, uid uint64, habitID, day string) error {
	if _, ok := f.members[habitID][uid]; !ok {
		return ErrNotJoined
	}
	if f.checkins[habitID][uid] == nil {
		f.checkins[habitID][uid] = map[string]bool{}
	}
	f.checkins[habitID][uid][day] = true
	return nil
}

func (f *fakeRepo) AddEcho(_ context.Context, from uint64, habitID string, target uint64, day string) error {
	if _, ok := f.members[habitID][from]; !ok {
		return ErrNotJoined
	}
	if !f.checkins[habitID][target][day] {
		return ErrNotFound
	}
	key := day
	if f.echoes[habitID][key] == nil {
		f.echoes[habitID][key] = map[uint64]bool{}
	}
	f.echoes[habitID][key][from] = true
	return nil
}

func TestHabitHallLifecycleAndGuards(t *testing.T) {
	ctx := context.Background()
	repo := newFakeRepo()
	fixedNow := func() time.Time { return time.Date(2026, 12, 18, 10, 0, 0, 0, time.UTC) }
	svc := NewService(repo).WithNow(fixedNow)

	max2 := 2
	created, err := svc.Create(ctx, 1, CreateHabitInput{
		Title:      "早起喝温水",
		Category:   "morning",
		Color:      "amber",
		Visibility: "public",
		MaxMembers: &max2,
		Day:        "2026-12-18",
	})
	if err != nil {
		t.Fatalf("create failed: %v", err)
	}
	if !created.Habit.Joined || created.Habit.MyRole != "owner" {
		t.Fatalf("expected creator auto-joined as owner")
	}

	// Guest (viewer=0) can browse public hall
	list, err := svc.ListHall(ctx, 0, ListHallInput{Day: "2026-12-18", Category: "morning"})
	if err != nil || len(list) != 1 {
		t.Fatalf("expected 1 public habit for guest, got %d err=%v", len(list), err)
	}

	// User 2 joins and checks in today
	joined, err := svc.Join(ctx, 2, created.Habit.ID, "2026-12-18")
	if err != nil || joined.Habit.MemberCount != 2 {
		t.Fatalf("user 2 join failed: %v", err)
	}
	// User 3 blocked by maxMembers=2
	if _, err := svc.Join(ctx, 3, created.Habit.ID, "2026-12-18"); !errors.Is(err, ErrHabitFull) {
		t.Fatalf("expected ErrHabitFull, got %v", err)
	}
	// Reject backdated check-in
	if _, err := svc.CheckIn(ctx, 2, created.Habit.ID, "2026-12-15"); !errors.Is(err, ErrCheckinDate) {
		t.Fatalf("expected ErrCheckinDate, got %v", err)
	}
	// Today check-in succeeds
	checked, err := svc.CheckIn(ctx, 2, created.Habit.ID, "2026-12-18")
	if err != nil || !checked.Habit.CheckedInToday || checked.Habit.CheckedInTodayCount != 1 {
		t.Fatalf("today checkin failed: %+v err=%v", checked.Habit, err)
	}
	// Cannot echo self
	if _, err := svc.Echo(ctx, 2, created.Habit.ID, 2, "2026-12-18"); !errors.Is(err, ErrValidation) {
		t.Fatalf("expected self-echo rejected, got %v", err)
	}
	// Owner can echo user 2
	if _, err := svc.Echo(ctx, 1, created.Habit.ID, 2, "2026-12-18"); err != nil {
		t.Fatalf("owner echo failed: %v", err)
	}
	// Owner hides from hall -> guest can no longer see it in hall
	priv := "private"
	if _, err := svc.Update(ctx, 1, created.Habit.ID, UpdateHabitInput{Visibility: &priv, Day: "2026-12-18"}); err != nil {
		t.Fatalf("update visibility failed: %v", err)
	}
	listAfter, _ := svc.ListHall(ctx, 0, ListHallInput{Day: "2026-12-18"})
	if len(listAfter) != 0 {
		t.Fatalf("expected private habit hidden from hall")
	}
	// Existing member (user 2) still sees it in mine
	mine, _ := svc.ListMine(ctx, 2, "2026-12-18")
	if len(mine) != 1 {
		t.Fatalf("expected user 2 still sees joined habit")
	}
}
