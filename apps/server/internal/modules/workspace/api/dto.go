package api

import (
	"bytes"
	"encoding/json"
	"fmt"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/response"
)

type SaveRequest struct {
	ExpectedServerRevision *uint64              `json:"expectedServerRevision"`
	Workspace              *workspace.Workspace `json:"workspace"`
	rawWorkspace           json.RawMessage
}

func (r *SaveRequest) UnmarshalJSON(data []byte) error {
	type plain SaveRequest
	var parsed plain
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&parsed); err != nil {
		return err
	}
	*r = SaveRequest(parsed)
	var raw map[string]json.RawMessage
	if err := json.Unmarshal(data, &raw); err != nil {
		return err
	}
	r.rawWorkspace = raw["workspace"]
	return nil
}

func (r SaveRequest) Validate() []response.ValidationDetail {
	var details []response.ValidationDetail
	if r.ExpectedServerRevision == nil {
		details = append(details, response.ValidationDetail{Field: "expectedServerRevision", Reason: "required"})
	} else if *r.ExpectedServerRevision >= workspace.MaxServerRevision {
		details = append(details, response.ValidationDetail{Field: "expectedServerRevision", Reason: "out_of_range"})
	}
	if r.Workspace == nil {
		return append(details, response.ValidationDetail{Field: "workspace", Reason: "required"})
	}
	details = append(details, requiredFields(r.rawWorkspace, "workspace", []string{"schemaVersion", "projects", "tasks", "settings"})...)
	var raw map[string]json.RawMessage
	_ = json.Unmarshal(r.rawWorkspace, &raw)
	details = append(details, requiredFields(raw["settings"], "workspace.settings", []string{"reduceMotion", "dailyEntertainmentMinutes"})...)
	collections := []struct {
		name   string
		fields []string
	}{
		{"projects", []string{"id", "title", "description", "status", "building"}},
		{"tasks", []string{"id", "title", "description", "nextStep", "kind", "status", "important", "urgent", "category"}},
	}
	if _, hasHabits := raw["habits"]; hasHabits {
		collections = append(collections, struct {
			name   string
			fields []string
		}{"habits", []string{"id", "title", "note", "color", "frequency", "weeklyTarget", "status", "checkins"}})
	}
	if _, hasRewards := raw["rewards"]; hasRewards {
		collections = append(collections, struct {
			name   string
			fields []string
		}{"rewards", []string{"id", "title", "note", "targetKind", "targetTitle", "status"}})
	}
	for _, collection := range collections {
		var records []json.RawMessage
		_ = json.Unmarshal(raw[collection.name], &records)
		for i, record := range records {
			details = append(details, requiredFields(record, fmt.Sprintf("workspace.%s[%d]", collection.name, i), collection.fields)...)
			if len(details) >= 20 {
				return details[:20]
			}
		}
	}
	return details
}

func requiredFields(raw json.RawMessage, path string, fields []string) []response.ValidationDetail {
	var obj map[string]json.RawMessage
	if err := json.Unmarshal(raw, &obj); err != nil || obj == nil {
		return []response.ValidationDetail{{Field: path, Reason: "required_object"}}
	}
	var details []response.ValidationDetail
	for _, field := range fields {
		value, ok := obj[field]
		if !ok || bytes.Equal(bytes.TrimSpace(value), []byte("null")) {
			details = append(details, response.ValidationDetail{Field: path + "." + field, Reason: "required"})
		}
	}
	return details
}
