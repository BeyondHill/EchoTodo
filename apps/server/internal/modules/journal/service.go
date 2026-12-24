package journal

import (
	"context"
	"fmt"
	"strings"
	"time"
	"unicode/utf8"
)

type Repository interface {
	ListFocusRecords(ctx context.Context, userID uint64, limit int) ([]FocusRecord, error)
	MergeFocusRecords(ctx context.Context, userID uint64, records []FocusRecord) error
	ListReviewNotes(ctx context.Context, userID uint64) (map[string]string, error)
	SaveReviewNote(ctx context.Context, userID uint64, day, note string) error
	ListEchoInbox(ctx context.Context, userID uint64, day string, limit int) (EchoInbox, error)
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

func validateDay(day string) error {
	parsed, err := time.Parse("2006-01-02", day)
	if err != nil || parsed.Format("2006-01-02") != day {
		return fmt.Errorf("%w: day must be YYYY-MM-DD", ErrValidation)
	}
	return nil
}

func sanitizeFocusRecord(raw FocusRecord) (FocusRecord, error) {
	id := strings.TrimSpace(raw.ID)
	if id == "" || len(id) > 64 {
		return FocusRecord{}, fmt.Errorf("%w: invalid focus record id", ErrValidation)
	}
	mode := strings.TrimSpace(raw.Mode)
	if mode == "" {
		mode = "focus"
	}
	if mode != "focus" && mode != "countup" {
		return FocusRecord{}, fmt.Errorf("%w: invalid focus mode", ErrValidation)
	}
	cat := strings.TrimSpace(raw.Category)
	if cat == "" {
		cat = "work"
	}
	switch cat {
	case "work", "study", "life", "entertainment", "rest":
	default:
		return FocusRecord{}, fmt.Errorf("%w: invalid focus category", ErrValidation)
	}
	title := strings.TrimSpace(raw.Title)
	if title == "" {
		title = "独立专注"
	}
	if utf8.RuneCountInString(title) > 200 {
		title = string([]rune(title)[:200])
	}
	if raw.DurationMs <= 0 || raw.DurationMs > MaxFocusDurationMs {
		return FocusRecord{}, fmt.Errorf("%w: invalid durationMs", ErrValidation)
	}
	if raw.CompletedAt.IsZero() {
		return FocusRecord{}, fmt.Errorf("%w: completedAt required", ErrValidation)
	}
	var taskID *string
	if raw.TaskID != nil {
		trimmed := strings.TrimSpace(*raw.TaskID)
		if trimmed != "" {
			if len(trimmed) > 128 {
				return FocusRecord{}, fmt.Errorf("%w: invalid taskId", ErrValidation)
			}
			taskID = &trimmed
		}
	}
	var byDate map[string]int
	if len(raw.ActivityByDate) > 0 {
		if len(raw.ActivityByDate) > 14 {
			return FocusRecord{}, fmt.Errorf("%w: activityByDate too large", ErrValidation)
		}
		byDate = make(map[string]int, len(raw.ActivityByDate))
		for k, v := range raw.ActivityByDate {
			if err := validateDay(k); err != nil {
				return FocusRecord{}, err
			}
			if v < 0 || v > MaxFocusDurationMs {
				return FocusRecord{}, fmt.Errorf("%w: invalid activityByDate value", ErrValidation)
			}
			if v > 0 {
				byDate[k] = v
			}
		}
	}
	return FocusRecord{
		ID:             id,
		Mode:           mode,
		Title:          title,
		Category:       cat,
		TaskID:         taskID,
		DurationMs:     raw.DurationMs,
		CompletedAt:    raw.CompletedAt.UTC(),
		ActivityByDate: byDate,
	}, nil
}

func (s *Service) ListFocusRecords(ctx context.Context, userID uint64) ([]FocusRecord, error) {
	records, err := s.repo.ListFocusRecords(ctx, userID, MaxFocusListLimit)
	if err != nil {
		return nil, err
	}
	if records == nil {
		records = []FocusRecord{}
	}
	return records, nil
}

func (s *Service) MergeFocusRecords(ctx context.Context, userID uint64, incoming []FocusRecord) ([]FocusRecord, error) {
	if len(incoming) > MaxFocusBatchSize {
		return nil, fmt.Errorf("%w: at most %d focus records per sync", ErrValidation, MaxFocusBatchSize)
	}
	cleaned := make([]FocusRecord, 0, len(incoming))
	seen := make(map[string]struct{}, len(incoming))
	for _, r := range incoming {
		item, err := sanitizeFocusRecord(r)
		if err != nil {
			return nil, err
		}
		if _, dup := seen[item.ID]; dup {
			continue
		}
		seen[item.ID] = struct{}{}
		cleaned = append(cleaned, item)
	}
	if len(cleaned) > 0 {
		if err := s.repo.MergeFocusRecords(ctx, userID, cleaned); err != nil {
			return nil, err
		}
	}
	return s.ListFocusRecords(ctx, userID)
}

func (s *Service) ListReviewNotes(ctx context.Context, userID uint64) (map[string]string, error) {
	notes, err := s.repo.ListReviewNotes(ctx, userID)
	if err != nil {
		return nil, err
	}
	if notes == nil {
		notes = map[string]string{}
	}
	return notes, nil
}

func (s *Service) SaveReviewNote(ctx context.Context, userID uint64, day, note string) (string, error) {
	day = strings.TrimSpace(day)
	if err := validateDay(day); err != nil {
		return "", err
	}
	if !utf8.ValidString(note) || utf8.RuneCountInString(note) > MaxReviewNoteRunes {
		return "", fmt.Errorf("%w: 回顾感想不能超过 %d 字", ErrValidation, MaxReviewNoteRunes)
	}
	if err := s.repo.SaveReviewNote(ctx, userID, day, note); err != nil {
		return "", err
	}
	return note, nil
}

func (s *Service) ListEchoInbox(ctx context.Context, userID uint64, dayStr string) (EchoInbox, error) {
	day, err := normalizeDay(dayStr, s.now())
	if err != nil {
		return EchoInbox{}, err
	}
	inbox, err := s.repo.ListEchoInbox(ctx, userID, day, MaxInboxItems)
	if err != nil {
		return EchoInbox{}, err
	}
	if inbox.Items == nil {
		inbox.Items = []EchoInboxItem{}
	}
	return inbox, nil
}
