package workspace

import (
	"testing"
	"time"
)

func strPtr(v string) *string { return &v }
func intPtr(v int) *int       { return &v }

func TestMergeChangesRewardsLifecycleAndValidation(t *testing.T) {
	now := time.Date(2026, 12, 18, 11, 0, 0, 0, time.UTC)
	base := EmptySnapshot()

	habit := Habit{
		ID:           "h-walk",
		Title:        "每日散步",
		Color:        "sage",
		Frequency:    "daily",
		WeeklyTarget: 7,
		Status:       "active",
		Checkins:     []string{"2026-12-18"},
	}
	reward := Reward{
		ID:          "r-coffee",
		Title:       "请自己喝一杯手冲咖啡",
		Note:        "满 7 天的温柔犒劳",
		TargetKind:  "habit",
		TargetID:    strPtr("h-walk"),
		TargetTitle: "每日散步",
		TargetDays:  intPtr(7),
		Status:      "active",
	}

	snap1, err := MergeChanges(base, ChangeSet{
		Projects: []ProjectChange{},
		Tasks:    []TaskChange{},
		Habits:   []HabitChange{{ID: habit.ID, ExpectedVersion: 0, Value: &habit}},
		Rewards:  []RewardChange{{ID: reward.ID, ExpectedVersion: 0, Value: &reward}},
	}, now)
	if err != nil {
		t.Fatalf("create habit and reward failed: %v", err)
	}
	if snap1.RecordVersions.Rewards[reward.ID] != 1 {
		t.Fatalf("expected reward version 1, got %d", snap1.RecordVersions.Rewards[reward.ID])
	}

	// Conflict on stale version
	_, err = MergeChanges(snap1, ChangeSet{
		Projects: []ProjectChange{},
		Tasks:    []TaskChange{},
		Rewards:  []RewardChange{{ID: reward.ID, ExpectedVersion: 0, Value: &reward}},
	}, now)
	if err != ErrConflict {
		t.Fatalf("expected ErrConflict, got %v", err)
	}

	// Redeem reward and delete original habit while preserving redeemed memory with targetId=nil
	redeemed := reward
	redeemed.Status = "redeemed"
	redeemed.RedeemedOn = strPtr("2026-12-18")
	redeemed.TargetID = nil
	snap2, err := MergeChanges(snap1, ChangeSet{
		Projects: []ProjectChange{},
		Tasks:    []TaskChange{},
		Habits:   []HabitChange{{ID: habit.ID, ExpectedVersion: 1, Value: nil}},
		Rewards:  []RewardChange{{ID: reward.ID, ExpectedVersion: 1, Value: &redeemed}},
	}, now)
	if err != nil {
		t.Fatalf("redeem reward and delete habit failed: %v", err)
	}
	if snap2.RecordVersions.Rewards[reward.ID] != 2 {
		t.Fatalf("expected reward version 2, got %d", snap2.RecordVersions.Rewards[reward.ID])
	}
	if len(snap2.Workspace.Rewards) != 1 || snap2.Workspace.Rewards[0].Status != "redeemed" {
		t.Fatalf("unexpected rewards after redeem: %+v", snap2.Workspace.Rewards)
	}

	// Active reward pointing to missing habit must fail validation
	invalidReward := Reward{
		ID:          "r-bad",
		Title:       "看场电影",
		TargetKind:  "habit",
		TargetID:    strPtr("missing-habit"),
		TargetTitle: "不存在的习惯",
		TargetDays:  intPtr(7),
		Status:      "active",
	}
	if _, err := MergeChanges(snap2, ChangeSet{
		Projects: []ProjectChange{},
		Tasks:    []TaskChange{},
		Rewards:  []RewardChange{{ID: invalidReward.ID, ExpectedVersion: 0, Value: &invalidReward}},
	}, now); err == nil {
		t.Fatalf("expected validation error for missing habit target")
	}
}
