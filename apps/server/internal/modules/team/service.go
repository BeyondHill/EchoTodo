package team

import (
	"context"
	"strings"
	"time"
)

type Repository interface {
	ListTeams(ctx context.Context, userID uint64, day string) ([]TeamSummary, error)
	ListMyTasks(ctx context.Context, userID uint64, day string) ([]MyTeamTaskItem, error)
	GetTeamDetail(ctx context.Context, userID uint64, teamID, day string) (TeamDetail, error)

	CreateTeam(ctx context.Context, userID uint64, id, name, motto, inviteCode, day string) (TeamDetail, error)
	JoinTeam(ctx context.Context, userID uint64, inviteCode, day string) (TeamDetail, error)
	UpdateTeam(ctx context.Context, userID uint64, teamID, name, motto, day string) (TeamDetail, error)
	RotateInviteCode(ctx context.Context, userID uint64, teamID, newCode, day string) (TeamDetail, error)
	LeaveTeam(ctx context.Context, userID uint64, teamID string) error
	DeleteTeam(ctx context.Context, userID uint64, teamID string) error
	RemoveMember(ctx context.Context, userID uint64, teamID string, targetUserID uint64, day string) (TeamDetail, error)

	CreateHabit(ctx context.Context, userID uint64, teamID, habitID, title, note, color, day string) (TeamDetail, error)
	DeleteHabit(ctx context.Context, userID uint64, teamID, habitID, day string) (TeamDetail, error)
	CheckInHabit(ctx context.Context, userID uint64, teamID, habitID, day string) (TeamDetail, error)
	EchoHabitCheckin(ctx context.Context, userID uint64, teamID, habitID string, targetUserID uint64, day string) (TeamDetail, error)

	CreateTask(ctx context.Context, userID uint64, teamID, taskID, title, note string, scheduledOn *string, assignToMe bool, day string) (TeamDetail, error)
	UpdateTask(ctx context.Context, userID uint64, teamID, taskID string, input UpdateTaskInput) (TeamDetail, error)
	DeleteTask(ctx context.Context, userID uint64, teamID, taskID, day string) (TeamDetail, error)

	CreateReward(ctx context.Context, userID uint64, teamID, rewardID, title, note, targetKind string, habitID *string, targetCount int, day string) (TeamDetail, error)
	RedeemReward(ctx context.Context, userID uint64, teamID, rewardID, day string, note *string) (TeamDetail, error)
	DeleteReward(ctx context.Context, userID uint64, teamID, rewardID, day string) (TeamDetail, error)
}

type Service struct {
	repo Repository
	now  func() time.Time
}

func NewService(repo Repository) *Service {
	return &Service{repo: repo, now: time.Now}
}

func (s *Service) WithClock(now func() time.Time) *Service {
	if now != nil {
		s.now = now
	}
	return s
}

func (s *Service) ListTeams(ctx context.Context, userID uint64, rawDay string) ([]TeamSummary, error) {
	day, err := NormalizeQueryDay(rawDay, s.now())
	if err != nil {
		return nil, err
	}
	return s.repo.ListTeams(ctx, userID, day)
}

func (s *Service) ListMyTasks(ctx context.Context, userID uint64, rawDay string) ([]MyTeamTaskItem, error) {
	day, err := NormalizeQueryDay(rawDay, s.now())
	if err != nil {
		return nil, err
	}
	return s.repo.ListMyTasks(ctx, userID, day)
}

func (s *Service) GetTeamDetail(ctx context.Context, userID uint64, teamID, rawDay string) (TeamDetail, error) {
	day, err := NormalizeQueryDay(rawDay, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.GetTeamDetail(ctx, userID, strings.TrimSpace(teamID), day)
}

func (s *Service) CreateTeam(ctx context.Context, userID uint64, input CreateTeamInput) (TeamDetail, error) {
	name, err := ValidateText(input.Name, "name", 1, 60, "小队名称")
	if err != nil {
		return TeamDetail{}, err
	}
	motto, err := ValidateText(input.Motto, "motto", 0, 200, "小队口号")
	if err != nil {
		return TeamDetail{}, err
	}
	day, err := NormalizeQueryDay(input.Day, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	id, err := GenerateID("tm")
	if err != nil {
		return TeamDetail{}, err
	}
	code, err := GenerateInviteCode()
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.CreateTeam(ctx, userID, id, name, motto, code, day)
}

func (s *Service) JoinTeam(ctx context.Context, userID uint64, rawCode, rawDay string) (TeamDetail, error) {
	code := strings.ToUpper(strings.TrimSpace(rawCode))
	code = strings.TrimPrefix(code, "ECHO-")
	if len(code) != 6 {
		return TeamDetail{}, invalid("inviteCode", "invalid", "请输入 6 位小队邀请码")
	}
	day, err := NormalizeQueryDay(rawDay, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.JoinTeam(ctx, userID, code, day)
}

func (s *Service) UpdateTeam(ctx context.Context, userID uint64, teamID string, input UpdateTeamInput) (TeamDetail, error) {
	name, err := ValidateText(input.Name, "name", 1, 60, "小队名称")
	if err != nil {
		return TeamDetail{}, err
	}
	motto, err := ValidateText(input.Motto, "motto", 0, 200, "小队口号")
	if err != nil {
		return TeamDetail{}, err
	}
	day, err := NormalizeQueryDay(input.Day, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.UpdateTeam(ctx, userID, strings.TrimSpace(teamID), name, motto, day)
}

func (s *Service) RotateInviteCode(ctx context.Context, userID uint64, teamID, rawDay string) (TeamDetail, error) {
	day, err := NormalizeQueryDay(rawDay, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	code, err := GenerateInviteCode()
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.RotateInviteCode(ctx, userID, strings.TrimSpace(teamID), code, day)
}

func (s *Service) LeaveTeam(ctx context.Context, userID uint64, teamID string) error {
	return s.repo.LeaveTeam(ctx, userID, strings.TrimSpace(teamID))
}

func (s *Service) DeleteTeam(ctx context.Context, userID uint64, teamID string) error {
	return s.repo.DeleteTeam(ctx, userID, strings.TrimSpace(teamID))
}

func (s *Service) RemoveMember(ctx context.Context, userID uint64, teamID string, targetUserID uint64, rawDay string) (TeamDetail, error) {
	if targetUserID == 0 || targetUserID == userID {
		return TeamDetail{}, invalid("userId", "invalid", "不能移除自己")
	}
	day, err := NormalizeQueryDay(rawDay, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.RemoveMember(ctx, userID, strings.TrimSpace(teamID), targetUserID, day)
}

func (s *Service) CreateHabit(ctx context.Context, userID uint64, teamID string, input CreateHabitInput) (TeamDetail, error) {
	title, err := ValidateText(input.Title, "title", 1, 100, "习惯名称")
	if err != nil {
		return TeamDetail{}, err
	}
	note, err := ValidateText(input.Note, "note", 0, 500, "习惯说明")
	if err != nil {
		return TeamDetail{}, err
	}
	color := strings.TrimSpace(input.Color)
	if color == "" {
		color = "ocean"
	}
	if !ValidHabitColor(color) {
		return TeamDetail{}, invalid("color", "invalid", "习惯色标无效")
	}
	day, err := NormalizeQueryDay(input.Day, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	habitID, err := GenerateID("th")
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.CreateHabit(ctx, userID, strings.TrimSpace(teamID), habitID, title, note, color, day)
}

func (s *Service) DeleteHabit(ctx context.Context, userID uint64, teamID, habitID, rawDay string) (TeamDetail, error) {
	day, err := NormalizeQueryDay(rawDay, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.DeleteHabit(ctx, userID, strings.TrimSpace(teamID), strings.TrimSpace(habitID), day)
}

func (s *Service) CheckInHabit(ctx context.Context, userID uint64, teamID, habitID, rawDay string) (TeamDetail, error) {
	day, err := ValidateCheckinDay(rawDay, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.CheckInHabit(ctx, userID, strings.TrimSpace(teamID), strings.TrimSpace(habitID), day)
}

func (s *Service) EchoHabitCheckin(ctx context.Context, userID uint64, teamID, habitID string, targetUserID uint64, rawDay string) (TeamDetail, error) {
	if targetUserID == 0 {
		return TeamDetail{}, invalid("targetUserId", "required", "请选择要鼓励的队友")
	}
	if targetUserID == userID {
		return TeamDetail{}, ErrCannotEchoSelf
	}
	day, err := ParseDay(strings.TrimSpace(rawDay))
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.EchoHabitCheckin(ctx, userID, strings.TrimSpace(teamID), strings.TrimSpace(habitID), targetUserID, day.Format("2006-01-02"))
}

func (s *Service) CreateTask(ctx context.Context, userID uint64, teamID string, input CreateTaskInput) (TeamDetail, error) {
	title, err := ValidateText(input.Title, "title", 1, 200, "任务标题")
	if err != nil {
		return TeamDetail{}, err
	}
	note, err := ValidateText(input.Note, "note", 0, 1000, "任务说明")
	if err != nil {
		return TeamDetail{}, err
	}
	var scheduledOn *string
	if input.ScheduledOn != nil && strings.TrimSpace(*input.ScheduledOn) != "" {
		parsed, err := ParseDay(strings.TrimSpace(*input.ScheduledOn))
		if err != nil {
			return TeamDetail{}, err
		}
		formatted := parsed.Format("2006-01-02")
		scheduledOn = &formatted
	}
	day, err := NormalizeQueryDay(input.Day, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	taskID, err := GenerateID("tt")
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.CreateTask(ctx, userID, strings.TrimSpace(teamID), taskID, title, note, scheduledOn, input.AssignToMe, day)
}

func (s *Service) UpdateTask(ctx context.Context, userID uint64, teamID, taskID string, input UpdateTaskInput) (TeamDetail, error) {
	normalized := input
	if input.Title != nil {
		title, err := ValidateText(*input.Title, "title", 1, 200, "任务标题")
		if err != nil {
			return TeamDetail{}, err
		}
		normalized.Title = &title
	}
	if input.Note != nil {
		note, err := ValidateText(*input.Note, "note", 0, 1000, "任务说明")
		if err != nil {
			return TeamDetail{}, err
		}
		normalized.Note = &note
	}
	if input.ScheduledOn != nil && strings.TrimSpace(*input.ScheduledOn) != "" {
		parsed, err := ParseDay(strings.TrimSpace(*input.ScheduledOn))
		if err != nil {
			return TeamDetail{}, err
		}
		formatted := parsed.Format("2006-01-02")
		normalized.ScheduledOn = &formatted
	}
	if input.Status != nil {
		status := strings.TrimSpace(*input.Status)
		if status != "todo" && status != "done" {
			return TeamDetail{}, invalid("status", "invalid", "任务状态无效")
		}
		normalized.Status = &status
	}
	if input.Claim && input.Unclaim {
		return TeamDetail{}, invalid("claim", "conflict", "不能同时认领与取消认领")
	}
	day, err := NormalizeQueryDay(input.Day, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	normalized.Day = day
	return s.repo.UpdateTask(ctx, userID, strings.TrimSpace(teamID), strings.TrimSpace(taskID), normalized)
}

func (s *Service) DeleteTask(ctx context.Context, userID uint64, teamID, taskID, rawDay string) (TeamDetail, error) {
	day, err := NormalizeQueryDay(rawDay, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.DeleteTask(ctx, userID, strings.TrimSpace(teamID), strings.TrimSpace(taskID), day)
}

func (s *Service) CreateReward(ctx context.Context, userID uint64, teamID string, input CreateRewardInput) (TeamDetail, error) {
	title, err := ValidateText(input.Title, "title", 1, 100, "心愿奖励内容")
	if err != nil {
		return TeamDetail{}, err
	}
	note, err := ValidateText(input.Note, "note", 0, 500, "心愿说明")
	if err != nil {
		return TeamDetail{}, err
	}
	kind := strings.TrimSpace(input.TargetKind)
	var habitID *string
	switch kind {
	case "habit_checkins":
		if input.TargetCount < 1 || input.TargetCount > 10000 {
			return TeamDetail{}, invalid("targetCount", "range", "打卡目标人次须在 1 到 10000 之间")
		}
		if input.HabitID != nil && strings.TrimSpace(*input.HabitID) != "" {
			trimmed := strings.TrimSpace(*input.HabitID)
			habitID = &trimmed
		}
	case "tasks_done":
		if input.TargetCount < 1 || input.TargetCount > 1000 {
			return TeamDetail{}, invalid("targetCount", "range", "任务目标件数须在 1 到 1000 之间")
		}
	default:
		return TeamDetail{}, invalid("targetKind", "invalid", "心愿目标类型无效")
	}
	day, err := NormalizeQueryDay(input.Day, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	rewardID, err := GenerateID("tr")
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.CreateReward(ctx, userID, strings.TrimSpace(teamID), rewardID, title, note, kind, habitID, input.TargetCount, day)
}

func (s *Service) RedeemReward(ctx context.Context, userID uint64, teamID, rewardID string, input RedeemRewardInput) (TeamDetail, error) {
	day, err := NormalizeQueryDay(input.Day, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	var note *string
	if input.Note != nil {
		validated, err := ValidateText(*input.Note, "note", 0, 500, "兑现感言")
		if err != nil {
			return TeamDetail{}, err
		}
		note = &validated
	}
	return s.repo.RedeemReward(ctx, userID, strings.TrimSpace(teamID), strings.TrimSpace(rewardID), day, note)
}

func (s *Service) DeleteReward(ctx context.Context, userID uint64, teamID, rewardID, rawDay string) (TeamDetail, error) {
	day, err := NormalizeQueryDay(rawDay, s.now())
	if err != nil {
		return TeamDetail{}, err
	}
	return s.repo.DeleteReward(ctx, userID, strings.TrimSpace(teamID), strings.TrimSpace(rewardID), day)
}
