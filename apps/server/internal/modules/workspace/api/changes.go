package api

import (
	"bytes"
	"encoding/json"
	"fmt"

	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi/response"
)

type ChangesRequest struct {
	workspace.ChangeSet
	raw map[string]json.RawMessage
}

func (r *ChangesRequest) UnmarshalJSON(data []byte) error {
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&r.ChangeSet); err != nil {
		return err
	}
	return json.Unmarshal(data, &r.raw)
}

func (r ChangesRequest) Validate() []response.ValidationDetail {
	details := requiredFieldsMap(r.raw, "", []string{"projects", "tasks"})
	collections := []struct {
		name   string
		fields []string
	}{
		{"projects", []string{"id", "title", "description", "status", "building"}},
		{"tasks", []string{"id", "title", "description", "nextStep", "kind", "status", "important", "urgent", "category"}},
	}
	if _, hasHabits := r.raw["habits"]; hasHabits {
		collections = append(collections, struct {
			name   string
			fields []string
		}{"habits", []string{"id", "title", "note", "color", "frequency", "weeklyTarget", "status", "checkins"}})
	}
	if _, hasRewards := r.raw["rewards"]; hasRewards {
		collections = append(collections, struct {
			name   string
			fields []string
		}{"rewards", []string{"id", "title", "note", "targetKind", "targetTitle", "status"}})
	}
	for _, collection := range collections {
		var records []json.RawMessage
		_ = json.Unmarshal(r.raw[collection.name], &records)
		for i, raw := range records {
			path := fmt.Sprintf("%s[%d]", collection.name, i)
			details = append(details, requiredFields(raw, path, []string{"id", "expectedVersion"})...)
			var obj map[string]json.RawMessage
			_ = json.Unmarshal(raw, &obj)
			value, exists := obj["value"]
			if !exists {
				details = append(details, response.ValidationDetail{Field: path + ".value", Reason: "required"})
			} else if !bytes.Equal(bytes.TrimSpace(value), []byte("null")) {
				details = append(details, requiredFields(value, path+".value", collection.fields)...)
			}
			if len(details) >= 20 {
				return details[:20]
			}
		}
	}
	if raw, exists := r.raw["settings"]; exists {
		details = append(details, requiredFields(raw, "settings", []string{"expectedVersion", "value"})...)
		var obj map[string]json.RawMessage
		_ = json.Unmarshal(raw, &obj)
		details = append(details, requiredFields(obj["value"], "settings.value", []string{"reduceMotion", "dailyEntertainmentMinutes"})...)
	}
	if raw, exists := r.raw["expectedServerRevision"]; exists && bytes.Equal(bytes.TrimSpace(raw), []byte("null")) {
		details = append(details, response.ValidationDetail{Field: "expectedServerRevision", Reason: "required"})
	}
	if len(details) > 0 {
		return details
	}
	if err := workspace.ValidateChanges(r.ChangeSet); err != nil {
		if e, ok := err.(*workspace.ValidationError); ok {
			return []response.ValidationDetail{{Field: e.Field, Reason: e.Reason}}
		}
	}
	return nil
}

func requiredFieldsMap(raw map[string]json.RawMessage, path string, fields []string) []response.ValidationDetail {
	var details []response.ValidationDetail
	for _, field := range fields {
		value, ok := raw[field]
		if !ok || bytes.Equal(bytes.TrimSpace(value), []byte("null")) {
			name := field
			if path != "" {
				name = path + "." + field
			}
			details = append(details, response.ValidationDetail{Field: name, Reason: "required"})
		}
	}
	return details
}

type ImportRequest struct{ SaveRequest }

func (r *ImportRequest) UnmarshalJSON(data []byte) error { return json.Unmarshal(data, &r.SaveRequest) }
func (r ImportRequest) Validate() []response.ValidationDetail {
	details := r.SaveRequest.Validate()
	if r.ExpectedServerRevision != nil && *r.ExpectedServerRevision != 0 {
		details = append(details, response.ValidationDetail{Field: "expectedServerRevision", Reason: "initial_import_only"})
	}
	return details
}
