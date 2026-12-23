package workspace

const MaxServerRevision uint64 = 9007199254740991

type Snapshot struct {
	ServerRevision uint64         `json:"serverRevision"`
	Workspace      Workspace      `json:"workspace"`
	RecordVersions RecordVersions `json:"recordVersions"`
}

type RecordVersions struct {
	Projects map[string]uint64 `json:"projects"`
	Tasks    map[string]uint64 `json:"tasks"`
	Habits   map[string]uint64 `json:"habits"`
	Rewards  map[string]uint64 `json:"rewards"`
	Settings uint64            `json:"settings"`
}

type ProjectChange struct {
	ID              string   `json:"id"`
	ExpectedVersion uint64   `json:"expectedVersion"`
	Value           *Project `json:"value"`
}
type TaskChange struct {
	ID              string `json:"id"`
	ExpectedVersion uint64 `json:"expectedVersion"`
	Value           *Task  `json:"value"`
}
type HabitChange struct {
	ID              string `json:"id"`
	ExpectedVersion uint64 `json:"expectedVersion"`
	Value           *Habit `json:"value"`
}
type RewardChange struct {
	ID              string  `json:"id"`
	ExpectedVersion uint64  `json:"expectedVersion"`
	Value           *Reward `json:"value"`
}
type SettingsChange struct {
	ExpectedVersion uint64   `json:"expectedVersion"`
	Value           Settings `json:"value"`
}
type ChangeSet struct {
	Projects               []ProjectChange `json:"projects"`
	Tasks                  []TaskChange    `json:"tasks"`
	Habits                 []HabitChange   `json:"habits,omitempty"`
	Rewards                []RewardChange  `json:"rewards,omitempty"`
	Settings               *SettingsChange `json:"settings,omitempty"`
	ExpectedServerRevision *uint64         `json:"expectedServerRevision,omitempty"`
}

type Workspace struct {
	SchemaVersion int       `json:"schemaVersion"`
	Projects      []Project `json:"projects"`
	Tasks         []Task    `json:"tasks"`
	Habits        []Habit   `json:"habits"`
	Rewards       []Reward  `json:"rewards"`
	Settings      Settings  `json:"settings"`
}

type Reward struct {
	ID          string  `json:"id"`
	Title       string  `json:"title"`
	Note        string  `json:"note"`
	TargetKind  string  `json:"targetKind"`
	TargetID    *string `json:"targetId"`
	TargetTitle string  `json:"targetTitle"`
	TargetDays  *int    `json:"targetDays"`
	Status      string  `json:"status"`
	RedeemedOn  *string `json:"redeemedOn"`
}

type Habit struct {
	ID           string   `json:"id"`
	Title        string   `json:"title"`
	Note         string   `json:"note"`
	Color        string   `json:"color"`
	Frequency    string   `json:"frequency"`
	WeeklyTarget int      `json:"weeklyTarget"`
	Status       string   `json:"status"`
	Checkins     []string `json:"checkins"`
}

type Settings struct {
	ReduceMotion              bool `json:"reduceMotion"`
	DailyEntertainmentMinutes int  `json:"dailyEntertainmentMinutes"`
}

type Project struct {
	ID          string  `json:"id"`
	Title       string  `json:"title"`
	Description string  `json:"description"`
	Status      string  `json:"status"`
	Building    string  `json:"building"`
	Color       string  `json:"color,omitempty"`
	StartOn     *string `json:"startOn,omitempty"`
	DueOn       *string `json:"dueOn,omitempty"`
	Notes       string  `json:"notes,omitempty"`
}

type Task struct {
	ID          string  `json:"id"`
	Title       string  `json:"title"`
	Description string  `json:"description"`
	NextStep    string  `json:"nextStep"`
	Kind        string  `json:"kind"`
	Status      string  `json:"status"`
	Important   bool    `json:"important"`
	Urgent      bool    `json:"urgent"`
	Category    string  `json:"category"`
	ProjectID   *string `json:"projectId"`
	ParentID    *string `json:"parentId"`
	ScheduledOn *string `json:"scheduledOn"`
	StartOn     *string `json:"startOn"`
	DueOn       *string `json:"dueOn"`
	ReminderAt  *string `json:"reminderAt"`
	CompletedAt *string `json:"completedAt"`
}
