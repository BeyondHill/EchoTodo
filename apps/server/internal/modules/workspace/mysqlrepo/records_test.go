package mysqlrepo

import (
	"reflect"
	"testing"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
)

func TestTaskEventTypesPreserveFactsWithoutInventingImportCompletions(t *testing.T) {
	before := workspace.Task{ID: "t", Title: "旧标题", Kind: "task", Status: "todo", Category: "work"}
	completedAt, date := "2026-10-11T03:00:00Z", "2026-10-12"
	after := before
	after.Status = "done"
	after.CompletedAt = &completedAt
	after.ScheduledOn = &date
	after.Title = "新标题"
	for _, tc := range []struct {
		name              string
		before, after     *workspace.Task
		existed, imported bool
		want              []string
	}{
		{"import done", nil, &after, false, true, []string{"imported"}},
		{"create", nil, &before, false, false, []string{"created"}},
		{"restore", nil, &after, true, false, []string{"restored"}},
		{"complete reschedule edit", &before, &after, true, false, []string{"updated", "completed", "rescheduled"}},
		{"reopen", &after, &before, true, false, []string{"updated", "reopened", "rescheduled"}},
		{"delete", &before, nil, true, false, []string{"deleted"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := taskEventTypes(tc.before, tc.after, tc.existed, tc.imported); !reflect.DeepEqual(got, tc.want) {
				t.Fatalf("got %v, want %v", got, tc.want)
			}
		})
	}
}
