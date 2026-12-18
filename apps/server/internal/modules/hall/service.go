package hall

import (
	"context"
	"fmt"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
)

type Repository interface {
	ListPublicHabits(ctx context.Context, viewerUserID uint64, day, category, query, sort string, joinedOnly bool) ([]PublicHabitSummary, error)
	ListMyHabits(ctx context.Context, userID uint64, day string) ([]PublicHabitSummary, error)
	GetHabitDetail(ctx context.Context, viewerUserID uint64, habitID, day string) (PublicHabitDetail, error)
	CreateHabit(ctx context.Context, ownerUserID uint64, id, title, note, category, color, visibility string, maxMembers int) error
	UpdateHabit(ctx context.Context, ownerUserID uint64, habitID string, title, note, category, color, visibility *string, maxMembers *int) error
	DeleteHabit(ctx context.Context, ownerUserID uint64, habitID string) error
	JoinHabit(ctx context.Context, userID uint64, habitID string) error
	LeaveHabit(ctx context.Context, userID uint64, habitID string) error
	CheckIn(ctx context.Context, userID uint64, habitID, day string) error
	AddEcho(ctx context.Context, fromUserID uint64, habitID string, targetUserID uint64, day string) error
}

type Service struct {
	repo Repository
	now  func() time.Time
}

func NewService(repo Repository) *Service {
	return &Service{repo: repo, now: time.Now}
}

func (s *Service) WithNow(fn func() time.Time) *Service {
	if fn != nil {
		s.now = fn
	}
	return s
}

func normalizeDay(day string, fallback time.Time) (string, error) {
	trimmed := strings.TrimSpace(day)
	if trimmed == "" {
		return fallback.UTC().Format("2006-01-02"), nil
	}
	parsed, err := time.Parse("2006-01-02", trimmed)
	if err != nil || parsed.Format("2006-01-02") != trimmed {
		return "", fmt.Errorf("%w: day must be YYYY-MM-DD", ErrValidation)
	}
	return trimmed, nil
}

func validateTodayWindow(day string, now time.Time) error {
	parsed, err := time.Parse("2006-01-02", day)
	if err != nil {
		return fmt.Errorf("%w: invalid day", ErrValidation)
	}
	todayUTC := time.Date(now.UTC().Year(), now.UTC().Month(), now.UTC().Day(), 0, 0, 0, 0, time.UTC)
	diff := int(parsed.Sub(todayUTC).Hours() / 24)
	if diff < -1 || diff > 1 {
		return fmt.Errorf("%w: 打卡仅支持当天，不支持跨天补卡", ErrCheckinDate)
	}
	return nil
}

func validateCategory(v string, allowEmpty bool) (string, error) {
	c := strings.TrimSpace(v)
	if c == "" {
		if allowEmpty {
			return "", nil
		}
		return "other", nil
	}
	switch c {
	case "morning", "study", "fitness", "reading", "life", "other":
		return c, nil
	default:
		return "", fmt.Errorf("%w: invalid category", ErrValidation)
	}
}

func validateColor(v string) (string, error) {
	c := strings.TrimSpace(v)
	if c == "" {
		return "ocean", nil
	}
	switch c {
	case "ocean", "amber", "terracotta", "sage", "lavender":
		return c, nil
	default:
		return "", fmt.Errorf("%w: invalid color", ErrValidation)
	}
}

func validateVisibility(v string) (string, error) {
	vis := strings.TrimSpace(v)
	if vis == "" {
		return "public", nil
	}
	if vis != "public" && vis != "private" {
		return "", fmt.Errorf("%w: visibility must be public or private", ErrValidation)
	}
	return vis, nil
}

func validateMaxMembers(v int) (int, error) {
	if v == 0 {
		return 0, nil
	}
	if v < 2 || v > MaxAllowedMembers {
		return 0, fmt.Errorf("%w: maxMembers must be 0 or 2..%d", ErrValidation, MaxAllowedMembers)
	}
	return v, nil
}

func normalizeSort(v string) string {
	switch strings.TrimSpace(strings.ToLower(v)) {
	case "members":
		return "members"
	case "newest":
		return "newest"
	default:
		return "active"
	}
}

func (s *Service) ListHall(ctx context.Context, viewerUserID uint64, in ListHallInput) ([]PublicHabitSummary, error) {
	day, err := normalizeDay(in.Day, s.now())
	if err != nil {
		return nil, err
	}
	cat, err := validateCategory(in.Category, true)
	if err != nil {
		return nil, err
	}
	q := strings.TrimSpace(in.Query)
	if utf8.RuneCountInString(q) > 60 {
		q = string([]rune(q)[:60])
	}
	if in.JoinedOnly && viewerUserID == 0 {
		return []PublicHabitSummary{}, nil
	}
	items, err := s.repo.ListPublicHabits(ctx, viewerUserID, day, cat, q, normalizeSort(in.Sort), in.JoinedOnly)
	if err != nil {
		return nil, err
	}
	if items == nil {
		items = []PublicHabitSummary{}
	}
	return items, nil
}

func (s *Service) ListMine(ctx context.Context, userID uint64, dayStr string) ([]PublicHabitSummary, error) {
	if userID == 0 {
		return nil, ErrForbidden
	}
	day, err := normalizeDay(dayStr, s.now())
	if err != nil {
		return nil, err
	}
	items, err := s.repo.ListMyHabits(ctx, userID, day)
	if err != nil {
		return nil, err
	}
	if items == nil {
		items = []PublicHabitSummary{}
	}
	return items, nil
}

func (s *Service) GetDetail(ctx context.Context, viewerUserID uint64, habitID, dayStr string) (PublicHabitDetail, error) {
	id := strings.TrimSpace(habitID)
	if id == "" {
		return PublicHabitDetail{}, fmt.Errorf("%w: habitId required", ErrValidation)
	}
	day, err := normalizeDay(dayStr, s.now())
	if err != nil {
		return PublicHabitDetail{}, err
	}
	detail, err := s.repo.GetHabitDetail(ctx, viewerUserID, id, day)
	if err != nil {
		return PublicHabitDetail{}, err
	}
	if detail.TodayParticipants == nil {
		detail.TodayParticipants = []TodayParticipant{}
	}
	if detail.MyRecentCheckins == nil {
		detail.MyRecentCheckins = []string{}
	}
	return detail, nil
}

func (s *Service) Create(ctx context.Context, ownerUserID uint64, in CreateHabitInput) (PublicHabitDetail, error) {
	if ownerUserID == 0 {
		return PublicHabitDetail{}, ErrForbidden
	}
	title := strings.TrimSpace(in.Title)
	if title == "" || utf8.RuneCountInString(title) > 100 {
		return PublicHabitDetail{}, fmt.Errorf("%w: 打卡标题需为 1-100 字", ErrValidation)
	}
	note := strings.TrimSpace(in.Note)
	if utf8.RuneCountInString(note) > 500 {
		return PublicHabitDetail{}, fmt.Errorf("%w: 说明不能超过 500 字", ErrValidation)
	}
	cat, err := validateCategory(in.Category, false)
	if err != nil {
		return PublicHabitDetail{}, err
	}
	color, err := validateColor(in.Color)
	if err != nil {
		return PublicHabitDetail{}, err
	}
	vis, err := validateVisibility(in.Visibility)
	if err != nil {
		return PublicHabitDetail{}, err
	}
	maxM := DefaultMaxMembers
	if in.MaxMembers != nil {
		maxM, err = validateMaxMembers(*in.MaxMembers)
		if err != nil {
			return PublicHabitDetail{}, err
		}
	}
	day, err := normalizeDay(in.Day, s.now())
	if err != nil {
		return PublicHabitDetail{}, err
	}
	id := uuid.NewString()
	if err := s.repo.CreateHabit(ctx, ownerUserID, id, title, note, cat, color, vis, maxM); err != nil {
		return PublicHabitDetail{}, err
	}
	return s.GetDetail(ctx, ownerUserID, id, day)
}

func (s *Service) Update(ctx context.Context, ownerUserID uint64, habitID string, in UpdateHabitInput) (PublicHabitDetail, error) {
	id := strings.TrimSpace(habitID)
	if ownerUserID == 0 {
		return PublicHabitDetail{}, ErrForbidden
	}
	if id == "" {
		return PublicHabitDetail{}, fmt.Errorf("%w: habitId required", ErrValidation)
	}
	day, err := normalizeDay(in.Day, s.now())
	if err != nil {
		return PublicHabitDetail{}, err
	}
	var titlePtr, notePtr, catPtr, colorPtr, visPtr *string
	var maxPtr *int
	if in.Title != nil {
		t := strings.TrimSpace(*in.Title)
		if t == "" || utf8.RuneCountInString(t) > 100 {
			return PublicHabitDetail{}, fmt.Errorf("%w: 打卡标题需为 1-100 字", ErrValidation)
		}
		titlePtr = &t
	}
	if in.Note != nil {
		n := strings.TrimSpace(*in.Note)
		if utf8.RuneCountInString(n) > 500 {
			return PublicHabitDetail{}, fmt.Errorf("%w: 说明不能超过 500 字", ErrValidation)
		}
		notePtr = &n
	}
	if in.Category != nil {
		c, err := validateCategory(*in.Category, false)
		if err != nil {
			return PublicHabitDetail{}, err
		}
		catPtr = &c
	}
	if in.Color != nil {
		c, err := validateColor(*in.Color)
		if err != nil {
			return PublicHabitDetail{}, err
		}
		colorPtr = &c
	}
	if in.Visibility != nil {
		v, err := validateVisibility(*in.Visibility)
		if err != nil {
			return PublicHabitDetail{}, err
		}
		visPtr = &v
	}
	if in.MaxMembers != nil {
		m, err := validateMaxMembers(*in.MaxMembers)
		if err != nil {
			return PublicHabitDetail{}, err
		}
		maxPtr = &m
	}
	if err := s.repo.UpdateHabit(ctx, ownerUserID, id, titlePtr, notePtr, catPtr, colorPtr, visPtr, maxPtr); err != nil {
		return PublicHabitDetail{}, err
	}
	return s.GetDetail(ctx, ownerUserID, id, day)
}

func (s *Service) Delete(ctx context.Context, ownerUserID uint64, habitID string) error {
	id := strings.TrimSpace(habitID)
	if ownerUserID == 0 {
		return ErrForbidden
	}
	if id == "" {
		return fmt.Errorf("%w: habitId required", ErrValidation)
	}
	return s.repo.DeleteHabit(ctx, ownerUserID, id)
}

func (s *Service) Join(ctx context.Context, userID uint64, habitID, dayStr string) (PublicHabitDetail, error) {
	id := strings.TrimSpace(habitID)
	if userID == 0 {
		return PublicHabitDetail{}, ErrForbidden
	}
	if id == "" {
		return PublicHabitDetail{}, fmt.Errorf("%w: habitId required", ErrValidation)
	}
	day, err := normalizeDay(dayStr, s.now())
	if err != nil {
		return PublicHabitDetail{}, err
	}
	if err := s.repo.JoinHabit(ctx, userID, id); err != nil {
		return PublicHabitDetail{}, err
	}
	return s.GetDetail(ctx, userID, id, day)
}

func (s *Service) Leave(ctx context.Context, userID uint64, habitID string) error {
	id := strings.TrimSpace(habitID)
	if userID == 0 {
		return ErrForbidden
	}
	if id == "" {
		return fmt.Errorf("%w: habitId required", ErrValidation)
	}
	return s.repo.LeaveHabit(ctx, userID, id)
}

func (s *Service) CheckIn(ctx context.Context, userID uint64, habitID, dayStr string) (PublicHabitDetail, error) {
	id := strings.TrimSpace(habitID)
	if userID == 0 {
		return PublicHabitDetail{}, ErrForbidden
	}
	if id == "" {
		return PublicHabitDetail{}, fmt.Errorf("%w: habitId required", ErrValidation)
	}
	day, err := normalizeDay(dayStr, s.now())
	if err != nil {
		return PublicHabitDetail{}, err
	}
	if err := validateTodayWindow(day, s.now()); err != nil {
		return PublicHabitDetail{}, err
	}
	if err := s.repo.CheckIn(ctx, userID, id, day); err != nil {
		return PublicHabitDetail{}, err
	}
	return s.GetDetail(ctx, userID, id, day)
}

func (s *Service) Echo(ctx context.Context, fromUserID uint64, habitID string, targetUserID uint64, dayStr string) (PublicHabitDetail, error) {
	id := strings.TrimSpace(habitID)
	if fromUserID == 0 {
		return PublicHabitDetail{}, ErrForbidden
	}
	if id == "" || targetUserID == 0 {
		return PublicHabitDetail{}, fmt.Errorf("%w: habitId and targetUserId required", ErrValidation)
	}
	if fromUserID == targetUserID {
		return PublicHabitDetail{}, fmt.Errorf("%w: 不能给自己点回响", ErrValidation)
	}
	day, err := normalizeDay(dayStr, s.now())
	if err != nil {
		return PublicHabitDetail{}, err
	}
	if err := s.repo.AddEcho(ctx, fromUserID, id, targetUserID, day); err != nil {
		return PublicHabitDetail{}, err
	}
	return s.GetDetail(ctx, fromUserID, id, day)
}
