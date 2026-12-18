package workspace

import (
	"encoding/json"
	"fmt"
	"reflect"
	"sort"
	"time"
)

func EmptySnapshot() Snapshot {
	return Snapshot{Workspace: EmptyWorkspace(), RecordVersions: RecordVersions{Projects: map[string]uint64{}, Tasks: map[string]uint64{}, Habits: map[string]uint64{}, Rewards: map[string]uint64{}}}
}

func ValidateChanges(changes ChangeSet) error {
	if changes.Projects == nil || changes.Tasks == nil {
		return invalid("changes", "required_array")
	}
	if len(changes.Projects) > 1000 || len(changes.Tasks) > 5000 || len(changes.Habits) > 200 || len(changes.Rewards) > 200 {
		return invalid("changes", "item_limit")
	}
	if changes.ExpectedServerRevision != nil && *changes.ExpectedServerRevision >= MaxServerRevision {
		return invalid("expectedServerRevision", "revision_limit")
	}
	for _, records := range []struct {
		name     string
		ids      []string
		versions []uint64
		valueIDs []*string
	}{
		projectChangeFields(changes.Projects), taskChangeFields(changes.Tasks), habitChangeFields(changes.Habits), rewardChangeFields(changes.Rewards),
	} {
		seen := map[string]bool{}
		for i, id := range records.ids {
			field := fmt.Sprintf("%s[%d]", records.name, i)
			if err := validateText(field+".id", id, 128, true); err != nil {
				return err
			}
			if seen[id] {
				return invalid(field+".id", "duplicate_id")
			}
			seen[id] = true
			if records.versions[i] >= MaxServerRevision {
				return invalid(field+".expectedVersion", "version_limit")
			}
			if records.valueIDs[i] != nil && *records.valueIDs[i] != id {
				return invalid(field+".value.id", "id_mismatch")
			}
		}
	}
	if changes.Settings != nil && changes.Settings.ExpectedVersion >= MaxServerRevision {
		return invalid("settings.expectedVersion", "version_limit")
	}
	return nil
}

type changeFields = struct {
	name     string
	ids      []string
	versions []uint64
	valueIDs []*string
}

func projectChangeFields(changes []ProjectChange) changeFields {
	f := changeFields{name: "projects"}
	for _, c := range changes {
		f.ids = append(f.ids, c.ID)
		f.versions = append(f.versions, c.ExpectedVersion)
		var id *string
		if c.Value != nil {
			id = &c.Value.ID
		}
		f.valueIDs = append(f.valueIDs, id)
	}
	return f
}
func taskChangeFields(changes []TaskChange) changeFields {
	f := changeFields{name: "tasks"}
	for _, c := range changes {
		f.ids = append(f.ids, c.ID)
		f.versions = append(f.versions, c.ExpectedVersion)
		var id *string
		if c.Value != nil {
			id = &c.Value.ID
		}
		f.valueIDs = append(f.valueIDs, id)
	}
	return f
}
func habitChangeFields(changes []HabitChange) changeFields {
	f := changeFields{name: "habits"}
	for _, c := range changes {
		f.ids = append(f.ids, c.ID)
		f.versions = append(f.versions, c.ExpectedVersion)
		var id *string
		if c.Value != nil {
			id = &c.Value.ID
		}
		f.valueIDs = append(f.valueIDs, id)
	}
	return f
}
func rewardChangeFields(changes []RewardChange) changeFields {
	f := changeFields{name: "rewards"}
	for _, c := range changes {
		f.ids = append(f.ids, c.ID)
		f.versions = append(f.versions, c.ExpectedVersion)
		var id *string
		if c.Value != nil {
			id = &c.Value.ID
		}
		f.valueIDs = append(f.valueIDs, id)
	}
	return f
}

func normalizeHabit(h Habit) Habit {
	if h.Checkins == nil {
		h.Checkins = []string{}
	} else {
		copied := append([]string(nil), h.Checkins...)
		sort.Strings(copied)
		h.Checkins = copied
	}
	return h
}

// MergeChanges operates on an isolated candidate. Versions include tombstones,
// so restoring a deleted ID requires the version observed after deletion.
func MergeChanges(base Snapshot, changes ChangeSet, now time.Time) (Snapshot, error) {
	if err := ValidateChanges(changes); err != nil {
		return Snapshot{}, err
	}
	if changes.ExpectedServerRevision != nil && *changes.ExpectedServerRevision != base.ServerRevision {
		return Snapshot{}, ErrConflict
	}
	if base.ServerRevision >= MaxServerRevision {
		return Snapshot{}, invalid("serverRevision", "revision_limit")
	}
	for _, c := range changes.Projects {
		if base.RecordVersions.Projects[c.ID] != c.ExpectedVersion {
			return Snapshot{}, ErrConflict
		}
	}
	for _, c := range changes.Tasks {
		if base.RecordVersions.Tasks[c.ID] != c.ExpectedVersion {
			return Snapshot{}, ErrConflict
		}
	}
	for _, c := range changes.Habits {
		if base.RecordVersions.Habits[c.ID] != c.ExpectedVersion {
			return Snapshot{}, ErrConflict
		}
	}
	for _, c := range changes.Rewards {
		if base.RecordVersions.Rewards[c.ID] != c.ExpectedVersion {
			return Snapshot{}, ErrConflict
		}
	}
	if changes.Settings != nil && changes.Settings.ExpectedVersion != base.RecordVersions.Settings {
		return Snapshot{}, ErrConflict
	}
	payload, err := json.Marshal(base)
	if err != nil {
		return Snapshot{}, err
	}
	var result Snapshot
	if err = json.Unmarshal(payload, &result); err != nil {
		return Snapshot{}, err
	}
	if result.RecordVersions.Projects == nil {
		result.RecordVersions.Projects = map[string]uint64{}
	}
	if result.RecordVersions.Tasks == nil {
		result.RecordVersions.Tasks = map[string]uint64{}
	}
	if result.RecordVersions.Habits == nil {
		result.RecordVersions.Habits = map[string]uint64{}
	}
	if result.RecordVersions.Rewards == nil {
		result.RecordVersions.Rewards = map[string]uint64{}
	}
	if result.Workspace.Habits == nil {
		result.Workspace.Habits = []Habit{}
	}
	if result.Workspace.Rewards == nil {
		result.Workspace.Rewards = []Reward{}
	}
	for _, c := range changes.Projects {
		index := -1
		for i, p := range result.Workspace.Projects {
			if p.ID == c.ID {
				index = i
				break
			}
		}
		if c.Value == nil {
			if c.ExpectedVersion == 0 {
				return Snapshot{}, invalid("projects", "missing_record")
			}
			if index >= 0 {
				result.Workspace.Projects = append(result.Workspace.Projects[:index], result.Workspace.Projects[index+1:]...)
			}
		} else if index >= 0 {
			result.Workspace.Projects[index] = *c.Value
		} else {
			result.Workspace.Projects = append(result.Workspace.Projects, *c.Value)
		}
	}
	for _, c := range changes.Tasks {
		index := -1
		for i, task := range result.Workspace.Tasks {
			if task.ID == c.ID {
				index = i
				break
			}
		}
		if c.Value == nil {
			if c.ExpectedVersion == 0 {
				return Snapshot{}, invalid("tasks", "missing_record")
			}
			if index >= 0 {
				result.Workspace.Tasks = append(result.Workspace.Tasks[:index], result.Workspace.Tasks[index+1:]...)
			}
		} else if index >= 0 {
			result.Workspace.Tasks[index] = *c.Value
		} else {
			result.Workspace.Tasks = append(result.Workspace.Tasks, *c.Value)
		}
	}
	for _, c := range changes.Habits {
		index := -1
		for i, habit := range result.Workspace.Habits {
			if habit.ID == c.ID {
				index = i
				break
			}
		}
		if c.Value == nil {
			if c.ExpectedVersion == 0 {
				return Snapshot{}, invalid("habits", "missing_record")
			}
			if index >= 0 {
				result.Workspace.Habits = append(result.Workspace.Habits[:index], result.Workspace.Habits[index+1:]...)
			}
		} else {
			normalized := normalizeHabit(*c.Value)
			if index >= 0 {
				result.Workspace.Habits[index] = normalized
			} else {
				result.Workspace.Habits = append(result.Workspace.Habits, normalized)
			}
		}
	}
	for _, c := range changes.Rewards {
		index := -1
		for i, reward := range result.Workspace.Rewards {
			if reward.ID == c.ID {
				index = i
				break
			}
		}
		if c.Value == nil {
			if c.ExpectedVersion == 0 {
				return Snapshot{}, invalid("rewards", "missing_record")
			}
			if index >= 0 {
				result.Workspace.Rewards = append(result.Workspace.Rewards[:index], result.Workspace.Rewards[index+1:]...)
			}
		} else if index >= 0 {
			result.Workspace.Rewards[index] = *c.Value
		} else {
			result.Workspace.Rewards = append(result.Workspace.Rewards, *c.Value)
		}
	}
	if changes.Settings != nil {
		result.Workspace.Settings = changes.Settings.Value
	}
	deriveStages(&result.Workspace, base.Workspace, now)
	if err := Validate(result.Workspace); err != nil {
		return Snapshot{}, err
	}
	oldProjects := map[string]Project{}
	newProjects := map[string]Project{}
	for _, p := range base.Workspace.Projects {
		oldProjects[p.ID] = p
	}
	for _, p := range result.Workspace.Projects {
		newProjects[p.ID] = p
	}
	oldTasks := map[string]Task{}
	newTasks := map[string]Task{}
	for _, task := range base.Workspace.Tasks {
		oldTasks[task.ID] = task
	}
	for _, task := range result.Workspace.Tasks {
		newTasks[task.ID] = task
	}
	for id, value := range newProjects {
		old, exists := oldProjects[id]
		if !exists || !reflect.DeepEqual(old, value) {
			result.RecordVersions.Projects[id]++
		}
	}
	for id := range oldProjects {
		if _, exists := newProjects[id]; !exists {
			result.RecordVersions.Projects[id]++
		}
	}
	for id, value := range newTasks {
		old, exists := oldTasks[id]
		if !exists || !reflect.DeepEqual(old, value) {
			result.RecordVersions.Tasks[id]++
		}
	}
	for id := range oldTasks {
		if _, exists := newTasks[id]; !exists {
			result.RecordVersions.Tasks[id]++
		}
	}
	oldHabits := map[string]Habit{}
	newHabits := map[string]Habit{}
	for _, h := range base.Workspace.Habits {
		oldHabits[h.ID] = normalizeHabit(h)
	}
	for _, h := range result.Workspace.Habits {
		newHabits[h.ID] = normalizeHabit(h)
	}
	for id, value := range newHabits {
		old, exists := oldHabits[id]
		if !exists || !reflect.DeepEqual(old, value) {
			result.RecordVersions.Habits[id]++
		}
	}
	for id := range oldHabits {
		if _, exists := newHabits[id]; !exists {
			result.RecordVersions.Habits[id]++
		}
	}
	oldRewards := map[string]Reward{}
	newRewards := map[string]Reward{}
	for _, r := range base.Workspace.Rewards {
		oldRewards[r.ID] = r
	}
	for _, r := range result.Workspace.Rewards {
		newRewards[r.ID] = r
	}
	for id, value := range newRewards {
		old, exists := oldRewards[id]
		if !exists || !reflect.DeepEqual(old, value) {
			result.RecordVersions.Rewards[id]++
		}
	}
	for id := range oldRewards {
		if _, exists := newRewards[id]; !exists {
			result.RecordVersions.Rewards[id]++
		}
	}
	for _, v := range result.RecordVersions.Tasks {
		if v > MaxServerRevision {
			return Snapshot{}, invalid("tasks", "version_limit")
		}
	}
	for _, v := range result.RecordVersions.Projects {
		if v > MaxServerRevision {
			return Snapshot{}, invalid("projects", "version_limit")
		}
	}
	for _, v := range result.RecordVersions.Habits {
		if v > MaxServerRevision {
			return Snapshot{}, invalid("habits", "version_limit")
		}
	}
	for _, v := range result.RecordVersions.Rewards {
		if v > MaxServerRevision {
			return Snapshot{}, invalid("rewards", "version_limit")
		}
	}
	if result.RecordVersions.Settings == 0 || base.Workspace.Settings != result.Workspace.Settings {
		result.RecordVersions.Settings++
	}
	if result.RecordVersions.Settings > MaxServerRevision {
		return Snapshot{}, invalid("settings", "version_limit")
	}
	result.ServerRevision++
	return result, nil
}

func deriveStages(state *Workspace, previous Workspace, now time.Time) {
	type progress struct {
		total, done, nonTodo int
		latest               *string
	}
	children := map[string]progress{}
	previousTasks := map[string]Task{}
	for _, task := range previous.Tasks {
		previousTasks[task.ID] = task
	}
	for _, task := range state.Tasks {
		if task.ParentID == nil {
			continue
		}
		p := children[*task.ParentID]
		p.total++
		if task.Status == "done" {
			p.done++
			if task.CompletedAt != nil {
				if p.latest == nil {
					p.latest = task.CompletedAt
				} else {
					a, ea := time.Parse(time.RFC3339Nano, *p.latest)
					b, eb := time.Parse(time.RFC3339Nano, *task.CompletedAt)
					if ea == nil && eb == nil && b.After(a) {
						p.latest = task.CompletedAt
					}
				}
			}
		}
		if task.Status != "todo" {
			p.nonTodo++
		}
		children[*task.ParentID] = p
	}
	for i := range state.Tasks {
		task := &state.Tasks[i]
		p, exists := children[task.ID]
		if !exists {
			continue
		}
		status := "todo"
		if p.done == p.total {
			status = "done"
		} else if p.nonTodo > 0 {
			status = "doing"
		}
		if status == "done" {
			before, exists := previousTasks[task.ID]
			if exists && before.Status == "done" && before.CompletedAt != nil {
				// Preserve the stored completion instant until the derived state
				// actually changes; ignore a submitted timestamp for this parent.
				completedAt := *before.CompletedAt
				task.CompletedAt = &completedAt
			} else {
				at := now.UTC().Truncate(time.Millisecond).Format(time.RFC3339Nano)
				if p.latest != nil {
					at = *p.latest
				}
				task.CompletedAt = &at
			}
		} else {
			task.CompletedAt = nil
		}
		task.Status = status
	}
}
